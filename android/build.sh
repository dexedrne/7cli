#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
: "${ANDROID_HOME:?Set ANDROID_HOME to your Android SDK}"
tools="${BUILD_TOOLS:-$ANDROID_HOME/build-tools/35.0.0}"
platform="${ANDROID_JAR:-$ANDROID_HOME/platforms/android-35/android.jar}"
export PATH="$tools:$PATH"
umask 077
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p build "$stage"/{classes,assets,res/drawable-nodpi}
cp ../LICENSE "$stage/assets/LICENSE"
cp ../ios/SevenDuo/Assets.xcassets/AppIcon.appiconset/Icon.png "$stage/res/drawable-nodpi/icon.png"
aapt2 compile --dir "$stage/res" -o "$stage/res.zip"
aapt2 link -I "$platform" -A "$stage/assets" --manifest AndroidManifest.xml -o "$stage/app.apk" "$stage/res.zip"
javac --release 17 -classpath "$platform" -d "$stage/classes" Terminal.java
jar cf "$stage/app.jar" -C "$stage/classes" .
d8 --lib "$platform" --min-api 28 --output "$stage" "$stage/app.jar"
zip -jq "$stage/app.apk" "$stage/classes.dex"
zipalign -f 4 "$stage/app.apk" "$stage/aligned.apk"
# A local development key, never checked in.
keystore="${XDG_DATA_HOME:-$HOME/.local/share}/7cli/android-dev.jks"
mkdir -p "$(dirname "$keystore")"
if [ ! -f "$keystore" ]; then
    keytool -genkeypair -keystore "$keystore" -storepass android -keypass android -alias debugkey \
        -keyalg RSA -keysize 3072 -validity 3650 -dname 'CN=7CLI Mobile Development'
fi
apksigner sign --ks "$keystore" --ks-pass pass:android --out build/7CLI-Android.apk "$stage/aligned.apk"
apksigner verify build/7CLI-Android.apk
echo "Built android/build/7CLI-Android.apk"
