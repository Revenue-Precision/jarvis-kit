"use client";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub): pieces the Studio's files share (./studio.tsx, ./studio-edit.tsx): the Studio's
 * data shape, price and date formatting, library files as blob: URLs, the preview tile, the download link, the
 * buttons and the segmented control.
 */
import { useEffect, useState, type ReactNode } from "react";
import type { Asset, MarketingSpend, PostState } from "@/lib/marketing/studio";
import { Spinner, cx } from "./ui";

export type EditOpInfo = {
  op: "edit" | "outpaint" | "upscale" | "cutout";
  label: string;
  needsPrompt: boolean;
  sizes: string[];
  models: { key: string; label: string; prices: Record<string, number>; perImageInUsd: number }[];
};
export type StudioData = {
  product: string;
  slug: string;
  endCard: { wordmark: string; ground: string; ink: string; accent: string };
  assets: Asset[];
  posts: PostState[];
  spend: MarketingSpend;
  hasKey: boolean;
  imageModels: { key: string; id: string; label: string; sizes: string[]; size: string | null; estimateUsd: number; sizePrices: Record<string, number> }[];
  editOps: EditOpInfo[];
  outpaintAspects: string[];
  maxEditImages: number;
  omniLimits: { endFrameMaxSeconds: number; extendSeconds: { min: number; max: number }; extendTotalMax: number; editMaxSeconds: number };
  omniInputUsdPerSecond: number;
  defaultImageModel: string;
  pricesSource: { url: string; checked: string };
  clipModel: { id: string; label: string; usdPerSecond: Record<"720p" | "1080p", number>; seconds: { min: number; max: number }; note: string };
  defaultClipSeconds: number;
  motionPrompt: string;
  brandPreset: string;
  brandReferences: readonly { key: string; label: string; path: string }[];
  indicativeLabel: string | null;
  aspects: readonly string[];
  pictureIdeas: string[];
  motionIdeas: string[];
};
export type StudioLoad = { state: "loading" } | { state: "error"; message: string } | { state: "ok"; data: StudioData };

export const API = "/api/admin/marketing/studio";

