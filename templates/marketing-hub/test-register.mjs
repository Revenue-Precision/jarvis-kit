// Marketing hub kit: lets `node --test` run the kit's TypeScript tests in jarvis-kit with no install (Node strips the
// types itself). Resolves the extensionless imports Next.js code uses ("../content" → content.ts), "@/…" to the kit's
// files/, and "server-only" to nothing. The apps run the same tests with tsx (scripts/check-marketing-hub).
import { register } from "node:module";

register(
  "data:text/javascript," +
    encodeURIComponent(`
      import { existsSync, statSync } from "node:fs";
      import { fileURLToPath, pathToFileURL } from "node:url";
      import path from "node:path";
      const FILES = ${JSON.stringify(new URL("./files/", import.meta.url).href)};
      export async function resolve(spec, ctx, next) {
        if (spec === "server-only") return { url: "data:text/javascript,", shortCircuit: true };
        let s = spec;
        if (s.startsWith("@/")) s = new URL(s.slice(2), FILES).href;
        else if ((s.startsWith("./") || s.startsWith("../")) && ctx.parentURL) s = new URL(s, ctx.parentURL).href;
        else {
          try { return await next(spec, ctx); }
          catch (e) {
            // Packages the kit itself doesn't have (sharp): from an app's node_modules when MH_NODE_MODULES says where.
            if (!process.env.MH_NODE_MODULES) throw e;
            return next(spec, { ...ctx, parentURL: pathToFileURL(path.join(process.env.MH_NODE_MODULES, "..", "index.js")).href });
          }
        }
        const p = fileURLToPath(s);
        for (const c of [p, p + ".ts", p + ".tsx", path.join(p, "index.ts")]) if (existsSync(c) && !statSync(c).isDirectory()) return { url: pathToFileURL(c).href, shortCircuit: true };
        return next(spec, ctx);
      }
    `),
  import.meta.url,
);
