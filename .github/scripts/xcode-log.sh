#!/bin/bash
set -eo pipefail

log="$RUNNER_TEMP/$1.log"
shift

# Keep WebKit process chatter in the artifact while streaming diagnostics to Actions.
"$@" 2>&1 | tee "$log" | awk '
  /^Build Timing Summary/ { timing = 1 }
  timing || /^\*\*/ || /^(✔ Test run|✘)/ ||
    /^([^[:space:]]+: )?(fatal error|error|warning):/ { print; fflush() }
  /^\*\*/ { timing = 0 }
' || {
  status=$?
  echo "Command failed. Last 20 lines of $(basename "$log") follow."
  tail -n 20 "$log"
  exit "$status"
}
