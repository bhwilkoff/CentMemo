set -eo pipefail
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
xcodebuild build -project CentMemo.xcodeproj -scheme CentMemo -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd \
  -configuration Debug APP_ID_SUFFIX=.shots "SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG SHOTS" CODE_SIGN_ENTITLEMENTS= CODE_SIGNING_ALLOWED=NO > out/build.log 2>&1 || { grep error: out/build.log | head; exit 1; }
swiftc probe/winid.swift -o build/winid
app=build/dd/Build/Products/Debug/CentMemo.app
APP_MUTE=1 APP_APPEARANCE=light APP_SKIP_ONBOARD=1 APP_WINDOW=1200x850 APP_NOW=2026-06-15T19:00:00-06:00 \
  APP_START_ITEM=a0000000-0000-4000-8000-000000000004 APP_START_SHARE=link "$app/Contents/MacOS/CentMemo" > out/app.log 2>&1 &
pid=$!
sleep 25
screencapture -x out/screen.png
screencapture -x -o -l"$(build/winid $pid)" out/window.png || true
kill $pid || true
grep -E "PROBE|WebContent|WebKit|sandbox|XPC" out/app.log | head -40
ls "$app/Contents/Resources" | grep story
