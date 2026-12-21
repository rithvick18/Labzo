import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

part 'rf_figure.dart';

enum RfAnnotation { boundaries, ticks }

typedef RfPoint = ({double x, double y});
typedef DetectedRfLane = ({
  RfPoint? origin,
  RfPoint? front,
  List<RfPoint> bands,
});
typedef RfStarterAxis = ({RfPoint origin, RfPoint front});
typedef RfDetection = ({
  List<DetectedRfLane> lanes,
  RfStarterAxis? starterAxis,
  RfAnnotation? annotation,
});

List<DetectedRfLane> detectRfLanes(img.Image photo) =>
    detectRfPhoto(photo).lanes;

/// Estimates landmarks in photo coordinates, including on a sideways paper strip.
RfDetection detectRfPhoto(img.Image photo) {
  const maxDimension = 480;
  final longestSide = math.max(photo.width, photo.height);
  final scale = math.min(1.0, maxDimension / longestSide);
  final width = (photo.width * scale).round();
  final height = (photo.height * scale).round();
  if (math.min(width, height) < 32) {
    return (lanes: const [], starterAxis: null, annotation: null);
  }
  // Inspect fine print and ticks before reducing the photo for spot detection.
  final figure = _readAnnotatedFigure(photo);
  if (figure != null) return figure;

  final image = longestSide > maxDimension
      ? img.copyResize(
          photo,
          width: width,
          height: height,
          interpolation: img.Interpolation.average,
        )
      : photo;
  RfPoint toPhoto(RfPoint point) => (
    x: (point.x + .5) * photo.width / width,
    y: (point.y + .5) * photo.height / height,
  );

  final sideways = width > height;
  if (sideways) {
    final axis = _uprightStripRow(_Pixels(image));
    if (axis != null) {
      return (
        lanes: const [],
        starterAxis: (origin: toPhoto(axis.origin), front: toPhoto(axis.front)),
        annotation: null,
      );
    }
  }
  final portrait = sideways ? img.copyRotate(image, angle: 90) : image;
  final pixels = _Pixels(portrait);
  final paper = _findPaper(pixels);
  if (paper == null) {
    return _readPlate(sideways ? _Pixels(image) : pixels, toPhoto);
  }

  // Align the sample end before the final crop. Rotating a previously
  // cropped strip can shift its edges and change weak band candidates.
  final narrow = paper.image.width < paper.image.height * .48;
  var project = paper.toImage;
  var aligned = _Pixels(paper.image);
  var seed = narrow ? _sourceSpot(aligned) : null;
  var reversed = false;
  if (seed != null && seed.y < aligned.height / 2) {
    final rotated = _findPaper(_Pixels(img.copyRotate(portrait, angle: 180)));
    if (rotated != null) {
      project = rotated.toImage;
      aligned = _Pixels(rotated.image);
      seed = _sourceSpot(aligned);
      reversed = true;
    }
  }

  RfPoint fromPaper(RfPoint point) {
    final mapped = project(point);
    final x = reversed ? portrait.width - 1 - mapped.x : mapped.x;
    final y = reversed ? portrait.height - 1 - mapped.y : mapped.y;
    return toPhoto(sideways ? (x: y, y: height - 1 - x) : (x: x, y: y));
  }

  if (!narrow) return _readPlate(aligned, fromPaper);
  final result = _readStrip(aligned, seed, fromPaper);
  if (result.lanes.isEmpty || result.lanes.first.origin == null) {
    // A caption or the side of one strip can win the edge vote in a
    // multi-sample photo. Look for aligned deposits in the original frame
    // before suggesting a sideways lane or using a single partial strip.
    final row = _sampleRow(sideways ? _Pixels(image) : pixels, toPhoto);
    if (row != null) return row;
  }
  return result;
}

