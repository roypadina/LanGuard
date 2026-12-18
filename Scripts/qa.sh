#!/bin/bash
# QA suite runner (padina-qa template). Scripts/qa.sh [fast|full] [--filter <regex>]
# Prints PASS / XFAIL / XPASS / FAIL / SKIP per scenario ID of docs/qa/test-plan.md and checks
# plan <-> test coverage. Exit 1 on any FAIL, any XPASS (a fixed bug still wrapped in knownBug),
# a test ID missing from the plan, a plan ID with no test (unless its header says DEFERRED), a duplicate plan ID,
# or (unfiltered full, or QA_BUILD=1) an app build that fails or is not configured (build_app).
# Needs bash, sed, awk, comm. Copy into the app repo as Scripts/qa.sh and edit only the CONFIG block.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

# ---- CONFIG (per app) -------------------------------------------------------------------------
PLAN=docs/qa/test-plan.md
TEST_DIR=LanGuardPackage/Tests
# Environment a developer's or agent's session may carry that must never reach the tests
# (it would point them at real state). Add the app's own variables (e.g. MYAPP_STATE_DIR).
SCRUB_RE='^((CLAUDE_CODE_|SESSIONHOPPER_|GHOSTEX_)[A-Za-z0-9_]*|CLAUDECODE|CLAUDE_CONFIG_DIR|LANGUARD_TEST|RENDER_FEEDBACK|RENDER_GUIDE|RENDER_SCREENSHOTS)='
FAIL_RE='error:|failed \(|Test .* failed'   # lines of the test log worth printing when the run is red
CALLER_TEST_DIR=   # optional: another SwiftPM package of the repo whose scenario tests call this app (STACK.md); empty = none
run_tests() {   # $1 = tier, $2 = filter (may be empty); output goes to the log. Exclude a GUI/app-hosted target: add `--skip <Target>`.
    local rc=0
    (cd LanGuardPackage && swift test --parallel --num-workers "${QA_WORKERS:-4}" ${2:+--filter "$2"}) || rc=1
    # The caller package runs only its scenario tests, also in an unfiltered run (its own suite is not this app's).
    [ -z "$CALLER_TEST_DIR" ] || (cd "$CALLER_TEST_DIR" && swift test --parallel --num-workers "${QA_WORKERS:-4}" --filter "${2:-test_[A-Z]+[0-9]+[a-z]?_}") || rc=1
    return $rc
}
build_app() {   # Compile the WHOLE app, compile-only: no install, no release signing, no launch (e.g. `CI=1 ./build.sh`).
    # Xcode app shell + package, compile-only, unsigned, in a throwaway DerivedData; unregister the product so the
    # installed menu-bar app keeps its status item (macOS 27 LaunchServices).
    local dd; dd=$(mktemp -d "${TMPDIR:-/tmp}/lg-qa-dd.XXXXXX") || return 1
    xcodebuild -workspace LanGuard.xcworkspace -scheme LanGuard -configuration Debug -derivedDataPath "$dd" CODE_SIGNING_ALLOWED=NO build -quiet; local rc=$?
    find "$dd" -name LanGuard.app -maxdepth 6 -exec /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u {} \; 2>/dev/null
    rm -rf "$dd"; return $rc
}
test_ids() {    # print one scenario ID per line (ID = LETTERS-DIGITS[letter]) for every test in TEST_DIR
    grep -rhoE --exclude-dir=.build 'func test_[A-Z]+[0-9]+[a-z]?_' "$TEST_DIR" ${CALLER_TEST_DIR:+"$CALLER_TEST_DIR"} | sed -E 's/func test_([A-Z]+)([0-9]+[a-z]?)_/\1-\2/'
}
test_locations() {   # "<ID><TAB><repo path>:<line><TAB><test name>" per test, for the round report's links
    grep -rnoE --exclude-dir=.build 'func test_[A-Z]+[0-9]+[a-z]?_[A-Za-z0-9_]*' "$TEST_DIR" ${CALLER_TEST_DIR:+"$CALLER_TEST_DIR"} |
        sed -E 's/^([^:]+):([0-9]+):func (test_([A-Z]+)([0-9]+[a-z]?)_[A-Za-z0-9_]*)/\4-\5	\1:\2	\3/'
}
# ------------------------------------------------------------------------------------------------
: "${FAIL_RE:=error:|failed \(|Test .* failed}"   # an older CONFIG block without FAIL_RE keeps working

