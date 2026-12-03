#!/bin/bash
#
# test.sh - behavioural tests for the ai-aligned-wrangler shim.
#
# Runs against a throwaway PATH of fake wrangler/npx/bunx/pnpx/cf binaries and a
# throwaway state dir; never touches the user's real tools or
# ~/.ai-aligned-wrangler.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHIM="$SCRIPT_DIR/executable_ai-aligned-wrangler"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/aaw-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/real" "$TMP/nocf"
install -m 0755 "$SHIM" "$TMP/bin/ai-aligned-wrangler"
for t in wrangler npx bunx pnpx; do ln -sf ai-aligned-wrangler "$TMP/bin/$t"; done

# Fake real tools: print what ran, exit with $FAKE_EXIT (default 0).
for t in wrangler bunx pnpx cf; do
    cat > "$TMP/real/$t" <<EOF
#!/bin/sh
echo "REAL-$t \$*"
exit \${FAKE_EXIT:-0}
EOF
done
# The fake npx can also start wrangler from PATH, like a tool that shells out.
cat > "$TMP/real/npx" <<'EOF'
#!/bin/sh
if [ "$1" = run-wrangler ]; then shift; exec wrangler "$@"; fi
echo "REAL-npx $*"
exit ${FAKE_EXIT:-0}
EOF
chmod 0755 "$TMP/real/"*
for t in wrangler npx bunx pnpx; do cp "$TMP/real/$t" "$TMP/nocf/$t"; done

BASE_PATH="$TMP/bin:$TMP/real:/usr/bin:/bin:/usr/sbin:/sbin"
export AI_ALIGNED_WRANGLER_HOME="$TMP/state"
unset I_REALLY_WANT_WRANGER I_REALLY_WANT_WRANGLER npm_lifecycle_event \
      AI_ALIGNED_WRANGLER_DISABLE AI_ALIGNED_WRANGLER_CF _AAW_PASSED FAKE_EXIT

PASS=0; FAIL=0
GREEN=$'\033[0;32m'; RED=$'\033[0;31m'; NC=$'\033[0m'
ok() { printf '%s✓%s %s\n' "$GREEN" "$NC" "$1"; PASS=$((PASS+1)); }
no() { printf '%s✗%s %s\n' "$RED" "$NC" "$1"; printf '    %s\n' "${2:-}"; FAIL=$((FAIL+1)); }

# run <agent|human> [VAR=val ...] -- cmd args...  -> sets $OUT, $ERR, $RC
run() {
    local who="$1"; shift
    local envs=()
    while [ "$1" != "--" ]; do envs+=("$1"); shift; done
    shift
    if [ "$who" = agent ]; then
        envs+=(CLAUDECODE=1)
    else
        # Tests may themselves run under an agent; force "no agent".
        envs+=(AMI_PASSTHROUGH=true)
    fi
    OUT="$(env -u CLAUDECODE PATH="$BASE_PATH" "${envs[@]}" "$@" 2>"$TMP/err")"
    RC=$?
    ERR="$(cat "$TMP/err")"
}

blocked() {
    local name="$1"; shift
    run agent -- "$@"
    if [ "$RC" = 1 ] && [ -z "$OUT" ] \
        && printf '%s' "$ERR" | grep -q "use the new cf CLI, it's in your path" \
        && printf '%s' "$ERR" | grep -q "I_REALLY_WANT_WRANGER"; then
        ok "blocked: $name"
    else
        no "blocked: $name" "rc=$RC out='$OUT' err='$ERR'"
    fi
}

passes() {
    local name="$1" who="$2" expect="$3"; shift 3
    run "$who" "$@"
    if [ "$RC" = 0 ] && [ "$OUT" = "$expect" ]; then
        ok "passes: $name"
    else
        no "passes: $name" "rc=$RC out='$OUT' (want '$expect') err='$ERR'"
    fi
}

echo "== agents are steered away from wrangler"
blocked "wrangler deploy"                     wrangler deploy
blocked "wrangler --version"                  wrangler --version
blocked "npx wrangler d1 execute"             npx wrangler d1 execute db --remote --command "SELECT 1"
blocked "npx -y wrangler@4 deploy"            npx -y wrangler@4 deploy
blocked "npx --yes wrangler whoami"           npx --yes wrangler whoami
blocked "npx --no-install wrangler tail"      npx --no-install wrangler tail
blocked "npx -p wrangler wrangler deploy"     npx -p wrangler wrangler deploy
blocked "npx --package=wrangler@latest ..."   npx --package=wrangler@latest wrangler deploy
blocked "npx -c 'wrangler deploy'"            npx -c "wrangler deploy"
blocked "npx --call='  wrangler deploy'"      npx "--call=  wrangler deploy"
blocked "npx npm:wrangler@4"                  npx npm:wrangler@4 deploy
blocked "npx -- wrangler"                     npx -- wrangler deploy
blocked "npx --registry URL wrangler"         npx --registry https://r.example wrangler deploy
blocked "bunx wrangler"                       bunx wrangler deploy
blocked "bunx --bun wrangler@4"               bunx --bun wrangler@4 deploy
blocked "pnpx wrangler"                       pnpx wrangler deploy
blocked "node_modules/.bin/wrangler path"     npx ./node_modules/.bin/wrangler deploy