export const usd = (v: number | null | undefined, dp = 2) => `$${Number(v ?? 0).toFixed(dp)}`;
/** A unit price as Google writes it: at least cents, up to 4 decimals ($0.0336, $0.067, $0.24). */
export const unitUsd = (v: number) => {
  const r = Number(v.toFixed(4));
  return `$${r.toFixed(Math.max(2, (String(r).split(".")[1] ?? "").length))}`;
};
export const when = (iso: string) => new Date(iso).toLocaleString("en-GB", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
export const KIND_LABEL: Record<Asset["kind"], string> = { image: "Picture", clip: "Clip", video: "Long video", gif: "GIF" };
const ext = (a: Asset) => (a.mime === "image/gif" ? "gif" : a.mime?.includes("webm") ? "webm" : a.mime?.startsWith("video/") ? "mp4" : a.mime === "image/jpeg" ? "jpg" : a.mime === "image/webp" ? "webp" : "png");
/** Downloads are named after the product (set once the Studio has its data). */
let filePrefix = "marketing";
export const setFilePrefix = (p: string) => { filePrefix = p || "marketing"; };
export const fileName = (a: Asset) => `${filePrefix}-${a.kind}-${(a.title || a.id).toLowerCase().replace(/[^a-z0-9]+/g, "-").slice(0, 40).replace(/^-+|-+$/g, "")}.${ext(a)}`;
export const isVideo = (a: Asset) => !!a.mime?.startsWith("video/");

/** Library files as blob: URLs, one fetch per asset per page load (signed links change on every load). */
export const blobCache = new Map<string, Promise<string>>();
export function useBlobUrl(a: Asset | null | undefined): string | null {
  const [url, setUrl] = useState<{ id: string; url: string } | null>(null);
  useEffect(() => {
    if (!a?.url) return;
    let live = true;
    let p = blobCache.get(a.id);
    if (!p) {
      p = fetch(a.url).then(async (r) => {
        if (!r.ok) throw new Error(`HTTP ${r.status}`);
        return URL.createObjectURL(await r.blob());
      });
      p.catch(() => blobCache.delete(a.id));
      blobCache.set(a.id, p);
    }
    p.then((u) => live && setUrl({ id: a.id, url: u }), () => undefined);
    return () => { live = false; };
  }, [a?.id, a?.url]);
  return a && url?.id === a.id ? url.url : null;
}

/** The checkerboard a transparent picture is shown on. */
export const CHECKER = { backgroundImage: "repeating-conic-gradient(#d4d4d4 0% 25%, #fff 0% 50%)", backgroundSize: "16px 16px" };

export function Preview({ a, className, controls }: { a: Asset; className?: string; controls?: boolean }) {
  const url = useBlobUrl(a);
  if (!url) {
    return (
      <div className={cx("flex items-center justify-center bg-[var(--mh-panel-2)] text-[12px] text-[var(--mh-muted)]", className)}>
        {a.status === "failed" ? "Failed" : <Spinner />}
      </div>
    );
  }
  if (isVideo(a)) return <video src={url} className={cx("bg-black object-cover", className)} autoPlay={!controls} controls={controls} loop muted playsInline />;
  // A cut-out (transparent PNG) sits on a checkerboard so its edges show.
  const checker = (a.meta?.edit as { transparent?: boolean } | undefined)?.transparent ? CHECKER : undefined;
  // eslint-disable-next-line @next/next/no-img-element -- a private library file, shown from a blob: URL
  return <img src={url} alt={a.title ?? ""} style={checker} className={cx("bg-[var(--mh-panel-2)] object-cover", className)} />;
}

/** Download a library file as it is (from its blob), or a picture with the "Indicative image" label drawn on. */
export function DownloadLink({ a, label, children, className }: { a: Asset; label?: string | null; children: ReactNode; className?: string }) {
  const url = useBlobUrl(a);
  const [busy, setBusy] = useState(false);
  if (!url) return null;
  if (label && a.kind === "image") {
    return (
      <button type="button" className={className} disabled={busy} onClick={async () => {
        setBusy(true);
        try { const { downloadLabelled } = await import("@/lib/marketing/media-browser"); await downloadLabelled(url, fileName(a), label); } finally { setBusy(false); }
      }}>{children}</button>
    );
  }
  return <a href={url} download={fileName(a)} className={className}>{children}</a>;
}

export const btn = "inline-flex h-9 items-center justify-center gap-1.5 rounded-md border border-[var(--mh-border-2)] bg-[var(--mh-panel)] px-3 text-[13px] font-medium hover:bg-[var(--mh-hover)] disabled:cursor-not-allowed disabled:opacity-40 sm:h-8";
export const btnPrimary = "inline-flex h-9 items-center justify-center gap-1.5 rounded-md bg-[var(--mh-primary)] px-3.5 text-[13px] font-medium text-[var(--mh-on-primary)] hover:opacity-90 disabled:cursor-not-allowed disabled:opacity-40";
export const field = "min-w-0 rounded-md border border-[var(--mh-input-border)] bg-[var(--mh-panel)] px-2.5 py-2 text-[16px] sm:text-[13.5px]";
export const select = "h-10 min-w-0 max-w-full px-2 text-[16px] sm:h-8 sm:text-[13px]";

export function Seg({ options, value, onChange, label }: { options: { value: string; label: ReactNode; disabled?: boolean; title?: string }[]; value: string; onChange: (v: string) => void; label: string }) {
  return (
    <div role="group" aria-label={label} className="flex max-w-full flex-wrap gap-1">
      {options.map((o) => (
        <button key={o.value} type="button" title={o.title} disabled={o.disabled} aria-pressed={value === o.value} onClick={() => onChange(o.value)}
          className={cx("inline-flex h-9 items-center gap-1.5 rounded-md border px-3 text-[13px] font-medium disabled:opacity-40 sm:h-8", value === o.value ? "border-[var(--mh-fg)] bg-[var(--mh-fg)] text-[var(--mh-bg)]" : "border-[var(--mh-border)] bg-[var(--mh-panel)] hover:bg-[var(--mh-hover)]")}>
          {o.label}
        </button>
      ))}
    </div>
  );
}