RfDetection? _sampleRow(_Pixels pixels, RfPoint Function(RfPoint) toPhoto) {
  final spots = _findSpots(pixels, origin: null, front: null);
  final deposits = spots.where((s) => s.y > pixels.height * .70).toList()
    ..sort((a, b) => a.x.compareTo(b.x));
  if (deposits.length < 2 ||
      deposits.last.x - deposits.first.x < pixels.width * .30) {
    return null;
  }
  final center = deposits.reduce(
    (a, b) =>
        (a.x - pixels.middleX).abs() < (b.x - pixels.middleX).abs() ? a : b,
  );
  if (deposits.any((s) => (s.y - center.y).abs() > pixels.height * .04)) {
    return null;
  }

  // Keep the inferred axis editable. A row of spots cannot establish
  // where the solvent stopped.
  final bands = spots.where(
    (s) =>
        (s.x - center.x).abs() < pixels.width * .08 &&
        s.y < center.y - pixels.height * .08,
  );
  return (
    lanes: [(origin: null, front: null, bands: bands.map(toPhoto).toList())],
    starterAxis: (
      origin: toPhoto(center),
      front: toPhoto((x: center.x, y: pixels.height * .15)),
    ),
    annotation: null,
  );
}

RfDetection _readPlate(_Pixels pixels, RfPoint Function(RfPoint) toPhoto) {
  final (origin, front) = _findReferenceLines(pixels);
  return (
    lanes: _detectLanes(pixels, toPhoto, origin: origin, front: front),
    starterAxis: null,
    annotation: null,
  );
}

List<DetectedRfLane> _detectLanes(
  _Pixels pixels,
  RfPoint Function(RfPoint) toPhoto, {
  required _ReferenceLine? origin,
  required _ReferenceLine? front,
}) {
  var spots = _findSpots(pixels, origin: origin, front: front);
  if (origin == null && front != null) {
    origin = _findDottedOrigin(pixels, front, spots);
    if (origin != null) {
      spots = _findSpots(pixels, origin: origin, front: front);
    }
  }
  final slope = switch ((origin, front)) {
    (final origin?, final front?) => (origin.slope + front.slope) / 2,
    _ => origin?.slope ?? front?.slope ?? 0,
  };
  final groups = _groupSpots(spots, slope, pixels.width);

  RfPoint? intersect(_ReferenceLine? line, double across) {
    if (line == null) return null;
    // The lane's direction is normal to the average reference line.
    final x = (across - slope * line.yAt(0)) / (1 + slope * line.slope);
    final y = line.yAt(x);
    if (x < 0 || x >= pixels.width || y < 0 || y >= pixels.height) return null;
    return toPhoto((x: x, y: y));
  }

  if (groups.isEmpty) {
    if (origin == null && front == null) return const [];
    final across = pixels.middleX + slope * (origin ?? front)!.centerY;
    return [
      (
        origin: intersect(origin, across),
        front: intersect(front, across),
        bands: [],
      ),
    ];
  }

  return [
    for (final group in groups)
      (
        origin: intersect(origin, group.across),
        front: intersect(front, group.across),
        bands: group.spots.map(toPhoto).toList(),
      ),
  ];
}

// A long paper edge must be visible at many positions along the run.
// Cap each vote so a few high-contrast ink strokes cannot dominate.
typedef _Edge = ({int position, double slope, double score});

List<_Edge> _paperEdges(_Pixels pixels, {required bool vertical}) {
  final length = vertical ? pixels.height : pixels.width;
  final breadth = vertical ? pixels.width : pixels.height;
  final stride = vertical ? 1 : pixels.width;
  final samples = math.min(41, length ~/ 2);
  final best = List<_Edge?>.filled(breadth, null);
  final channels = [pixels.red, pixels.green, pixels.blue];
  final rows = <({double offset, List<({int x, int strength})> edges})>[];
  for (var i = 0; i < samples; i++) {
    final along = (length * (.12 + .76 * i / (samples - 1))).round();
    final start = vertical ? along * pixels.width : along;
    final edges = <({int x, int strength})>[];
    for (var x = 2; x < breadth - 2; x++) {
      final index = start + x * stride;
      var strength = 0;
      for (final channel in channels) {
        final left = channel[index - 2 * stride];
        final right = channel[index + 2 * stride];
        final center = channel[index];
        strength = math.max(
          strength,
          math.max((left - right).abs(), ((left + right) ~/ 2 - center).abs()),
        );
      }
      if (strength >= 7) edges.add((x: x, strength: math.min(120, strength)));
    }
    rows.add((offset: along - (length - 1) / 2, edges: edges));
  }
  final steps = (length * .12).ceil();
  for (var step = -steps; step <= steps; step++) {
    final slope = step / length * 2;
    final votes = Float32List(breadth);
    final support = Int32List(breadth);
    for (final row in rows) {
      final shift = (row.offset * slope).round();
      for (final edge in row.edges) {
        final position = edge.x - shift;
        if (position < 0 || position >= breadth) continue;
        votes[position] += edge.strength;
        support[position]++;
      }
    }
    for (var x = 0; x < breadth; x++) {
      if (support[x] < samples * .62) continue;
      final score = votes[x] / samples - slope.abs();
      if (score > (best[x]?.score ?? 0)) {
        best[x] = (position: x, slope: slope, score: score);
      }
    }
  }
  return best.whereType<_Edge>().toList()
    ..sort((a, b) => b.score.compareTo(a.score));
}