echo "== everything else passes through"
passes "npx prettier (agent)"         agent "REAL-npx prettier --check ." -- npx prettier --check .
passes "npx tool with wrangler arg"   agent "REAL-npx some-tool wrangler"  -- npx some-tool wrangler
passes "npx -p wrangler-like pkg"     agent "REAL-npx -p wranglerish foo"  -- npx -p wranglerish foo
passes "bunx vitest"                  agent "REAL-bunx vitest run"         -- bunx vitest run
passes "cf itself"                    agent "REAL-cf d1 query"             -- cf d1 query
passes "I_REALLY_WANT_WRANGER=1"      agent "REAL-wrangler deploy"         I_REALLY_WANT_WRANGER=1 -- wrangler deploy
passes "I_REALLY_WANT_WRANGER npx"    agent "REAL-npx wrangler deploy"     I_REALLY_WANT_WRANGER=yes -- npx wrangler deploy
passes "I_REALLY_WANT_WRANGLER alias" agent "REAL-wrangler deploy"         I_REALLY_WANT_WRANGLER=1 -- wrangler deploy
passes "package.json script"          agent "REAL-wrangler deploy"         npm_lifecycle_event=deploy -- wrangler deploy
passes "DISABLE=true"                 agent "REAL-wrangler deploy"         AI_ALIGNED_WRANGLER_DISABLE=true -- wrangler deploy
passes "human wrangler"               human "REAL-wrangler deploy"         -- wrangler deploy
passes "human npx wrangler"           human "REAL-npx -y wrangler deploy"  -- npx -y wrangler deploy
passes "human bunx wrangler"          human "REAL-bunx wrangler deploy"    -- bunx wrangler deploy

echo "== edge cases"
run agent "PATH=$TMP/bin:$TMP/nocf:/usr/bin:/bin" -- wrangler deploy
if [ "$RC" = 0 ] && [ "$OUT" = "REAL-wrangler deploy" ] && printf '%s' "$ERR" | grep -q "not on PATH"; then
    ok "no cf on PATH: wrangler is let through, with a note"
else
    no "no cf on PATH: wrangler is let through, with a note" "rc=$RC out='$OUT' err='$ERR'"
fi

run agent AI_ALIGNED_WRANGLER_CF=no-such-cf-cli -- wrangler deploy
if [ "$RC" = 0 ] && [ "$OUT" = "REAL-wrangler deploy" ]; then
    ok "AI_ALIGNED_WRANGLER_CF names the replacement"
else
    no "AI_ALIGNED_WRANGLER_CF names the replacement" "rc=$RC out='$OUT' err='$ERR'"
fi

run human FAKE_EXIT=3 -- wrangler deploy
if [ "$RC" = 3 ]; then ok "exit status of the real tool is kept"; else no "exit status of the real tool is kept" "rc=$RC"; fi

# A tool started via npx that shells out to wrangler is still caught: the
# npx pass-through must not mark the session as allowed (an agent harness
# launched with npx would otherwise disable the shim for its whole session).
run agent -- npx run-wrangler deploy
if [ "$RC" = 1 ] && printf '%s' "$ERR" | grep -q "cf CLI"; then
    ok "npx pass-through does not leak an allow mark"
else
    no "npx pass-through does not leak an allow mark" "rc=$RC out='$OUT' err='$ERR'"
fi

run human "PATH=$TMP/bin:/usr/bin:/bin" -- wrangler deploy
if [ "$RC" = 127 ] && printf '%s' "$ERR" | grep -q "command not found"; then
    ok "no real wrangler: 127, not a loop"
else
    no "no real wrangler: 127, not a loop" "rc=$RC err='$ERR'"
fi

# Symlink chains (e.g. Homebrew, or a second link to the shim) still resolve.
ln -sf "$TMP/bin/wrangler" "$TMP/real/wrangler-link"
mkdir -p "$TMP/bin2"; ln -sf "$TMP/bin/ai-aligned-wrangler" "$TMP/bin2/wrangler"
run human "PATH=$TMP/bin2:$TMP/bin:$TMP/real:/usr/bin:/bin" -- wrangler deploy
if [ "$RC" = 0 ] && [ "$OUT" = "REAL-wrangler deploy" ]; then
    ok "shim reached through a second symlink skips itself"
else
    no "shim reached through a second symlink skips itself" "rc=$RC out='$OUT' err='$ERR'"
fi

echo "== cli"
run agent -- ai-aligned-wrangler check npx -y wrangler deploy
case "$OUT" in block:*) ok "check reports a block";; *) no "check reports a block" "out='$OUT'";; esac
run agent -- ai-aligned-wrangler check npx prettier
case "$OUT" in pass:*) ok "check reports a pass for other packages";; *) no "check reports a pass for other packages" "out='$OUT'";; esac
run agent -- ai-aligned-wrangler log 100
if printf '%s' "$OUT" | grep -q "blocked" && printf '%s' "$OUT" | grep -q "requested"; then
    ok "decisions are logged"
else
    no "decisions are logged" "out='$OUT'"
fi
run agent -- ai-aligned-wrangler doctor
if printf '%s' "$OUT" | grep -q "real $TMP/real/wrangler"; then
    ok "doctor finds the real wrangler"
else
    no "doctor finds the real wrangler" "out='$OUT'"
fi

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