tier=fast
filter=
if [ $# -gt 0 ] && [[ "$1" != -* ]]; then tier=$1; shift; fi
while [ $# -gt 0 ]; do
    case "$1" in
        --filter) [ $# -ge 2 ] || { echo "--filter needs a value" >&2; exit 2; }; filter=$2; shift 2 ;;
        *) echo "usage: Scripts/qa.sh [fast|full] [--filter <regex>]" >&2; exit 2 ;;
    esac
done
case "$tier" in fast|full) ;; *) echo "unknown tier: $tier" >&2; exit 2 ;; esac

scrubbed=$(env | sed -nE "s/${SCRUB_RE}.*/\\1/p" | sort | tr '\n' ' ')
for v in $scrubbed; do unset "$v"; done

# Tests write state only under QA_SANDBOX (temp, removed at exit) and append result lines to QA_RESULTS.
export QA_SANDBOX; QA_SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/qa-sandbox.XXXXXX")
export QA_RESULTS="$QA_SANDBOX/results.txt"
export QA_NOTES="$QA_SANDBOX/notes.txt"   # failure messages per scenario ID (file:line + message)
export QA_EVIDENCE="$QA_SANDBOX/evidence"  # per-test evidence (helper's evidence(...) + one test-*.json per test)
mkdir -p "$QA_EVIDENCE"
: > "$QA_RESULTS"
trap 'rm -rf "$QA_SANDBOX"' EXIT
[ "$tier" = full ] && export QA_SLOW=1

log="${TMPDIR:-/tmp}/qa-$tier-$(basename "$QA_SANDBOX").log"   # unique per run: worktrees are all named wt
start=$(date +%s); started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# App compile step: required in an unfiltered full run (and with QA_BUILD=1); an old CONFIG without build_app fails it.
build=skipped
if { [ "$tier" = full ] && [ -z "$filter" ]; } || [ "${QA_BUILD:-0}" = 1 ]; then
    if ! declare -F build_app > /dev/null; then build=missing
    elif build_app > "$log" 2>&1; then build=ok
    else build=failed; fi
fi
run_tests "$tier" "$filter" >> "$log" 2>&1
rc=$?
secs=$(( $(date +%s) - start ))

# ZZ-* IDs are the helper's own self-tests: hidden unless QA_SELFTEST=1.
st=${QA_SELFTEST:-0}
awk -v tier="$tier" -v rc="$rc" -v secs="$secs" -v st="$st" '
    $1 ~ /^ZZ-/ && st != "1" { next }
    { n++; c[$2]++; ids[$2] = ids[$2] " " $1 }
    END {
        printf "QA %s: %d scenario tests in %dm%02ds (test command exit %d)\n", tier, n, secs / 60, secs % 60, rc
        split("PASS XFAIL XPASS FAIL SKIP", order, " ")
        note["XFAIL"] = "(open bugs: still failing as expected)"
        note["XPASS"] = "(fixed: remove the knownBug wrapper, flip the plan label)"
        for (i = 1; i <= 5; i++) {
            k = order[i]; list = (k == "PASS" ? "" : ids[k])
            if (length(list) > 120) list = substr(list, 1, 120) " ..."
            printf "  %-6s %3d%s  %s\n", k, c[k] + 0, list, note[k]
        }
    }' <(sort "$QA_RESULTS")
