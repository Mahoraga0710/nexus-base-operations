CREATE OR REPLACE FUNCTION public.approve_ai_task_plan(
  p_project_id uuid,
  p_new_tasks jsonb DEFAULT '[]'::jsonb,
  p_assignments jsonb DEFAULT '[]'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_item jsonb;
  v_draft_key text;
  v_parent_key text;
  v_parent_id uuid;
  v_task_id uuid;
  v_assignee_id uuid;
  v_title text;
  v_description text;
  v_priority public.priority_level;
  v_due_date date;
  v_ids jsonb := '{}'::jsonb;
  v_seen jsonb := '{}'::jsonb;
  v_created integer := 0;
  v_assigned integer := 0;
  v_position integer;
BEGIN
  IF v_actor IS NULL
     OR NOT public.is_staff(v_actor)
     OR NOT EXISTS (
       SELECT 1 FROM public.profiles p
       WHERE p.id = v_actor AND p.status = 'active'
     ) THEN
    RAISE EXCEPTION 'Only active staff can approve AI task plans' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.projects p WHERE p.id = p_project_id) THEN
    RAISE EXCEPTION 'Project not found or unavailable' USING ERRCODE = 'P0002';
  END IF;

  IF p_new_tasks IS NULL OR jsonb_typeof(p_new_tasks) <> 'array'
     OR jsonb_array_length(p_new_tasks) > 80 THEN
    RAISE EXCEPTION 'New task list must contain at most 80 tasks';
  END IF;
  IF p_assignments IS NULL OR jsonb_typeof(p_assignments) <> 'array'
     OR jsonb_array_length(p_assignments) > 80 THEN
    RAISE EXCEPTION 'Assignment list must contain at most 80 tasks';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_new_tasks) AS item(value) LOOP
    IF jsonb_typeof(v_item) <> 'object' THEN
      RAISE EXCEPTION 'Each task draft must be an object';
    END IF;

    v_draft_key := v_item ->> 'draft_id';
    v_title := btrim(COALESCE(v_item ->> 'title', ''));
    v_description := NULLIF(btrim(COALESCE(v_item ->> 'description', '')), '');
    v_parent_key := NULLIF(v_item ->> 'parent_draft_id', '');
    v_assignee_id := NULLIF(v_item ->> 'assignee_id', '')::uuid;
    v_due_date := NULLIF(v_item ->> 'due_date', '')::date;

    IF v_draft_key IS NULL OR length(v_draft_key) > 80 OR v_draft_key = ''
       OR v_ids ? v_draft_key THEN
      RAISE EXCEPTION 'Task draft identifiers must be unique and valid';
    END IF;
    IF v_title = '' OR length(v_title) > 200 THEN
      RAISE EXCEPTION 'Task titles must be between 1 and 200 characters';
    END IF;
    IF v_description IS NOT NULL AND length(v_description) > 5000 THEN
      RAISE EXCEPTION 'Task descriptions cannot exceed 5000 characters';
    END IF;

    v_priority := COALESCE(NULLIF(v_item ->> 'priority', ''), 'medium')::public.priority_level;
    v_parent_id := NULL;
    IF v_parent_key IS NOT NULL THEN
      IF NOT (v_ids ? v_parent_key) THEN
        RAISE EXCEPTION 'A task parent must be included earlier in the approved task list';
      END IF;
      v_parent_id := (v_ids ->> v_parent_key)::uuid;
    END IF;

    IF v_assignee_id IS NOT NULL AND NOT EXISTS (
      SELECT 1
      FROM public.profiles p
      JOIN public.user_roles r ON r.user_id = p.id
      WHERE p.id = v_assignee_id
        AND p.status = 'active'
        AND r.role IN ('admin', 'employee')
    ) THEN
      RAISE EXCEPTION 'Every task owner must be an active Admin or Employee';
    END IF;

    SELECT COALESCE(MAX(t.position), 0) + 1 INTO v_position
    FROM public.tasks t WHERE t.project_id = p_project_id;

    INSERT INTO public.tasks (
      project_id, parent_task_id, title, description, status, priority,
      assignee_id, due_date, position, created_by
    ) VALUES (
      p_project_id, v_parent_id, v_title, v_description, 'todo', v_priority,
      v_assignee_id, v_due_date, v_position, v_actor
    ) RETURNING id INTO v_task_id;

    v_ids := jsonb_set(v_ids, ARRAY[v_draft_key], to_jsonb(v_task_id::text), true);
    v_created := v_created + 1;
  END LOOP;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_assignments) AS item(value) LOOP
    IF jsonb_typeof(v_item) <> 'object' THEN
      RAISE EXCEPTION 'Each assignment must be an object';
    END IF;

    v_task_id := (v_item ->> 'task_id')::uuid;
    v_assignee_id := (v_item ->> 'assignee_id')::uuid;

    IF v_seen ? v_task_id::text THEN
      RAISE EXCEPTION 'A task can appear only once in the approved assignment list';
    END IF;
    v_seen := jsonb_set(v_seen, ARRAY[v_task_id::text], 'true'::jsonb, true);

    IF NOT EXISTS (
      SELECT 1
      FROM public.profiles p
      JOIN public.user_roles r ON r.user_id = p.id
      WHERE p.id = v_assignee_id
        AND p.status = 'active'
        AND r.role IN ('admin', 'employee')
    ) THEN
      RAISE EXCEPTION 'Every task owner must be an active Admin or Employee';
    END IF;

    UPDATE public.tasks t
    SET assignee_id = v_assignee_id
    WHERE t.id = v_task_id
      AND t.project_id = p_project_id
      AND t.assignee_id IS NULL
      AND t.status NOT IN ('done', 'requested');

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Only open, unassigned tasks in the selected project can be assigned';
    END IF;
    v_assigned := v_assigned + 1;
  END LOOP;

  RETURN jsonb_build_object('created_count', v_created, 'assigned_count', v_assigned);
END;
$function$;

REVOKE ALL ON FUNCTION public.approve_ai_task_plan(uuid, jsonb, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.approve_ai_task_plan(uuid, jsonb, jsonb) FROM anon;
GRANT EXECUTE ON FUNCTION public.approve_ai_task_plan(uuid, jsonb, jsonb) TO authenticated;