import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'models/prediction_record.dart';
import 'screens/home_screen.dart';
import 'screens/first_run_screen.dart';
import 'screens/measurement_selector.dart';
import 'services/measurement_photo_picker.dart';
import 'widgets/loading_screen.dart';
import 'services/history_service.dart';
import 'services/ph_analyzer.dart';
import 'services/diagnostics.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Flutter collects the app and model entries from the root NOTICES file.
  LicenseRegistry.addLicense(() async* {
    if (Platform.isAndroid || Platform.isIOS) {
      yield LicenseEntryWithLineBreaks([
        Platform.isAndroid ? 'LiteRT (TensorFlow Lite)' : 'TensorFlow Lite',
      ], await rootBundle.loadString('assets/licenses/tensorflow-lite.txt'));
    }
  });

  // Enhanced error handling
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    Diagnostics.record('framework', details.exception);
  };

  // Platform-specific error handling
  PlatformDispatcher.instance.onError = (error, stack) {
    Diagnostics.record('platform', error);
    return true;
  };

  await Diagnostics.initialize();
  runApp(const MeasurementApp());
}

class MeasurementApp extends StatelessWidget {
  const MeasurementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Labzo',
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      themeMode: ThemeMode.light,
      home: MeasurementSelector(
        buildPh: (photo) => AppInitializer(interruptedPhoto: photo),
      ),
    );
  }

  static ThemeData _theme() {
    final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF376B5D));
    final theme = ThemeData(useMaterial3: true, colorScheme: colors);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return theme.copyWith(
      scaffoldBackgroundColor: const Color(0xFFFAFAF7),
      appBarTheme: const AppBarTheme(centerTitle: true, elevation: 0),
      textTheme: theme.textTheme.copyWith(
        headlineMedium: theme.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.9,
          height: 1.15,
        ),
        titleLarge: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: shape,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
      ),
    );
  }
}

class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key, this.interruptedPhoto});

  final InterruptedPhoto? interruptedPhoto;

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  static Future<void>? _startup;

  bool _initialized = false;
  bool _setupComplete = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      await (_startup ??= _preparePhStorage());
      final setupBox = Hive.box<bool>(FirstRunScreen.boxName);
      _setupComplete = setupBox.get(
        FirstRunScreen.completeKey,
        defaultValue: false,
      )!;

      if (mounted) {
        setState(() {
          _initialized = true;
        });
      }
    } catch (e) {
      _startup = null;
      Diagnostics.record('initialization', e);

      if (mounted) {
        setState(() {
          _errorMessage =
              'Unable to open local history or calibration. Check available storage and retry. Existing history has not been cleared.';
        });
      }
    }
  }

  static Future<void> _preparePhStorage() async {
    debugPrint('Starting pH initialization on $defaultTargetPlatform');
    await Hive.initFlutter();
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(PredictionRecordAdapter());
    }
    await HistoryService.getBox();
    await PHAnalyzer().trainFromAssets();
    await Hive.openBox<bool>(FirstRunScreen.boxName);
    try {
      await HistoryService.cleanupOrphans();
      final tempDir = await getTemporaryDirectory();
      final analysisDir = Directory('${tempDir.path}/ph_analysis');
      if (await analysisDir.exists()) {
        await for (final entry in analysisDir.list(followLinks: false)) {
          if (entry is File &&
              DateTime.now().difference(await entry.lastModified()).inHours >=
                  24) {
            await entry.delete();
          }
        }
      }
    } on FileSystemException {
      debugPrint('Temporary file cleanup deferred.');
    }
  }

  Future<void> _retryInitialization() async {
    setState(() {
      _initialized = false;
      _errorMessage = null;
    });
    await _initializeApp();
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage case final message?) {
      return ErrorScreen(errorMessage: message, onRetry: _retryInitialization);
    }
    if (!_initialized) return const LoadingScreen();
    return _setupComplete
        ? HomeScreen(interruptedPhoto: widget.interruptedPhoto)
        : FirstRunScreen(interruptedPhoto: widget.interruptedPhoto);
  }
}
