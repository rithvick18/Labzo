# Release engineering

## Version and build inputs

Use the reviewed Git tag or full commit in a clean checkout. Install Flutter 3.41.6 (revision `db50e20168db8fee486b9abf32fc912de3bc5b6a`, Dart 3.11.4), an Android SDK with platform 36, Android SDK build-tools 36.1.0 and a JDK compatible with Gradle 8.14 (CI uses JDK 17). Use macOS, Xcode and CocoaPods 1.16.2 for iOS. Flutter installs the Gradle wrapper on the first Android build. Keep pubspec.lock and ios/Podfile.lock under version control. A first build needs network access for SDK tools and dependencies.

Use MAJOR.MINOR.PATCH for incompatible changes, added functionality and fixes respectively. Increment the integer build number across all distributed builds. Both editions use the same pubspec version and build. Match CITATION.cff and the About version to pubspec, then use the tag `vMAJOR.MINOR.PATCH-buildN`. Preserve each published tag and its files. Keep the [Labzo concept DOI](https://doi.org/10.5281/zenodo.25131138) in the README badge and citation metadata across releases. Follow the [Zenodo archiving guide](zenodo_archiving.md) for version-specific citations. The app's calibration schema and profile versions have separate meanings.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub --coverage
flutter test --no-pub --dart-define=PH_GEMINI_RESEARCH=true
python3 tool/check_offline_assets.py
python3 tool/check_release.py
uvx --from cffconvert==2.0.0 cffconvert --validate
```

## Android artifacts

Classroom uses `io.github.rithvick18.ph_analyzer`. Research uses `io.github.rithvick18.ph_analyzer.research`. Both require the original release key. Configure the ignored android/key.properties with storeFile, storePassword, keyAlias and keyPassword. Relative paths resolve from android/. Keep the keystore outside the tracked tree.

```sh
export PH_BUILD_TOOLS="$ANDROID_HOME/build-tools/36.1.0"
bash tool/build_signed_apks.sh --tag v1.2.0-build8
```

The command builds each edition separately, verifies its signature and manifest using apksigner and aapt, compares the packaged assets to the source, checks the bundled notices and creates SHA256SUMS beside the APKs under local-release/. It requires an unused output directory and the historical signer. A fresh rebuild can have different binary hashes. Retain the exact approved files for distribution.

For local signing, retain the verified APKs and require the tag’s test and compile jobs to pass before attaching those files to the draft. Remote signing is optional. To enable it on trusted release tags, set the repository variable `PH_CI_SIGNING=true` and configure the protected GitHub environment `android-release` with required reviewers and tag restrictions. Supply `PH_KEYSTORE_BASE64` and `PH_KEY_PROPERTIES_BASE64` as environment secrets. The latter encodes a complete Java properties file with `storeFile=release.jks` and the existing key credentials. CI uses an ephemeral runner and uploads verified files as workflow artifacts. GitHub Release publication requires an explicit maintainer action. For compile-only Android checks use `PH_UNSIGNED_VALIDATION=true flutter build apk --release --no-pub`.

In the research APK, approved adult users can enter their own Gemini key under Settings. Selecting **Send photo to Gemini** submits the full photo and the dye crop. Both editions calculate color comparisons locally.

## iOS identity

The project keeps the existing development team and development bundle identifiers. Select the owner's registered production bundle ID and signing profile in Xcode before archiving. CI runs `flutter build ios --release --no-codesign` only; this checks compilation, not distribution readiness.

To update a development-signed install on a paired iPhone, use the same signing team and bundle identifier as the installed app:

```sh
flutter build ios --release
xcrun devicectl device install app --device "<device-id>" build/ios/iphoneos/Runner.app
```

## Required verification

Run the [offline reviewer walkthrough](reviewer.md) on the exact signed classroom APK. The two synthetic PNGs in `docs/examples` have no experimental provenance.

- CI passes formatting, analysis, regression tests, offline asset checks, and unsigned Android/iOS compilation.
- On real Android and iOS devices: grant/deny/revoke camera permission; background/resume; rotate; navigate away during initialization; choose gallery photos; cancel selection; capture/confirm/copy/share and reopen earlier saved records; try offline mode; test interrupted Android image picking.
- With system Dark Mode enabled, verify that launch, measurement screens, and results use the light appearance.
- Select known colored image patches in portrait, landscape, and EXIF-rotated photos. Verify selected pixels, thumbnails, stored overlays, and PDF annotations agree.
- Verify camera failure never shows or records a demo without explicit selection. Verify every demo, unvalidated result, and legacy record stays identified after saving and sharing.
- Test missing/corrupted history, storage exhaustion, interrupted saves, older records, orphan cleanup, and user-controlled deletion. Do not erase history to hide an initialization failure.
- Test large text, screen readers, move/resize controls, small phones, reduced motion, long/Unicode notes, and iPad sharing.
- Inspect a release bundle for `.env` assets or credentials, and inspect the merged Android manifest to ensure no dependency adds unauthorized permissions such as microphone permission.
- Approve the measurement validation described in `measurement_validation.md`, or retain experimental labeling and limit the release claims accordingly.
- Use a small beta first and monitor actionable user-reported diagnostics. Keep a known-good build and retain schema compatibility for rollback.

No cloud telemetry is enabled. Diagnostics are local and exclude image bytes, notes, paths, and exception messages. Previously distributed Gemini keys, if any, must be rotated/revoked by the account owner; removing them from this build does not revoke old copies.

## Classroom candidate provenance

Record the reviewed commit, Flutter and Dart versions, calibration hash, MagicTouch model SHA-256, dependency lockfile, exact signed artifact hashes, signing identities, device test results, and archival DOI or stable URL. Confirm all source and model files are included in a clean clone and verify model redistribution notices. Archive the exact signed binaries used in student pilots with the corresponding source. Reviewer instructions must identify supported operating systems, installation steps, an offline example, and the exact build.

For Android 1.0.0 build 4, both APK signatures verify with signer certificate SHA-256 `29c2ea2df85527a2ab5606b7634119d5e9d219858805e0d2c26ea8792b9469ad`. The released manifests specify Android API 24 as the minimum. Only the research APK includes the internet permission. Physical-device results have yet to be recorded. See the [release assets and file checksums](https://github.com/rithvick18/Labzo/releases/tag/v1.0.0-build4).
