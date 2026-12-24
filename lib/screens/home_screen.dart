import 'package:flutter/material.dart';

import '../app_version.dart';
import 'package:flutter/services.dart';
import '../services/diagnostics.dart';
import '../services/gemini_validator_service.dart';
import 'package:image_picker/image_picker.dart';
import '../models/prediction_record.dart';
import '../services/history_service.dart';
import '../services/measurement_photo_picker.dart';
import '../widgets/measurement_record_tile.dart';
import '../widgets/measurement_page.dart';
import 'guide_screen.dart';
import 'gemini_settings_screen.dart';
import 'history_screen.dart';
import 'live_camera_screen.dart';
import 'roi_selector.dart';
import 'calibration_manager_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool openCaptureOnStart;
  final InterruptedPhoto? interruptedPhoto;
  const HomeScreen({
    super.key,
    this.openCaptureOnStart = false,
    this.interruptedPhoto,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PredictionRecord> _recentRecords = [];
  bool _isLoadingHistory = true;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    HistoryService.revision.addListener(_loadRecentRecords);
    Future.microtask(() => _loadRecentRecords());
    if (widget.interruptedPhoto != null || widget.openCaptureOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.interruptedPhoto case final photo?) {
          _showRecoveredImage(photo);
        } else {
          _openCamera();
        }
      });
    }
  }

  @override
  void dispose() {
    HistoryService.revision.removeListener(_loadRecentRecords);
    super.dispose();
  }

  void _showRecoveredImage(InterruptedPhoto photo) {
    if (photo.path case final path?) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ROISelector(imagePath: path, source: 'recovered'),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The interrupted photo selection could not be restored. Please choose the photo again.',
          ),
        ),
      );
    }
  }

  Future<void> _loadRecentRecords() async {
    if (!mounted) return;
    try {
      final records = await HistoryService.getAllRecords();
      if (mounted) {
        setState(() {
          _recentRecords = records;
          _historyError = null;
          _isLoadingHistory = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _historyError =
              'Unable to load local history. Check storage and retry.';
          _isLoadingHistory = false;
        });
      }
    }
  }

  Future<void> _pickImage(BuildContext context, ImageSource source) async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: source);
      if (image != null && context.mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ROISelector(
              imagePath: image.path,
              source: source == ImageSource.camera ? 'camera' : 'gallery',
              capturedAt: DateTime.now(),
            ),
          ),
        );
        if (mounted) _loadRecentRecords();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not open the photo. Check camera or gallery access and try again.',
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _openCamera() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LiveCameraScreen()));
    await _loadRecentRecords();
  }

  Future<void> _openHistory() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
    await _loadRecentRecords();
  }

  void _showSettingsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Settings', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                const ListTile(
                  leading: Icon(Icons.memory),
                  title: Text('Color analysis'),
                  subtitle: Text('Local CIELAB color comparisons'),
                ),
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text('Calibration Manager'),
                  subtitle: const Text('Create and select dye profiles'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CalibrationManagerScreen(),
                      ),
                    );
                  },
                ),
                if (GeminiValidatorService.researchBuild)
                  ListTile(
                    leading: const Icon(Icons.security),
                    title: const Text('Gemini API key'),
                    subtitle: const Text(
                      'Optional dye-pad identity checks for adult research',
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const GeminiSettingsScreen(),
                        ),
                      );
                    },
                  )
                else
                  const ListTile(
                    leading: Icon(Icons.security),
                    title: Text('Photos stay on this device'),
                    subtitle: Text(
                      'Color comparisons and on-device segmentation work offline.',
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('Copy local diagnostics'),
                  subtitle: const Text(
                    'Error types only; no photos, notes, or file paths.',
                  ),
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: Diagnostics.summary),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Diagnostics copied. Nothing was uploaded.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Labzo Version'),
                  subtitle: Text(appVersion),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatRelativeTime(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    return MeasurementPage(
      maxWidth: 1000,
      showBack: true,
      action: IconButton(
        tooltip: 'Settings',
        icon: const Icon(Icons.settings_outlined),
        onPressed: () => _showSettingsModal(context),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scan = _scanSection(context);
          final history = _historySection(context);
          if (constraints.maxWidth >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: scan),
                const SizedBox(width: 48),
                Expanded(flex: 2, child: history),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [scan, const SizedBox(height: 32), history],
          );
        },
      ),
    );
  }

  Widget _scanSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Scan Dye Paper', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          'Photograph the dye and clean reference paper together in even light.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (!GeminiValidatorService.researchBuild) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: 'Color analysis runs offline on this device.',
              child: Container(
                key: const Key('on_device_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 16,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Offline analysis on this device',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 3.1,
            child: RotatedBox(
              quarterTurns: 1,
              child: Image.asset(
                'assets/Reference.jpeg',
                fit: BoxFit.cover,
                alignment: const Alignment(-0.04, 0),
                semanticLabel:
                    'Example of dye samples placed on reference paper',
              ),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Reference photo',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const GuideScreen())),
              icon: const Icon(Icons.menu_book_outlined, size: 18),
              label: const Text('Guide'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _openCamera,
          icon: const Icon(Icons.filter_center_focus),
          label: const Text('Open live camera'),
        ),
        const SizedBox(height: 8),
        OverflowBar(
          alignment: MainAxisAlignment.center,
          spacing: 8,
          overflowAlignment: OverflowBarAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => _pickImage(context, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: const Text('Quick photo'),
            ),
            TextButton.icon(
              onPressed: () => _pickImage(context, ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined, size: 20),
              label: const Text('From gallery'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _historySection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Earlier measurements',
                style: theme.textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'View history',
              onPressed: _openHistory,
              icon: const Icon(Icons.arrow_forward),
            ),
          ],
        ),
        const Divider(height: 12),
        if (_historyError != null) ...[
          Text(
            _historyError!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _loadRecentRecords,
              child: const Text('Retry history'),
            ),
          ),
        ] else if (_isLoadingHistory)
          const LinearProgressIndicator(semanticsLabel: 'Loading history')
        else if (_recentRecords.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Copy each comparison record from the results screen before leaving. Only older saved measurements appear here.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final record in _recentRecords.take(3))
            MeasurementRecordTile(
              record: record,
              dateLabel: _formatRelativeTime(record.timestamp),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => RecordDetailScreen(record: record),
                ),
              ),
            ),
      ],
    );
  }
}
