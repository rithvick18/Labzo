import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../services/dye_segmenter.dart';
import '../services/image_geometry.dart';
import '../services/image_preparation.dart';
import '../services/calibration_profile_service.dart';
import '../services/ph_analyzer.dart';
import '../services/color_comparison.dart';
import '../models/calibration_profile.dart';
import 'qualitative_result_screen.dart';

class ROISelector extends StatefulWidget {
  final String imagePath;
  final String source;
  final DateTime? capturedAt;
  final bool calibrationPoint;
  const ROISelector({
    super.key,
    required this.imagePath,
    this.source = 'gallery',
    this.capturedAt,
    this.calibrationPoint = false,
  });
  @override
  State<ROISelector> createState() => _ROISelectorState();
}

class _ROISelectorState extends State<ROISelector> {
  Uint8List? _bytes;
  Size _imageSize = Size.zero;
  String? _normalizedPath;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  final bool _useReference = true;
  bool _selectReference = false;
  Rect? _dye;
  Rect? _reference;
  Offset? _start;
  List<CalibrationProfile> _profiles = [];
  String _selectedId = CalibrationProfileService.bundledId;
  String? _profileError;
  bool _profilesLoading = true;
  DyeMask? _dyeMask;
  Rect? _segmentedFor;
  ui.Image? _maskImage;
  bool _segmenting = false;
  Timer? _segmentTimer;
  int _segmentToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
    if (!widget.calibrationPoint) _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    try {
      final profiles = await CalibrationProfileService.getAll();
      final selected = await CalibrationProfileService.activeId();
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _selectedId = selected;
          _profilesLoading = false;
          if (selected != CalibrationProfileService.bundledId &&
              !profiles.any((p) => p.id == selected)) {
            _profileError =
                'Selected calibration is missing. Choose a profile before analyzing.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _profileError = e.toString();
          _profilesLoading = false;
        });
      }
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final directory = await getTemporaryDirectory();
      final result = await compute(prepareImage, {
        'path': widget.imagePath,
        'tempDirPath': directory.path,
      });
      final path = result['path'] as String;
      if (!mounted) {
        await _remove(path);
        return;
      }
      setState(() {
        _normalizedPath = path;
        _bytes = result['bytes'] as Uint8List;
        _imageSize = Size(
          (result['width'] as int).toDouble(),
          (result['height'] as int).toDouble(),
        );
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              'Unable to prepare this image. Choose a readable photo under 25 MB and 24 megapixels.';
        });
      }
    }
  }

  Future<void> _remove(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      /* OS temp cleanup is the fallback. */
    }
  }

  @override
  void dispose() {
    final path = _normalizedPath;
    if (path != null) unawaited(_remove(path));
    _segmentTimer?.cancel();
    _maskImage?.dispose();
    super.dispose();
  }

  Rect? get _selected => _selectReference ? _reference : _dye;
  void _setSelected(Rect rect) => setState(() {
    if (_selectReference) {
      _reference = rect;
    } else {
      _dye = rect;
      _clearMask();
    }
  });

  void _clearMask() {
    _segmentToken++;
    _segmentTimer?.cancel();
    _dyeMask = null;
    _segmentedFor = null;
    _segmenting = false;
    _maskImage?.dispose();
    _maskImage = null;
  }

  void _scheduleSegmentation() {
    _segmentTimer?.cancel();
    _segmentTimer = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_segment()),
    );
  }

  /// Finds the pad inside the dye box so only paper pixels are measured. Null
  /// means the whole box is used, exactly as before segmentation existed.
  Future<DyeMask?> _segment() async {
    final rect = _dye, path = _normalizedPath;
    if (rect == null || path == null) return null;
    if (_segmentedFor == rect) return _dyeMask;
    final token = ++_segmentToken;
    setState(() => _segmenting = true);
    DyeMask? mask;
    ui.Image? overlay;
    try {
      final model = await DyeSegmenter.loadModel();
      if (model != null) {
        mask = await compute(segmentDyeRegion, <String, Object>{
          'path': path,
          'roi': rect,
          'model': model,
        });
      }
      if (mask != null) overlay = await _maskOverlay(mask);
    } catch (_) {
      mask = null;
    }
    if (!mounted || token != _segmentToken) {
      overlay?.dispose();
      return mask;
    }
    setState(() {
      _maskImage?.dispose();
      _maskImage = overlay;
      _dyeMask = mask;
      _segmentedFor = rect;
      _segmenting = false;
    });
    return mask;
  }

  static Future<ui.Image> _maskOverlay(DyeMask mask) {
    final pixels = Uint8List(mask.width * mask.height * 4);
    for (var i = 0; i < mask.bits.length; i++) {
      if (mask.bits[i] == 0) continue;
      pixels
        ..[i * 4] = 76
        ..[i * 4 + 1] = 175
        ..[i * 4 + 2] = 80
        ..[i * 4 + 3] = 120;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      mask.width,
      mask.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  /// Accessible alternatives to freehand drawing, in image coordinates.
  void _adjust(double dx, double dy, double sizeFactor) {
    final r =
        _selected ??
        Rect.fromLTWH(
          _imageSize.width * .4,
          _imageSize.height * (_selectReference ? .65 : .35),
          _imageSize.width * .2,
          _imageSize.height * .1,
        );
    final width = (r.width * sizeFactor).clamp(4.0, _imageSize.width);
    final height = (r.height * sizeFactor).clamp(4.0, _imageSize.height);
    final left = (r.center.dx - width / 2 + dx * _imageSize.width).clamp(
      0.0,
      _imageSize.width - width,
    );
    final top = (r.center.dy - height / 2 + dy * _imageSize.height).clamp(
      0.0,
      _imageSize.height - height,
    );
    _setSelected(Rect.fromLTWH(left, top, width, height));
    if (!_selectReference) _scheduleSegmentation();
  }

  Future<void> _submit() async {
    if (_busy || _dye == null || (_useReference && _reference == null)) return;
    if (_dye!.width < 4 ||
        _dye!.height < 4 ||
        (_useReference && (_reference!.width < 4 || _reference!.height < 4))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select regions at least 4 by 4 pixels.')),
      );
      return;
    }
    if (_useReference && _dye!.overlaps(_reference!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dye and reference paper regions must not overlap.'),
        ),
      );
      return;
    }
    if (_reference == null || !_useReference) return;
    if (!widget.calibrationPoint &&
        (_profileError != null || _profilesLoading)) {
      return;
    }
    final imagePath = _normalizedPath!;
    final dyeRect = _dye!;
    final referenceRect = _reference!;
    final selectedId = _selectedId;
    final selectedProfile = selectedId == CalibrationProfileService.bundledId
        ? null
        : _profiles.firstWhere((p) => p.id == selectedId);
    setState(() => _busy = true);
    _segmentTimer?.cancel();
    final dyeMask = await _segment();
    if (!mounted) return;
    if (dyeMask == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Confirm manual selection'),
          content: const Text(
            'The pad outline could not be found. Use the whole selected box only if it contains dye paper alone, without the background.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Adjust selection'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Use this dye-only box'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (confirmed != true) {
        setState(() => _busy = false);
        return;
      }
    }
    if (!widget.calibrationPoint && widget.source != 'demo') {
      final controlsPassed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Check your test results'),
          content: const Text(
            'Follow your instructor’s procedure to test the samples with known pH '
            'and the blank (a test without the unknown sample).\n\n'
            'Continue only if all checks gave the expected results.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('All checks passed'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (controlsPassed != true) {
        setState(() => _busy = false);
        return;
      }
    }
    if (widget.calibrationPoint) {
      try {
        final colors = await compute(readRegions, (
          path: imagePath,
          dye: dyeRect,
          paper: referenceRect,
          mask: dyeMask,
        ));
        if (mounted) Navigator.of(context).pop((colors.dye, colors.reference));
      } catch (e) {
        if (mounted) {
          setState(() => _busy = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e is MeasurementQualityException
                    ? e.message
                    : 'Could not read the regions. Select the photo again.',
              ),
            ),
          );
        }
      }
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QualitativeResultScreen(
          imagePath: imagePath,
          dyeRect: dyeRect,
          referenceRect: referenceRect,
          dyeMask: dyeMask,
          calibration: selectedProfile?.calibration,
          calibrationName: selectedProfile?.name ?? 'Bundled experimental',
          source: widget.source,
        ),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Preparing photo')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Photo unavailable')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                const SizedBox(height: 16),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.calibrationPoint
              ? 'Capture calibration color'
              : widget.source == 'demo'
              ? 'DEMO — Confirm regions'
              : 'Confirm photo regions',
        ),
        actions: [
          IconButton(
            tooltip: 'Reset selected regions',
            onPressed: _busy
                ? null
                : () => setState(() {
                    _dye = null;
                    _reference = null;
                    _clearMask();
                  }),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Text(
                      'Select the dye and clean reference paper in the same photo. Check that the outline covers only dye paper.',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Wrap(
                      spacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        ChoiceChip(
                          label: const Text('Dye pad'),
                          selected: !_selectReference,
                          onSelected: (_) =>
                              setState(() => _selectReference = false),
                        ),
                        if (_useReference)
                          ChoiceChip(
                            label: const Text('Reference paper'),
                            selected: _selectReference,
                            onSelected: (_) =>
                                setState(() => _selectReference = true),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: (viewport.maxHeight * .5).clamp(220.0, 600.0),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxHeight <= 0 ||
                            constraints.maxWidth <= 0) {
                          return const SizedBox.shrink();
                        }
                        final geometry = ImageGeometry(
                          _imageSize,
                          Size(constraints.maxWidth, constraints.maxHeight),
                        );
                        Offset point(Offset p) => geometry
                            .toImage(Rect.fromLTWH(p.dx, p.dy, 0, 0))
                            .topLeft;
                        return Semantics(
                          label:
                              'Photo selection canvas. Use the region adjustment buttons below as an alternative to dragging.',
                          child: GestureDetector(
                            onPanStart: (d) {
                              _start = point(d.localPosition);
                            },
                            onPanUpdate: (d) {
                              if (_start != null) {
                                _setSelected(
                                  Rect.fromPoints(
                                    _start!,
                                    point(d.localPosition),
                                  ),
                                );
                              }
                            },
                            onPanEnd: (_) {
                              _start = null;
                              if (!_selectReference) _scheduleSegmentation();
                            },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(
                                  _bytes!,
                                  fit: BoxFit.contain,
                                  semanticLabel: 'Captured photo',
                                ),
                                CustomPaint(
                                  painter: _SelectionPainter(
                                    geometry,
                                    _dye,
                                    _useReference ? _reference : null,
                                    _maskImage,
                                    _dyeMask?.region,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_dye != null && !_selectReference)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        _segmenting
                            ? 'Finding the pad edges…'
                            : _segmentedFor != _dye
                            ? ''
                            : _dyeMask != null
                            ? 'Pad outline found. Only the green area is measured.'
                            : 'Pad outline not found. Adjust the box or confirm a dye-only manual selection.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Place or reset active region at center',
                        onPressed: () {
                          setState(() {
                            if (_selectReference) {
                              _reference = null;
                            } else {
                              _dye = null;
                              _clearMask();
                            }
                          });
                          _adjust(0, 0, 1);
                        },
                        icon: const Icon(Icons.center_focus_strong),
                      ),
                      IconButton(
                        tooltip: 'Move region left',
                        onPressed: () => _adjust(-.02, 0, 1),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      IconButton(
                        tooltip: 'Move region right',
                        onPressed: () => _adjust(.02, 0, 1),
                        icon: const Icon(Icons.arrow_forward),
                      ),
                      IconButton(
                        tooltip: 'Move region up',
                        onPressed: () => _adjust(0, -.02, 1),
                        icon: const Icon(Icons.arrow_upward),
                      ),
                      IconButton(
                        tooltip: 'Move region down',
                        onPressed: () => _adjust(0, .02, 1),
                        icon: const Icon(Icons.arrow_downward),
                      ),
                      IconButton(
                        tooltip: 'Enlarge region',
                        onPressed: () => _adjust(0, 0, 1.2),
                        icon: const Icon(Icons.add),
                      ),
                      IconButton(
                        tooltip: 'Shrink region',
                        onPressed: () => _adjust(0, 0, .8),
                        icon: const Icon(Icons.remove),
                      ),
                    ],
                  ),
                  if (!widget.calibrationPoint && _profilesLoading)
                    const LinearProgressIndicator(),
                  if (!widget.calibrationPoint)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          if (_profileError != null)
                            Text(
                              _profileError!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          DropdownButtonFormField<String>(
                            key: ValueKey('analysis_calibration_$_selectedId'),
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Dye calibration for this analysis',
                            ),
                            initialValue:
                                _selectedId ==
                                        CalibrationProfileService.bundledId ||
                                    _profiles.any((p) => p.id == _selectedId)
                                ? _selectedId
                                : CalibrationProfileService.bundledId,
                            items: [
                              const DropdownMenuItem(
                                value: CalibrationProfileService.bundledId,
                                child: Text(
                                  'Bundled experimental',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ..._profiles.map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    p.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (id) async {
                              if (id == null) return;
                              setState(() => _busy = true);
                              try {
                                await CalibrationProfileService.select(id);
                                if (mounted) {
                                  setState(() {
                                    _selectedId = id;
                                    _profileError = null;
                                  });
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => _profileError =
                                        'Could not select this profile. Please retry.',
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed:
                            !_busy &&
                                (widget.calibrationPoint ||
                                    (!_profilesLoading &&
                                        _profileError == null)) &&
                                _dye != null &&
                                _reference != null
                            ? _submit
                            : null,
                        icon: const Icon(Icons.analytics_outlined),
                        label: Text(
                          widget.calibrationPoint
                              ? 'Use selected colors'
                              : 'Compare colors',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionPainter extends CustomPainter {
  final ImageGeometry geometry;
  final Rect? dye;
  final Rect? reference;
  final ui.Image? mask;
  final Rect? maskRegion;
  _SelectionPainter(
    this.geometry,
    this.dye,
    this.reference,
    this.mask,
    this.maskRegion,
  );
  @override
  void paint(Canvas canvas, Size size) {
    if (mask != null && maskRegion != null) {
      canvas.save();
      if (dye != null) canvas.clipRect(geometry.toScreen(dye!));
      canvas.drawImageRect(
        mask!,
        Rect.fromLTWH(0, 0, mask!.width.toDouble(), mask!.height.toDouble()),
        geometry.toScreen(maskRegion!),
        Paint()..filterQuality = FilterQuality.low,
      );
      canvas.restore();
    }
    for (final item in [
      (dye, Colors.redAccent),
      (reference, Colors.blueAccent),
    ]) {
      if (item.$1 == null) continue;
      final rect = geometry.toScreen(item.$1!);
      canvas.drawRect(
        rect,
        Paint()
          ..color = item.$2
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      final text = TextPainter(
        text: TextSpan(
          text: item.$1 == dye ? 'Dye' : 'Reference',
          style: TextStyle(
            color: Colors.white,
            backgroundColor: Colors.black87,
            fontSize: 12,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = rect.left.clamp(
        0.0,
        (size.width - text.width).clamp(0.0, size.width),
      );
      final y = rect.top >= text.height + 3
          ? rect.top - text.height - 3
          : (rect.bottom + 3).clamp(
              0.0,
              (size.height - text.height).clamp(0.0, size.height),
            );
      text.paint(canvas, Offset(x, y));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter old) =>
      old.dye != dye ||
      old.reference != reference ||
      old.mask != mask ||
      old.geometry.viewport != geometry.viewport;
}
