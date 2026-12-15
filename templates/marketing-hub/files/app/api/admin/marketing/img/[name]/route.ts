import { NextResponse } from "next/server";
import { IMG_NAME, readPostImage } from "@/lib/marketing/content";
import { marketingAdmin } from "@/lib/marketing/studio";

/**
 * GET /api/admin/marketing/img/<post id>.jpg → a post image from docs/marketing/posts/img, as it is. Admins only. The
 * name must match /^[\w-]+\.jpg$/ and be one of the files listed in that folder; the request's text is never used as
 * a path. Cached privately for an hour.
 */
export const runtime = "nodejs";

export async function GET(_req: Request, { params }: { params: Promise<{ name: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { name } = await params;
  const buf = IMG_NAME.test(name) ? readPostImage(name) : null;
  if (!buf) return NextResponse.json({ error: "Not found." }, { status: 404, headers: { "Cache-Control": "no-store" } });
  return new Response(new Uint8Array(buf), {
    headers: {
      "Content-Type": "image/jpeg",
      "Content-Length": String(buf.length),
      "Cache-Control": "private, max-age=3600",
      "X-Content-Type-Options": "nosniff",
    },
  });
}
