#!/bin/sh
# Builds the demo for the browser on Vercel, which has no Flutter of its own.
set -eu
version=3.44.2
commit=c9a6c484230f8b5e408ec57be1ef71dee1e77020
sdk=${FLUTTER_SDK:-/tmp/flutter}
if [ ! -d "$sdk" ]; then
  git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$sdk"
fi
# A tag can be moved, a commit cannot.
test "$(git -C "$sdk" rev-parse HEAD)" = "$commit"
export PATH="$sdk/bin:$PATH"
flutter --disable-analytics
flutter pub get --enforce-lockfile
flutter build web --release --no-web-resources-cdn
find build/web -name '*.symbols' -delete
# Who shows a shared link wants the whole address of its picture.
if [ -n "${VERCEL_PROJECT_PRODUCTION_URL:-}" ]; then
  sed -i "s|content=\"share.png\"|content=\"https://$VERCEL_PROJECT_PRODUCTION_URL/share.png\"|" build/web/index.html
fi
