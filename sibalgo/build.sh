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
"$KNC" Core.kt "$HERE/kotlin/Types.kt" "$HERE/kotlin/Wrapper.kt" "$HERE/kotlin/Export.kt" \
  -target ios_arm64 -produce framework -opt -Xbinary=bundleId=com.sibtest.sibalgo -o SibAlgo
nm -gU SibAlgo.framework/SibAlgo | grep -E "_sib_(reset|process)$" || { echo "HATA: sib_ fonksiyonlari bulunamadi"; exit 1; }
rm -rf "$HERE/ios/SibAlgo.framework"
cp -R SibAlgo.framework "$HERE/ios/"
