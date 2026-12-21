import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ph_analyzer/screens/measurement_selector.dart';
import 'package:ph_analyzer/services/gemini_validator_service.dart';

void main() {
  testWidgets('build disclosure and licenses are reachable before setup', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MeasurementSelector(
          recover: () async => null,
          buildPh: (_) => throw StateError('Opened pH setup'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Measurements work offline.'), findsOneWidget);
    await tester.tap(find.text('About & licenses'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        GeminiValidatorService.researchBuild
            ? 'Research build'
            : 'Offline classroom build',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('full photo and selected dye crop'),
      findsOneWidget,
    );
    expect(find.text('Measurement limits'), findsOneWidget);
    expect(find.textContaining('Apache License, Version 2.0'), findsOneWidget);
    expect(
      find.textContaining('Choose Labzo in the license list'),
      findsOneWidget,
    );
    final licenses = find.text('View licenses');
    await tester.ensureVisible(licenses);
    await tester.pumpAndSettle();
    await tester.tap(licenses);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
