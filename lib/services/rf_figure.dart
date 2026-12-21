part of 'rf_detector.dart';

typedef _Stroke = ({int left, int right, int y});

// Look for repeated horizontal callouts with a shared column. A thin stroke
// has contrast against both shoulders, unlike an edge of the paper.
List<_Stroke> _horizontalStrokes(_Pixels pixels) {
  final _Pixels(:width, :height, :lightness) = pixels;
  final scale = math.min(width, height);
  final flank = math.max(2, (scale * .01).round());
  final tolerance = flank ~/ 2;
  final reach = flank * width;
  // Thin marks lose contrast when the figure is downsampled.
  final minimumContrast = flank <= 4 ? 40 : 48;
  bool hasInk(int i) {
    final above = lightness[i] - lightness[i - reach];
    final below = lightness[i] - lightness[i + reach];
    return math.min(above, below) > minimumContrast ||
        math.max(above, below) < -minimumContrast;
  }

  final last = Int32List(width)..fillRange(0, width, -height);
  final lines = <_Stroke>[];
  for (var y = flank; y < height - flank; y++) {
    var start = 0;
    for (var x = 0; x <= width; x++) {
      if (x < width) {
        if (hasInk(y * width + x)) last[x] = y;
        if (y - last[x] <= 2 * tolerance) continue;
      }
      if (x - start > scale * .05) {
        lines.add((left: start, right: x, y: y - tolerance));
      }
      start = x + 1;
    }
  }
  int length(_Stroke line) => line.right - line.left;
  lines.sort((a, b) => length(b).compareTo(length(a)));
  final retained = <_Stroke>[];
  for (final line in lines) {
    if (retained.every((other) => (line.y - other.y).abs() > 2 * flank)) {
      // A sloped leader can span multiple rows. Center the mark on
      // its ink instead of choosing the first row of the tolerance window.
      var sum = 0;
      var count = 0;
      for (var col = line.left; col < line.right; col++) {
        for (
          var y = math.max(flank, line.y - flank);
          y <= math.min(height - flank - 1, line.y + flank);
          y++
        ) {
          if (hasInk(y * width + col)) {
            sum += y;
            count++;
          }
        }
      }
      if (count > 0) {
        retained.add((
          left: line.left,
          right: line.right,
          y: (sum / count).round(),
        ));
      }
    }
  }
  return retained..sort((a, b) => a.y.compareTo(b.y));
}

