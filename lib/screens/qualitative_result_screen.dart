import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/calibration_data.dart';
import '../services/color_comparison.dart';
import '../services/calibration_profile_service.dart';
import '../services/diagnostics.dart';
import '../services/dye_segmenter.dart';
import '../services/gemini_validator_service.dart';
import '../services/ph_analyzer.dart';

/// Classroom comparison of measured colors and known standards.
class QualitativeResultScreen extends StatefulWidget {
  final RegionInput input;
  final CalibrationData? calibration;
  final String calibrationName;
  final String source;

  const QualitativeResultScreen({
    super.key,
    required String imagePath,
    required Rect dyeRect,
    required Rect referenceRect,
    required DyeMask? dyeMask,
    required this.calibration,
    required this.calibrationName,
    required this.source,
  }) : input = (
         path: imagePath,
         dye: dyeRect,
         paper: referenceRect,
         mask: dyeMask,
       );

  const QualitativeResultScreen.example({super.key})
    : input = (path: null, dye: exampleDye, paper: examplePaper, mask: null),
      calibration = null,
      calibrationName = 'Bundled experimental',
      source = 'demo';

  @override
  State<QualitativeResultScreen> createState() => _ComparisonState();
}

class _ComparisonState extends State<QualitativeResultScreen> {
  late final _comparison = _compare();
  final _recordedAt = DateTime.now();
  bool _exporting = false;
  bool get isDemo => widget.source == 'demo';
  RegionInput get input => widget.input;

  Future<ColorComparison> _compare() async {
    final calibration =
        widget.calibration ?? await CalibrationProfileService.bundled();
    final colors = input.path == null
        ? readRegions(input)
        : await compute(readRegions, input);
    return ColorComparison(colors, calibration);
  }