// In a row of separate papers, the seams can look like reference lines
// after rotation. Never measure across them. Suggest one upright strip for
// review when at least three similar widths span most of the photograph.
RfStarterAxis? _uprightStripRow(_Pixels pixels) {
  final edges = <_Edge>[];
  for (final edge in _paperEdges(pixels, vertical: true)) {
    // Suppress weaker texture edges between the main seams.
    if (edge.score < 18 ||
        (edges.isNotEmpty && edge.score < edges.first.score * .35)) {
      break;
    }
    if (edges.every(
      (e) => (edge.position - e.position).abs() > pixels.width * .08,
    )) {
      edges.add(edge);
    }
  }
  edges.sort((a, b) => a.position.compareTo(b.position));
  for (var i = 0; i + 3 < edges.length; i++) {
    final row = edges.sublist(i, i + 4);
    final spacing = (row.last.position - row.first.position) / 3;
    if (spacing < pixels.width * .18 || spacing > pixels.height * .55) continue;
    if (row.indexed.any((pair) {
      final (j, edge) = pair;
      return (edge.position - row.first.position - j * spacing).abs() >
              spacing * .15 ||
          (edge.slope - row[1].slope).abs() > .10;
    })) {
      continue;
    }
    final x = (row[1].position + row[2].position) / 2;
    final slope = (row[1].slope + row[2].slope) / 2;
    final offset = pixels.height * .25;
    return (
      origin: (x: x + offset * slope, y: pixels.height * .75),
      front: (x: x - offset * slope, y: pixels.height * .25),
    );
  }
  return null;
}

typedef _Paper = ({img.Image image, RfPoint Function(RfPoint) toImage});

_Paper? _findPaper(_Pixels photo) {
  final sides = _paperEdges(photo, vertical: true);
  if (sides.isEmpty) return null;
  final first = sides.first;
  final second = sides
      .where(
        (edge) =>
            (edge.position - first.position).abs() >=
                math.max(24, photo.height * .09) &&
            (edge.slope - first.slope).abs() < .065,
      )
      .firstOrNull;
  if (second == null) return null;
  final slope = (first.slope + second.slope) / 2;
  final center = (first.position + second.position) / 2;
  final breadth = (first.position - second.position).abs();
  final inset = math.max(3, (breadth * .055).round());
  final width = breadth - 2 * inset;
  final height = photo.height;
  // Follow the side edges and sample perpendicular to them. Keep the
  // inverse transform for placing the measurements on the original photo.
  RfPoint project(double x, double y) {
    final offset = x - (width - 1) / 2;
    return (
      x: center + offset + slope * (y - (height - 1) / 2),
      y: y - slope * offset,
    );
  }

  final aligned = img.Image(width: width, height: height);
  for (final pixel in aligned) {
    final point = project(pixel.x.toDouble(), pixel.y.toDouble());
    final index =
        point.y.round().clamp(0, height - 1) * photo.width +
        point.x.round().clamp(0, photo.width - 1);
    pixel.setRgb(photo.red[index], photo.green[index], photo.blue[index]);
  }
  final ends = _paperEdges(
    _Pixels(aligned),
    vertical: false,
  ).where((edge) => edge.slope.abs() <= .12);
  final top = ends.where((edge) => edge.position < height * .12).firstOrNull;
  final bottom = ends.where((edge) => edge.position > height * .88).firstOrNull;
  final start = top == null ? 0 : top.position + 3;
  final end = bottom == null ? height : bottom.position - 3;
  return (
    image: img.copyCrop(
      aligned,
      x: 0,
      y: start,
      width: width,
      height: end - start,
    ),
    toImage: (point) => project(point.x, point.y + start),
  );
}

