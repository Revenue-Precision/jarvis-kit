/**
 * Marketing hub (jarvis-kit templates/marketing-hub): what the hub's write routes accept. Pure; tested.
 */
export const LISTING_STATUSES = ["todo", "submitted", "live", "rejected", "skipped"] as const;
export const OUTREACH_CHANNELS = ["email", "linkedin", "phone", "other"] as const;
export const OUTREACH_OUTCOMES_KEYS = ["sent", "followed_up", "replied", "yes", "no", "do_not_contact"] as const;

/** A short free-text field: trimmed, control characters out, cut to `max`; null when empty or not text. */
export function cleanText(v: unknown, max: number): string | null {
  if (typeof v !== "string") return null;
  // eslint-disable-next-line no-control-regex -- removing control characters is the point
  const s = v.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "").trim().slice(0, max);
  return s || null;
}

/** An https:// (or http://) address, at most 500 characters; null otherwise. */
export function cleanUrl(v: unknown): string | null {
  if (typeof v !== "string" || v.length > 500) return null;
  try {
    const u = new URL(v.trim());
    return u.protocol === "https:" || u.protocol === "http:" ? u.toString() : null;
  } catch {
    return null;
  }
}
