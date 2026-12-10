#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.."
export LANG=en_US.UTF-8
export FLUTTER="${FLUTTER:-$(command -v flutter)}"
if [ -z "$FLUTTER" ]; then
  echo "error: flutter is not on PATH, set FLUTTER=/path/to/bin/flutter" >&2
  exit 1
fi

status=0
# `flutter test` rewrites the committed lock file with the local SDK's versions.
lock_backup="$(mktemp)"
cp pubspec.lock "$lock_backup"
trap 'cp "$lock_backup" pubspec.lock; rm -f "$lock_backup"' EXIT
"$FLUTTER" test || status=1
ruby test/ios/build_dotenv_json_test.rb --verbose || status=1
ruby test/ios/ios_build_test.rb --verbose || status=1
exit $status
