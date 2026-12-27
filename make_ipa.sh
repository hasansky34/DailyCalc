#!/bin/bash
# Builds an unsigned DailyCalc.ipa for appdb, which signs it when installing.
# Run on a Mac with Xcode:  bash make_ipa.sh
set -euo pipefail
cd "$(dirname "$0")"

rm -rf build Payload DailyCalc.ipa

xcodebuild \
  -project DailyCalc.xcodeproj \
  -target DailyCalc \
  -configuration Release \
  -sdk iphoneos \
  SYMROOT="$PWD/build" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP="build/Release-iphoneos/DailyCalc.app"
WIDGET="$APP/PlugIns/DailyCalcWidget.appex"
[ -d "$WIDGET" ] || { echo "The widget is missing from the build." >&2; exit 1; }

# Stamp the App Group into both parts with a temporary signature that belongs to nobody,
# so the service that signs the app can see that the widget needs it.
ID="$(sed -n 's/^APP_BUNDLE_ID *= *//p' Config/Signing.xcconfig)"
for PART in Widget App; do
  sed "s/\$(APP_BUNDLE_ID)/$ID/" "Config/$PART.entitlements" > "build/$PART.entitlements"
done
codesign --force --sign - --entitlements build/Widget.entitlements "$WIDGET"
codesign --force --sign - --entitlements build/App.entitlements "$APP"

for PART in "$WIDGET" "$APP"; do
  codesign -d --entitlements - --xml "$PART" 2>/dev/null | grep -q "group.$ID" \
    || { echo "The App Group is missing from $PART." >&2; exit 1; }
done

mkdir Payload
cp -R "$APP" Payload/
zip -qry DailyCalc.ipa Payload
rm -rf Payload

echo "Done: $PWD/DailyCalc.ipa"
