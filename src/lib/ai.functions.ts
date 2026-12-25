import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";

const analyzeSchema = z.object({
  title: z.string().min(1, "Title is required"),
  description: z.string().min(1, "Description is required"),
});

export const analyzeRequirement = createServerFn({ method: "POST" })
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
});

export const summarizeProjectStatus = createServerFn({ method: "POST" })
  .validator(projectSummarySchema)
  .handler(async ({ data }) => {
    const { generateWithGemini } = await import("./gemini.server");
    const result = await generateWithGemini({
      systemInstruction:
        "You are a project operations assistant. Provide: (1) a brief executive status summary, (2) key risks or items to watch, and (3) a short client-friendly status update they can copy and send. Keep it concise.",
      prompt: [
        `Project: ${data.name}`,
        data.description ? `Description: ${data.description}` : "",
        `Status: ${data.status} | Priority: ${data.priority}`,
        data.dueDate ? `Due date: ${data.dueDate}` : "Due date: not set",
        `Tasks: ${data.openTasks} open / ${data.totalTasks} total (${data.totalTasks - data.openTasks} done)`,
      ]
        .filter(Boolean)
        .join("\n"),
    });

    return { summary: result };
  });
