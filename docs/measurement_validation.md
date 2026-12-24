# Measurement validation before accuracy claims

The bundled calibration and quality thresholds are experimental. Passing software tests establishes implementation behavior, not measurement accuracy.

Define the intended strip brand and lot, valid pH interval, sample types, reaction timing, required reference paper, illumination, and supported phones. Follow the strip manufacturer's instructions for sample handling and reading time. Do not infer reference pH from a household substance label.

Collect paired strip photographs and independent reference measurements. Preserve raw images, normalized snapshots, selected ROIs, calibration/algorithm versions, device/camera identity, strip lot, lighting, reading time, and reference measurement provenance. Include repeats, blank/non-strip negatives, glare, shadows, motion blur, and samples outside the intended pH range.

Keep calibration/training images separate from validation images. Separate phone/lot/session groups to avoid evaluating near-duplicate captures from the same sample on both sides. Test the complete acquisition-to-report workflow.

Before evaluating, specify acceptable error, bias, repeatability, and rejection rates for the intended use. Report sample counts, mean absolute error, signed bias, high-percentile absolute error, repeatability, accepted/rejected counts, and subgroup results. A single overall average can hide device- or range-specific failures.

Tune color-distance and image-quality rejection thresholds only on development data, then evaluate untouched holdout data. Calibrate any uncertainty interval empirically. Never turn a raw color-distance score into a percentage confidence without evidence.

Release gate: the owner approves a written validation report and operating envelope. Until then, retain the unvalidated estimate labeling and avoid accuracy or suitability claims. No reference dataset or independently measured results were supplied with this repository.

## User-created dye profiles

User-created calibration profiles record known pH anchors and observed dye/reference colors for one dye or strip product. The classroom workflow ranks those anchors and flags distant or ambiguous matches. Only the legacy numerical analyzer interpolates between anchors. The profile's name, product, lot, pH range, ID, version, and hash support provenance; they are not evidence of measurement accuracy. Independent testing against reference measurements across phones, lighting, lots, and the full claimed range is still required before an accuracy claim.

## Rigor tracker

All entries are open. The project owner should assign named people and replace each pending evidence link with the archived protocol or report. ±0.5 pH is a proposed target and must not be described as achieved without a prespecified acceptance criterion and independent results.

| Gap | Owner | Status | Closure criterion | Evidence |
| --- | --- | --- | --- | --- |
| Dye and capture protocol | Research lead, to assign | Open | Document dye preparation and batch, substrate, samples, timing, reference, lighting, supported devices and permitted ranges | Pending protocol |
| Reference and capture quality | Analytical lead, to assign | Open | Validate acceptance and rejection under realistic lighting, focus, reference and glare conditions | Pending capture study |
| Calibration coverage | Analytical lead, to assign | Open | Collect independent standards over useful range, especially curve turns and 2.9–7.0 gap; compare spline and piecewise-linear fits on development data and freeze method before holdout | Pending calibration dataset |
| ±0.5 performance | Analytical lead, to assign | Open | Prespecify target fraction and confidence criterion; evaluate blinded grouped holdout against certified buffers or calibrated meter and report bias, repeatability, errors and intervals | Pending validation report |
| False accepts and rejection | Analytical lead, to assign | Open | Report valid-sample acceptance and invalid-sample false acceptance with denominators for blanks, wrong materials, glare and out-of-range inputs | Pending validation report |
| Segmentation and manual selection | Software and analytical leads, to assign | Open | Evaluate actual bundled model and manual selection against reviewed regions on held-out photos and quantify effect on color and pH | Pending mask study |
| Signed devices and accessibility | Release lead, to assign | Open | Test exact signed candidate on each claimed platform for offline startup, permissions, lifecycle, storage, export, large text, TalkBack and VoiceOver | Pending device report |
| Classroom evidence | Education lead, to assign | Open | Complete ethics review as applicable, repeated pilots and assessment of learning goals for each audience | Pending classroom report |

## Study design

Pre-register the operating envelope, the ±0.5 acceptance fraction and confidence criterion, maximum tolerated rejection and false-acceptance rates, and the treatment of boundary and ambiguous colors before testing. Use independent dye batches, physical samples, devices, operators and days. Split at the physical-sample, batch, device and session level as appropriate so related photographs do not leak between development and holdout. Record raw and normalized images, reference measurements and meter calibration, image and model hashes, ROI/mask, profile, read time, environmental conditions, controls, results and rejections. Report subgroup counts, bias, absolute error, repeatability, acceptance and false acceptance with uncertainty. Revisit the operating range or claims if the frozen system fails. See the [Eurachem method-validation guide](https://www.eurachem.org/index.php/publications/guides/mv).
