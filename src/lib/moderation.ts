import {
  RegExpMatcher,
  englishDataset,
  englishRecommendedTransformers,
} from "obscenity";

import { supabase } from "@/integrations/supabase/client";

const matcher = new RegExpMatcher({
  ...englishDataset.build(),
  ...englishRecommendedTransformers,
});

export function containsBlockedLanguage(text: string): boolean {
  if (!text.trim()) return false;
  return matcher.hasMatch(text);
}

const STRIKE_THRESHOLD = 3;

export async function checkContentModeration(
  text: string,
  options: { userId?: string; context: string },
): Promise<{ blocked: boolean; message?: string; strikes?: number }> {
  if (!containsBlockedLanguage(text)) {
    return { blocked: false };
  }

  let strikes = 1;

  if (options.userId) {
    // Count prior server-recorded moderation strikes so clearing localStorage can't reset them.
    const { count } = await supabase
      .from("activity_events")
      .select("id", { count: "exact", head: true })
      .eq("actor_id", options.userId)
      .in("event_type", ["conduct_warning", "conduct_flag"]);

    strikes = (count ?? 0) + 1;

    const eventType = strikes >= STRIKE_THRESHOLD ? "conduct_flag" : "conduct_warning";
    const summary =
      strikes >= STRIKE_THRESHOLD
        ? `Flagged for repeated blocked language in ${options.context} (strike ${strikes})`
        : `Blocked language attempt in ${options.context} (warning ${strikes}/${STRIKE_THRESHOLD})`;

    await supabase
      .from("activity_events")
      .insert({
        actor_id: options.userId,
        event_type: eventType,
        entity_type: "moderation",
        entity_id: options.userId,
        summary,
      })
      .then(({ error }) => {
        if (error) console.warn("Failed to log moderation event:", error.message);
      });
  }

  const message =
    strikes >= STRIKE_THRESHOLD
      ? "Blocked for inappropriate language. This attempt has been logged for workspace admins."
      : `Please keep language professional. Repeated attempts are logged for workspace admins. (Warning ${strikes}/${STRIKE_THRESHOLD})`;

  return { blocked: true, message, strikes };
}
