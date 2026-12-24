# Release history

## Labzo 1.2.0 (build 8) — 2026-12-24

[Android downloads and checksums](https://github.com/rithvick18/Labzo/releases/tag/v1.2.0-build8) · [Archived source](https://doi.org/10.5281/zenodo.25586759)

- Added an offline worked color example and [reviewer fixtures](docs/reviewer.md).
- Color records now include ranked standards, match status, version and edition. Exact ties are flagged. Calibration and sample comparison share the same background extraction and reject overlapping pixel bounds.
- Rf results show projected distances and export the final marker coordinates and unrounded ratios. Figure annotations remain attached to the original lane.
- Fixed repeated camera permission requests, compact-screen access, mask overlays, release-mode region labels and share-sheet positioning. Disabled Android backup and removed comments and embedded color profiles from normalized PNGs.
- Retained the bundled model and calibration. The release makes no new analytical accuracy claims.

## Labzo 1.1.0 (build 7) — 2026-12-21

[Android downloads and checksums](https://github.com/rithvick18/Labzo/releases/tag/v1.1.0-build7) · [Archived source](https://doi.org/10.5281/zenodo.25490865)

pH Lens is now Labzo. The Android editions appear as Labzo and Labzo Research and retain their existing application IDs.

The Rf calculator aligns narrow strips to the paper edges, checks for bands close to the sample deposit and separates marker labels. Faint bands require manual placement. Both Android editions exclude legacy phone-state and external-storage permissions.

The calculator flags estimates based on figure annotations for review. When it recognizes a row of separate upright papers, it suggests a lane on one paper and leaves the reference marks for the user to confirm.

## pH Lens 1.0.1 (build 6) — academic software release

pH Lens supports smartphone-assisted CIELAB comparison of indicator papers with known standards, custom experimental calibration profiles, and image-based Rf estimation for paper chromatography and TLC. The classroom APK works offline. The separate research APK adds an optional Gemini dye-pad identity check for approved adult participants.

This patch synchronizes the app's displayed version and software citation, retains the light appearance introduced in development build 5, and adds verification of signed APKs and instructions for reconstructing and citing the source snapshot. The original application code was AI-generated and is distributed under Apache-2.0. Third-party components retain their own licenses.

The release retains the existing eight-anchor experimental reference profile, model and measurement algorithms. Quantitative pH accuracy has not been independently established. Rf estimates depend on photo geometry and marker placement. Researchers should record the edition, build and calibration actually used. This software release contains no separate study data, student observations or experimental validation results.

## 1.0.0 (build 5) — development snapshot

Commit `f169290` adopted the light theme on Android and iOS. The project CI passed on this commit.

## 1.0.0 (build 4) — public Android test release

The signed classroom and research APKs accompanied commit `33cc757`. The app provided offline license notices, a privacy policy and citation instructions. [GitHub release and downloads](https://github.com/rithvick18/Labzo/releases/tag/v1.0.0-build4)
