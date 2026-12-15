/**
 * Marketing hub kit: this repo's copy is still the kit's code. Every file listed in .marketing-hub.json (written by
 * jarvis-kit scripts/add-marketing-hub) must hash to what was copied. A change here belongs in the kit first, then
 * `scripts/add-marketing-hub <repo> --update`. Skipped where there is no manifest (in jarvis-kit itself).
 */
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "./harness";

describe("marketing hub copy", () => {
  it("matches the kit files it was copied from (.marketing-hub.json)", () => {
    const mf = path.join(process.cwd(), ".marketing-hub.json");
    if (!existsSync(mf)) return;
    const m = JSON.parse(readFileSync(mf, "utf8")) as { version: string; files: Record<string, string> };
    const changed = Object.entries(m.files).filter(([rel, hash]) => {
      const p = path.join(process.cwd(), rel);
      return !existsSync(p) || createHash("sha256").update(readFileSync(p)).digest("hex") !== hash;
    });
    expect(changed.map(([rel]) => rel), "changed or missing kit files (change the kit, then re-copy)").toEqual([]);
  });
});
