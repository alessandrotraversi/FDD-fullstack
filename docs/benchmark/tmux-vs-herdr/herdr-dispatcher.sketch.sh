#!/usr/bin/env bash
# herdr-dispatcher.sketch.sh — SKETCH, NOT EXECUTED.
#
# Why this exists: to estimate the glue code (benchmark dimension D6) needed to run
# an FDD wave on herdr instead of tmux. It mirrors Steps 4–6 of
# .claude/skills/implement-and-evaluate-tmux/SKILL.md. Command names and JSON paths
# come from herdr 0.9.5 docs (agent-automation.mdx, cli-reference.mdx); verify them
# with `herdr --help` before use.
#
# Usage: herdr-dispatcher.sketch.sh <max-parallel> <team-timeout-ms> F03:asset-upload F05:extraction ...
# Requires: herdr server running, jq, gh authenticated, deps already validated (Step 1).

set -euo pipefail

max_parallel="${1:?max-parallel}"; shift
team_timeout_ms="${1:?team-timeout-ms}"; shift
base_branch="$(git symbolic-ref --short refs/remotes/origin/HEAD | cut -d/ -f2)"
log_dir=".claude/worktrees/.wave-$(date -u +%Y-%m-%dT%H-%M-%SZ)"
mkdir -p "$log_dir"

log_event() { printf '{"ts":"%s","feature":"%s","event":"%s"}\n' "$(date -u +%FT%TZ)" "$1" "$2" >> "$log_dir/events.jsonl"; }

spawn_team() {
    local fid="$1" slug="$2" name pane
    name="$(printf '%s' "$fid" | tr '[:upper:]' '[:lower:]')"
    # R1: worktree + workspace in one call; herdr groups it under the repo workspace.
    pane="$(herdr worktree create --branch "feat/${fid}-${slug}" --base "$base_branch" \
              --label "${fid}-${slug}" --no-focus | jq -r '.result.root_pane.pane_id')"
    # R2: start Claude Code as a recognized agent, without skipping permissions:
    # a permission prompt now surfaces as `blocked` instead of hanging silently.
    herdr agent start "$name" --kind claude --pane "$pane"
    # --wait makes herdr confirm the prompt produced `working` activity; the short timeout
    # then returns control (exit 1 is expected), so the later wait cannot match the
    # pre-prompt idle state.
    herdr agent prompt "$name" "/implement-and-evaluate ${fid}" --wait --timeout 10000 >/dev/null || true
    log_event "$fid" "spawned"
}

# R3/R4: block on lifecycle state instead of polling status files every 300 s.
watch_team() {
    local fid="$1" name state
    name="$(printf '%s' "$fid" | tr '[:upper:]' '[:lower:]')"
    while :; do
        state="$(herdr agent wait "$name" --until blocked --until idle --until done \
                   --timeout "$team_timeout_ms" | jq -r '.result.agent.status // .result.agent.agent_status' || echo timeout)"
        log_event "$fid" "$state"
        case "$state" in
            blocked) herdr notification show "$fid needs input" --sound request || true
                     herdr agent wait "$name" --until working --timeout "$team_timeout_ms" >/dev/null || return 1 ;;
            idle|done) return 0 ;;   # /implement-and-evaluate finished its turn; journal holds the verdict
            *) return 1 ;;           # timeout or unknown: keep worktree for inspection
        esac
    done
}

# Throttled dispatch: at most $max_parallel watchers alive at once.
for pair in "$@"; do
    while [ "$(jobs -rp | wc -l)" -ge "$max_parallel" ]; do wait -n || true; done
    fid="${pair%%:*}"; slug="${pair#*:}"
    spawn_team "$fid" "$slug"
    watch_team "$fid" &
done
wait

echo "wave finished; events in $log_dir/events.jsonl — consolidate wave-status.md from journals as in Step 7"
