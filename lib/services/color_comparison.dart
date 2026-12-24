import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

import '../app_version.dart';
import '../models/calibration_data.dart';
import 'color_converter.dart';
import 'dye_segmenter.dart';
import 'gemini_validator_service.dart';
import 'image_geometry.dart';
import 'ph_analyzer.dart';
import 'robust_extractor.dart';
import 'strip_validator_service.dart';

/// The synthetic example uses the same PNG extraction as a real selection.
const exampleDye = Rect.fromLTWH(0, 0, 80, 80);
const examplePaper = Rect.fromLTWH(80, 0, 80, 80);

Uint8List examplePng() {
  final image = img.Image(width: 160, height: 80);
  img.fill(image, color: img.ColorRgb8(199, 199, 199));
  img.fillRect(
    image,
    x1: 0,
    y1: 0,
    x2: 79,
    y2: 79,
    color: img.ColorRgb8(175, 122, 131),
  );
  return img.encodePng(image);
}

typedef RegionInput = ({String? path, Rect dye, Rect paper, DyeMask? mask});

typedef RegionColors = ({
  List<int> dye,
  List<int> reference,
  String imageHash,
  int width,
  int height,
});

/// Only accepts app-prepared PNG snapshots. Hash the exact bytes decoded.
RegionColors readRegions(RegionInput input) {
  final bytes = input.path == null
      ? examplePng()
      : File(input.path!).readAsBytesSync();
  final image = img.decodePng(bytes);
  if (image == null) {
    throw const MeasurementQualityException('Choose the photo again.');
  }
  if (ImageGeometry.pixelBounds(
    image,
    input.dye,
  ).overlaps(ImageGeometry.pixelBounds(image, input.paper))) {
    throw const MeasurementQualityException(
      'Leave a gap between the dye and reference paper regions.',
    );
  }
  final dye = ImageGeometry.crop(image, input.dye);
  final reference = ImageGeometry.crop(image, input.paper);
  final mask = dyeMaskFor(image, input.dye, input.mask);
  if (input.mask != null && mask == null) {
    throw const MeasurementQualityException(
      'The pad outline is no longer valid. Select the dye again.',
    );
  }
  StripValidatorService.checkPatch(dye, mask: mask);
  StripValidatorService.checkReference(reference);
  return (
    dye: RobustColorExtractor.extract(dye, mask: mask),
    reference: RobustColorExtractor.extract(reference),
    imageHash: sha256.convert(bytes).toString(),
    width: image.width,
    height: image.height,
  );
}

typedef StandardDistance = ({CalibrationAnchor anchor, double distance});

class ColorComparison {
  ColorComparison(this.colors, this.calibration)
    : delta = ColorConverter.deltaLab(colors.dye, colors.reference) {
    final ranked =
        calibration.anchors.map((anchor) {
          final standard = ColorConverter.deltaLab(anchor.dyeRgb, anchor.bgRgb);
          var squared = 0.0;
          for (var i = 0; i < 3; i++) {
            final d = delta[i] - standard[i];
            squared += d * d;
          }
          return (anchor: anchor, distance: math.sqrt(squared));
        }).toList()..sort((a, b) {
          final order = a.distance.compareTo(b.distance);
          return order == 0 ? a.anchor.ph.compareTo(b.anchor.ph) : order;
        });
    comparisons = List.unmodifiable(ranked);
  }

  final RegionColors colors;
  final CalibrationData calibration;
  final List<double> delta;
  late final List<StandardDistance> comparisons;
  StandardDistance get closest => comparisons.first;
  bool get outside => closest.distance > calibration.maxColorDistance;
  bool get ambiguous => comparisons
      .skip(1)
      .any(
        (c) =>
            c.distance == closest.distance ||
            ((c.anchor.ph - closest.anchor.ph).abs() >= 1 &&
                c.distance <= closest.distance + 1),
      );

  Map<String, Object> record({
    required RegionInput input,
    required String source,
    required DateTime recordedAt,
    required String? modelHash,
  }) {
    final mask = input.mask;
    final demo = source == 'demo';
    List<double> bounds(Rect r) => [r.left, r.top, r.right, r.bottom];
    return {
      'schema': 2,
      'app_version': appVersion,
      'edition': GeminiValidatorService.researchBuild
          ? 'research'
          : 'classroom',
      'recorded_at_utc': recordedAt.toUtc().toIso8601String(),
      'algorithm': 'cielab-known-standard-comparison-v2',
      'quality_checks':
          'Dye and reference checks passed under provisional thresholds.',
      'outcome': 'cannot determine pH',
      'match': outside
          ? 'outside'
          : ambiguous
          ? 'ambiguous'
          : 'closest',
      'ranked_standards': [
        for (final c in comparisons)
          {'standard_ph': c.anchor.ph, 'distance': c.distance},
      ],
      'source': demo ? 'demo' : 'sample',
      'acquisition': input.path == null ? 'synthetic example' : source,
      'image_sha256': colors.imageHash,
      'image_width': colors.width,
      'image_height': colors.height,
      'dye_region': bounds(input.dye),
      'reference_region': bounds(input.paper),
      'dye_rgb': colors.dye,
      'reference_rgb': colors.reference,
      'delta_lab': delta,
      'calibration': calibration.toJson(),
      'calibration_sha256': calibration.hash,
      'method': input.path == null
          ? 'fixed example rectangles'
          : mask != null
          ? 'on-device segmentation'
          : 'confirmed manual rectangle',
      if (mask != null) ...{
        'model_sha256': modelHash!,
        'mask': {
          'region': bounds(mask.region),
          'width': mask.width,
          'height': mask.height,
          'bits_base64': base64Encode(mask.bits),
        },
      },
      'controls': demo ? 'demo' : 'user confirmed controls passed',
    };
  }
}
