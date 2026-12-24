# Labzo privacy policy

This policy describes the Android classroom and research editions of Labzo.

## Classroom measurements

When you take or select a photo, the app uses its pixels on your device to compare indicator colors or measure distances on a chromatogram. The classroom APK has no internet permission. Both editions perform these measurements locally and can be used without a Gemini API key. The app has no analytics service. Its local diagnostic log holds up to 30 events with a time, processing stage and error type.

## Optional Gemini checks in the research edition

The research edition offers a dye-pad identity check for approved adult participants. You control two separate requests to Google’s Gemini API:

| When you choose | What leaves your device | Purpose |
| --- | --- | --- |
| **Test connection and save** | Your API key and a short text prompt asking for an “OK” reply | Verify access before storing the key in device secure storage. This request contains no photo. |
| **Send photo to Gemini** | Your API key, a JPEG of the full photo (resized if needed), a JPEG of the selected dye crop, the crop coordinates and instructions for checking the pad | Google returns an identity assessment. On a connection or temporary service failure the app may send the same request to a fallback Gemini model. |

The photo goes directly to Google. Selecting a small dye region still sends the surrounding scene. Before sending, check the entire frame for faces, names, student identifiers, private notes or confidential material. You can skip the check and keep using the local comparison.

Google’s processing and retention depend on the account, service tier and region. Under its unpaid-service terms, Google may use submissions and responses to improve its products, and human reviewers may examine them. Review the terms for the project that owns your key before sending a photo. [Gemini API Additional Terms](https://ai.google.dev/gemini-api/terms) and [Google Privacy Policy](https://policies.google.com/privacy).

## Storage, sharing and deletion

- The Android app requests that system backup be disabled. Device transfer behavior may depend on the OS and manufacturer. Normalization drops PNG text comments and embedded color profiles. The full scene may still identify people or locations.
- The app uses a temporary normalized photo for analysis. New classroom comparisons are not added to History. Older saved measurements and their app-managed images can be deleted in **History**. Custom calibration profiles can be removed in **Calibration Manager**.
- **Copy comparison record** and **Copy Rf record** put results, app version, edition, image hash and coordinates on the system clipboard. The color record includes calibration values and any segmentation mask. Other apps and devices may have access to clipboard content. **Share comparison photo** opens the device share sheet with the normalized photo. The destination you choose controls its copy. Delete original gallery photos and exported copies where you saved them.
- **Delete saved API key** in Gemini settings removes the key from this device. The key owner can revoke it through Google. Deleting the key or clearing the app’s storage does not withdraw earlier requests from Google.
- For general questions about the app’s data handling, contact the [project maintainer through the repository](https://github.com/rithvick18/Labzo/issues). Keep photos, API keys and participant details out of public issues. For questions about participation or study records, contact the researcher who provided the app.
