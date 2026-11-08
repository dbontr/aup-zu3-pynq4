#!/usr/bin/env bash
set -euo pipefail

if (( $# < 2 || $# > 3 )); then
    echo "Usage: capture-boot.sh <serial-device> <new-log-file> [seconds]" >&2
    exit 2
fi

device=$1
log=$2
seconds=${3:-180}
[[ -c "$device" ]] || { echo "Serial device is not a character device: $device" >&2; exit 2; }
[[ "$seconds" =~ ^[0-9]+$ ]] && (( seconds >= 10 && seconds <= 900 )) || {
    echo "Capture duration must be 10-900 seconds" >&2
    exit 2
}
[[ ! -e "$log" && ! -L "$log" ]] || {
    echo "Refusing to overwrite existing log: $log" >&2
    exit 2
}
umask 077
for tool in stty timeout tee; do
    command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 2; }
done

stty -F "$device" 115200 raw -echo -ixon -ixoff -crtscts
echo "Capture started. Power-cycle the board with the physical selector set to SD." >&2
status=0
timeout "$seconds" cat "$device" | tee "$log" || status=${PIPESTATUS[0]}
if (( status != 0 && status != 124 )); then
    echo "Serial capture failed with exit status $status" >&2
    exit "$status"
fi
echo "Capture saved to $log; this does not establish a successful boot." >&2
