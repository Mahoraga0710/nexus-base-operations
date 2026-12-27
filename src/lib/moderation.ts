import { supabase } from "@/integrations/supabase/client";

const SEVERE_TERMS = [
  "nigger",
  "nigga",
  "faggot",
  "fag",
  "retard",
  "kike",
  "chink",
  "spic",
  "tranny",
];

const PROFANITY_TERMS = [
  "fuck",
  "shit",
  "bitch",
  "asshole",
  "cunt",
  "dickhead",
  "motherfucker",
];

const LEET_MAP: Record<string, string> = {
  "0": "o",
  "1": "i",
  "!": "i",
  "3": "e",
  "4": "a",
  "@": "a",
  "5": "s",
  "$": "s",
  "7": "t",
  "+": "t",
};

function deLeet(input: string): string {
  return input
    .toLowerCase()
    .split("")
    .map((ch) => LEET_MAP[ch] ?? ch)
    .join("");
}

function normalizeCollapsed(input: string): string {
  return deLeet(input)
    .replace(/[^a-z]/g, "")
    .replace(/(.)\1{2,}/g, "$1");
}

function normalizeWords(input: string): string[] {
  return deLeet(input)
    .replace(/[.|_*~\-\\/]+/g, "")
    .split(/\s+/)
    .map((w) => w.replace(/[^a-z]/g, "").replace(/(.)\1{2,}/g, "$1"))
    .filter(Boolean);
}

export function containsBlockedLanguage(text: string): boolean {
  if (!text.trim()) return false;

  const collapsed = normalizeCollapsed(text);
  for (const term of SEVERE_TERMS) {
    if (collapsed.includes(term)) return true;
  }

  const words = normalizeWords(text);
  for (const w of words) {
    if (SEVERE_TERMS.includes(w) || PROFANITY_TERMS.includes(w)) {
      return true;
    }
  }

  return false;
}

const STRIKE_THRESHOLD = 3;

export async function checkContentModeration(
  text: string,
  options: { userId?: string; context: string },
): Promise<{ blocked: boolean; message?: string; strikes?: number }> {
  if (!containsBlockedLanguage(text)) {
    return { blocked: false };
  }

  const storageKey = `nexus:mod-strikes:${options.userId ?? "anon"}`;
  let strikes = 1;

  if (typeof window !== "undefined") {
    try {
      const prev = Number(localStorage.getItem(storageKey) ?? "0");
      strikes = Number.isFinite(prev) ? prev + 1 : 1;
      localStorage.setItem(storageKey, String(strikes));
    } catch {
      // ignore storage errors
    }
  }

  if (strikes >= STRIKE_THRESHOLD && options.userId) {
    await supabase
      .from("activity_events")
      .insert({
        actor_id: options.userId,
        event_type: "conduct_flag",
        entity_type: "moderation",
        entity_id: options.userId,
        summary: `Flagged for repeated blocked language in ${options.context} (strike ${strikes})`,
      })
      .then(({ error }) => {
        if (error) console.warn("Failed to log conduct flag:", error.message);
      });
  }

  const message =
    strikes >= STRIKE_THRESHOLD
      ? "Blocked for inappropriate language. This attempt has been logged for workspace admins."
      : `Please keep language professional. Repeated attempts are logged for workspace admins. (Warning ${strikes}/${STRIKE_THRESHOLD})`;

  return { blocked: true, message, strikes };
}
