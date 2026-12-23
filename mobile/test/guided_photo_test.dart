import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sharespace_mobile/guided_photo.dart';

void main() {
  test('saved photo matches centered preview crop', () {
    final source = img.Image(width: 200, height: 100);
    img.fill(source, color: img.ColorRgb8(0, 200, 0));
    img.fillRect(source,
        x1: 0, y1: 0, x2: 49, y2: 99, color: img.ColorRgb8(200, 0, 0));
    img.fillRect(source,
        x1: 150, y1: 0, x2: 199, y2: 99, color: img.ColorRgb8(0, 0, 200));
    final encoded = Uint8List.fromList(img.encodePng(source));
    final output = prepareGuidedPhoto({'bytes': encoded, 'aspect': 1.0});
    final decoded = img.decodeJpg(output)!;
    expect(decoded.width, 100);
    expect(decoded.height, 100);
    final center = decoded.getPixel(50, 50);
    expect(center.g, greaterThan(180));
    expect(center.r, lessThan(20));
    expect(center.b, lessThan(20));
  });

  test('EXIF rotation is baked consistently for reference and captured image',
      () {
    final source = img.Image(width: 120, height: 80);
    img.fill(source, color: img.ColorRgb8(120, 80, 40));
    source.exif.imageIfd.orientation = 6;
    final encoded = Uint8List.fromList(img.encodeJpg(source));
    expect(referencePhotoAspect(encoded), closeTo(2 / 3, .001));
    final result =
        img.decodeJpg(prepareGuidedPhoto({'bytes': encoded, 'aspect': 2 / 3}))!;
    expect(result.width, 80);
    expect(result.height, 120);
    expect(result.exif.imageIfd.orientation ?? 1, 1);
  });

  test('capture output limits its longest dimension', () {
    final source = img.Image(width: 2400, height: 1200);
    final encoded = Uint8List.fromList(img.encodePng(source));
    final result =
        img.decodeJpg(prepareGuidedPhoto({'bytes': encoded, 'aspect': 2.0}))!;
    expect(result.width, 2000);
    expect(result.height, 1000);
  });

  test('invalid photo data and non-finite aspect are rejected', () {
    expect(() => referencePhotoAspect(Uint8List.fromList([1, 2, 3])),
        throwsFormatException);
    expect(
        () => prepareGuidedPhoto({'bytes': Uint8List(0), 'aspect': double.nan}),
        throwsArgumentError);
  });
}
