#!/usr/bin/env bash
# Agent helper for this repository's GitHub Actions workflow.
# It only reads GitHub state; it never builds on the local machine.
# Requires an authenticated gh CLI (`gh auth login`) with repo access.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

WORKFLOW="${CI_WORKFLOW:-ci.yml}"
GH_BIN="${GH_BIN:-gh}"
ARTIFACT_PATTERN="${CI_ARTIFACT_PATTERN:-MacSwiftUITemplate-universal-*}"
NO_COLOR="${NO_COLOR:-1}"
GH_NO_UPDATE_NOTIFIER="${GH_NO_UPDATE_NOTIFIER:-1}"
export NO_COLOR GH_NO_UPDATE_NOTIFIER

COMMAND=""
REPO=""
RUN_ID=""
TIMEOUT=900
INTERVAL=15
DEST=""

usage() {
  cat <<'EOF'
Usage: scripts/ci-macos.sh <command> [options]

Commands:
  status    Show the latest CI workflow run
  wait      Wait for a run; exit 0 = success, 1 = failure, 2 = timeout/error
  logs      Save failed-step logs and print a bounded summary
  artifact  Download the universal app artifact and print its path
  help      Show this help

Options:
  --repo OWNER/NAME  Override the repository detected from the checkout
  --run ID           Use a specific run instead of the latest
  --timeout SECONDS  wait timeout, default 900
  --interval SECONDS wait poll interval, default 15
  --dest DIR         artifact destination, default .artifacts/download/<run>

Environment:
  GH_BIN                 gh executable to use (default: gh)
  CI_WORKFLOW            workflow file name (default: ci.yml)
  CI_ARTIFACT_PATTERN    artifact name pattern (default: MacSwiftUITemplate-universal-*)
  XDG_CACHE_HOME         set it when gh cannot create ~/.cache/gh (sandboxes)

Examples:
  scripts/ci-macos.sh status
  scripts/ci-macos.sh wait --timeout 600
  scripts/ci-macos.sh logs
  scripts/ci-macos.sh artifact
  scripts/ci-macos.sh wait --run 123456789 --repo owner/repo
EOF
}

die() { echo "ci-macos: $*" >&2; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    status|wait|logs|artifact) COMMAND="$1"; shift ;;
    help|-h|--help) COMMAND="help"; shift ;;
    --repo)
      REPO="${2:-}"; [ -n "$REPO" ] || die "--repo needs a value"; shift 2 ;;
    --run)
      RUN_ID="${2:-}"; [ -n "$RUN_ID" ] || die "--run needs a value"; shift 2 ;;
    --timeout)
      TIMEOUT="${2:-}"; [ -n "$TIMEOUT" ] || die "--timeout needs a value"; shift 2 ;;
    --interval)
      INTERVAL="${2:-}"; [ -n "$INTERVAL" ] || die "--interval needs a value"; shift 2 ;;
    --dest)
      DEST="${2:-}"; [ -n "$DEST" ] || die "--dest needs a value"; shift 2 ;;
    *)
      die "unknown argument: $1 (try --help)" ;;
  esac
done

[ -n "$COMMAND" ] || { usage >&2; exit 2; }
[ "$COMMAND" = "help" ] && { usage; exit 0; }

case "$TIMEOUT" in ''|*[!0-9]*) die "--timeout must be a whole number of seconds" ;; esac
case "$INTERVAL" in ''|*[!0-9]*) die "--interval must be a whole number of seconds" ;; esac
[ "$INTERVAL" -gt 0 ] || die "--interval must be greater than 0"

command -v "$GH_BIN" >/dev/null 2>&1 || \
  die "gh CLI not found; install it and run 'gh auth login' (or set GH_BIN)"

if [ -z "$REPO" ]; then
  REPO="$("$GH_BIN" repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null)" || true
fi
[ -n "$REPO" ] || die "cannot detect the repository; run inside the checkout or pass --repo"

latest_run() {
  "$GH_BIN" run list --repo "$REPO" --workflow "$WORKFLOW" --limit 1 \
    --json databaseId --jq '.[0].databaseId // empty'
}

select_run() {
  if [ -z "$RUN_ID" ]; then
    RUN_ID="$(latest_run)"
    [ -n "$RUN_ID" ] || die "no run found for workflow '$WORKFLOW' in $REPO"
  fi
}

