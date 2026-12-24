import 'package:flutter/material.dart';

import '../services/gemini_validator_service.dart';
import '../services/measurement_photo_picker.dart';
import '../widgets/measurement_page.dart';
import 'app_notices_screen.dart';
import 'rf_capture_screen.dart';
import 'qualitative_result_screen.dart';

class MeasurementSelector extends StatefulWidget {
  const MeasurementSelector({
    super.key,
    required this.buildPh,
    this.recover = MeasurementPhotoPicker.recover,
  });

  final Widget Function(InterruptedPhoto?) buildPh;
  final Future<InterruptedPhoto?> Function() recover;

  @override
  State<MeasurementSelector> createState() => _MeasurementSelectorState();
}

class _MeasurementSelectorState extends State<MeasurementSelector> {
  bool _recovering = true;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _recover();
    });
  }

  Future<void> _recover() async {
    final photo = await widget.recover();
    if (!mounted) return;
    setState(() => _recovering = false);
    if (photo != null) await _open(isRf: photo.isRf, photo: photo);
  }

  Future<void> _open({required bool isRf, InterruptedPhoto? photo}) async {
    if (_opening) return;
    setState(() => _opening = true);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => isRf
            ? RfCaptureScreen(interruptedPhoto: photo)
            : widget.buildPh(photo),
      ),
    );
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = !_recovering && !_opening;
    return MeasurementPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choose a measurement', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: enabled ? () => _open(isRf: false) : null,
            icon: const Icon(Icons.colorize_outlined),
            label: const Text('Compare pH indicator colors'),
          ),
          const SizedBox(height: 8),
          const Text('Compare indicator paper with known dye standards.'),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: enabled ? () => _open(isRf: true) : null,
            icon: const Icon(Icons.straighten),
            label: const Text('Rf Calculator'),
          ),
          const SizedBox(height: 8),
          const Text('Measure bands on a TLC plate or paper chromatogram.'),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: enabled
                ? () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const QualitativeResultScreen.example(),
                    ),
                  )
                : null,
            icon: const Icon(Icons.science_outlined),
            label: const Text('Try a color example'),
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          const Text(
            GeminiValidatorService.researchBuild
                ? 'Measurements work offline. This research build also offers '
                      'optional online dye-pad checks with Gemini.'
                : 'Measurements work offline. Optional Gemini dye-pad checks '
                      'are available in a separate Android research build.',
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: enabled
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AppNoticesScreen(),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.info_outline),
              label: const Text('About & licenses'),
            ),
          ),
          if (_recovering) ...[
            const SizedBox(height: 24),
            const LinearProgressIndicator(
              semanticsLabel: 'Checking for an interrupted photo',
            ),
          ],
        ],
      ),
    );
  }
}
