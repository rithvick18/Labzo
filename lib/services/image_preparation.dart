import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';
import 'diagnostics.dart';
import 'ph_analyzer.dart';
import 'rf_detector.dart';

/// Normalized pixels shared by the photo preview and its measurements.
typedef PreparedImagePixels = ({Uint8List bytes, int width, int height});

PreparedImagePixels prepareImagePixels(String path) =>
    _encodePixels(_loadPreparedImage(path));

({PreparedImagePixels photo, RfDetection detection}) prepareRfPhoto(
  String path,
) {
  final image = _loadPreparedImage(path);
  final photo = _encodePixels(image);
  try {
    return (photo: photo, detection: detectRfPhoto(image));
  } catch (error) {
    Diagnostics.record('chromatogram detection', error);
    return (
      photo: photo,
      detection: (lanes: const [], starterAxis: null, annotation: null),
    );
  }
}

img.Image _loadPreparedImage(String path) {
  var image = PHAnalyzer.loadAndNormalizeImage(path);
  if (image.width < 4 || image.height < 4) {
    throw const MeasurementQualityException('Choose a larger photo.');
  }
  const maxPixels = 6 * 1000 * 1000;
  if (image.width * image.height > maxPixels) {
    final scale = math.sqrt(maxPixels / (image.width * image.height));
    image = img.copyResize(
      image,
      width: (image.width * scale).floor(),
      height: (image.height * scale).floor(),
      interpolation: img.Interpolation.average,
    );
  }
  // Avoid forwarding source PNG comments or embedded profile metadata.
  // The comparison assumes sRGB channel values throughout.
  image.textData = null;
  image.iccProfile = null;
  return image;
}

PreparedImagePixels _encodePixels(img.Image image) => (
  bytes: Uint8List.fromList(img.encodePng(image)),
  width: image.width,
  height: image.height,
);

/// Creates an owned, lossless snapshot for the pH measurement workflow.
Map<String, dynamic> prepareImage(Map<String, String> params) {
  final image = prepareImagePixels(params['path']!);
  final directory = Directory('${params['tempDirPath']!}/ph_analysis')
    ..createSync(recursive: true);
  final path = '${directory.path}/${const Uuid().v4()}.png';
  File(path).writeAsBytesSync(image.bytes, flush: true);
  return {
    'bytes': image.bytes,
    'width': image.width,
    'height': image.height,
    'path': path,
  };
}