  Future<void> _export(
    ColorComparison result, {
    BuildContext? shareButton,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      if (shareButton != null) {
        final box = shareButton.findRenderObject() as RenderBox;
        final path = input.path;
        if (path != null && !File(path).existsSync()) {
          _message(
            'The temporary photo is unavailable. Select the photo again.',
          );
          return;
        }
        await Share.shareXFiles(
          [
            path == null
                ? XFile.fromData(
                    examplePng(),
                    mimeType: 'image/png',
                    name: 'labzo-demo.png',
                  )
                : XFile(path),
          ],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          text: isDemo
              ? 'Labzo demo image for a practice comparison.'
              : 'Labzo normalized comparison photo.',
        );
      } else {
        String? modelHash;
        if (input.mask != null) {
          final model = await DyeSegmenter.loadModel();
          if (model == null) throw StateError('Missing model');
          modelHash = await compute(_hash, model);
        }
        final evidence = result.record(
          input: input,
          source: widget.source,
          recordedAt: _recordedAt,
          modelHash: modelHash,
        );
        if (!mounted) return;
        await Clipboard.setData(
          ClipboardData(
            text: const JsonEncoder.withIndent('  ').convert(evidence),
          ),
        );
        _message(
          'Comparison record copied. Keep the normalized PNG with this record.',
        );
      }
    } catch (error) {
      Diagnostics.record('comparison export', error);
      _message(
        shareButton == null
            ? 'Could not copy the record. Try again.'
            : 'Could not share the photo. Check storage and try again.',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  static String _bounds(Rect rect) =>
      '(${rect.left.floor()}, ${rect.top.floor()}) to (${rect.right.ceil()}, ${rect.bottom.ceil()}) px';

  static String _hash(Uint8List bytes) => sha256.convert(bytes).toString();

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(isDemo ? 'Demo color comparison' : 'Color comparison'),
    ),
    body: FutureBuilder(
      future: _comparison,
      builder: (context, snapshot) {
        if (!snapshot.hasData && !snapshot.hasError) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Text(
              error is MeasurementQualityException
                  ? error.toString()
                  : 'Could not read the selected regions. Select the photo again.',
            ),
          );
        }
        final result = snapshot.requireData;
        final comparisons = result.comparisons;
        final closest = result.closest;
        final outside = result.outside;
        final ambiguous = result.ambiguous;
        final heading = switch ((outside, ambiguous)) {
          (true, _) => 'No close color match',
          (_, true) => 'Multiple similar color matches',
          _ => 'Closest color match: pH ${closest.anchor.ph} standard',
        };
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (input.path == null) ...[
                const Text(
                  'Practice example',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Image.memory(
                  examplePng(),
                  height: 84,
                  semanticLabel:
                      'Synthetic dye on the left and reference on the right',
                ),
                const SizedBox(height: 8),
                const Text(
                  'The left and right patches use the exact dye and paper colors of the bundled pH 2.9 standard. A distance of zero checks the calculation. This example provides no evidence of measurement accuracy.',
                ),
                const SizedBox(height: 16),
              ],
              Text(heading, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                outside
                    ? 'This color does not closely match any known standard. Check the dye profile and retake the photo with the reference in frame.'
                    : 'Numerical pH estimates require independent validation. Compare these colors with the known standards and your meter reading.',
              ),
              if (ambiguous && !outside)
                const Text(
                  'Standards with different pH values have similar colors. This color cannot distinguish them reliably.',
                ),
              const SizedBox(height: 20),
              Text(
                'Measured color',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Dye RGB ${result.colors.dye.join(', ')} • Reference RGB ${result.colors.reference.join(', ')}',
              ),
              Text(
                'Dye minus reference: ΔL* ${result.delta[0].toStringAsFixed(1)}, Δa* ${result.delta[1].toStringAsFixed(1)}, Δb* ${result.delta[2].toStringAsFixed(1)}',
              ),
              if (GeminiValidatorService.researchBuild && !isDemo)
                _GeminiIdentityCheck(
                  imagePath: input.path!,
                  dyeRect: input.dye,
                  dyeMask: input.mask,
                ),
              const SizedBox(height: 16),
              Text(
                'Standards · ${widget.calibrationName}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Lower CIELAB distances indicate closer colors. The pH labels belong to the standards. Color alone cannot establish sample pH.',
              ),
              ...comparisons.map(
                (c) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color.fromARGB(
                      255,
                      c.anchor.dyeRgb[0],
                      c.anchor.dyeRgb[1],
                      c.anchor.dyeRgb[2],
                    ),
                  ),
                  title: Text('Known standard pH ${c.anchor.ph}'),
                  subtitle: Text(
                    'Color distance ${c.distance.toStringAsFixed(1)}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'New comparisons are not saved to History. Copy the record before leaving. Share only photos free of personal information.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _exporting ? null : () => _export(result),
                icon: const Icon(Icons.copy),
                label: const Text('Copy comparison record'),
              ),
              Builder(
                builder: (button) => OutlinedButton.icon(
                  onPressed: _exporting
                      ? null
                      : () => _export(result, shareButton: button),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share comparison photo'),
                ),
              ),
              Text(
                'Profile ${result.calibration.id}, version ${result.calibration.version}\nCalibration SHA-256 ${result.calibration.hash}\nSelection: ${input.path == null
                    ? 'fixed example rectangles'
                    : input.mask != null
                    ? 'on-device segmentation'
                    : 'confirmed manual rectangle'}\nDye region ${_bounds(input.dye)}\nReference region ${_bounds(input.paper)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _GeminiIdentityCheck extends StatefulWidget {
  const _GeminiIdentityCheck({
    required this.imagePath,
    required this.dyeRect,
    required this.dyeMask,
  });

  final String imagePath;
  final Rect dyeRect;
  final DyeMask? dyeMask;

  @override
  State<_GeminiIdentityCheck> createState() => _GeminiIdentityCheckState();
}

class _GeminiIdentityCheckState extends State<_GeminiIdentityCheck> {
  bool _busy = false;
  String? _outcome;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _outcome = null;
    });
    String outcome;
    try {
      final result = await GeminiValidatorService.validate(
        imagePath: widget.imagePath,
        dyeRect: widget.dyeRect,
        dyeMask: widget.dyeMask,
      );
      outcome = switch (result.status) {
        'valid' => 'Gemini identified the selection as a dye pad.',
        'invalid' => 'Gemini rejected the selection as a dye pad.',
        _ => 'Gemini could not identify the dye pad with confidence.',
      };
    } on PadValidationException catch (error) {
      outcome = error.toString();
    } catch (_) {
      outcome =
          'Could not check dye-pad identity. Check the connection and API key.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Optional identity check',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'Send the full photo and dye crop to Google for an adult research identity check. This does not change the color comparison.',
        ),
        OutlinedButton(
          onPressed: _busy ? null : _check,
          child: Text(
            _busy ? 'Checking dye-pad identity…' : 'Send photo to Gemini',
          ),
        ),
        if (_outcome case final text?)
          Semantics(liveRegion: true, child: Text(text)),
      ],
    ),
  );
}