// A deposited sample covers a patch near one end. Compare its interior
// with both margins on the same row to suppress lines and handwriting.
RfPoint? _sourceSpot(_Pixels paper) {
  final _Pixels(:width, :height, :lightness) = paper;
  final radius = math.max(2, width ~/ 12);
  final blurred = _boxBlur(
    lightness,
    width,
    height,
    radiusX: radius,
    radiusY: radius,
  );
  ({double contrast, RfPoint point}) endSpot(int start, int end) {
    var best = (contrast: 0.0, point: (x: 0.0, y: 0.0));
    for (var y = start; y < end; y++) {
      final row = y * width;
      final background = math.min(
        blurred[row + radius],
        blurred[row + width - 1 - radius],
      );
      for (var x = width ~/ 4; x < width * .75; x++) {
        final contrast = background - blurred[row + x];
        if (contrast > best.contrast) {
          best = (
            contrast: contrast,
            point: (x: x.toDouble(), y: y.toDouble()),
          );
        }
      }
    }
    return best;
  }

  final top = endSpot((height * .05).round(), (height * .24).round());
  final bottom = endSpot((height * .76).round(), (height * .95).round());
  final (best, other) = top.contrast > bottom.contrast
      ? (top, bottom)
      : (bottom, top);
  return best.contrast >= 14 && best.contrast > other.contrast * 1.35
      ? best.point
      : null;
}

RfDetection _readStrip(
  _Pixels strip,
  RfPoint? seed,
  RfPoint Function(RfPoint) toPhoto,
) {
  final width = strip.width;
  final height = strip.height;

  final seedY = seed?.y;
  final (origin, front) = _findReferenceLines(
    strip,
    strip: true,
    sourceY: seedY,
  );
  final x = seed?.x ?? strip.middleX;
  final base = origin?.yAt(x) ?? seedY ?? height * .85;
  final starter = (
    origin: toPhoto((x: x, y: base)),
    front: toPhoto((x: x, y: front?.yAt(x) ?? height * .15)),
  );
  if (origin == null && front == null) {
    return (lanes: const [], starterAxis: starter, annotation: null);
  }
  final bands = origin == null || front == null
      ? <RfPoint>[]
      : _findSpots(strip, origin: origin, front: front, narrowStrip: true)
            .where((spot) => (spot.x - x).abs() < width * .2)
            .map(toPhoto)
            .toList();
  return (
    lanes: [
      (
        origin: origin == null ? null : starter.origin,
        front: front == null ? null : starter.front,
        bands: bands,
      ),
    ],
    starterAxis: starter,
    annotation: null,
  );
}

class _Pixels {
  _Pixels(img.Image image)
    : width = image.width,
      height = image.height,
      red = Uint8List(image.width * image.height),
      green = Uint8List(image.width * image.height),
      blue = Uint8List(image.width * image.height),
      lightness = Float32List(image.width * image.height) {
    for (final pixel in image) {
      final index = pixel.y * width + pixel.x;
      red[index] = (pixel.rNormalized * 255).round();
      green[index] = (pixel.gNormalized * 255).round();
      blue[index] = (pixel.bNormalized * 255).round();
      lightness[index] =
          .25 * red[index] + .55 * green[index] + .20 * blue[index];
    }
  }

  final int width;
  final int height;
  final Uint8List red;
  final Uint8List green;
  final Uint8List blue;
  final Float32List lightness;

  double get middleX => (width - 1) / 2;
}

class _ReferenceLine {
  const _ReferenceLine(this.centerY, this.slope, this.middleX, this.score);

  final int centerY;
  final double slope;
  final double middleX;
  final double score;

  double yAt(num x) => centerY + slope * (x - middleX);
}

