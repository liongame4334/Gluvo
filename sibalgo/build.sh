#!/bin/bash
# GitHub'daki macOS makinesinde calisir: algoritmayi indirir, sinar, iOS icin derler.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
KV=2.2.21
NG=6947bbd4ea9099f28c945264850c2ad685fec247
RAW="https://raw.githubusercontent.com/ctqvva/JugglucoNG/$NG/Common/src"
WORK="$(mktemp -d)"
cd "$WORK"

curl -fsSL -o kn.tar.gz "https://github.com/JetBrains/kotlin/releases/download/v$KV/kotlin-native-prebuilt-macos-aarch64-$KV.tar.gz"
tar xzf kn.tar.gz
KNC="$WORK/kotlin-native-prebuilt-macos-aarch64-$KV/bin/kotlinc-native"

curl -fsSL -o original.kt "$RAW/main/java/tk/glucodata/drivers/sibionics/v116a/SibionicsExactV116A.kt"
curl -fsSL -o startup.csv "$RAW/test/resources/sibionics_exact_v116a_startup.csv"
python3 "$HERE/kotlin/patch.py" original.kt Core.kt
python3 "$HERE/kotlin/make_test.py" startup.csv Test.kt

echo "== Dogruluk testi"
"$KNC" Core.kt "$HERE/kotlin/Types.kt" "$HERE/kotlin/Wrapper.kt" Test.kt -opt -o test
./test.kexe

echo "== iOS icin derleme"
# "dynamic" kutuphane @CName fonksiyonlarini disari acar; framework'e kendimiz sarariz.
"$KNC" Core.kt "$HERE/kotlin/Types.kt" "$HERE/kotlin/Wrapper.kt" "$HERE/kotlin/Export.kt" \
  -target ios_arm64 -produce dynamic -opt -o SibAlgo
FW="$HERE/ios/SibAlgo.framework"
rm -rf "$FW"
mkdir -p "$FW"
cp libSibAlgo.dylib "$FW/SibAlgo"
install_name_tool -id @rpath/SibAlgo.framework/SibAlgo "$FW/SibAlgo"
cat > "$FW/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>SibAlgo</string>
<key>CFBundleIdentifier</key><string>com.sibtest.sibalgo</string>
<key>CFBundleName</key><string>SibAlgo</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>15.5</string>
</dict></plist>
PLIST
SYMBOLS="$(nm -gU "$FW/SibAlgo")"
for f in _sib_reset _sib_process; do
  if ! grep -qE " $f\$" <<< "$SYMBOLS"; then
    echo "HATA: $f bulunamadi. Bulunanlar:"
    grep -i sib <<< "$SYMBOLS" | head -40
    exit 1
  fi
done
echo "Algoritma kutuphanesi hazir"

# Uygulama acikken de bildirim gorunsun diye AppDelegate'e tek satir ekle.
# (iOS klasoru her derlemede yeniden olusturuldugu icin burada yapiliyor.)
python3 - "$HERE/../ios/Runner/AppDelegate.swift" <<'PY'
import sys
path = sys.argv[1]
src = open(path).read()
mark = "return super.application("
if "UNUserNotificationCenter" not in src:
    if src.count(mark) != 1:
        sys.exit("HATA: AppDelegate.swift beklenen yapida degil")
    src = src.replace(mark, "UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate\n    " + mark)
    src = "import UserNotifications\n" + src
    open(path, "w").write(src)
PY

# Kilit ekrani gostergesi (Canli Etkinlik): izin ve widget eklentisi.
ROOT="$HERE/.."
python3 - "$ROOT/ios/Runner/Info.plist" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, "rb") as f:
    data = plistlib.load(f)
data["NSSupportsLiveActivities"] = True
with open(path, "wb") as f:
    plistlib.dump(data, f)
PY
ruby -e "require 'xcodeproj'" 2>/dev/null || gem install xcodeproj --no-document || gem install xcodeproj --no-document --user-install
ruby "$ROOT/liveactivity/widget/add_widget.rb" "$ROOT/ios"
