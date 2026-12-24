import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ph_analyzer/screens/qualitative_result_screen.dart';
import 'package:ph_analyzer/models/calibration_data.dart';

Future<void> settleComparison(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (
      var i = 0;
      i < 100 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('comparison keeps pH qualitative and gates the Gemini action', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('ph_comparison_');
    final image = img.Image(width: 80, height: 40);
    img.fill(image, color: img.ColorRgb8(199, 199, 199));
    img.fillRect(
      image,
      x1: 0,
      y1: 0,
      x2: 39,
      y2: 39,
      color: img.ColorRgb8(175, 122, 131),
    );
    final path = '${directory.path}/sample.png';
    File(path).writeAsBytesSync(img.encodePng(image));
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: QualitativeResultScreen(
            imagePath: path,
            dyeRect: const Rect.fromLTWH(0, 0, 40, 40),
            referenceRect: const Rect.fromLTWH(40, 0, 40, 40),
            dyeMask: null,
            calibration: CalibrationData.fromJsonString(
              File('assets/calibration.json').readAsStringSync(),
            ),
            calibrationName: 'Bundled experimental',
            source: 'gallery',
          ),
        ),
      );
      await settleComparison(tester);
      final heading = find.text('Closest color match: pH 2.9 standard');
      expect(heading, findsOneWidget);
      expect(find.text('Known standard pH 2.9'), findsOneWidget);
      expect(
        find.textContaining(
          'Numerical pH estimates require independent validation',
        ),
        findsOneWidget,
      );
      expect(find.text('Save to History'), findsNothing);
      final gemini = find.text('Send photo to Gemini');
      if (const bool.fromEnvironment('PH_GEMINI_RESEARCH')) {
        FlutterSecureStorage.setMockInitialValues({});
        await tester.tap(gemini);
        await tester.pumpAndSettle();
        expect(find.text('Set up your Gemini API key first.'), findsOneWidget);
        expect(heading, findsOneWidget);
      } else {
        expect(gemini, findsNothing);
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      directory.deleteSync(recursive: true);
    }
  });

  testWidgets('clipped reference blocks comparison', (tester) async {
    final directory = Directory.systemTemp.createTempSync('ph_reference_');
    final image = img.Image(width: 80, height: 40);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    img.fillRect(
      image,
      x1: 0,
      y1: 0,
      x2: 39,
      y2: 39,
      color: img.ColorRgb8(175, 122, 131),
    );
    final path = '${directory.path}/sample.png';
    File(path).writeAsBytesSync(img.encodePng(image));
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: QualitativeResultScreen(
            imagePath: path,
            dyeRect: const Rect.fromLTWH(0, 0, 40, 40),
            referenceRect: const Rect.fromLTWH(40, 0, 40, 40),
            dyeMask: null,
            calibration: CalibrationData.fromJsonString(
              File('assets/calibration.json').readAsStringSync(),
            ),
            calibrationName: 'Example',
            source: 'gallery',
          ),
        ),
      );
      await settleComparison(tester);
      expect(find.textContaining('Reference paper is clipped'), findsOneWidget);
      expect(find.text('Copy comparison record'), findsNothing);
      expect(find.text('Send photo to Gemini'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      directory.deleteSync(recursive: true);
    }
  });
}
