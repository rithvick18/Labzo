import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../services/gemini_validator_service.dart';
import '../services/image_geometry.dart';
import '../services/rf_calculator.dart';
import '../services/rf_detector.dart';

Offset? _toOffset(RfPoint? point) =>
    point == null ? null : Offset(point.x, point.y);

class _Lane {
  _Lane({this.annotation});
  final RfAnnotation? annotation;

  factory _Lane.initial(
    Size size,
    List<DetectedRfLane> detected,
    RfStarterAxis? starterAxis,
    RfAnnotation? annotation,
  ) {
    final middle = size.width / 2;
    DetectedRfLane? best;
    var bestLandmarks = -1;
    var bestDistance = double.infinity;
    for (final candidate in detected) {
      final landmarks =
          (candidate.origin == null ? 0 : 1) +
          (candidate.front == null ? 0 : 1) +
          (candidate.bands.isEmpty ? 0 : 1);
      final x =
          (candidate.bands.firstOrNull ?? candidate.origin ?? candidate.front)
              ?.x ??
          middle;
      final distance = (x - middle).abs();
      if (landmarks > bestLandmarks ||
          (landmarks == bestLandmarks && distance < bestDistance)) {
        best = candidate;
        bestLandmarks = landmarks;
        bestDistance = distance;
      }
    }

    final lane = _Lane(annotation: annotation)
      ..origin = _toOffset(best?.origin)
      ..front = _toOffset(best?.front)
      ..bands.addAll([
        for (final point in best?.bands ?? const <RfPoint>[])
          Offset(point.x, point.y),
      ]);
    final x =
        (lane.origin ?? lane.front ?? lane.bands.firstOrNull)?.dx ?? middle;
    if (lane.origin == null) {
      final lowest = lane.bands.fold<double>(lane.front?.dy ?? 0, (y, band) {
        return math.max(y, band.dy);
      });
      lane.origin =
          _toOffset(starterAxis?.origin) ??
          Offset(
            x,
            math.max(size.height * .85, lowest + (size.height - lowest) * .15),
          );
      lane.starterMarks.add(_Mark.origin);
    }
    if (lane.front == null) {
      final highest = lane.bands.fold(lane.origin!.dy, (y, band) {
        return math.min(y, band.dy);
      });
      lane.front =
          _toOffset(starterAxis?.front) ??
          Offset(x, math.min(size.height * .15, highest * .85));
      lane.starterMarks.add(_Mark.front);
    }
    if (lane.bands.isEmpty) {
      lane.bands.add(Offset.lerp(lane.origin, lane.front, .5)!);
      lane.starterMarks.add(_Mark.band);
    }
    return lane;
  }

  Offset? origin;
  Offset? front;
  final bands = <Offset>[];
  // A starter band, when present, is always the first band in the lane.
  final starterMarks = <_Mark>{};

  double? rf(Offset band) {
    final start = origin;
    final end = front;
    if (start == null || end == null || starterMarks.isNotEmpty) return null;
    return calculateRf(
      origin: (x: start.dx, y: start.dy),
      front: (x: end.dx, y: end.dy),
      band: (x: band.dx, y: band.dy),
    );
  }

  String? get error {
    if (origin == null || front == null || starterMarks.isNotEmpty) return null;
    if (origin == front) {
      return 'Mark the origin and solvent front at different points.';
    }
    final invalid = bands.indexWhere((band) => rf(band) == null);
    return invalid < 0
        ? null
        : 'Band ${invalid + 1} lies outside the origin-to-front interval.';
  }

  bool get complete =>
      starterMarks.isEmpty &&
      origin != null &&
      front != null &&
      bands.isNotEmpty &&
      error == null;
}

enum _Mark { origin, front, band }

class RfMeasurementScreen extends StatefulWidget {
  const RfMeasurementScreen({
    super.key,
    required this.bytes,
    required this.imageSize,
    this.detectedLanes = const [],
    this.starterAxis,
    this.annotation,
  });

  final Uint8List bytes;
  final Size imageSize;
  final List<DetectedRfLane> detectedLanes;
  final RfStarterAxis? starterAxis;
  final RfAnnotation? annotation;

  @override
  State<RfMeasurementScreen> createState() => _RfMeasurementScreenState();
}

class _RfMeasurementScreenState extends State<RfMeasurementScreen> {
  late final _lanes = [
    _Lane.initial(
      widget.imageSize,
      widget.detectedLanes,
      widget.starterAxis,
      widget.annotation,
    ),
  ];
  int _active = 0;
  _Mark? _mark;
  int? _editingBand;

  _Lane get _lane => _lanes[_active];

