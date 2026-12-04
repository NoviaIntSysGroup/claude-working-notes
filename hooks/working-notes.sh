#!/bin/sh
# Hook that keeps the observation-log skill in play. At session start it prints the skill into
# context and keeps .observations/ out of git. At the end of a turn it stops the turn once if
# the reply does not end with an Observations line, asking for a sweep of the turn.
dir=${CLAUDE_PROJECT_DIR:-.}
skill=${CLAUDE_PLUGIN_ROOT:-$(dirname "$0")/..}/skills/observation-log/SKILL.md

input=$(cat)
field() {
  printf '%s' "$input" | grep -o "\"$1\" *: *\"[^\"]*\"" | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/'
}

case "$(field hook_event_name)" in
  SessionStart)
    exclude=$(git -C "$dir" rev-parse --git-path info/exclude 2>/dev/null)
    if [ -n "$exclude" ]; then
      case "$exclude" in /*) ;; *) exclude=$dir/$exclude ;; esac
      grep -qx '/.observations/' "$exclude" 2>/dev/null ||
        { mkdir -p "$(dirname "$exclude")"; echo '/.observations/' >> "$exclude"; }
    fi
    printf 'The observation-log skill, loaded by the working-notes hook:\n\n'
    cat "$skill"
    ;;
  Stop)
    # Already continuing from this hook's stop: let the turn end, so it stops at most once.
    printf '%s' "$input" | grep -q '"stop_hook_active" *: *true' && exit 0
    # The closing message is in the input, or else in the transcript tail.
    closing=$input
    transcript=$(field transcript_path)
    printf '%s' "$input" | grep -q '"last_assistant_message"' ||
      { [ -f "$transcript" ] && closing=$(tail -n 3 "$transcript"); }
    printf '%s' "$closing" | grep -q 'Observations: ' && exit 0
    reason="Observation sweep, from the observation-log skill. Look back over this turn, from
      the message that started it and through every subagent's report, and at what it made
      clear about earlier turns: did something get in your way, could the code, docs or tools
      be better than they are, or did the user tell you something no instruction states? Log
      each with that skill, or give in one clause why not. Then end with one line,
      Observations: <what you logged, or nothing>."
    printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s' "$reason" | tr -s '\n ' '  ')"
    ;;
esac
exit 0
