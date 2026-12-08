#!/usr/bin/env python3
"""next-normalise.py: copy a Next.js build's prerendered pages with the build-specific parts taken out, so two builds
can be compared page by page with `diff -r` (the "pages unchanged" check).

  next-normalise.py .next/server/app OUT_DIR MANIFEST.txt

Takes .html/.rsc/.body/.meta files. Replaces the build id, %%drp hashes and the hashed names of /_next/static chunks,
css and media. Writes the normalised files under OUT_DIR and one "sha256  ./path" line per file to MANIFEST.txt.
Same result as dry run 1's two-pass normaliser (builder-r3-normalise-1.py then -2.py), so its saved baselines still compare.
"""
import hashlib, os, re, sys
if len(sys.argv) != 4: print(__doc__); sys.exit(2)
src, dst, manifest = sys.argv[1:4]
bid = open(os.path.join(src, "..", "..", "BUILD_ID")).read().strip()
PASS1 = [(re.compile(re.escape(bid)), "BUILDID"),
         (re.compile(r"%%drp:([^:%]+):[0-9a-f]+%%"), r"%%drp:\1:H%%"),
         (re.compile(r"(/_next/static/(?:chunks|css|media)/(?:[\w\-\[\]%.]*/)*?[\w\-.\[\]]*?)[-.]?[0-9a-f]{8,20}(\.(?:js|css|woff2?|png|svg|jpg|webp|ico))"), r"\1H\2"),
         (re.compile(r"\b[0-9a-f]{16}\.(js|css)\b"), r"H.\1")]
PASS2 = re.compile(r"(/_next/static/(?:chunks|css|media)/)(?:[^\"'\\\s,)]*/)?[^\"'\\\s,)/]+?(\.(?:js|css|woff2?|png|svg|jpe?g|webp|ico|avif))")
lines = []
for root, _, files in os.walk(src):
    for f in files:
        if not f.endswith((".html", ".rsc", ".body", ".meta")): continue
        p = os.path.join(root, f); rel = os.path.relpath(p, src)
        t = open(p, "rb").read().decode("utf8", "replace")
        for r, s in PASS1: t = r.sub(s, t)
        t = PASS2.sub(r"\1H\2", t)
        o = os.path.join(dst, rel); os.makedirs(os.path.dirname(o), exist_ok=True)
        open(o, "w").write(t)
        lines.append(hashlib.sha256(t.encode()).hexdigest() + "  ./" + rel)
lines.sort(key=lambda l: l[66:])
open(manifest, "w").write("\n".join(lines) + "\n")
print(len(lines), "files")