RfDetection? _readAnnotatedFigure(img.Image photo) {
  const limit = 1024;

  final image = math.max(photo.width, photo.height) <= limit
      ? photo
      : img.copyResize(
          photo,
          width: photo.width >= photo.height ? limit : null,
          height: photo.height > photo.width ? limit : null,
          interpolation: img.Interpolation.average,
        );
  if (math.min(image.width, image.height) < 100) return null;
  final pixels = _Pixels(image);
  final _Pixels(:width, :height) = pixels;
  final strokes = _horizontalStrokes(pixels);
  if (strokes.length < 3) return null;

  final size = math.min(width, height);
  final ticks = strokes
      .where(
        (line) => line.left > width * .7 && line.right - line.left < size * .14,
      )
      .toList();
  final isScale =
      ticks.length == 3 &&
      ticks.every(
        (line) =>
            (line.left - ticks.first.left).abs() <= size * .015 &&
            (line.right - ticks.first.right).abs() <= size * .015,
      );
  // A dashed border can leave a short straight segment. Retain only
  // leaders of comparable length that overlap along a shared column.
  final lengths = strokes.map((s) => s.right - s.left).toList()..sort();
  final typical = lengths[lengths.length * 3 ~/ 4];
  final lines = isScale
      ? ticks
      : strokes
            .where(
              (line) =>
                  line.right - line.left >= math.max(size * .07, typical * .55),
            )
            .toList();
  if (!isScale && lines.length < 4) return null;
  final left = lines.map((line) => line.left).reduce(math.max);
  final right = lines.map((line) => line.right).reduce(math.min);
  if (right - left < size * .035) return null;
  // Long rules spanning the full image are more likely to be grid lines.
  if ((!isScale && right > width * .96) || left < width * .12) return null;
  final start = lines.last.y;
  final span = start - lines.first.y;
  if (span < height * .35 ||
      lines.first.y < height * .04 ||
      start > height * .96) {
    return null;
  }

  // Locate the actual deposit near the lowest callout. A border or a text
  // baseline alone is insufficient evidence for a measurement.
  final radius = math.max(3, (span * .03).round());
  if (start + radius >= height || lines.first.y + radius >= height) return null;
  final level = _boxBlur(
    pixels.lightness,
    width,
    height,
    radiusX: radius ~/ 2,
    radiusY: radius,
  );
  var x = 0;
  var best = 0.0;
  final minimum = isScale ? 7 : 24;
  final margin = radius * 4;
  for (
    var col = math.max(margin, left - span);
    col < math.min(left, width - margin);
    col++
  ) {
    final i = start * width + col;
    final contrast = math.min(level[i - margin], level[i + margin]) - level[i];
    if (contrast < minimum || contrast <= best) continue;
    if (isScale && !_hasTickedLane(pixels, col, lines, radius)) continue;
    best = contrast;
    x = col;
  }
  if (x == 0) return null;
  var front = lines.first.y;
  final bands = <int>[];
  if (isScale) {
    bands.add(lines[1].y);
  } else {
    final edges = _boundaryProfile(pixels, x, radius);
    final gap = math.max(3, (radius * .7).ceil());
    int peak(int low, int high) {
      var peak = low;
      for (var y = low + 1; y <= high; y++) {
        if (edges[y] > edges[peak]) peak = y;
      }
      return peak;
    }

    final solvent = peak(math.max(0, front - radius), front + radius);
    if (edges[solvent] < 15) return null;
    // Each pigment label must have its own separate pencilled upper edge.
    for (var i = 1; i < lines.length - 1; i++) {
      final low = lines[i - 1].y + gap;
      final high = lines[i].y - radius;
      if (high <= low) return null;
      final edge = peak(low, high);
      if (edges[edge] < 10 || edge <= solvent + gap) return null;
      bands.add(edge);
    }
    front = solvent;
  }
  final annotation = isScale ? RfAnnotation.ticks : RfAnnotation.boundaries;
  RfPoint map(int y) => (
    x: (x + .5) * photo.width / pixels.width,
    y: (y + .5) * photo.height / pixels.height,
  );
  return (
    lanes: [
      (
        origin: map(start),
        front: map(front),
        bands: bands.reversed.map(map).toList(),
      ),
    ],
    starterAxis: null,
    annotation: annotation,
  );
}

// Check that a baseline runs toward the margin ticks and that a colored
// streak lies between the bottom two marks.
bool _hasTickedLane(_Pixels pixels, int x, List<_Stroke> ticks, int radius) {
  final _Pixels(:width, :lightness, :red, :green, :blue) = pixels;
  final base = ticks.last.y;
  final top = ticks[1].y;
  if (base - top < radius * 4 || x + radius >= ticks.last.left) return false;
  var support = 0;
  final end = ticks.last.left;
  for (var col = x; col < end; col++) {
    final i = base * width + col;
    final background = math.min(
      lightness[i - radius * width],
      lightness[i + radius * width],
    );
    for (var offset = -radius ~/ 2; offset <= radius ~/ 2; offset++) {
      if (background - lightness[i + offset * width] > 8) {
        support++;
        break;
      }
    }
  }
  if (support < (end - x) * .5) return false;
  var chromatic = 0;
  for (var row = top; row < base; row++) {
    final i = row * width + x;
    if (math.max(red[i], math.max(green[i], blue[i])) -
            math.min(red[i], math.min(green[i], blue[i])) >
        18) {
      chromatic++;
    }
  }
  return chromatic > (base - top) * .25;
}

Float32List _boundaryProfile(_Pixels pixels, int x, int radius) {
  final _Pixels(:width, :height, :lightness) = pixels;
  final light = _boxBlur(lightness, width, height, radiusX: 1, radiusY: 1);
  final profile = Float32List(height);
  final flank = math.max(3, radius ~/ 2);
  final tolerance = math.max(1, flank ~/ 3);
  final reach = flank * width;
  for (var y = flank + tolerance; y < height - flank - tolerance; y++) {
    var total = 0.0;
    for (var col = x - 4 * radius; col <= x + 4 * radius; col++) {
      var peak = 0.0;
      for (var dy = -tolerance; dy <= tolerance; dy++) {
        final i = (y + dy) * width + col;
        peak = math.max(
          peak,
          math.min(light[i - reach], light[i + reach]) - light[i],
        );
      }
      total += math.min(40, peak);
    }
    profile[y] = total / (8 * radius + 1);
  }
  return profile;
}
