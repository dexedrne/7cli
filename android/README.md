# 7CLI on Android

This is the smaller Android companion to the [iPhone port](../ios/README.md) of [Sneed’s 7CLI](https://github.com/sneedragon/7cli).

The [development APK](https://github.com/dexedrne/7cli/releases/tag/mobile-v0.1.0) runs on Android 9 and newer. Try the offline preview first, or sign in through the 777 browser page, approve the code and return to the app. The CLI token is encrypted using Android Keystore. This version keeps public presence off.

It shows the latest 50 messages. Tap a line to reply, tap the reply label to clear it, or type `/help`, `/who`, `/find words`, `/find` or `/logout`. The iPhone version adds Duo layouts, reactions and history.

## Build

Install JDK 17 or later, the Android 35 SDK platform, Build Tools 35.0.0 and zip. Set `ANDROID_HOME` to the SDK root. Run `./build.sh` inside this folder. The script uses the shared app icon and license, creates a local development key, signs the APK and checks its signature. The output is `build/7CLI-Android.apk`. A different signing key requires a fresh install.
