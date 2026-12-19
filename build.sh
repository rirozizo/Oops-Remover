#!/usr/bin/env bash
# Build Oops Remover from source (headless: javac + d8 + aapt2 + apksigner; no Gradle).
#
# Requirements:
#   - JDK 17+ (javac, keytool)
#   - Android SDK: build-tools 34.0.0 and platform android-34
#       export ANDROID_HOME=~/Android/Sdk
#   - Legacy Xposed API 82 jar is bundled at libs/xposed-api-82.jar (compile-only)
#
# Optional env:
#   BUILD_TOOLS          path to build-tools dir (default $ANDROID_HOME/build-tools/34.0.0)
#   ANDROID_PLATFORM     path to android.jar (default $ANDROID_HOME/platforms/android-34/android.jar)
#   KEYSTORE / KS_PASS / KS_ALIAS / KS_KEY_PASS
#       signing key; defaults to ~/.android/debug.keystore (created if missing)
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
BT=${BUILD_TOOLS:-$SDK/build-tools/34.0.0}
PLATFORM=${ANDROID_PLATFORM:-$SDK/platforms/android-34/android.jar}
PROVIDED=$ROOT/libs/xposed-api-82.jar

OUT=$ROOT/build
DIST=$ROOT/dist
FINAL=$DIST/OopsRemover.apk

KEYSTORE=${KEYSTORE:-$HOME/.android/debug.keystore}
KS_PASS=${KS_PASS:-android}
KS_ALIAS=${KS_ALIAS:-androiddebugkey}
KS_KEY_PASS=${KS_KEY_PASS:-$KS_PASS}

for f in "$BT/aapt2" "$BT/d8" "$BT/zipalign" "$BT/apksigner" "$PLATFORM" "$PROVIDED"; do
  [ -e "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

rm -rf "$OUT"
mkdir -p "$OUT"/res "$OUT"/classes "$OUT"/javac "$OUT"/dex "$OUT"/apk "$DIST"

echo "[1/6] aapt2 compile"
"$BT/aapt2" compile --dir "$ROOT/res" -o "$OUT/res/resources.zip"

echo "[2/6] aapt2 link"
"$BT/aapt2" link \
  -o "$OUT/apk/base.apk" \
  -I "$PLATFORM" \
  --manifest "$ROOT/AndroidManifest.xml" \
  -A "$ROOT/assets" \
  --min-sdk-version 28 --target-sdk-version 34 \
  --java "$OUT/classes" \
  "$OUT/res/resources.zip"

echo "[3/6] javac"
find "$ROOT/java" "$OUT/classes" -name '*.java' > "$OUT/sources.txt"
javac -nowarn -Xlint:none -source 11 -target 11 \
  -cp "$PLATFORM:$PROVIDED" -d "$OUT/javac" @"$OUT/sources.txt"
[ -n "$(find "$OUT/javac" -name '*.class' -print -quit)" ] || { echo "no classes produced" >&2; exit 1; }

echo "[4/6] d8"
"$BT/d8" --min-api 28 --lib "$PLATFORM" --classpath "$PROVIDED" \
  --output "$OUT/dex" $(find "$OUT/javac" -name '*.class')

echo "[5/6] package"
cp "$OUT/apk/base.apk" "$OUT/apk/unaligned.apk"
( cd "$OUT/dex" && zip -q -j "$OUT/apk/unaligned.apk" classes.dex )
"$BT/zipalign" -p -f 4 "$OUT/apk/unaligned.apk" "$OUT/apk/aligned.apk"

echo "[6/6] sign"
if [ ! -f "$KEYSTORE" ]; then
  mkdir -p "$(dirname "$KEYSTORE")"
  keytool -genkeypair -keystore "$KEYSTORE" -storepass "$KS_PASS" -keypass "$KS_KEY_PASS" \
    -alias "$KS_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug, O=Android, C=US" >/dev/null
fi
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass "pass:$KS_PASS" \
  --key-pass "pass:$KS_KEY_PASS" --ks-key-alias "$KS_ALIAS" \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$FINAL" "$OUT/apk/aligned.apk"

"$BT/apksigner" verify --min-sdk-version 28 "$FINAL"
echo "OK -> $FINAL"
