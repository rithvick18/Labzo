import 'package:flutter/material.dart';

import '../app_version.dart';

import '../services/gemini_validator_service.dart';
import '../widgets/measurement_page.dart';

class AppNoticesScreen extends StatelessWidget {
  const AppNoticesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MeasurementPage(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('About & licenses', style: text.headlineMedium),
          const SizedBox(height: 24),
          Text(
            GeminiValidatorService.researchBuild
                ? 'Research build'
                : 'Offline classroom build',
            style: text.titleLarge,
          ),
          const Text('Version $appVersion'),
          const SizedBox(height: 8),
          const Text(
            'Color comparisons and Rf calculations run on this device, even '
            'without an internet connection.',
          ),
          const SizedBox(height: 8),
          const Text(
            GeminiValidatorService.researchBuild
                ? 'In this build, approved adult researchers can use their own '
                      'Gemini API key for an optional online dye-pad identity check.'
                : 'A separate Android research build offers an optional online '
                      'dye-pad identity check with Gemini for approved adult '
                      'researchers using their own API key.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Choosing “Send photo to Gemini” in the research build sends the '
            'full photo and selected dye crop to Google. Gemini checks whether '
            'the selection looks like a dye pad. The color comparison stays local.',
          ),
          const SizedBox(height: 24),
          Text('Measurement limits', style: text.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Use these results for teaching and experimentation. A color match '
            'shows which dye standard looks closest under the capture conditions. '
            'The method has not been independently validated for measuring sample pH.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Rf estimates depend on where you mark the origin, band and solvent '
            'front. An angled photo can distort their distances.',
          ),
          const SizedBox(height: 24),
          Text('Software licenses', style: text.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'The original Labzo source code for both the offline classroom '
            'build and the Gemini research build is licensed under the Apache '
            'License, Version 2.0.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Choose Labzo in the license list to read the app’s license. '
            'Third-party libraries and the MediaPipe MagicTouch model have '
            'their own entries. All licenses are available offline.',
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () =>
                showLicensePage(context: context, applicationName: 'Labzo'),
            child: const Text('View licenses'),
          ),
        ],
      ),
    );
  }
}
