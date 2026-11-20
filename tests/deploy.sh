# shellcheck shell=bash
# tests/deploy.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-deploy (docs/DEPLOYS.md)
# with a fake `vercel` and a fake `gh`: nothing reaches Vercel or GitHub, and the hook URL / token must never show.
HD=$T/home-deploy; FD=$T/fake-deploy; mkdir -p "$HD/.config/jarvis" "$FD"
JD=$KIT/modules/work/home/.local/bin/jarvis-deploy
cat > "$FD/vercel" <<'FAKE'
#!/usr/bin/env bash
L=$FAKE_DEPLOY/vercel.log
printf 'ARGS:%s TOKEN:%s GIT:%s\n' "$*" "${VERCEL_TOKEN:+set}" "$([ -d .git ] && echo yes || echo no)" >> "$L"
case "$1 $2" in
"api /v9/projects/shop") echo '{"link":{"org":"example","repo":"shop-site","productionBranch":"master","deployHooks":[]},"rootDirectory":"web"}' ;;
"api /v9/projects/"*) echo '{"error":{"code":"not_found"}}'; exit 1 ;;
"deploy-hooks create") echo '{"status":"ok","hook":{"url":"https://api.vercel.com/v1/integrations/deploy/prj_fake/createdHook1"}}' ;;
"link --yes") mkdir -p .vercel ;;
"deploy --prod") echo "https://shop-abc123-example.vercel.app" ;;
esac
FAKE
cat > "$FD/gh" <<'FAKE'
#!/usr/bin/env bash
L=$FAKE_DEPLOY/gh.log
printf 'GH:%s\n' "$*" >> "$L"
case "$1 $2" in
"secret set") printf 'STDIN:%s\n' "$(cat)" >> "$L" ;;
"pr list") echo "" ;;
"pr create") echo "https://github.com/example/shop-site/pull/9" ;;
"repo clone") d=$4; git init -q "$d" && git -C "$d" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x ;;
"api repos/example/shop-site/contents/.github/workflows/vercel-shop.yml?ref=master") exit 1 ;;
"api repos/example/shop-site/git/ref/heads/master") echo 0123456789abcdef ;;
esac
[ "$1 $2 $3" = "api -X PUT" ] && for a in "$@"; do case $a in content=*) printf '%s' "${a#content=}" | base64 -d > "$FAKE_DEPLOY/workflow.yml" ;; esac; done
exit 0
FAKE
chmod +x "$FD/vercel" "$FD/gh"
D() { HOME=$HD FAKE_DEPLOY=$FD PATH="$FD:$PATH" JARVIS_VERCEL_TOKEN= VERCEL_TOKEN= "$JD" "$@" 2>&1 || true; }   # output only (run.sh uses pipefail)

check "jarvis-deploy parses and is executable" "bash -n '$JD' && [ -x '$JD' ]"
out=$(D setup shop --dry-run --team example)
check "setup --dry-run: repo, production branch and secret name from Vercel; changes nothing on GitHub" "grep -q 'example/shop-site (master, root web)' <<<\"\$out\" && grep -q 'VERCEL_DEPLOY_HOOK_SHOP' <<<\"\$out\" && ! grep -qE 'GH:(secret|pr create|api -X)' '$FD/gh.log' 2>/dev/null && ! grep -q 'deploy-hooks create' '$FD/vercel.log'"
check "setup --dry-run: an unknown project says so" "D setup nope --dry-run | grep -q 'not found on Vercel'"
hk=$T/hooks.txt; echo "shop https://api.vercel.com/v1/integrations/deploy/prj_fake/fileHookSecret9" > "$hk"; : > "$FD/gh.log"
out=$(D setup shop --hooks "$hk" --team example)
check "setup --hooks: the URL goes to the repo secret on stdin, never argv or output" "grep -qx 'STDIN:https://api.vercel.com/v1/integrations/deploy/prj_fake/fileHookSecret9' '$FD/gh.log' && grep -q 'GH:secret set VERCEL_DEPLOY_HOOK_SHOP -R example/shop-site' '$FD/gh.log' && ! grep '^GH:' '$FD/gh.log' | grep -q fileHookSecret9 && ! grep -q fileHookSecret9 <<<\"\$out\""
check "setup: opens a workflow PR into the production branch" "grep -q 'GH:pr create -R example/shop-site --base master --head jarvis/vercel-deploy-shop' '$FD/gh.log' && grep -q 'pull/9' <<<\"\$out\""
check "workflow: runs only on pushes to that branch, reads the hook from the secret, no-op without it" "grep -qx '    branches: \[master\]' '$FD/workflow.yml' && grep -q 'secrets.VERCEL_DEPLOY_HOOK_SHOP' '$FD/workflow.yml' && grep -q 'exit 0' '$FD/workflow.yml' && ! grep -q 'https://api.vercel.com' '$FD/workflow.yml'"
: > "$FD/gh.log"; out=$(D setup shop --team example)
check "setup without a hooks file creates the hook for the production branch, URL never shown" "grep -q 'ARGS:deploy-hooks create jarvis-main --git-branch master -p shop' '$FD/vercel.log' && grep -q 'STDIN:.*createdHook1' '$FD/gh.log' && ! grep -q createdHook1 <<<\"\$out\""
check "deploy without a token refuses and says where it goes" "D deploy shop | grep -q 'no JARVIS_VERCEL_TOKEN'"
printf 'JARVIS_VERCEL_TOKEN=tok_fake_value_77\n' > "$HD/.config/jarvis/secrets.env"; chmod 644 "$HD/.config/jarvis/secrets.env"
check "deploy refuses a secrets.env others can read" "D deploy shop | grep -q 'mode 600'"
chmod 600 "$HD/.config/jarvis/secrets.env"; : > "$FD/vercel.log"
out=$(D deploy shop --team example)
check "deploy: fresh checkout without .git, token via VERCEL_TOKEN (never argv), prints the URL" "grep -q 'ARGS:deploy --prod --yes -m jarvisCommit=.* TOKEN:set GIT:no' '$FD/vercel.log' && ! grep -q tok_fake_value_77 '$FD/vercel.log' && ! grep -q tok_fake_value_77 <<<\"\$out\" && grep -q 'deployed to production: https://shop-abc123-example.vercel.app' <<<\"\$out\""
