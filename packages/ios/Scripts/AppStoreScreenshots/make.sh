#!/bin/zsh
#
#  Builds the app, captures demo screens on a 6.9" iPhone and a 13" iPad simulator in English
#  and German, and composes the App Store screenshots into AppStore/Screenshots/<locale>/<device>.
#
#  Usage (from packages/ios):  Scripts/AppStoreScreenshots/make.sh
#  IPHONE=<udid> and IPAD=<udid> pick the simulators. Set RAW=<dir> to keep the raw captures
#  there (handy for adjusting callout crops), and COMPOSE_ONLY=1 to compose from them again
#  without building or capturing.
#
set -euo pipefail

ROOT=${0:A:h:h:h}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
OUT="$ROOT/AppStore/Screenshots"
RAW=${RAW:-$WORK/raw}
BID=dev.bene.Fremd
ICTOOL="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"

# The screens, each one launch of the demo build. Grammar and listening are in French, to show
# that there is more than Spanish. Review runs without auto-play: speaking while the session
# opens can close it on the iPad simulator.
screens=(
  today     "-demo"
  review    "-demo -screen review -reveal -card noche -words.autoPlay NO"
  reader    "-demo -screen reader -lookup coches"
  lesson    "-demo -language fr -screen lesson -lesson 2 -step 0"
  listen    "-demo -language fr -screen listen -transcript -seek 9"
  words     "-demo -screen words"
  progress  "-demo -screen progress"
  languages "-onboarding"
)

# capture <udid> <iphone|ipad> <en|de>: boots the simulator in that language, then captures
# every screen into $RAW/<lang>/<device>.
capture() {
  local sim=$1 kind=$2 lang=$3 dir="$RAW/$3/$2"
  local locale=$([[ $lang == de ]] && echo de_DE || echo en_US)
  mkdir -p "$dir"
  # The status bar's clock and date follow the system language and region.
  xcrun simctl boot "$sim" 2>/dev/null || true
  xcrun simctl bootstatus "$sim" -b >/dev/null
  xcrun simctl spawn "$sim" defaults write -g AppleLocale "$locale"
  xcrun simctl spawn "$sim" defaults write -g AppleLanguages -array "$lang"
  xcrun simctl shutdown "$sim"
  xcrun simctl boot "$sim"
  xcrun simctl bootstatus "$sim" -b >/dev/null
  xcrun simctl ui "$sim" appearance light
  local bars=(--time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState discharging --batteryLevel 100)
  [[ $kind == iphone ]] && bars+=(--cellularMode active --cellularBars 4)
  xcrun simctl status_bar "$sim" override $bars
  xcrun simctl install "$sim" "$APP"

  local args=(-AppleLanguages "($lang)" -AppleLocale "$locale" -nativeLanguage "$lang")
  # The first launch after a boot is slow.
  xcrun simctl launch "$sim" $BID -demo $args >/dev/null
  sleep 15
  for name launch in $screens; do
    xcrun simctl terminate "$sim" $BID 2>/dev/null || true
    xcrun simctl launch "$sim" $BID ${(z)launch} $args >/dev/null
    # Sessions open as a cover once the content has loaded, which is slow with both
    # simulators running: until then the screen is blank.
    if [[ $launch == *"-screen "(review|reader|lesson|listen)* ]]; then sleep 25; else sleep 12; fi
    xcrun simctl io "$sim" screenshot "$dir/$name.png" >/dev/null 2>&1
  done
  xcrun simctl terminate "$sim" $BID 2>/dev/null || true
  xcrun simctl status_bar "$sim" clear
  echo "  $lang $kind: $(ls "$dir" | wc -l | tr -d ' ') screens"
}

if [[ -z ${COMPOSE_ONLY:-} ]]; then
  # Any 6.9" iPhone renders at 1320 × 2868 and any 13" iPad at 2064 × 2752, the sizes App Store
  # Connect asks for. The last one listed runs the newest system.
  sim() { xcrun simctl list devices available | grep -E "$1" | tail -1 | grep -oE "[0-9A-F-]{36}" }
  IPHONE=${IPHONE:-$(sim "iPhone 1[7-9] Pro Max")}
  IPAD=${IPAD:-$(sim "iPad Pro 13-inch")}
  echo "› iPhone $IPHONE, iPad $IPAD"

  echo "› Building"
  xcodebuild -project "$ROOT/Fremd.xcodeproj" -scheme Fremd -configuration Debug -destination "id=$IPHONE" \
    -derivedDataPath "$WORK/dd" build -quiet
  APP=$(find "$WORK/dd/Build/Products" -maxdepth 2 -name Fremd.app | head -1)

  echo "› Capturing"
  # Both devices at once; German first, so the simulators are left in English.
  (capture $IPHONE iphone de; capture $IPHONE iphone en) &
  iphone=$!
  (capture $IPAD ipad de; capture $IPAD ipad en) &
  ipad=$!
  wait $iphone
  wait $ipad
fi

echo "› Composing"
"$ICTOOL" "$ROOT/Fremd/AppIcon.icon" --export-image --output-file "$WORK/icon.png" --platform iOS \
  --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null
swiftc -O -parse-as-library "${0:A:h}/compose.swift" -o "$WORK/compose"
# Clear the last run's slides; (N) lets the pattern match nothing on a first run.
rm -f "${OUT:?}"/*/*/*.png(N)
for lang locale in en en-US de de-DE; do
  "$WORK/compose" "$RAW/$lang/iphone" "$WORK/icon.png" "$OUT/$locale/iphone-6.9" iphone $lang
  "$WORK/compose" "$RAW/$lang/ipad" "$WORK/icon.png" "$OUT/$locale/ipad-13" ipad $lang
done
