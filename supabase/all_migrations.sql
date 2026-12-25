-- === 20260915101228_4ed3f5cb-6b51-417a-8c3d-7ab986646fb0.sql ===
-- ENUMS
CREATE TYPE public.app_role AS ENUM ('admin', 'employee', 'client');
CREATE TYPE public.client_status AS ENUM ('prospect', 'active', 'archived');
CREATE TYPE public.project_status AS ENUM ('planning', 'active', 'on_hold', 'completed', 'cancelled');
CREATE TYPE public.priority_level AS ENUM ('low', 'medium', 'high', 'urgent');
CREATE TYPE public.task_status AS ENUM ('backlog', 'todo', 'in_progress', 'review', 'done');
CREATE TYPE public.project_member_role AS ENUM ('lead', 'member', 'viewer');

-- SHARED TRIGGER FN
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END; $$;

-- PROFILES
CREATE TABLE public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT,
  avatar_url TEXT,
  job_title TEXT,
  phone TEXT,
  client_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- USER ROLES
CREATE TABLE public.user_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.app_role NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);
GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

-- SECURITY DEFINER HELPERS
CREATE OR REPLACE FUNCTION public.has_role(_user_id UUID, _role public.app_role)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role);
$$;

CREATE OR REPLACE FUNCTION public.is_staff(_user_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role IN ('admin','employee'));
$$;

CREATE OR REPLACE FUNCTION public.current_client_id()
RETURNS UUID LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT client_id FROM public.profiles WHERE id = auth.uid();
$$;

