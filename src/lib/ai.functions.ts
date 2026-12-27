import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";

import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";

const analyzeSchema = z.object({
  title: z.string().min(1, "Title is required"),
  description: z.string().min(1, "Description is required"),
});

export const analyzeRequirement = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .validator(analyzeSchema)
  .handler(async ({ data }) => {
    const { generateWithGemini } = await import("./gemini.server");
    const result = await generateWithGemini({
      systemInstruction:
        "You are an operations assistant for a software delivery team. Break down client requirements into: (1) a 2-line summary, (2) missing details/questions to clarify, and (3) a concise list of actionable engineering tasks with suggested priority (low, medium, high). Keep it clear and practical.",
      prompt: `Requirement Title: ${data.title}\n\nDescription:\n${data.description}`,
    });

    return { analysis: result };
  });

const projectSummarySchema = z.object({
  name: z.string().min(1),
  description: z.string().optional().default(""),
  status: z.string(),
  priority: z.string(),
  dueDate: z.string().optional().default(""),
  openTasks: z.number().int().nonnegative(),
  totalTasks: z.number().int().nonnegative(),
  tasks: z
    .array(
      z.object({
        title: z.string(),
        status: z.string(),
        priority: z.string(),
        due_date: z.string().nullable().optional(),
      }),
    )
    .optional()
    .default([]),
});

export const summarizeProjectStatus = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .validator(projectSummarySchema)
  .handler(async ({ data }) => {
    const { generateWithGemini } = await import("./gemini.server");
    const taskLines =
      data.tasks.length > 0
        ? data.tasks
            .map(
              (t) =>
                `- [${t.status}] ${t.title} (priority: ${t.priority}${t.due_date ? `, due: ${t.due_date}` : ""})`,
            )
            .join("\n")
        : "(No tasks created yet)";

    const result = await generateWithGemini({
      systemInstruction: [
        "You are a senior software delivery manager preparing a project status report.",
        "Use clean, readable plain text with uppercase section headings and simple '- ' bullets (avoid raw markdown like ###, **, or >).",
        "Cover these sections concisely without fluff:",
        "1. HEALTH & SUMMARY (rate as ON TRACK, AT RISK, or NEEDS SCOPING; note completion % and timeline reality)",
        "2. TASK BREAKDOWN (group highlights by done, active/in-progress, blocked/overdue, or urgent)",
        "3. RISKS & IMMEDIATE NEXT ACTIONS (concrete, software-engineering-focused steps)",
        "4. SUGGESTED INITIAL TASKS / MILESTONES (only if fewer than 3 tasks exist — give 4-6 realistic engineering tasks)",
        "5. CLIENT-READY UPDATE (short, professional email draft ready to copy and send)",
      ].join("\n"),
      prompt: [
        `Project: ${data.name}`,
        data.description ? `Description: ${data.description}` : "Description: not provided",
        `Status: ${data.status} | Priority: ${data.priority}`,
        data.dueDate ? `Target Due Date: ${data.dueDate}` : "Target Due Date: not set",
        `Today: ${new Date().toISOString().slice(0, 10)}`,
        `Task Count: ${data.openTasks} open / ${data.totalTasks} total (${data.totalTasks - data.openTasks} done)`,
        `Tasks:\n${taskLines}`,
      ].join("\n"),
    });

    return { summary: result };
  });
