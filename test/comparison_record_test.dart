import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ph_analyzer/app_version.dart';
import 'package:ph_analyzer/models/calibration_data.dart';
import 'package:ph_analyzer/screens/measurement_selector.dart';
import 'package:ph_analyzer/services/color_comparison.dart';
import 'package:ph_analyzer/services/dye_segmenter.dart';
import 'package:ph_analyzer/services/image_preparation.dart';
import 'package:ph_analyzer/services/ph_analyzer.dart';

void main() {
  const RegionInput example = (
    path: null,
    dye: exampleDye,
    paper: examplePaper,
    mask: null,
  );
  final calibration = CalibrationData.fromJsonString(
    File('assets/calibration.json').readAsStringSync(),
  );

  test('example uses actual pixel extraction and all eight standards', () {
    final colors = readRegions(example);
    expect(colors.dye, [175, 122, 131]);
    expect(colors.reference, [199, 199, 199]);
    expect(colors.imageHash, sha256.convert(examplePng()).toString());
    final result = ColorComparison(colors, calibration);
    expect(result.closest.anchor.ph, 2.9);
    expect(result.closest.distance, 0);
    expect(result.ambiguous, isFalse);
    expect(result.outside, isFalse);
    expect(result.comparisons.length, 8);
    expect(result.comparisons.map((c) => c.distance).toList(), isSorted<num>());
  });

  test(
    'gallery fixture matches the documented example, including delta Lab',
    () {
      final colors = readRegions((
        path: 'docs/examples/color-patches.png',
        dye: const Rect.fromLTWH(90, 100, 140, 180),
        paper: const Rect.fromLTWH(340, 100, 140, 180),
        mask: null,
      ));
      final result = ColorComparison(colors, calibration);
      expect(result.delta.map((v) => v.toStringAsFixed(1)), [
        '-23.5',
        '22.0',
        '3.4',
      ]);
      expect(result.comparisons[1].anchor.ph, 2.3);
      expect(result.comparisons[1].distance.toStringAsFixed(1), '16.3');
    },
  );

  test('a distant color stays outside even when two standards tie', () {
    CalibrationAnchor anchor(double ph) =>
        CalibrationAnchor(ph: ph, dyeRgb: [0, 0, 255], bgRgb: [199, 199, 199]);
    final result = ColorComparison(
      readRegions(example),
      CalibrationData(anchors: [anchor(1), anchor(8)]),
    );
    expect(result.outside, isTrue);
    expect(
      result.record(
        input: example,
        source: 'demo',
        recordedAt: DateTime.utc(2026),
        modelHash: null,
      )['match'],
      'outside',
    );
  });

  test('ties between adjacent standards do not imply a unique match', () {
    CalibrationAnchor anchor(double ph) => CalibrationAnchor(
      ph: ph,
      dyeRgb: [175, 122, 131],
      bgRgb: [199, 199, 199],
    );
    final result = ColorComparison(
      readRegions(example),
      CalibrationData(anchors: [anchor(2.9), anchor(3.0)]),
    );
    expect(result.ambiguous, isTrue);
    expect(result.closest.anchor.ph, 2.9);
    expect(
      result.record(
        input: example,
        source: 'demo',
        recordedAt: DateTime.utc(2026),
        modelHash: null,
      )['match'],
      'ambiguous',
    );
  });

  test('rejects overlapping pixels after rounding fractional coordinates', () {
    expect(
      () => readRegions((
        path: null,
        dye: const Rect.fromLTRB(0, 0, 79.2, 80),
        paper: const Rect.fromLTRB(79.8, 0, 160, 80),
        mask: null,
      )),
      throwsA(isA<MeasurementQualityException>()),
    );
  });

  test(
    'masked export is auditable without exporting the file path or notes',
    () {
      final dir = Directory.systemTemp.createTempSync('comparison_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final photo = File('${dir.path}/private.png')
        ..writeAsBytesSync(examplePng());
      final mask = DyeMask(
        roi: exampleDye,
        region: exampleDye,
        width: 2,
        height: 2,
        bits: Uint8List.fromList([1, 0, 1, 0]),
      );
      final input = (
        path: photo.path,
        dye: exampleDye,
        paper: examplePaper,
        mask: mask,
      );
      final result = ColorComparison(readRegions(input), calibration);
      final record = result.record(
        input: input,
        source: 'camera',
        recordedAt: DateTime.utc(2026),
        modelHash: 'test-model',
      );
      expect(record['source'], 'sample');
      expect(record['acquisition'], 'camera');
      expect(record['model_sha256'], 'test-model');
      expect(record['calibration_sha256'], calibration.hash);
      expect((record['mask'] as Map)['bits_base64'], base64Encode(mask.bits));
      expect(jsonEncode(record), isNot(contains(photo.path)));
      expect(record.containsKey('ph'), isFalse);
    },
  );

  test('normalized PNG drops identifying comments and keeps RGB', () {
    final dir = Directory.systemTemp.createTempSync('comparison_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final input = img.decodePng(examplePng())!
      ..textData = {'Author': 'private name'};
    final file = File('${dir.path}/original.png')
      ..writeAsBytesSync(img.encodePng(input));
    final output = img.decodePng(prepareImagePixels(file.path).bytes)!;
    expect(output.textData?['Author'], isNull);
    expect(output.getPixel(0, 0).r, 175);
    expect(
      img.decodePng(file.readAsBytesSync())!.textData?['Author'],
      'private name',
    );
  });

  testWidgets(
    'offline example exports a labeled record without camera, history or Gemini',
    (tester) async {
      String? text;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') text = call.arguments['text'];
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MeasurementSelector(
            recover: () async => null,
            buildPh: (_) => throw StateError('Unexpected setup'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try a color example'));
      await tester.pumpAndSettle();
      expect(find.text('Demo color comparison'), findsOneWidget);
      expect(find.text('Closest color match: pH 2.9 standard'), findsOneWidget);
      expect(find.text('Send photo to Gemini'), findsNothing);
      final copy = find.text('Copy comparison record');
      await tester.scrollUntilVisible(copy, 300);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Dye region (0, 0) to (80, 80) px'),
        findsOneWidget,
      );
      await tester.tap(copy);
      await tester.pumpAndSettle();
      final record = jsonDecode(text!);
      expect(record['app_version'], appVersion);
      expect(
        record['edition'],
        const bool.fromEnvironment('PH_GEMINI_RESEARCH')
            ? 'research'
            : 'classroom',
      );
      expect(record['controls'], 'demo');
      expect(record['source'], 'demo');
      expect(record['outcome'], 'cannot determine pH');
      expect(record['ranked_standards'][0], {
        'standard_ph': 2.9,
        'distance': 0.0,
      });
    },
  );
}