-- CLIENTS
CREATE TABLE public.clients (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  industry TEXT,
  website TEXT,
  contact_email TEXT,
  contact_phone TEXT,
  status public.client_status NOT NULL DEFAULT 'active',
  owner_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  notes TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clients TO authenticated;
GRANT ALL ON public.clients TO service_role;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE SET NULL;

-- PROJECTS
CREATE TABLE public.projects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id UUID NOT NULL REFERENCES public.clients(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT,
  status public.project_status NOT NULL DEFAULT 'planning',
  priority public.priority_level NOT NULL DEFAULT 'medium',
  start_date DATE,
  due_date DATE,
  budget NUMERIC(14,2),
  lead_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.projects TO authenticated;
GRANT ALL ON public.projects TO service_role;
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
CREATE INDEX idx_projects_client ON public.projects(client_id);

-- PROJECT MEMBERS
CREATE TABLE public.project_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role public.project_member_role NOT NULL DEFAULT 'member',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (project_id, user_id)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.project_members TO authenticated;
GRANT ALL ON public.project_members TO service_role;
ALTER TABLE public.project_members ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_project_member(_project_id UUID, _user_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.project_members WHERE project_id = _project_id AND user_id = _user_id)
      OR EXISTS (SELECT 1 FROM public.projects WHERE id = _project_id AND lead_id = _user_id);
$$;

CREATE OR REPLACE FUNCTION public.can_view_project(_project_id UUID, _user_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT public.is_staff(_user_id)
      OR EXISTS (
        SELECT 1 FROM public.projects p
        JOIN public.profiles pr ON pr.id = _user_id
        WHERE p.id = _project_id AND p.client_id = pr.client_id AND pr.client_id IS NOT NULL
      );
$$;

-- TASKS
CREATE TABLE public.tasks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  parent_task_id UUID REFERENCES public.tasks(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  status public.task_status NOT NULL DEFAULT 'backlog',
  priority public.priority_level NOT NULL DEFAULT 'medium',
  assignee_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  due_date DATE,
  position INTEGER NOT NULL DEFAULT 0,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tasks TO authenticated;
GRANT ALL ON public.tasks TO service_role;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
CREATE INDEX idx_tasks_project ON public.tasks(project_id);
CREATE INDEX idx_tasks_assignee ON public.tasks(assignee_id);

-- COMMENTS
CREATE TABLE public.comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID REFERENCES public.projects(id) ON DELETE CASCADE,
  task_id UUID REFERENCES public.tasks(id) ON DELETE CASCADE,
  parent_comment_id UUID REFERENCES public.comments(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  is_internal BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT comments_target_check CHECK (project_id IS NOT NULL OR task_id IS NOT NULL)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.comments TO authenticated;
GRANT ALL ON public.comments TO service_role;
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;

-- ACTIVITY EVENTS
CREATE TABLE public.activity_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  entity_type TEXT NOT NULL,
  entity_id UUID,
  project_id UUID REFERENCES public.projects(id) ON DELETE CASCADE,
  client_id UUID REFERENCES public.clients(id) ON DELETE CASCADE,
  event_type TEXT NOT NULL,
  summary TEXT,
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT ON public.activity_events TO authenticated;
GRANT ALL ON public.activity_events TO service_role;
ALTER TABLE public.activity_events ENABLE ROW LEVEL SECURITY;
CREATE INDEX idx_activity_project ON public.activity_events(project_id);
CREATE INDEX idx_activity_created ON public.activity_events(created_at DESC);

-- NOTIFICATIONS
CREATE TABLE public.notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type TEXT NOT NULL DEFAULT 'general',
  title TEXT NOT NULL,
  body TEXT,
  link TEXT,
  is_read BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, UPDATE, DELETE ON public.notifications TO authenticated;
GRANT ALL ON public.notifications TO service_role;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
CREATE INDEX idx_notifications_user ON public.notifications(user_id, is_read);

-- UPDATED_AT TRIGGERS
CREATE TRIGGER trg_profiles_updated BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER trg_clients_updated BEFORE UPDATE ON public.clients FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER trg_projects_updated BEFORE UPDATE ON public.projects FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER trg_tasks_updated BEFORE UPDATE ON public.tasks FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER trg_comments_updated BEFORE UPDATE ON public.comments FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- POLICIES: PROFILES
CREATE POLICY "profiles_select_own" ON public.profiles FOR SELECT TO authenticated USING (id = auth.uid());
CREATE POLICY "profiles_select_staff" ON public.profiles FOR SELECT TO authenticated USING (public.is_staff(auth.uid()));
CREATE POLICY "profiles_select_same_client" ON public.profiles FOR SELECT TO authenticated
  USING (client_id IS NOT NULL AND client_id = public.current_client_id());
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY "profiles_admin_all" ON public.profiles FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));

-- POLICIES: USER ROLES
CREATE POLICY "user_roles_select_own" ON public.user_roles FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "user_roles_select_staff" ON public.user_roles FOR SELECT TO authenticated USING (public.is_staff(auth.uid()));
CREATE POLICY "user_roles_admin_all" ON public.user_roles FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));

-- POLICIES: CLIENTS
CREATE POLICY "clients_select_staff" ON public.clients FOR SELECT TO authenticated USING (public.is_staff(auth.uid()));
CREATE POLICY "clients_select_own_company" ON public.clients FOR SELECT TO authenticated USING (id = public.current_client_id());
CREATE POLICY "clients_insert_staff" ON public.clients FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "clients_update_staff" ON public.clients FOR UPDATE TO authenticated
  USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "clients_delete_admin" ON public.clients FOR DELETE TO authenticated USING (public.has_role(auth.uid(), 'admin'));

-- POLICIES: PROJECTS
CREATE POLICY "projects_select_staff" ON public.projects FOR SELECT TO authenticated USING (public.is_staff(auth.uid()));
CREATE POLICY "projects_select_client" ON public.projects FOR SELECT TO authenticated USING (client_id = public.current_client_id());
CREATE POLICY "projects_insert_staff" ON public.projects FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "projects_update_lead_or_admin" ON public.projects FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin') OR public.is_project_member(id, auth.uid()))
  WITH CHECK (public.has_role(auth.uid(), 'admin') OR public.is_project_member(id, auth.uid()));
CREATE POLICY "projects_delete_admin" ON public.projects FOR DELETE TO authenticated USING (public.has_role(auth.uid(), 'admin'));

-- POLICIES: PROJECT MEMBERS
CREATE POLICY "project_members_select" ON public.project_members FOR SELECT TO authenticated
  USING (public.can_view_project(project_id, auth.uid()));
CREATE POLICY "project_members_write_staff" ON public.project_members FOR ALL TO authenticated
  USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

-- POLICIES: TASKS
CREATE POLICY "tasks_select" ON public.tasks FOR SELECT TO authenticated
  USING (public.can_view_project(project_id, auth.uid()));
CREATE POLICY "tasks_insert_staff" ON public.tasks FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "tasks_update_staff" ON public.tasks FOR UPDATE TO authenticated
  USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "tasks_delete_staff" ON public.tasks FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin') OR public.is_project_member(project_id, auth.uid()));

-- POLICIES: COMMENTS
CREATE OR REPLACE FUNCTION public.comment_project_id(_project_id UUID, _task_id UUID)
RETURNS UUID LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(_project_id, (SELECT project_id FROM public.tasks WHERE id = _task_id));
$$;

CREATE POLICY "comments_select" ON public.comments FOR SELECT TO authenticated
  USING (
    public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid())
    AND (is_internal = false OR public.is_staff(auth.uid()))
  );