case "$build" in
    ok) echo "  app build: ok" ;;
    failed) echo "  app build: FAILED (build_app in the CONFIG block)"; grep -E "$FAIL_RE" "$log" | head -20 ;;
    missing) echo "  app build: no build_app in the CONFIG block (a full run must compile the whole app; add it from the template)" ;;
esac
bad=$(awk -v st="$st" '($2 == "XPASS" || $2 == "FAIL") && !($1 ~ /^ZZ-/ && st != "1")' "$QA_RESULTS" | wc -l | tr -d ' ')
# In full nothing may be skipped (fast skips slowOnly tests on purpose).
[ "$tier" = full ] && bad=$(( bad + $(awk -v st="$st" '$2 == "SKIP" && !($1 ~ /^ZZ-/ && st != "1")' "$QA_RESULTS" | wc -l) ))

# Strict coverage: plan headers "#### <ID> | P0 | layer | STATUS | title" vs test IDs.
cov_err=0
if [ -f "$PLAN" ]; then
    t=$QA_SANDBOX/cov
    sed -nE 's/^#### ([A-Z]+-[0-9]+[a-z]?) \|.*/\1/p' "$PLAN" | sort -u > "$t.plan"
    dups=$(sed -nE 's/^#### ([A-Z]+-[0-9]+[a-z]?) \|.*/\1/p' "$PLAN" | sort | uniq -d | tr '\n' ' ' | sed 's/ $//')
    [ -n "$dups" ] && { echo "  duplicate plan IDs: $dups (one header per ID; the lead allocates new IDs)"; cov_err=1; }
    sed -nE 's/^#### ([A-Z]+-[0-9]+[a-z]?) \|[^|]*\|[^|]*\|[[:space:]]*DEFERRED[[:space:]]*\|.*/\1/p' "$PLAN" | sort -u > "$t.def"
    # Layers live / screen / agent / manual are not decided by this runner: no test is fine (the round report shows them).
    sed -nE 's/^#### ([A-Z]+-[0-9]+[a-z]?) \|[^|]*\|[[:space:]]*(live|screen|agent|manual)[[:space:]]*\|.*/\1/p' "$PLAN" | sort -u > "$t.ext"
    test_ids | grep -v '^ZZ-' | sort -u > "$t.tests"
    orphans=$(comm -13 "$t.plan" "$t.tests" | tr '\n' ' ' | sed 's/ $//')
    missing=$(comm -23 "$t.plan" "$t.tests" | comm -23 - "$t.def" | comm -23 - "$t.ext" | tr '\n' ' ' | sed 's/ $//')
    echo "  coverage: $(comm -12 "$t.plan" "$t.tests" | wc -l | tr -d ' ')/$(wc -l < "$t.plan" | tr -d ' ') plan IDs have a test; missing: ${missing:-none}; orphans: ${orphans:-none}; deferred: $(tr '\n' ' ' < "$t.def" | sed 's/ $//' | grep . || echo none)"
    [ -s "$t.ext" ] && echo "  not run by qa.sh (live/screen/agent/manual): $(tr '\n' ' ' < "$t.ext" | sed 's/ $//')"
    [ -n "$orphans$missing" ] && cov_err=1
    # Every test ID must have produced a result line (unfiltered runs): catches tests that never ran,
    # are not a QACase, or lost their line (tearDown without super).
    awk '{ print $1 }' "$QA_RESULTS" | sort -u > "$t.ran"
    if [ -z "$filter" ]; then
        norun=$(comm -23 "$t.tests" "$t.ran" | tr '\n' ' ' | sed 's/ $//')
        [ -n "$norun" ] && { echo "  no result: $norun (did not run, or not a QACase test)"; cov_err=1; }
    elif [ ! -s "$t.ran" ] && [ "${QA_ALLOW_EMPTY:-0}" != 1 ]; then
        echo "  no scenario test matched the filter (QA_ALLOW_EMPTY=1 to run only other tests)"; cov_err=1
    fi
    # Plan label vs result: a label that no longer matches what the test does fails the run.
    sed -nE 's/^#### ([A-Z]+-[0-9]+[a-z]?) \|[^|]*\|[^|]*\|[[:space:]]*([A-Z-]+)[[:space:]]*\|.*/\1 \2/p' "$PLAN" | sort -u > "$t.labels"
    drift=$(awk '{ print $1, $2 }' "$QA_RESULTS" | sort -u | join "$t.labels" - | awk '
        ($2 == "GUARD" || $2 == "CONTRACT") && $3 == "XFAIL" { printf "%s(%s but XFAIL) ", $1, $2 }
        $2 ~ /^XFAIL/ && $3 == "PASS" { printf "%s(%s but PASS) ", $1, $2 }
        $2 == "DEFERRED" { printf "%s(DEFERRED but has a test) ", $1 }')
    [ -n "$drift" ] && { echo "  label drift: $drift"; cov_err=1; }
else
    echo "  coverage: no plan at $PLAN"; cov_err=1
fi

# QA_KEEP_RESULTS=<file>: keep the per-test results (and the failure notes as <file>.notes) for the round report.
# The evidence (<file>.evidence/) gets run.json (command, timings, exit, commit, names of scrubbed variables, never
# values) and tests.tsv (ID -> test file:line); it is capped at QA_EVIDENCE_MAX_KB (default 5120): over the cap the
# helper files of passing tests go first, then every image.
if [ -n "${QA_KEEP_RESULTS:-}" ]; then
    sort "$QA_RESULTS" > "$QA_KEEP_RESULTS"
    if [ -f "$QA_NOTES" ]; then cp "$QA_NOTES" "$QA_KEEP_RESULTS.notes"; else : > "$QA_KEEP_RESULTS.notes"; fi
    ev="$QA_KEEP_RESULTS.evidence"
    rm -rf "$ev"; cp -R "$QA_EVIDENCE" "$ev"
    test_locations > "$ev/tests.tsv" 2>/dev/null
    j() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
    printf '{"command": "%s", "tier": "%s", "filter": "%s", "started": "%s", "seconds": %d, "testExit": %d, "commit": "%s", "os": "%s", "workers": "%s", "build": "%s", "scrubbed": "%s"}\n' \
        "$(j "Scripts/qa.sh $tier${filter:+ --filter $filter}")" "$tier" "$(j "$filter")" "$started" "$secs" "$rc" \
        "$(git rev-parse --short HEAD 2>/dev/null)" "$(uname -sr)" "${QA_WORKERS:-4}" "$build" "$(j "$scrubbed")" > "$ev/run.json"
    max=${QA_EVIDENCE_MAX_KB:-5120}
    if [ "$(du -sk "$ev" | cut -f1)" -gt "$max" ]; then
        for id in $(awk '$2 == "PASS" { print $1 }' "$QA_KEEP_RESULTS" | sort -u); do
            [ -d "$ev/$id" ] && find "$ev/$id" -type f ! -name 'test-*.json' -delete
        done
        [ "$(du -sk "$ev" | cut -f1)" -gt "$max" ] && find "$ev" -type f \( -name '*.png' -o -name '*.jpg' \) -delete
        echo "evidence over $max KB: helper files of passing tests (then images) removed" > "$ev/TRIMMED.txt"
    fi
fi
if [ "$rc" -ne 0 ]; then
    grep -E "$FAIL_RE" "$log" | head -40
fi
# The log is kept (and printed) only when something is red; a clean run leaves nothing in $TMPDIR.
case "$build" in failed|missing) bad=$(( bad + 1 )) ;; esac
if [ "$rc" -ne 0 ] || [ "$bad" -gt 0 ] || [ "$cov_err" -ne 0 ]; then echo "log: $log"; exit 1; fi
rm -f "$log"
exit 0