(_ReferenceLine?, _ReferenceLine?) _findReferenceLines(
  _Pixels pixels, {
  bool strip = false,
  double? sourceY,
}) {
  final _Pixels(:width, :height, :lightness, :middleX) = pixels;
  final insetX = (width * .11).ceil();
  final insetY = (height * .055).ceil();
  final flank = (height * .0085).round().clamp(3, 5);
  final light = _boxBlur(lightness, width, height, radiusX: 3, radiusY: 1);
  final ridge = Float32List(lightness.length);
  // Compare both shoulders to the center at several scales. Averaging across
  // the line suppresses texture, and the narrowest pencil marks get priority.
  for (final (distance, weight) in [
    (flank, 1.0),
    (flank * 2 - 1, .8),
    (flank * 3, .52),
  ]) {
    final offset = distance * width;
    for (var index = offset; index < ridge.length - offset; index++) {
      final above = light[index - offset];
      final below = light[index + offset];
      final center = light[index];
      final low = math.min(above, below) - center;
      final high = center - math.max(above, below);
      final contrast = math.max(low, high);
      // A ridge fades on both sides. A plate edge is primarily a step.
      if (contrast > 0 && (above - below).abs() < contrast * 3 + 6) {
        ridge[index] = math.max(ridge[index], contrast * weight);
      }
    }
  }

  final bestByRow = List<_ReferenceLine?>.filled(height, null);
  final columns = [for (var x = insetX; x < width - insetX; x += 2) x];
  final shifts = Int32List(columns.length);
  const segments = 6;
  final support = Int32List(segments);
  final segmentSizes = Int32List(segments);
  final segmentOf = [
    for (var i = 0; i < columns.length; i++) i * segments ~/ columns.length,
  ];
  for (final segment in segmentOf) {
    segmentSizes[segment]++;
  }

  // Search through roughly +/-17 degrees. Adjacent candidates differ by
  // at most two pixels at an image edge.
  final steps = math.max(24, (.3 * middleX / 2).ceil());
  for (var step = -steps; step <= steps; step++) {
    final slope = step * .3 / steps;
    for (var i = 0; i < columns.length; i++) {
      shifts[i] = (slope * (columns[i] - middleX)).round();
    }
    for (var y = insetY; y < height * .94; y++) {
      if (!strip && y >= height * .41 && y <= height * .62) continue;
      support.fillRange(0, segments, 0);
      var totalSupport = 0;
      var strength = 0.0;
      for (var i = 0; i < columns.length; i++) {
        final row = y + shifts[i];
        if (row <= flank || row >= height - flank - 1) continue;
        final contrast = _ridgeAt(ridge, row * width + columns[i], width);
        // Break ties between strong ridges in favor of their centers.
        strength += math.min(contrast, 10) + .02 * math.min(contrast, 120);
        if (contrast >= 1.4) {
          totalSupport++;
          support[segmentOf[i]]++;
        }
      }
      if (totalSupport < columns.length * .44) continue;
      var distributedSupport = 0;
      for (var i = 0; i < segments; i++) {
        if (support[i] > segmentSizes[i] * .38) distributedSupport++;
      }
      if (distributedSupport < 4) continue;
      final score = strength / columns.length;
      if (score >= 2.25 && score > (bestByRow[y]?.score ?? 0)) {
        bestByRow[y] = _ReferenceLine(y, slope, middleX, score);
      }
    }
  }

  final candidates = bestByRow.whereType<_ReferenceLine>().toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  final lines = <_ReferenceLine>[];
  for (final candidate in candidates) {
    if (lines.every(
      (line) => (line.centerY - candidate.centerY).abs() > flank * 2,
    )) {
      lines.add(candidate);
    }
  }

  if (strip) {
    // The source spot fixes the direction and constrains the baseline.
    // A front may be close to the baseline on a short development.
    final origin = lines
        .where(
          (line) =>
              line.centerY > height * .7 &&
              line.slope.abs() < .16 &&
              (sourceY == null ||
                  (line.centerY - sourceY).abs() < height * .06),
        )
        .firstOrNull;
    final base = origin?.centerY ?? sourceY;
    if (base == null) return (null, null);
    final fronts = lines
        .where((line) {
          if (line.centerY > base - height * .13 ||
              line.slope.abs() > .2 ||
              line.score < 4) {
            return false;
          }
          // Handwriting can resemble a line after blurring. Reject repeated
          // strokes crossing the candidate in the unsmoothed image.
          var crossings = 0;
          for (final x in columns) {
            final y = line.yAt(x).round();
            if (y < flank || y >= height - flank) continue;
            final index = y * width + x;
            final shoulder = math.min(
              lightness[index - flank * width],
              lightness[index + flank * width],
            );
            if (lightness[index] - shoulder > 20) crossings++;
          }
          return crossings <= columns.length * .15;
        })
        .take(2)
        .toList();
    if (fronts.length == 2 && fronts.last.score >= fronts.first.score * .9) {
      return (origin, null);
    }
    return (origin, fronts.firstOrNull);
  }

  final pairs =
      <({_ReferenceLine origin, _ReferenceLine front, double score})>[];
  for (final front in lines) {
    for (final origin in lines) {
      if (front.centerY >= height * .41 ||
          origin.centerY <= height * .62 ||
          origin.centerY - front.centerY < height * .26 ||
          (origin.slope - front.slope).abs() > .08) {
        continue;
      }
      pairs.add((
        origin: origin,
        front: front,
        score: origin.score + front.score,
      ));
    }
  }
  if (pairs.isEmpty) {
    final possibleOrigins = lines.where((line) => line.centerY > height * .62);
    final possibleFronts = lines.where((line) => line.centerY < height * .41);
    // If both ends have candidates but they disagree on direction, ask for
    // both rather than using a geometrically inconsistent reference pair.
    if (possibleOrigins.isNotEmpty && possibleFronts.isNotEmpty) {
      return (null, null);
    }
    return (possibleOrigins.singleOrNull, possibleFronts.singleOrNull);
  }
  pairs.sort((a, b) => b.score.compareTo(a.score));
  final best = pairs.first;
  final plausible = pairs.takeWhile((pair) => pair.score >= best.score * .90);
  return (
    plausible.every(
          (pair) =>
              pair.origin == best.origin ||
              pair.origin.score < best.origin.score * .90,
        )
        ? best.origin
        : null,
    plausible.every(
          (pair) =>
              pair.front == best.front ||
              pair.front.score < best.front.score * .90,
        )
        ? best.front
        : null,
  );
}

