"use client";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub; the standard: docs/sops/marketing-hub.md). One page, the same
 * five tabs in every app: Studio · Calendar · Growth · Results · Kit. The tab and the open item live in the URL
 * (?tab=calendar&post=w1-linkedin-pt-01, ?tab=kit&doc=launch-plan.md, ?tab=growth&g=outreach). Nothing here posts,
 * sends or spends: a person does it by hand and records it here.
 *
 * Mount it inside the app's own admin page (behind its admin guard); every API route checks again.
 */
import "./hub.css";
import { useCallback, useEffect, useState, type CSSProperties } from "react";
import type { HubData } from "@/lib/marketing/hub-server";
import { Note, Spinner, cx, useHubParam } from "./ui";
import { MarketingStudio, useStudio } from "./studio";
import { CalendarTab } from "./calendar";
import { GrowthTab } from "./growth";
import { ResultsTab } from "./results";
import { KitTab } from "./kit";

const TABS = [
  { key: "studio", label: "Studio" },
  { key: "calendar", label: "Calendar" },
  { key: "growth", label: "Growth" },
  { key: "results", label: "Results" },
  { key: "kit", label: "Kit" },
] as const;
export type HubTab = (typeof TABS)[number]["key"];

export function MarketingHub({ className }: { className?: string }) {
  const [tabParam, setTabParam] = useHubParam("tab");
  const tab: HubTab = TABS.some((t) => t.key === tabParam) ? (tabParam as HubTab) : "studio";
  const [data, setData] = useState<HubData | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const r = await fetch("/api/admin/marketing", { cache: "no-store" });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      setData(j as HubData);
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);
  // Loaded once, and again when a tab that shows state opens (a picture just made can then be picked for a post).
  useEffect(() => {
    void load();
  }, [load, tab]);

  const style = Object.fromEntries(Object.entries(data?.config.theme ?? {}).map(([k, v]) => [`--mh-${k}`, v])) as CSSProperties;
  const change = (k: HubTab) => {
    const u = new URL(window.location.href);
    for (const p of ["post", "doc", "g"]) u.searchParams.delete(p);
    window.history.replaceState(window.history.state, "", u.toString());
    setTabParam(k);
  };

  return (
    <div className={cx("mh-root", className)} style={style} data-testid="marketing-hub">
      <div className="mh-head">
        <div className="min-w-0">
          <h1 className="mh-title">Marketing</h1>
          <p className="mh-sub">Make the pictures and clips, plan what goes out, track every channel and see what brings customers. Nothing here posts, sends or spends.</p>
        </div>
        {data && <span className="mh-version" title="jarvis-kit templates/marketing-hub">hub {data.version}</span>}
      </div>
      <div role="tablist" aria-label="Marketing" className="mh-tabs">
        {TABS.map((t) => (
          <button key={t.key} role="tab" type="button" aria-selected={tab === t.key} className="mh-tab" onClick={() => change(t.key)} data-testid={`mh-tab-${t.key}`}>
            {t.label}
          </button>
        ))}
      </div>
      <div className="mh-body" role="tabpanel">
        {tab === "studio" ? (
          <StudioPane />
        ) : error ? (
          <Note tone="bad">Couldn&apos;t load the hub: {error}</Note>
        ) : !data ? (
          <p className="mh-muted"><Spinner label="Loading" /> Loading…</p>
        ) : (
          <>
            {data.state.missingTables.length > 0 && (
              <Note tone="warn">The marketing migration hasn&apos;t run on this database yet ({data.state.missingTables.join(", ")} missing): ticks and logs can&apos;t be saved until it has.</Note>
            )}
            {tab === "calendar" && <CalendarTab data={data} setData={setData} />}
            {tab === "growth" && <GrowthTab data={data} setData={setData} />}
            {tab === "results" && <ResultsTab data={data} />}
            {tab === "kit" && <KitTab data={data} />}
          </>
        )}
      </div>
    </div>
  );
}

function StudioPane() {
  const { load, reload } = useStudio();
  if (load.state === "loading") return <p className="mh-muted"><Spinner label="Loading" /> Loading the Studio…</p>;
  if (load.state === "error") return <Note tone="bad">Couldn&apos;t load the Studio: {load.message}</Note>;
  return <MarketingStudio data={load.data} reload={reload} />;
}
