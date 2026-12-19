# Oops Remover

A small Xposed module for **Vector** / **LSPosed** that blocks the "Oops" page that
**OMT Pay** (`com.tedmob.omt`) opens on rooted Android phones right after launch,
so the app starts normally at its home screen.

⚠️ Requires root. If your phone isn't rooted, you don't need this.

## Why

On a rooted device, OMT Pay's anti-tamper guard launches its own
`com.tedmob.omt/.features.launch.CallbackActivity` (the "Oops" screen) from many call
sites during startup (Zendesk initialization, datatransport service, etc.), so the app
never reaches the wallet.

Oops Remover hooks `android.app.ContextImpl.startActivity` inside the OMT Pay process
and drops any launch whose target is `CallbackActivity`.

## Requirements

- Android 8.1+ (minSdk 28), root via KernelSU / SukiSU / Magisk
- Vector (or LSPosed) Xposed framework
- OMT Pay (`com.tedmob.omt`) installed

## Install

1. Download the latest APK from [**Releases**](https://github.com/rirozizo/Oops-Remover/releases/latest)
   (`OopsRemover-2.2.apk`).
2. Install it on the phone:
   - tap the APK (allow "install unknown apps"), or
   - `adb install OopsRemover-2.2.apk`
3. Enable the module and give it scope for OMT Pay. The APK declares its recommended
   scope (`com.tedmob.omt`) through the `xposedscope` manifest metadata, so Vector
   will pre-select it.
   - **UI:** open Vector Manager → Modules → **Oops Remover** → enable → Scope →
     tick **OMT Pay**
   - **Root shell (scripted):**
     ```sh
     su -c "/system/bin/sh /data/adb/lspd/cli modules enable com.rawad.omtguard"
     su -c "/system/bin/sh /data/adb/lspd/cli scope add com.rawad.omtguard com.tedmob.omt/0"
     ```
4. Force-stop OMT Pay (Settings → Apps → OMT Pay → Force stop), then open it.
   It should land on the home screen instead of "Oops".

### Want the Oops page back?

```sh
su -c "touch /data/local/tmp/omtguard_allow"
```

Force-stop OMT Pay and reopen it — the launch is no longer blocked while that file
exists. Delete the file to block again (disabling the module does the same).

## How it works

- Entry point `com.rawad.omtguard.OmtHook` (`assets/xposed_init`) implements
  `IXposedHookLoadPackage` and only acts inside `com.tedmob.omt`.
- Hooks every `android.app.ContextImpl.startActivity` overload: when the `Intent`
  targets `CallbackActivity`, `param.setResult(null)` skips the call.
- Logs under the tag `OmtGuard` via `XposedBridge.log(...)` (logcat /
  Vector's log). The first three blocked launches include a Java stack trace.
- Manifest metadata: `xposedmodule`, `xposedminversion=93`, `xposedscope`
  (string-array resource `@array/xposed_scope` = `com.tedmob.omt`).

## Build from source

```sh
# Requirements: JDK 17+, Android SDK build-tools 34.0.0 + platform android-34
export ANDROID_HOME=$HOME/Android/Sdk
./build.sh
# -> dist/OopsRemover.apk
```

`build.sh` uses `aapt2` + `javac` + `d8` + `zipalign` + `apksigner` (no Gradle, no
Android Studio). It signs with `~/.android/debug.keystore` (created if missing)
unless you set `KEYSTORE`, `KS_PASS`, `KS_ALIAS`, `KS_KEY_PASS`.

The legacy Xposed API 82 jar is included at `libs/xposed-api-82.jar` and is
compile-only (`javac`/`d8 --classpath`; never packaged in the APK).

## Notes

- The module does not modify OMT Pay; it only intercepts the activity-start call
  inside the app's own process.
- Tested on Android 17 with Vector v2.2 (build 3080).
- Not affiliated with OMT Pay, Vector, or LSPosed.

## License

MIT — see [LICENSE](LICENSE).
