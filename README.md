# pH Lens

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25131139.svg)](https://doi.org/10.5281/zenodo.25131139)

A Flutter classroom app for exploring a custom pH-sensitive dye with CIELAB color comparisons. Students compare a selected dye region and same-photo reference paper with known standards. New classroom comparisons do not report a numerical sample pH because the dye and method have not yet been independently validated. ±0.5 pH is a research target, not an established uncertainty.

The classroom workflow operates offline. An on-device MediaPipe model suggests a dye outline. If it cannot, the student may confirm a tightly drawn dye-only rectangle. Neither selection establishes dye identity. The app requires selection of reference paper and asks the student to confirm that session controls passed. This confirmation records the student's statement and does not verify the controls. Reference and capture checks are provisional.

Use **Calibration Manager** to create experimental profiles from independently known pH standards and measured dye and reference RGB. Capture both regions in the same photo or enter measured RGB values. Profiles remain experimental. The bundled eight-anchor profile is an experimental reference required by the app. Quantitative pH accuracy has not been independently established. Scientific validation and experimental findings belong in the Journal of Chemical Education manuscript and Supporting Information.

The comparison page shows the measured RGB, differences in CIELAB, known standards and their color distances. **Copy comparison record** exports a JSON record with the image hash, selected regions, extraction method, calibration and segmentation mask. The app keeps a temporary normalized photo on the device for analysis. If exact reproduction is needed, use **Share comparison photo** to keep it with the record. New comparisons do not go into history. Earlier numerical history entries remain accessible with their original experimental labels. Avoid personal information in photos and notes.

The Android classroom build runs without a Gemini account or API key and declares no internet permission. The separate Android research build offers optional Gemini dye-pad identity checks for approved adult participants. See the [MagicTouch model source, checksum and license](assets/models/NOTICE.md).

See the [measurement validation and rigor tracker](docs/measurement_validation.md) and [classroom materials](docs/classroom_materials.md) for the teaching workflow and the evidence still needed for measurement claims.

## Source code and institutional development

The complete original source code of the pH Lens application was generated using AI. This declaration covers the application code for both Android builds. Flutter, third-party libraries and the bundled MediaPipe model have their own provenance and licenses.

We invite schools, colleges, universities and research groups to fork, adapt, validate and extend pH Lens. For example, a chemistry department can build a calibration profile for its own indicator, compare blinded samples against independent meter readings and share the protocol and results with the app version, lighting conditions and device models. See the [validation tracker](docs/measurement_validation.md).

## Copyright and license

The original pH Lens source code for both the offline classroom build and the Gemini research build is licensed under the [Apache License, Version 2.0](LICENSE). Third-party libraries and the bundled MagicTouch model retain their respective licenses.

Copyright © 2026 Rithvick K M, developer and licensor of the original pH Lens application. The developer reports creating the software independently, on personal equipment and time, outside college coursework or assigned research. SNS College of Technology addresses independent development in its [product ownership provisions](https://snsct.org/innovation-startup-policy/).

From **Choose a measurement**, open **About & licenses** for the measurement disclaimer and build information. Under **View licenses**, choose **pH Lens** for the app’s license or a third-party component for its notices. The license texts are available offline.

## Privacy

The classroom APK processes photos on the device. In the research APK, choosing **Send photo to Gemini** sends Google the full photo, the selected dye crop and its coordinates. Review the whole frame before sending. The [privacy policy](PRIVACY.md) explains key testing, Google’s data handling, local storage, sharing and deletion.

## Academic citation

Cite the version you actually used. For the first academic software release, use:

> K M, R. *pH Lens*, Version 1.0.1 (build 6); Zenodo, 2026. DOI: [10.5281/zenodo.25131139](https://doi.org/10.5281/zenodo.25131139).

Record the edition and calibration profile in your methods. The classroom study build requires confirmation from study records. Use the version DOI for build 6 and the concept DOI for the project across versions. [Zenodo concept DOI](https://doi.org/10.5281/zenodo.25131138) · [Build 6 Android APKs and checksums](https://github.com/rithvick18/pH-Lens/releases/tag/v1.0.1-build6) · [Archiving guide](docs/zenodo_archiving.md)

## Rf Calculator

Choose **Rf Calculator** at launch, then take or open a straight-on photo of a developed TLC plate or paper chromatogram. Keep the bands, marked origin line, and marked solvent front visible. Place broad plates upright with the origin below the solvent front. A narrow horizontal strip with visible edges can also be detected. The calculator accepts visible-light and UV photos with clear marks.

The app opens the photo with one lane and preplaced dots for the start line, solvent front, and bands. Tap a dot's label, then tap its correct position on the photo. A label marked **starter** is a suggested position. Place each starter dot on the corresponding mark in the photo to see the Rf estimate. Use **Add bands** for more spots in the same lane or **Add lane** to measure another lane. **View results** lists the estimates by lane. Rf is calculated from distances along the lane in the photo, without perspective correction.

Choose **Compare pH indicator colors** at launch to open the dye-paper workflow.

## Installation and published Android test APKs

Download a signed APK from the [pH Lens 1.0.0 (build 4) test release](https://github.com/rithvick18/pH-Lens/releases/tag/v1.0.0-build4). Both editions require Android 7.0 or later. They install side by side, and each can update its corresponding build 3 installation.

| App on your phone | Download | SHA-256 |
| --- | --- | --- |
| **pH Lens** (offline classroom) | [Classroom APK](https://github.com/rithvick18/pH-Lens/releases/download/v1.0.0-build4/pH-Lens-v1.0.0-build4-classroom.apk) | `256c357e0e8d41ddce47f515c66907ca34d97d19773bc6d95f1ceff68d6f62af` |
| **pH Lens Research** (optional Gemini checks for approved adults) | [Research APK](https://github.com/rithvick18/pH-Lens/releases/download/v1.0.0-build4/pH-Lens-v1.0.0-build4-research.apk) | `b4509298cf9efa2c1d77ebc101049e8dbaca82f6715b9d071e7c825aecbbaeb0` |

Both signatures and the bundled license entries were verified. Only the research APK requests internet permission. See the [release checklist](docs/release.md) for physical-device checks.

### Check About & licenses on your phone

1. Copy the APKs to your Android phone. Open each file in your file manager and tap **Install** or **Update**. If Android asks, allow the file manager to install apps from this source.
2. Turn on airplane mode and open **pH Lens**. On **Choose a measurement**, tap **About & licenses**. Confirm the page says **Offline classroom build** and explains that optional Gemini checks are available in a separate Android research build.
3. Scroll to **Software licenses**, tap **View licenses**, then tap **pH Lens** in the list. Confirm the full Apache License, Version 2.0 opens in airplane mode. You can also open **MediaPipe MagicTouch** to view its license and attribution.
4. Repeat in **pH Lens Research**. Confirm the page says **Research build** and explains that choosing **Send photo to Gemini** sends the full photo and selected dye crop to Google. You can check the notices and license in airplane mode without setting up a Gemini API key.

## Development

The intended SDK is Flutter 3.41.6 and Dart 3.11.4.

This version retains the light appearance introduced in development build 5.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
python3 tool/check_offline_assets.py
```

Android 7.0+ is the public APK target. The iOS project targets iOS 15+ and supports unsigned release compilation on macOS with Xcode and CocoaPods. No public iOS installer has been verified. Desktop and web scaffolding are outside the tested release targets. See the [build and signing instructions](docs/release.md) and [version history](CHANGELOG.md).
