import 'dart:typed_data';
import 'package:image/image.dart' as img;

double referencePhotoAspect(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Invalid reference image');
  final oriented = img.bakeOrientation(decoded);
  return oriented.width / oriented.height;
}

/// The camera preview uses a centered cover crop with this same aspect ratio.
/// No reference overlay is blended into the saved image.
Uint8List prepareGuidedPhoto(Map<String, Object> input) {
  final aspect = input['aspect'] as double;
  if (!aspect.isFinite || aspect <= 0) throw ArgumentError.value(aspect);
  final decoded = img.decodeImage(input['bytes'] as Uint8List);
  if (decoded == null) throw const FormatException('Invalid camera image');
  var image = img.bakeOrientation(decoded);
  var width = image.width;
  var height = image.height;
  if (width / height > aspect) {
    width = (height * aspect).round().clamp(1, image.width);
  } else {
    height = (width / aspect).round().clamp(1, image.height);
  }
  image = img.copyCrop(image,
      x: (image.width - width) ~/ 2,
      y: (image.height - height) ~/ 2,
      width: width,
      height: height);
  if (image.width > 2000 || image.height > 2000) {
    image = image.width >= image.height
        ? img.copyResize(image, width: 2000)
        : img.copyResize(image, height: 2000);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}
