import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

export function friendlyError(error: { message?: string; code?: string } | string | null | undefined, fallback = "Something went wrong. Please try again."): string {
  const msg = typeof error === "string" ? error : (error?.message ?? "");
  const code = typeof error === "object" && error ? error.code : undefined;

  if (code === "42501" || /row-level security policy/i.test(msg)) {
    return "You don't have permission to perform this action.";
  }
  if (code === "23502" || /violates not-null constraint/i.test(msg)) {
    const match = /column "([^"]+)"/i.exec(msg);
    const field = match?.[1]?.replace(/_/g, " ");
    return field ? `Please provide a value for ${field}.` : "A required field is missing.";
  }
  if (code === "23505" || /duplicate key value/i.test(msg)) {
    return "That record already exists.";
  }
  if (code === "23503" || /violates foreign key constraint/i.test(msg)) {
    return "This item is linked to other records and couldn't be changed.";
  }

  return msg || fallback;
}
