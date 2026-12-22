# AI-assisted task planning and delegation

## Goal

Add an approval-first AI work planner to NEXUS, the internal engineering workspace. It supports both generating a project task breakdown and suggesting owners for existing tasks. AI never creates or reassigns work by itself: a staff member reviews, edits, selects, and approves every change before it is saved.

## User experience

1. Add an **AI plan work** action to the existing Tasks experience. A staff member chooses a project and either generates a task breakdown or reviews unassigned work for owner suggestions.
2. For a new breakdown, the staff member can provide a short goal or requirements brief. The draft uses that brief, the selected project's name and description, and relevant existing task context. It may organize work using the task/subtask structure NEXUS already supports.
3. For existing work, suggest owners for open, unassigned tasks in the selected project. Do not silently change tasks that already have an owner.
4. Show every suggestion in an editable review list: task title, description, priority, optional parent task, suggested owner, and a short reason for the suggestion. Do not invent due dates; use one only when the staff member supplied a date or schedule.
5. The staff member can change suggestions, deselect items, approve the selected changes, or discard the draft. Generation and review create no database records; an unapproved draft is temporary and is lost if the page is refreshed.

## Recommendation boundaries

- Only active, approved Admin and Employee accounts can use the feature or be suggested as owners; Clients are never candidates.
- Prefer the selected project's lead and listed project members when that information is available. Use active staff as candidates when project membership has not been set up.
- Explain owner suggestions using available information such as job title, project role, and current open-task counts. NEXUS does not currently store a verified skills inventory or capacity, so present these as suggestions—not authoritative matching or workload estimates.
- Existing assignments remain unchanged unless a reviewer explicitly approves a change. The first release handles unassigned open tasks for reassignment suggestions.

## Security, persistence, and accountability

- Keep AI prompts and model calls on the server. Every server operation checks the signed-in user's active staff status and verifies access to the selected project and tasks.
- Load the candidate staff roster and task context server-side. Validate model output against a strict schema, reject unknown task/project/staff IDs, and never trust a client-supplied role or eligibility decision.
- Save only the exact reviewed changes. Use an authenticated, transaction-safe approval path so a multi-task approval cannot leave a partial batch. Reuse the existing projects, tasks, profiles, roles, project-membership, activity, and notification data; do not add a persistent AI-draft table.
- Before relying on existing task triggers, verify they are attached and create the expected activity records and assignment notifications. If they do not, include those effects in the approval transaction and retain the approving staff member as the actor.

## Technical approach

- Use the Lovable AI Gateway SDK from a TanStack Start server function called by the review screen; do not add a public model-proxy endpoint or put prompts in browser code.
- Use the workspace default text model on the Responses surface (`openai/gpt-6-astra`) after confirming it is listed for this workspace and generating/inspecting its current SDK contract. Stream the response to completion, validate structured JSON server-side, and return a reviewed draft to the screen. A request starts only after a staff member presses the generate action; each request uses workspace AI credits.
- Preserve the existing task data model and labels. Keep shared staff lookup and workspace labels in the common domain module so Tasks and any project entry point stay consistent.
- Add no tables for drafts. Add only a narrowly scoped database approval function/migration if needed for atomic, policy-checked batch writes; explain that schema change before applying it.

## Build order

1. Verify the current staff/project access policies, task activity and notification triggers, and project/team fields that are actually available; confirm the Gateway model and SDK contract.
2. Add the authenticated server-side context loader and schema-validated AI draft generation for both project breakdowns and unassigned task ownership suggestions.
3. Add the review-and-edit experience to the existing Tasks workflow, including clear loading, model-failure, empty-context, and discard states.
4. Add approval as a validated, atomic write; connect it to existing task activity and assignment notifications, correcting any missing behavior.
5. Test authorization, malformed model results, invalid IDs, no eligible staff, draft-without-save, discard, selective approval, and task/assignee notifications. Verify both flows in the browser as an approved staff user and verify an unapproved/non-staff user is denied.
6. Update the roadmap to reflect the AI delegation scope and leave unrelated client-portal, billing, and broader AI-analysis work out of this phase.

## Acceptance criteria

- Staff can generate a project task breakdown and receive owner suggestions for open, unassigned work.
- A generated draft is editable and nothing is saved until a person approves selected items.
- A rejected, malformed, or unauthorized request changes no tasks.
- Approval persists only the reviewed task fields/assignments and produces the expected activity and notifications.
- The UI clearly communicates that owners are recommendations based on incomplete team information, and assigned tasks are not automatically taken away from their current owners.