CREATE POLICY "comments_insert_own" ON public.comments FOR INSERT TO authenticated
  WITH CHECK (
    author_id = auth.uid()
    AND public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid())
    AND (is_internal = false OR public.is_staff(auth.uid()))
  );
CREATE POLICY "comments_update_own" ON public.comments FOR UPDATE TO authenticated
  USING (author_id = auth.uid()) WITH CHECK (author_id = auth.uid());
CREATE POLICY "comments_delete_own_or_admin" ON public.comments FOR DELETE TO authenticated
  USING (author_id = auth.uid() OR public.has_role(auth.uid(), 'admin'));

-- POLICIES: ACTIVITY EVENTS
CREATE POLICY "activity_select" ON public.activity_events FOR SELECT TO authenticated
  USING (
    public.is_staff(auth.uid())
    OR (project_id IS NOT NULL AND public.can_view_project(project_id, auth.uid()))
    OR (client_id IS NOT NULL AND client_id = public.current_client_id())
  );
CREATE POLICY "activity_insert_self" ON public.activity_events FOR INSERT TO authenticated
  WITH CHECK (actor_id = auth.uid());

-- POLICIES: NOTIFICATIONS
CREATE POLICY "notifications_select_own" ON public.notifications FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "notifications_update_own" ON public.notifications FOR UPDATE TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
CREATE POLICY "notifications_delete_own" ON public.notifications FOR DELETE TO authenticated USING (user_id = auth.uid());

-- NEW USER HANDLER
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  desired TEXT;
  assigned public.app_role;
BEGIN
  INSERT INTO public.profiles (id, full_name, avatar_url)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', NEW.raw_user_meta_data ->> 'name', split_part(NEW.email, '@', 1)),
    NEW.raw_user_meta_data ->> 'avatar_url'
  )
  ON CONFLICT (id) DO NOTHING;

  IF NOT EXISTS (SELECT 1 FROM public.user_roles) THEN
    assigned := 'admin';
  ELSE
    desired := NEW.raw_user_meta_data ->> 'role';
    IF desired IN ('employee', 'client') THEN
      assigned := desired::public.app_role;
    ELSE
      assigned := 'client';
    END IF;
  END IF;

  INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, assigned)
  ON CONFLICT (user_id, role) DO NOTHING;

  RETURN NEW;
END; $$;

CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ACTIVITY + NOTIFICATION TRIGGERS
CREATE OR REPLACE FUNCTION public.log_task_activity()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, event_type, summary)
    VALUES (auth.uid(), 'task', NEW.id, NEW.project_id, 'task_created', NEW.title);
    IF NEW.assignee_id IS NOT NULL AND NEW.assignee_id <> COALESCE(auth.uid(), '00000000-0000-0000-0000-000000000000') THEN
      INSERT INTO public.notifications (user_id, type, title, body, link)
      VALUES (NEW.assignee_id, 'task_assigned', 'New task assigned', NEW.title, '/tasks');
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.status IS DISTINCT FROM OLD.status THEN
      INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, event_type, summary, details)
      VALUES (auth.uid(), 'task', NEW.id, NEW.project_id, 'task_status_changed', NEW.title,
              jsonb_build_object('from', OLD.status, 'to', NEW.status));
    END IF;
    IF NEW.assignee_id IS DISTINCT FROM OLD.assignee_id AND NEW.assignee_id IS NOT NULL THEN
      INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, event_type, summary)
      VALUES (auth.uid(), 'task', NEW.id, NEW.project_id, 'task_assigned', NEW.title);
      INSERT INTO public.notifications (user_id, type, title, body, link)
      VALUES (NEW.assignee_id, 'task_assigned', 'Task assigned to you', NEW.title, '/tasks');
    END IF;
  END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER trg_task_activity
AFTER INSERT OR UPDATE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION public.log_task_activity();

CREATE OR REPLACE FUNCTION public.log_project_activity()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, client_id, event_type, summary)
    VALUES (auth.uid(), 'project', NEW.id, NEW.id, NEW.client_id, 'project_created', NEW.name);
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, client_id, event_type, summary, details)
    VALUES (auth.uid(), 'project', NEW.id, NEW.id, NEW.client_id, 'project_status_changed', NEW.name,
            jsonb_build_object('from', OLD.status, 'to', NEW.status));
  END IF;
  RETURN NEW;
END; $$;

CREATE TRIGGER trg_project_activity
AFTER INSERT OR UPDATE ON public.projects
FOR EACH ROW EXECUTE FUNCTION public.log_project_activity();

CREATE OR REPLACE FUNCTION public.log_comment_activity()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE pid UUID;
BEGIN
  pid := public.comment_project_id(NEW.project_id, NEW.task_id);
  INSERT INTO public.activity_events (actor_id, entity_type, entity_id, project_id, event_type, summary)
  VALUES (NEW.author_id, 'comment', NEW.id, pid, 'comment_added', left(NEW.body, 140));
  RETURN NEW;
END; $$;

CREATE TRIGGER trg_comment_activity
AFTER INSERT ON public.comments
FOR EACH ROW EXECUTE FUNCTION public.log_comment_activity();

CREATE OR REPLACE FUNCTION public.log_client_activity()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.activity_events (actor_id, entity_type, entity_id, client_id, event_type, summary)
  VALUES (auth.uid(), 'client', NEW.id, NEW.id, CASE WHEN TG_OP = 'INSERT' THEN 'client_created' ELSE 'client_updated' END, NEW.name);
  RETURN NEW;
END; $$;

CREATE TRIGGER trg_client_activity
AFTER INSERT OR UPDATE ON public.clients
FOR EACH ROW EXECUTE FUNCTION public.log_client_activity();

-- === 20260915101254_0b0e335b-977e-4a20-8214-3a46e34bee3e.sql ===
-- Trigger-only functions: not callable by any client
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_task_activity() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_project_activity() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_comment_activity() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_client_activity() FROM PUBLIC, anon, authenticated;