run_info() {
  "$GH_BIN" run view "$RUN_ID" --repo "$REPO" \
    --json status,conclusion,url \
    --jq '[.status, (.conclusion // ""), .url] | @tsv'
}

cmd_status() {
  select_run
  local info status conclusion url
  info="$(run_info)" || die "could not query run $RUN_ID"
  IFS=$'\t' read -r status conclusion url <<< "$info"
  printf 'run %s | status=%s | conclusion=%s | %s\n' \
    "$RUN_ID" "$status" "${conclusion:-pending}" "$url"
}

cmd_wait() {
  select_run
  local started now info status conclusion url last_status
  started="$(date +%s)"
  last_status=""
  status="unknown"
  while :; do
    if info="$(run_info 2>&1)"; then
      IFS=$'\t' read -r status conclusion url <<< "$info"
      if [ "$status" != "$last_status" ]; then
        printf 'run %s: %s\n' "$RUN_ID" "$status"
        last_status="$status"
      fi
      if [ "$status" = "completed" ]; then
        if [ "$conclusion" = "success" ]; then
          printf 'run %s: success - %s\n' "$RUN_ID" "$url"
          return 0
        fi
        printf 'run %s: %s - %s\n' "$RUN_ID" "${conclusion:-unknown}" "$url"
        return 1
      fi
    else
      printf 'ci-macos: transient gh error, retrying: %s\n' \
        "$(printf '%s' "$info" | head -n 1)" >&2
    fi
    now="$(date +%s)"
    if [ "$now" -ge $((started + TIMEOUT)) ]; then
      printf 'ci-macos: timed out after %ss (run %s status=%s)\n' \
        "$TIMEOUT" "$RUN_ID" "${status:-unknown}" >&2
      return 2
    fi
    sleep "$INTERVAL"
  done
}

cmd_logs() {
  select_run
  local info status conclusion url log_file summary_file
  info="$(run_info)" || die "could not query run $RUN_ID"
  IFS=$'\t' read -r status conclusion url <<< "$info"
  if [ "$status" != "completed" ]; then
    echo "run $RUN_ID is still $status; wait for it first:" >&2
    echo "  scripts/ci-macos.sh wait --run $RUN_ID" >&2
    return 2
  fi
  if [ "$conclusion" = "success" ]; then
    printf 'run %s succeeded; no failed logs. %s\n' "$RUN_ID" "$url"
    return 0
  fi
  log_file="$ROOT/.artifacts/ci/run-$RUN_ID-failed.log"
  summary_file="$ROOT/.artifacts/ci/run-$RUN_ID-summary.txt"
  mkdir -p "$(dirname "$log_file")"
  if ! "$GH_BIN" run view "$RUN_ID" --repo "$REPO" --log-failed \
      > "$log_file" 2> "$log_file.err"; then
    die "could not fetch failed logs; see $log_file.err"
  fi
  if grep -aEi 'error:|fatal|xctassert|build commands failed|failed' "$log_file" \
      | tail -n 40 | cut -c1-400 > "$summary_file"; then
    :
  fi
  printf 'run %s failed (%s) - %s\n' "$RUN_ID" "${conclusion:-unknown}" "$url"
  printf 'full failed log: %s (%s bytes)\n' "$log_file" "$(wc -c < "$log_file" | tr -d ' ')"
  printf '%s\n' '--- matching lines (bounded) ---'
  cat "$summary_file"
  printf '%s\n' '--- last 20 lines ---'
  tail -n 20 "$log_file" | cut -c1-400
}

cmd_artifact() {
  select_run
  local dest
  dest="${DEST:-$ROOT/.artifacts/download/$RUN_ID}"
  mkdir -p "$dest"
  printf 'downloading artifacts for run %s into %s\n' "$RUN_ID" "$dest"
  "$GH_BIN" run download "$RUN_ID" --repo "$REPO" \
    --pattern "$ARTIFACT_PATTERN" --dir "$dest" || \
    die "artifact download failed (is run $RUN_ID complete and successful?)"
  find "$dest" -type f -name '*.zip' -print
}

case "$COMMAND" in
  status) cmd_status ;;
  wait) cmd_wait ;;
  logs) cmd_logs ;;
  artifact) cmd_artifact ;;
esac
