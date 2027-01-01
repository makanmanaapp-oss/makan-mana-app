#!/usr/bin/env bash
# Installs the simulator build made from integration_test/device_main.dart on
# an iPhone simulator and waits for its answer in the app's output.
set -euo pipefail
udid="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d["udid"] for name, devices in json.load(sys.stdin)["devices"].items()
         if "iOS" in name for d in devices if d["name"].startswith("iPhone")]
print(found[-1])')"
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b > /dev/null
app="$(find build/ios/iphonesimulator -maxdepth 1 -name '*.app' -type d | head -1)"
xcrun simctl install "$udid" "$app"
log="$(mktemp)"
xcrun simctl launch --console-pty "$udid" com.makanmana.apps.qa > "$log" 2>&1 &
for _ in $(seq 1 100); do
  if line="$(grep -a -m1 -E 'FOOD EYE (OK|FAILED)' "$log")"; then
    echo "$line"
    case "$line" in *"FOOD EYE OK"*) exit 0 ;; *) exit 1 ;; esac
  fi
  if grep -a -q 'terminating due to' "$log"; then break; fi
  sleep 3
done
grep -a -m3 -A3 '\*\*\* ' "$log" || true
tail -60 "$log"
xcrun simctl spawn "$udid" log show --last 10m --style compact \
  --predicate 'process == "Runner"' | grep -iE 'FOOD EYE|flutter|onnx' | tail -60
exit 1
