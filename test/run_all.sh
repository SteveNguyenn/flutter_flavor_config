#!/usr/bin/env bash
# Runs the Android option tests, then the Dart and iOS tests.
set -uo pipefail
cd "$(dirname "$0")/.."
export LANG=en_US.UTF-8
export FLUTTER="${FLUTTER:-$(command -v flutter)}"
if [ -z "$FLUTTER" ]; then
  echo "error: flutter is not on PATH, set FLUTTER=/path/to/bin/flutter" >&2
  exit 1
fi
echo "using $FLUTTER"

status=0
ruby test/android/android_options_test.rb --verbose || status=1
ruby test/android/disabled_features_test.rb --verbose || status=1
bash test/ios/run_tests.sh || status=1
exit $status