double _ridgeAt(Float32List ridge, int index, int stride) => math.max(
  ridge[index],
  .6 * math.max(ridge[index - stride], ridge[index + stride]),
);

/// A spotted plate may have discrete origin ticks in place of a pencil line.
/// Require a lower row of small dark marks aligned with distinct band lanes.
_ReferenceLine? _findDottedOrigin(
  _Pixels pixels,
  _ReferenceLine front,
  List<RfPoint> bands,
) {
  final _Pixels(:width, :height, :lightness, :middleX) = pixels;
  final upperBands = bands.where((point) => point.y < height * .68).toList();
  final lanes = _groupSpots(upperBands, front.slope, width);
  if (lanes.length < 3) return null;

  final light = _boxBlur(lightness, width, height, radiusX: 1, radiusY: 1);
  final radius = (width * .024).round().clamp(4, 8);
  final dots = <RfPoint>[];
  for (final lane in lanes) {
    RfPoint? dot;
    var bestContrast = 4.0;
    final bottom = math.min(height - radius, height * .92);
    for (var y = (height * .73).ceil(); y < bottom; y++) {
      final centerX = lane.across - front.slope * y;
      final left = math.max(radius, (centerX - width * .07).ceil());
      final right = math.min(
        width - radius - 1,
        (centerX + width * .07).floor(),
      );
      for (var x = left; x <= right; x++) {
        final index = y * width + x;
        final row = math.min(light[index - radius], light[index + radius]);
        final column = math.min(
          light[index - radius * width],
          light[index + radius * width],
        );
        final contrast = math.min(row, column) - light[index];
        if (contrast > bestContrast) {
          dot = (x: x.toDouble(), y: y.toDouble());
          bestContrast = contrast;
        }
      }
    }
    final mark = dot;
    if (mark == null ||
        dots.any((other) => (other.x - mark.x).abs() < width * .08)) {
      return null;
    }
    dots.add(mark);
  }
  dots.sort((a, b) => a.x.compareTo(b.x));
  final first = dots.first;
  final last = dots.last;
  final span = last.x - first.x;
  if (span < width * .34) return null;
  final slope = (last.y - first.y) / span;
  if ((slope - front.slope).abs() > .08 ||
      dots.any(
        (dot) =>
            (dot.y - first.y - slope * (dot.x - first.x)).abs() > height * .013,
      )) {
    return null;
  }
  final centerY = (first.y + slope * (middleX - first.x)).round();
  return _ReferenceLine(centerY, slope, middleX, 0);
}