-- Policy helper functions: signed-in only (required for row-level policy evaluation)
REVOKE ALL ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_staff(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.current_client_id() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_project_member(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_view_project(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.comment_project_id(uuid, uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_staff(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_client_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_project_member(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_project(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.comment_project_id(uuid, uuid) TO authenticated;

-- === 20260915111644_1453903b-155e-46bb-9d07-184111a2e30f.sql ===
-- 1. account status
DO $$ BEGIN
  CREATE TYPE public.account_status AS ENUM ('pending','active','suspended','disabled');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS email TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS status public.account_status NOT NULL DEFAULT 'active';

UPDATE public.profiles p SET email = u.email FROM auth.users u WHERE u.id = p.id AND p.email IS NULL;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE
  desired TEXT;
  assigned public.app_role;
BEGIN
  INSERT INTO public.profiles (id, full_name, avatar_url, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', NEW.raw_user_meta_data ->> 'name', split_part(NEW.email, '@', 1)),
    NEW.raw_user_meta_data ->> 'avatar_url',
    NEW.email
  )
  ON CONFLICT (id) DO UPDATE SET email = EXCLUDED.email;

  IF NOT EXISTS (SELECT 1 FROM public.user_roles) THEN
    assigned := 'admin';
  ELSE
    desired := NEW.raw_user_meta_data ->> 'role';
    IF desired IN ('employee', 'client') THEN
      assigned := desired::public.app_role;
    ELSE
      assigned := 'client';
    END IF;
  END IF;

  INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, assigned)
  ON CONFLICT (user_id, role) DO NOTHING;

  RETURN NEW;
END; $function$;

-- 2. feedback
DO $$ BEGIN
  CREATE TYPE public.feedback_status AS ENUM ('open','acknowledged','resolved');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.feedback (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  client_id UUID REFERENCES public.clients(id) ON DELETE SET NULL,
  author_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  subject TEXT NOT NULL,
  body TEXT NOT NULL,
  rating INTEGER CHECK (rating BETWEEN 1 AND 5),
  status public.feedback_status NOT NULL DEFAULT 'open',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.feedback TO authenticated;
GRANT ALL ON public.feedback TO service_role;
ALTER TABLE public.feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS feedback_select ON public.feedback;
CREATE POLICY feedback_select ON public.feedback FOR SELECT TO authenticated
  USING (public.can_view_project(project_id, auth.uid()));
DROP POLICY IF EXISTS feedback_insert ON public.feedback;
CREATE POLICY feedback_insert ON public.feedback FOR INSERT TO authenticated
  WITH CHECK (author_id = auth.uid() AND public.can_view_project(project_id, auth.uid()));
DROP POLICY IF EXISTS feedback_update ON public.feedback;
CREATE POLICY feedback_update ON public.feedback FOR UPDATE TO authenticated
  USING (author_id = auth.uid() OR public.is_staff(auth.uid()))
  WITH CHECK (author_id = auth.uid() OR public.is_staff(auth.uid()));
DROP POLICY IF EXISTS feedback_delete_admin ON public.feedback;
CREATE POLICY feedback_delete_admin ON public.feedback FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

DROP TRIGGER IF EXISTS trg_feedback_updated ON public.feedback;
CREATE TRIGGER trg_feedback_updated BEFORE UPDATE ON public.feedback
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX IF NOT EXISTS idx_feedback_project ON public.feedback(project_id);

-- 3. files
CREATE TABLE IF NOT EXISTS public.files (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id UUID REFERENCES public.projects(id) ON DELETE CASCADE,
  task_id UUID REFERENCES public.tasks(id) ON DELETE CASCADE,
  client_id UUID REFERENCES public.clients(id) ON DELETE SET NULL,
  uploader_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  file_name TEXT NOT NULL,
  storage_path TEXT NOT NULL,
  mime_type TEXT,
  size_bytes BIGINT,
  is_internal BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT files_target_check CHECK (project_id IS NOT NULL OR task_id IS NOT NULL)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.files TO authenticated;
GRANT ALL ON public.files TO service_role;
ALTER TABLE public.files ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS files_select ON public.files;
CREATE POLICY files_select ON public.files FOR SELECT TO authenticated
  USING (public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid())
         AND (is_internal = false OR public.is_staff(auth.uid())));
DROP POLICY IF EXISTS files_insert ON public.files;
CREATE POLICY files_insert ON public.files FOR INSERT TO authenticated
  WITH CHECK (uploader_id = auth.uid()
    AND public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid())
    AND (is_internal = false OR public.is_staff(auth.uid())));
DROP POLICY IF EXISTS files_update_own_or_staff ON public.files;
CREATE POLICY files_update_own_or_staff ON public.files FOR UPDATE TO authenticated
  USING (uploader_id = auth.uid() OR public.is_staff(auth.uid()))
  WITH CHECK (uploader_id = auth.uid() OR public.is_staff(auth.uid()));
DROP POLICY IF EXISTS files_delete ON public.files;
CREATE POLICY files_delete ON public.files FOR DELETE TO authenticated
  USING (uploader_id = auth.uid() OR public.has_role(auth.uid(), 'admin'));

DROP TRIGGER IF EXISTS trg_files_updated ON public.files;
CREATE TRIGGER trg_files_updated BEFORE UPDATE ON public.files
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE INDEX IF NOT EXISTS idx_files_project ON public.files(project_id);
CREATE INDEX IF NOT EXISTS idx_files_task ON public.files(task_id);

-- === 20260918172601_7dffd4e2-7495-4246-86e9-acc27ef65880.sql ===
-- New enum types
CREATE TYPE public.request_kind AS ENUM ('task', 'project');
CREATE TYPE public.request_status AS ENUM ('submitted', 'accepted', 'declined', 'completed');
CREATE TYPE public.plan_tier AS ENUM ('free', 'pro', 'enterprise');

-- Tasks can be in a client-requested state
ALTER TYPE public.task_status ADD VALUE IF NOT EXISTS 'requested';

-- Client requests
CREATE TABLE public.client_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id uuid NOT NULL REFERENCES public.clients(id) ON DELETE CASCADE,
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  kind public.request_kind NOT NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  title text NOT NULL,
  body text NOT NULL,
  priority public.priority_level NOT NULL DEFAULT 'medium',
  desired_date date,
  status public.request_status NOT NULL DEFAULT 'submitted',
  resolution_note text,
  resolved_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  resolved_at timestamptz,
  created_task_id uuid REFERENCES public.tasks(id) ON DELETE SET NULL,
  created_project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT client_requests_task_needs_project CHECK (kind <> 'task' OR project_id IS NOT NULL)
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.client_requests TO authenticated;
GRANT ALL ON public.client_requests TO service_role;
ALTER TABLE public.client_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY client_requests_select ON public.client_requests
  FOR SELECT TO authenticated
  USING (public.is_staff(auth.uid()) OR client_id = public.current_client_id());

CREATE POLICY client_requests_insert ON public.client_requests
  FOR INSERT TO authenticated
  WITH CHECK (
    requester_id = auth.uid()
    AND (
      public.is_staff(auth.uid())
      OR (
        client_id = public.current_client_id()
        AND status = 'submitted'
        AND (project_id IS NULL OR public.can_view_project(project_id, auth.uid()))
      )
    )
  );

CREATE POLICY client_requests_update_staff ON public.client_requests
  FOR UPDATE TO authenticated
  USING (public.is_staff(auth.uid()))
  WITH CHECK (public.is_staff(auth.uid()));

CREATE POLICY client_requests_update_own_pending ON public.client_requests
  FOR UPDATE TO authenticated
  USING (requester_id = auth.uid() AND client_id = public.current_client_id() AND status = 'submitted')
  WITH CHECK (requester_id = auth.uid() AND client_id = public.current_client_id() AND status = 'submitted');

CREATE POLICY client_requests_delete_admin ON public.client_requests
  FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role));

CREATE INDEX client_requests_client_idx ON public.client_requests (client_id, created_at DESC);
CREATE INDEX client_requests_status_idx ON public.client_requests (status, created_at DESC);
CREATE INDEX client_requests_project_idx ON public.client_requests (project_id);

CREATE TRIGGER client_requests_set_updated_at
  BEFORE UPDATE ON public.client_requests
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Helper: can the current user see a given request
CREATE OR REPLACE FUNCTION public.can_view_request(_request_id uuid, _user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.client_requests r
    WHERE r.id = _request_id
      AND (public.is_staff(_user_id) OR r.client_id = public.current_client_id())
  )
$$;

REVOKE EXECUTE ON FUNCTION public.can_view_request(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_view_request(uuid, uuid) TO authenticated;

-- Reference links on a request
CREATE TABLE public.request_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL REFERENCES public.client_requests(id) ON DELETE CASCADE,
  url text NOT NULL,
  label text,
  created_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.request_links TO authenticated;
GRANT ALL ON public.request_links TO service_role;
ALTER TABLE public.request_links ENABLE ROW LEVEL SECURITY;

CREATE POLICY request_links_select ON public.request_links
  FOR SELECT TO authenticated
  USING (public.can_view_request(request_id, auth.uid()));

CREATE POLICY request_links_insert ON public.request_links
  FOR INSERT TO authenticated
  WITH CHECK (public.can_view_request(request_id, auth.uid()));

CREATE POLICY request_links_delete ON public.request_links
  FOR DELETE TO authenticated
  USING (
    public.is_staff(auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.client_requests r
      WHERE r.id = request_id AND r.requester_id = auth.uid() AND r.status = 'submitted'
    )
  );

CREATE INDEX request_links_request_idx ON public.request_links (request_id);

-- Files may belong to a request
ALTER TABLE public.files ADD COLUMN request_id uuid REFERENCES public.client_requests(id) ON DELETE CASCADE;
CREATE INDEX files_request_idx ON public.files (request_id);

DROP POLICY IF EXISTS files_select ON public.files;
CREATE POLICY files_select ON public.files
  FOR SELECT TO authenticated
  USING (
    (
      (request_id IS NOT NULL AND public.can_view_request(request_id, auth.uid()))
      OR (request_id IS NULL AND public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid()))
    )
    AND (is_internal = false OR public.is_staff(auth.uid()))
  );

DROP POLICY IF EXISTS files_insert ON public.files;
CREATE POLICY files_insert ON public.files
  FOR INSERT TO authenticated
  WITH CHECK (
    uploader_id = auth.uid()
    AND (
      (request_id IS NOT NULL AND public.can_view_request(request_id, auth.uid()))
      OR (request_id IS NULL AND public.can_view_project(public.comment_project_id(project_id, task_id), auth.uid()))
    )
    AND (is_internal = false OR public.is_staff(auth.uid()))
  );

-- Subscriptions per client company
CREATE TABLE public.client_subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id uuid NOT NULL UNIQUE REFERENCES public.clients(id) ON DELETE CASCADE,
  tier public.plan_tier NOT NULL DEFAULT 'free',
  status text NOT NULL DEFAULT 'active',
  stripe_customer_id text,
  stripe_subscription_id text,
  current_period_end timestamptz,
  cancel_at_period_end boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT ON public.client_subscriptions TO authenticated;
GRANT ALL ON public.client_subscriptions TO service_role;
ALTER TABLE public.client_subscriptions ENABLE ROW LEVEL SECURITY;

CREATE POLICY client_subscriptions_select ON public.client_subscriptions
  FOR SELECT TO authenticated
  USING (public.is_staff(auth.uid()) OR client_id = public.current_client_id());

CREATE TRIGGER client_subscriptions_set_updated_at
  BEFORE UPDATE ON public.client_subscriptions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Daily request usage per company
CREATE TABLE public.request_usage (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id uuid NOT NULL REFERENCES public.clients(id) ON DELETE CASCADE,
  usage_date date NOT NULL DEFAULT (now() AT TIME ZONE 'utc')::date,
  request_count integer NOT NULL DEFAULT 0,
  last_request_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (client_id, usage_date)
);

GRANT SELECT ON public.request_usage TO authenticated;
GRANT ALL ON public.request_usage TO service_role;
ALTER TABLE public.request_usage ENABLE ROW LEVEL SECURITY;

CREATE POLICY request_usage_select ON public.request_usage
  FOR SELECT TO authenticated
  USING (public.is_staff(auth.uid()) OR client_id = public.current_client_id());

CREATE TRIGGER request_usage_set_updated_at
  BEFORE UPDATE ON public.request_usage
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Daily allowance per tier
CREATE OR REPLACE FUNCTION public.tier_daily_limit(_tier public.plan_tier)
RETURNS integer
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE _tier
    WHEN 'free' THEN 5
    WHEN 'pro' THEN 50
    ELSE NULL
  END
$$;

REVOKE EXECUTE ON FUNCTION public.tier_daily_limit(public.plan_tier) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.tier_daily_limit(public.plan_tier) TO authenticated;


-- === 20260918172611_a2f31797-c758-4733-825e-43e83f418123.sql ===
CREATE OR REPLACE FUNCTION public.tier_daily_limit(_tier public.plan_tier)
RETURNS integer
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT CASE _tier
    WHEN 'free' THEN 5
    WHEN 'pro' THEN 50
    ELSE NULL
  END
$$;


-- === 20260918172629_e7f238ff-ae55-40ef-b94b-ad7f3eaf3461.sql ===
CREATE POLICY request_attachments_select ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'request-attachments'
    AND (
      public.is_staff(auth.uid())
      OR (storage.foldername(name))[1] = public.current_client_id()::text
    )
  );

CREATE POLICY request_attachments_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'request-attachments'
    AND owner = auth.uid()
    AND (
      public.is_staff(auth.uid())
      OR (storage.foldername(name))[1] = public.current_client_id()::text
    )
  );

CREATE POLICY request_attachments_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'request-attachments'
    AND (owner = auth.uid() OR public.has_role(auth.uid(), 'admin'::public.app_role))
  );


-- === 20260918172654_d4013b06-b834-4ae6-85fd-92c81cf62c3a.sql ===
CREATE OR REPLACE FUNCTION public.enforce_request_quota()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _tier public.plan_tier;
  _limit integer;
  _today date := (now() AT TIME ZONE 'utc')::date;
  _row public.request_usage%ROWTYPE;
BEGIN
  SELECT COALESCE(s.tier, 'free') INTO _tier
  FROM public.clients c
  LEFT JOIN public.client_subscriptions s ON s.client_id = c.id
  WHERE c.id = NEW.client_id;

  IF _tier IS NULL THEN
    _tier := 'free';
  END IF;

  _limit := public.tier_daily_limit(_tier);

  INSERT INTO public.request_usage (client_id, usage_date, request_count, last_request_at)
  VALUES (NEW.client_id, _today, 0, NULL)
  ON CONFLICT (client_id, usage_date) DO NOTHING;

  SELECT * INTO _row
  FROM public.request_usage
  WHERE client_id = NEW.client_id AND usage_date = _today
  FOR UPDATE;

  IF _row.last_request_at IS NOT NULL AND _row.last_request_at > now() - interval '20 seconds' THEN
    RAISE EXCEPTION 'REQUEST_COOLDOWN: please wait a few seconds before submitting another request';
  END IF;

  IF _limit IS NOT NULL AND _row.request_count >= _limit THEN
    RAISE EXCEPTION 'REQUEST_LIMIT_REACHED: daily request limit of % reached for this plan', _limit;
  END IF;

  UPDATE public.request_usage
  SET request_count = _row.request_count + 1,
      last_request_at = now()
  WHERE id = _row.id;

  RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.enforce_request_quota() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER client_requests_enforce_quota
  BEFORE INSERT ON public.client_requests
  FOR EACH ROW EXECUTE FUNCTION public.enforce_request_quota();

CREATE OR REPLACE FUNCTION public.my_request_allowance()
RETURNS TABLE (tier public.plan_tier, daily_limit integer, used_today integer)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    COALESCE(s.tier, 'free'::public.plan_tier) AS tier,
    public.tier_daily_limit(COALESCE(s.tier, 'free'::public.plan_tier)) AS daily_limit,
    COALESCE(u.request_count, 0) AS used_today
  FROM (SELECT public.current_client_id() AS cid) base
  LEFT JOIN public.client_subscriptions s ON s.client_id = base.cid
  LEFT JOIN public.request_usage u
    ON u.client_id = base.cid AND u.usage_date = (now() AT TIME ZONE 'utc')::date
  WHERE base.cid IS NOT NULL
$$;

REVOKE EXECUTE ON FUNCTION public.my_request_allowance() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_request_allowance() TO authenticated;


-- === 20260919081352_65994195-3bfc-45aa-bb22-5fa1a346de57.sql ===
ALTER TABLE public.files DROP CONSTRAINT files_target_check;
ALTER TABLE public.files ADD CONSTRAINT files_target_check CHECK (project_id IS NOT NULL OR task_id IS NOT NULL OR request_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS files_request_id_idx ON public.files(request_id);
