# Labzo 1.2.0 build 8 for classroom review

Labzo compares indicator colors with standards and estimates chromatographic retention factors (Rf) from image markers. Both activities work offline. The supplied examples check software behavior using synthetic pixels. They provide no experimental evidence about accuracy or classroom outcomes.

## Install and identify the app

1. On a computer, download the classroom APK and SHA256SUMS from the [build 8 release](https://github.com/rithvick18/Labzo/releases/tag/v1.2.0-build8). Get the PNG files from [examples](examples). If you received a review package, extract it and use its included checksum file. From that folder run `grep -F classroom.apk SHA256SUMS | shasum -a 256 -c -` on macOS or `grep -F classroom.apk SHA256SUMS | sha256sum -c -` on Linux. On Windows, compare `Get-FileHash .\Labzo-v1.2.0-build8-classroom.apk -Algorithm SHA256` with the entry in SHA256SUMS.
2. Transfer the classroom APK and the PNG files in **examples** to an Android 7.0 or later test device. Put the images in Pictures. Follow your institution’s installation rules. Open the APK with the file manager and select **Install** or **Update**. If you temporarily allowed installation from this source, restore that setting afterward. The package ID is `io.github.rithvick18.ph_analyzer`.
3. Turn on airplane mode. Open **Labzo → About & licenses**. Check for **Offline classroom build** and **Version 1.2.0+8**. The classroom APK has no internet permission. No account, API key, camera access or network connection is needed for these examples.

## Check the color comparison

Choose **Try a color example**. The two synthetic patches reproduce the bundled standard labeled pH 2.9. The left patch has RGB (175, 122, 131) and the right patch has RGB (199, 199, 199). Expect ΔL\* −23.5, Δa\* 22.0 and Δb\* 3.4 after rounding. The pH 2.9 standard should rank first at distance 0.0, followed by the pH 2.3 standard at 16.3. These labels describe the standards. The app does not assign a numerical pH to the sample.

Scroll to **Copy comparison record** and paste into a local text file. Check for `"source": "demo"`, `"controls": "demo"` and eight entries in `ranked_standards`. **Share comparison photo** opens the device share sheet. If retaining the image, save the unchanged PNG alongside the JSON. Messaging services may recompress images. The hash identifies the normalized PNG.

For an optional selection exercise, choose **Compare pH indicator colors**, use the default calibration on a fresh installation, then choose **From gallery → color-patches.png**. Draw a box inside the pink patch, select **Reference paper** and draw a separate box inside the gray area. Inspect the mask and labels. At the controls prompt, choose **Go back**. A synthetic image cannot establish that experimental controls passed.

## Check the Rf calculation

Select **Rf Calculator → Choose from gallery → rf-half.png**. Confirm the lower line is Start, the upper line is Front and Band 1 is centered on the magenta spot. Tap a marker label and then its location to adjust it. Choose **View results**. The ideal marker centers give 120 ÷ 240 = 0.50. Detection and placement can move a marker by a pixel. The screen rounds Rf to two decimals. **Copy Rf record** retains the coordinates and unrounded ratio. Moving the band toward the front should increase Rf.

The app projects the band displacement onto the lane. For start S, front F and band B, Rf = ((B − S) · (F − S)) / ((F − S) · (F − S)). A tilted plate, an inaccurate mark or using a band edge instead of its center can change the estimate. Check annotated figures against their legends.

## Interpret and reproduce the calculation

The app normalizes orientation and reduces images larger than six megapixels for analysis. Coordinates are in this image, with x increasing rightward and y downward from the top left. Crop bounds round outward to integer pixels. The upper bounds are exclusive. A segmentation mask restricts the dye rectangle to included pixels. Mask data are row-major bytes encoded as base64. The grid covers the recorded mask region and is sampled at pixel centers.

For each region, Labzo orders pixels by binned brightness (0.299R + 0.587G + 0.114B). It retains ranks from floor(0.05N) through floor(0.95N) exclusive, weighting partial boundary bins proportionally. It rounds channel means to integers, assumes sRGB and converts to CIELAB with a D65 white point. It subtracts reference L\*, a\* and b\* from the dye values. Each distance is the Euclidean distance between that difference vector and the corresponding vector for a standard. The app flags distances above the profile limit and exact ties or near matches within one distance unit separated by at least one pH unit. These thresholds are experimental.

For a real activity use an instructor-approved profile, independently characterized standards and a blank. Follow the approved protocol and confirm controls only when tested. Record the device, dye batch, lighting, timing and independent measurements separately. Avoid identifiable photos. Copy results before leaving the screen. New comparisons and Rf records are not saved to History.

## Identify the reviewed software

Report Labzo 1.2.0 (build 8), offline classroom edition, the APK checksum and the calibration ID, version and hash where applicable. The Zenodo source archive for build 8 has DOI [10.5281/zenodo.25586759](https://doi.org/10.5281/zenodo.25586759). The concept DOI [10.5281/zenodo.25131138](https://doi.org/10.5281/zenodo.25131138) covers the project. Build 7 has a separate archival DOI. Use the actual study version from the study records. The source archive contains the implementation, tests, dependency locks, license, privacy policy and build instructions in docs/release.md.
