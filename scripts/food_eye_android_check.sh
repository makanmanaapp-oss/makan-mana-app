#!/usr/bin/env bash
# Installs the release build made from integration_test/device_main.dart on the
# running emulator and waits for its answer in the log.
set -euo pipefail
adb install -r build/app/outputs/flutter-apk/app-qa-release.apk
adb logcat -c
adb shell monkey -p com.makanmana.apps.qa -c android.intent.category.LAUNCHER 1
for _ in $(seq 1 60); do
  line="$(adb logcat -d | grep -m1 -E 'FOOD EYE (OK|FAILED)' || true)"
  if [ -n "$line" ]; then
    echo "$line"
    case "$line" in *"FOOD EYE OK"*) exit 0 ;; *) exit 1 ;; esac
  fi
  sleep 3
done
adb logcat -d | grep -iE 'flutter|onnx|AndroidRuntime|FATAL' | tail -80
exit 1