  void _selectLane(int index) {
    _active = index;
    _editingBand = null;
    _mark = null;
  }

  void _place(Offset tap, ImageGeometry geometry) {
    final bounds = geometry.toScreen(Offset.zero & widget.imageSize);
    if (!bounds.contains(tap)) return;
    final pixel = (tap - geometry.offset) / geometry.scale;
    setState(() {
      switch (_mark) {
        case _Mark.origin:
          _editingBand = null;
          _lane.origin = pixel;
          _lane.starterMarks.remove(_Mark.origin);
          _mark = _lane.front == null
              ? _Mark.front
              : _lane.bands.isEmpty
              ? _Mark.band
              : null;
        case _Mark.front:
          _editingBand = null;
          _lane.front = pixel;
          _lane.starterMarks.remove(_Mark.front);
          _mark = _lane.origin == null
              ? _Mark.origin
              : _lane.bands.isEmpty
              ? _Mark.band
              : null;
        case _Mark.band:
          if (_editingBand case final index?) {
            _lane.bands[index] = pixel;
            if (index == 0) _lane.starterMarks.remove(_Mark.band);
            _editingBand = null;
            _mark = null;
          } else {
            _lane.bands.add(pixel);
          }
        case null:
          break;
      }
    });
  }

  void _showResults() {
    final results = _RfResults(
      lanes: List.unmodifiable(_lanes),
      bytes: widget.bytes,
      imageSize: widget.imageSize,
      recordedAt: DateTime.now().toUtc(),
    );
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => results));
  }

  Widget _photo() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.labelSmall!.copyWith(
      color: Colors.white,
    );
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final geometry = ImageGeometry(widget.imageSize, constraints.biggest);
          return InteractiveViewer(
            maxScale: 6,
            child: GestureDetector(
              key: const Key('rf_photo'),
              behavior: HitTestBehavior.opaque,
              onTapUp: _mark == null
                  ? null
                  : (details) => _place(details.localPosition, geometry),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    widget.bytes,
                    fit: BoxFit.contain,
                    semanticLabel: 'Chromatogram photo',
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _LaneMarks(
                        geometry: geometry,
                        labelStyle: labelStyle,
                        origin: _lane.origin,
                        front: _lane.front,
                        bands: [
                          if (_mark == null)
                            for (final lane in _lanes)
                              if (lane != _lane) ..._bandMarks(lane),
                          ..._bandMarks(_lane, active: true),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<_BandMark> _bandMarks(_Lane lane, {bool active = false}) => [
    for (final (index, point) in lane.bands.indexed)
      (
        point: point,
        label: switch (lane.rf(point)) {
          final rf? => 'Band ${index + 1} · ${rf.toStringAsFixed(2)}',
          null => 'Band ${index + 1}',
        },
        active: active,
      ),
  ];

  String get _reviewInstruction {
    if (_lane.starterMarks.isNotEmpty) {
      return 'Tap a starter label, then tap where its dot belongs on the photo.';
    }
    if (_lane.annotation != null) {
      return switch (_lane.annotation!) {
        RfAnnotation.boundaries =>
          'Check the dashed upper edges used for the bands and the marked solvent front.',
        RfAnnotation.ticks =>
          'Check the figure ticks used for the start, solute front and solvent front.',
      };
    }
    return switch (_lane) {
      _Lane(origin: null) => 'Tap Start line to mark where the sample began.',
      _Lane(front: null) =>
        'Tap Solvent front to mark how far the liquid went.',
      _Lane(bands: []) => 'Tap Add bands to mark a spot.',
      _ => 'Check the dots. To move one, tap its label, then tap the photo.',
    };
  }

  String _label(String label, _Mark mark) =>
      _lane.starterMarks.contains(mark) ? '$label · starter' : label;

  Widget _controls({required bool compact}) {
    final colors = Theme.of(context).colorScheme;
    final horizontalPadding = compact ? 12.0 : 16.0;
    final instruction = switch (_mark) {
      _Mark.origin => 'Tap where the sample was first placed.',
      _Mark.front => 'Tap the line that shows how far the liquid went.',
      _Mark.band =>
        _editingBand == null
            ? 'Tap the middle of each spot you want to add.'
            : 'Tap the middle of spot ${_editingBand! + 1}.',
      null => _reviewInstruction,
    };
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(horizontalPadding, 4, horizontalPadding, 8),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_lanes.length == 1)
              Text('Lane 1', style: Theme.of(context).textTheme.titleSmall)
            else
              DropdownButton<int>(
                value: _active,
                onChanged: (index) => setState(() => _selectLane(index!)),
                items: [
                  for (var i = 0; i < _lanes.length; i++)
                    DropdownMenuItem(value: i, child: Text('Lane ${i + 1}')),
                ],
              ),
            if (_lanes.length > 1)
              TextButton(
                onPressed: () => setState(() {
                  _lanes.removeAt(_active);
                  _selectLane(_active == 0 ? 0 : _active - 1);
                }),
                child: const Text('Discard lane'),
              ),
            TextButton.icon(
              onPressed: _lanes.every((lane) => lane.complete)
                  ? () => setState(() {
                      _lanes.add(_Lane());
                      _selectLane(_lanes.length - 1);
                      _mark = _Mark.origin;
                    })
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Add lane'),
            ),
          ],
        ),
        Semantics(liveRegion: true, child: Text(instruction)),
        if (_lane.error case final error?)
          Semantics(
            liveRegion: true,
            child: Text(error, style: TextStyle(color: colors.error)),
          ),
        const SizedBox(height: 4),
        Wrap(
          spacing: compact ? 6 : 8,
          runSpacing: compact ? 0 : 4,
          children: [
            ChoiceChip(
              label: Text(_label('Start line', _Mark.origin)),
              selected: _mark == _Mark.origin,
              onSelected: (selected) => setState(() {
                _mark = selected ? _Mark.origin : null;
                _editingBand = null;
              }),
            ),
            ChoiceChip(
              label: Text(_label('Solvent front', _Mark.front)),
              selected: _mark == _Mark.front,
              onSelected: (selected) => setState(() {
                _mark = selected ? _Mark.front : null;
                _editingBand = null;
              }),
            ),
            ChoiceChip(
              label: const Text('Add bands'),
              selected: _mark == _Mark.band && _editingBand == null,
              onSelected: (selected) => setState(() {
                _mark = selected ? _Mark.band : null;
                _editingBand = null;
              }),
            ),
            for (final (i, band) in _lane.bands.indexed)
              InputChip(
                label: Text(switch (_lane.rf(band)) {
                  final rf? => 'Band ${i + 1} · Rf ${rf.toStringAsFixed(2)}',
                  null when i == 0 => _label('Band 1', _Mark.band),
                  null => 'Band ${i + 1}',
                }),
                selected: _mark == _Mark.band && _editingBand == i,
                onSelected: (selected) => setState(() {
                  _mark = selected ? _Mark.band : null;
                  _editingBand = selected ? i : null;
                }),
                onDeleted: () => setState(() {
                  _lane.bands.removeAt(i);
                  if (i == 0) _lane.starterMarks.remove(_Mark.band);
                  _mark = null;
                  _editingBand = null;
                }),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Review chromatogram')),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _photo()),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .46,
              ),
              child: _controls(compact: constraints.maxWidth < 360),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: FilledButton(
                onPressed: _lanes.every((lane) => lane.complete)
                    ? _showResults
                    : null,
                child: const Text('View results'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

typedef _BandMark = ({Offset point, String label, bool active});

class _LaneMarks extends CustomPainter {
  const _LaneMarks({
    required this.geometry,
    required this.labelStyle,
    required this.origin,
    required this.front,
    required this.bands,
  });

  final ImageGeometry geometry;
  final TextStyle labelStyle;
  final Offset? origin;
  final Offset? front;
  final List<_BandMark> bands;

  Offset _screen(Offset point) => point * geometry.scale + geometry.offset;

  // Reserve every marker before laying out text. On horizontal lanes the
  // nearest free space is often above or below the dot.
  Rect? _labelBounds(Offset center, Size size, List<Rect> occupied) {
    final viewport = Offset.zero & geometry.viewport;
    if (size.width > viewport.width || size.height > viewport.height) {
      return null;
    }
    for (var row = 0; row <= occupied.length; row++) {
      final distance = 10 + size.height / 2 + row * (size.height + 4);
      for (final offset in [
        if (row == 0) ...[
          Offset(10 + size.width / 2, 0),
          Offset(-10 - size.width / 2, 0),
        ],
        Offset(0, -distance),
        Offset(0, distance),
      ]) {
        final point = center + offset;
        final rect = Rect.fromLTWH(
          (point.dx - size.width / 2).clamp(0.0, viewport.width - size.width),
          (point.dy - size.height / 2).clamp(
            0.0,
            viewport.height - size.height,
          ),
          size.width,
          size.height,
        );
        if (!occupied.any(rect.overlaps)) return rect;
      }
    }
    return null;
  }

  void _drawMark(
    Canvas canvas,
    Offset point,
    String label,
    List<Rect> occupied, {
    bool active = true,
  }) {
    final center = _screen(point);
    final paint = Paint()
      ..color = active ? const Color(0xFF20473F) : const Color(0xFF343F3B);
    canvas.drawCircle(center, 6, Paint()..color = Colors.white);
    canvas.drawCircle(center, 4, paint);
    final text = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    final bounds = _labelBounds(
      center,
      Size(text.width + 6, text.height + 6),
      occupied,
    );
    if (bounds != null) {
      occupied.add(bounds.inflate(2));
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(3)),
        paint,
      );
      text.paint(canvas, bounds.topLeft + const Offset(3, 3));
    }
    text.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final occupied = [
      for (final point in [origin, front, ...bands.map((band) => band.point)])
        if (point != null) Rect.fromCircle(center: _screen(point), radius: 8),
    ];
    if (origin case final start?) {
      if (front case final end?) {
        canvas.drawLine(
          _screen(start),
          _screen(end),
          Paint()
            ..color = const Color(0xFF20473F)
            ..strokeWidth = 2,
        );
      }
      _drawMark(canvas, start, 'Start', occupied);
    }
    if (front case final end?) _drawMark(canvas, end, 'Front', occupied);
    for (final band in bands) {
      _drawMark(canvas, band.point, band.label, occupied, active: band.active);
    }
  }

  @override
  bool shouldRepaint(covariant _LaneMarks oldDelegate) =>
      geometry != oldDelegate.geometry ||
      labelStyle != oldDelegate.labelStyle ||
      origin != oldDelegate.origin ||
      front != oldDelegate.front ||
      !listEquals(bands, oldDelegate.bands);
}

class _RfResults extends StatelessWidget {
  const _RfResults({
    required this.lanes,
    required this.bytes,
    required this.imageSize,
    required this.recordedAt,
  });

  final List<_Lane> lanes;
  final Uint8List bytes;
  final Size imageSize;
  final DateTime recordedAt;

  static String _hash(Uint8List bytes) => sha256.convert(bytes).toString();

  Future<void> _copy(BuildContext context) async {
    List<double> point(Offset p) => [p.dx, p.dy];
    var message = 'Rf record copied.';
    try {
      final hash = await compute(_hash, bytes);
      if (!context.mounted) return;
      final record = {
        'schema': 1,
        'app_version': appVersion,
        'edition': GeminiValidatorService.researchBuild
            ? 'research'
            : 'classroom',
        'recorded_at_utc': recordedAt.toIso8601String(),
        'algorithm': 'rf-lane-projection-v1',
        'image_sha256': hash,
        'image_width': imageSize.width,
        'image_height': imageSize.height,
        'coordinates': 'normalized image pixels from top left, x right, y down',
        'perspective_corrected': false,
        'lanes': [
          for (final lane in lanes)
            {
              'origin': point(lane.origin!),
              'solvent_front': point(lane.front!),
              'initial_figure_annotation': lane.annotation?.name,
              'solvent_distance_px': (lane.front! - lane.origin!).distance,
              'bands': [
                for (final band in lane.bands)
                  {
                    'point': point(band),
                    'projected_distance_px':
                        lane.rf(band)! * (lane.front! - lane.origin!).distance,
                    'rf': lane.rf(band)!,
                  },
              ],
            },
        ],
      };
      await Clipboard.setData(
        ClipboardData(text: const JsonEncoder.withIndent('  ').convert(record)),
      );
    } catch (_) {
      message = 'Could not copy the Rf record. Try again.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rf results')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Rf = band migration distance ÷ solvent-front distance'),
          const SizedBox(height: 8),
          const Text(
            'Distances are measured along each lane in image pixels. Check marker positions and use a straight-on photo. The app does not correct perspective.',
          ),
          for (final (i, lane) in lanes.indexed) ...[
            const SizedBox(height: 16),
            Text(
              'Lane ${i + 1}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (lane.annotation != null)
              Text(
                lane.annotation == RfAnnotation.boundaries
                    ? 'Initial markers used upper band edges. Check the figure legend.'
                    : 'Initial markers used figure ticks. Check the figure legend.',
              ),
            for (final (j, band) in lane.bands.indexed)
              _bandResult(context, j, lane, band),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy),
            label: const Text('Copy Rf record'),
          ),
        ],
      ),
    ),
  );

  Widget _bandResult(BuildContext context, int index, _Lane lane, Offset band) {
    final distance = (lane.front! - lane.origin!).distance;
    final value = lane.rf(band)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text('Band ${index + 1}'),
              Text(
                'Rf ${value.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          Text(
            '${(value * distance).toStringAsFixed(1)} px ÷ ${distance.toStringAsFixed(1)} px',
          ),
        ],
      ),
    );
  }
}