List<RfPoint> _findSpots(
  _Pixels pixels, {
  required _ReferenceLine? origin,
  required _ReferenceLine? front,
  bool narrowStrip = false,
}) {
  final _Pixels(:width, :height, :red, :green, :blue) = pixels;
  final score = Float32List(width * height);
  final rx = math.max(5, (width * (narrowStrip ? .16 : .09)).round());
  final ry = math.max(3, (height * .018).round()) * width;
  // On a short run, a height-based sample can fall inside the source
  // deposit. Compare with nearby paper on the scale of the strip width.
  final verticalRadius = narrowStrip
      ? math.max(4, width ~/ 7)
      : math.max(4, (height * .075).round());
  final blurRadius = (width * .018).round().clamp(1, 5);
  final fluorescentGreen = _hasGreenBackground(pixels);
  final rawChannels = fluorescentGreen ? [green] : [red, green, blue];
  final channels = [
    for (final channel in rawChannels)
      _boxBlur(
        channel,
        width,
        height,
        radiusX: blurRadius,
        radiusY: blurRadius,
      ),
  ];
  final texture = _backgroundTexture(pixels, rawChannels, channels);
  final minContrast = math.max(fluorescentGreen ? 5.0 : 7.0, texture * 1.8);
  // A faint, diffuse stain on a narrow strip needs manual confirmation.
  final peakFloor = narrowStrip ? 22.0 : (fluorescentGreen ? 10.0 : 13.0);
  final minPeak = math.max(peakFloor, texture * 5.5);
  final marginX = math.max(rx, (width * .13).ceil());
  final marginY = math.max(verticalRadius, (height * .08).ceil());
  final originMargin = math.max(5.0, height * .023);
  // Compare against both sides of the band on smoothed color channels.
  // The side-to-side comparison suppresses plate edges and slopes in lighting.
  for (var y = marginY; y < height - marginY; y++) {
    for (var x = marginX; x < width - marginX; x++) {
      if ((origin != null && y >= origin.yAt(x) - originMargin) ||
          (front != null && y <= front.yAt(x) + 5)) {
        continue;
      }
      final index = y * width + x;
      var contrast = 0.0;
      for (final channel in channels) {
        final left = index - rx;
        final right = index + rx;
        final above = (channel[left - ry] + channel[right - ry]) / 2;
        final below = (channel[left + ry] + channel[right + ry]) / 2;
        final center = channel[index];
        final top = channel[index - verticalRadius * width];
        final bottom = channel[index + verticalRadius * width];
        final low = math.min(
          math.min(channel[left], channel[right]),
          math.min(above, below),
        );
        final high = math.max(
          math.max(channel[left], channel[right]),
          math.max(above, below),
        );
        // When the reference sample lands on the start deposit, use the
        // lightest paper in the gap. This keeps the lower half of a nearby
        // dark band from being clipped and pulling its centroid upward.
        var lowerPaper = bottom;
        if (narrowStrip &&
            origin != null &&
            origin.yAt(x) - y < 3 * verticalRadius) {
          for (var step = 2; step < verticalRadius; step++) {
            lowerPaper = math.max(lowerPaper, channel[index + step * width]);
          }
        }
        final dark = math.min(
          low - center,
          2 * (math.min(top, lowerPaper) - center),
        );
        final bright = math.min(
          center - high,
          2 * (center - math.max(top, bottom)),
        );
        contrast = math.max(
          contrast,
          fluorescentGreen ? low - center : math.max(dark, bright),
        );
      }
      if (contrast >= minContrast) score[index] = contrast;
    }
  }

  final spots = <RfPoint>[];
  final minArea = math.max(18, (width * height * .00038).round());
  for (var start = 0; start < score.length; start++) {
    if (score[start] == 0) continue;
    final pending = <int>[];
    var total = 0.0, sumX = 0.0, sumY = 0.0, peak = 0.0;
    var touchesOrigin = false;
    var left = width, right = 0, top = height, bottom = 0;

    void add(int index) {
      final weight = score[index];
      if (weight == 0) return;
      score[index] = 0;
      pending.add(index);
      final (x, y) = (index % width, index ~/ width);
      if (origin != null && y >= origin.yAt(x) - originMargin - 2) {
        touchesOrigin = true;
      }
      peak = math.max(peak, weight);
      total += weight;
      sumX += weight * x;
      sumY += weight * y;
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }

    add(start);
    for (var i = 0; i < pending.length; i++) {
      final index = pending[i];
      // The image margins above leave a zero score at every outer pixel.
      add(index - width);
      add(index + width);
      add(index - 1);
      add(index + 1);
    }
    final spotWidth = right - left + 1;
    final spotHeight = bottom - top + 1;
    if (!touchesOrigin &&
        pending.length >= minArea &&
        peak >= minPeak &&
        left > marginX &&
        right < width - marginX - 1 &&
        top > marginY &&
        bottom < height - marginY - 1 &&
        spotWidth >= 5 &&
        spotHeight >= 4 &&
        spotWidth <= width * (narrowStrip ? .46 : .22) &&
        spotHeight <= height * .18 &&
        spotWidth / spotHeight <= 9 &&
        spotHeight / spotWidth <= 4 &&
        pending.length > .42 * spotWidth * spotHeight) {
      spots.add((x: sumX / total, y: sumY / total));
    }
  }
  return spots;
}

