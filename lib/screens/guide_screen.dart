import 'package:flutter/material.dart';
import 'live_camera_screen.dart';
import 'qualitative_result_screen.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const steps = [
      (
        'Prepare the dye paper',
        'Follow the instructions for your dye paper, including the reading time in your instructor’s validated protocol.',
      ),
      (
        'Photograph one patch',
        'Keep the dye and clean reference paper in the same photo. Use even light and hold the camera steady. Avoid glare, colored lighting and deep shadows.',
      ),
      (
        'Select the regions',
        'Select the dye patch and the reference paper in the photo. Keep other patches outside the dye selection.',
      ),
      (
        'Compare known standards',
        'The app compares CIELAB color differences with the selected known standards. Numerical pH requires independent validation.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Capture guide')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                for (final (index, step) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 36,
                          child: Text(
                            '${index + 1}.',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(step.$1, style: theme.textTheme.titleLarge),
                              const SizedBox(height: 6),
                              Text(step.$2, style: theme.textTheme.bodyLarge),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 24),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const QualitativeResultScreen.example(),
                    ),
                  ),
                  child: const Text('Explore a known-color example'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LiveCameraScreen()),
                  ),
                  icon: const Icon(Icons.filter_center_focus),
                  label: const Text('Open live camera'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