bool _hasGreenBackground(_Pixels pixels) {
  final _Pixels(:width, :height, :red, :green, :blue) = pixels;
  var greenSamples = 0;
  var count = 0;
  for (var y = height ~/ 5; y < height * .8; y += 4) {
    for (var x = width ~/ 5; x < width * .8; x += 4) {
      final index = y * width + x;
      if (green[index] - math.max(red[index], blue[index]) >= 45) {
        greenSamples++;
      }
      count++;
    }
  }
  return greenSamples > count * .7;
}

double _backgroundTexture(
  _Pixels pixels,
  List<Uint8List> raw,
  List<Float32List> blurred,
) {
  final _Pixels(:width, :height) = pixels;
  final samples = <double>[];
  for (var y = height ~/ 6; y < height * 5 / 6; y += 4) {
    for (var x = width ~/ 6; x < width * 5 / 6; x += 4) {
      final index = y * width + x;
      var deviation = 0.0;
      for (var i = 0; i < raw.length; i++) {
        deviation = math.max(
          deviation,
          (raw[i][index] - blurred[i][index]).abs(),
        );
      }
      samples.add(deviation);
    }
  }
  // Isolated bands and pencil marks should not raise the noise floor.
  samples.sort();
  return samples[samples.length ~/ 2];
}

Float32List _boxBlur(
  List<num> values,
  int width,
  int height, {
  required int radiusX,
  required int radiusY,
}) {
  final horizontal = Float32List(values.length);
  final result = Float32List(values.length);
  for (var y = 0; y < height; y++) {
    final row = y * width;
    var sum = 0.0;
    for (var dx = -radiusX; dx < radiusX; dx++) {
      sum += values[row + dx.clamp(0, width - 1)];
    }
    for (var x = 0; x < width; x++) {
      sum += values[row + math.min(x + radiusX, width - 1)];
      horizontal[row + x] = sum / (radiusX * 2 + 1);
      sum -= values[row + math.max(x - radiusX, 0)];
    }
  }
  for (var x = 0; x < width; x++) {
    var sum = 0.0;
    for (var dy = -radiusY; dy < radiusY; dy++) {
      sum += horizontal[dy.clamp(0, height - 1) * width + x];
    }
    for (var y = 0; y < height; y++) {
      sum += horizontal[math.min(y + radiusY, height - 1) * width + x];
      result[y * width + x] = sum / (radiusY * 2 + 1);
      sum -= horizontal[math.max(y - radiusY, 0) * width + x];
    }
  }
  return result;
}

class _SpotGroup {
  _SpotGroup(this.across, RfPoint first) : spots = [first];

  double across;
  final List<RfPoint> spots;

  void add(double position, RfPoint spot) {
    across = (across * spots.length + position) / (spots.length + 1);
    spots.add(spot);
  }
}

List<_SpotGroup> _groupSpots(List<RfPoint> spots, double slope, int width) {
  double across(RfPoint point) => point.x + slope * point.y;
  double along(RfPoint point) => point.y - slope * point.x;
  spots.sort((a, b) => across(a).compareTo(across(b)));
  final groups = <_SpotGroup>[];
  final tolerance = math.max(4, width * .035);
  for (final spot in spots) {
    final position = across(spot);
    if (groups.isEmpty || position - groups.last.across > tolerance) {
      groups.add(_SpotGroup(position, spot));
    } else {
      groups.last.add(position, spot);
    }
  }
  for (final group in groups) {
    group.spots.sort((a, b) => along(b).compareTo(along(a)));
  }
  return groups;
}
