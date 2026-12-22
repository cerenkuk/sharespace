import 'dart:async';
import 'package:geolocator/geolocator.dart';

class ApproximatePoint {
  const ApproximatePoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
  factory ApproximatePoint.fromCoordinates(double latitude, double longitude) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw ArgumentError('Geçersiz konum');
    }
    double centre(double n, double limit) =>
        (((n / .02).floor() * .02 + .01) * 100)
            .roundToDouble()
            .clamp(-limit * 100, limit * 100) /
        100;
    return ApproximatePoint(centre(latitude, 89.99), centre(longitude, 179.99));
  }
}

class ApproximateLocationService {
  Future<ApproximatePoint> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception(
          'Konum servisi kapalı. Haritadan bir bölge seçebilir veya şehir filtresini kullanabilirsin.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception(
          'Konum izni verilmedi. Listeyi şehir filtresiyle kullanmaya devam edebilirsin.');
    }
    try {
      final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 30)));
      // Discard the precise device position immediately; never persist it.
      return ApproximatePoint.fromCoordinates(
          position.latitude, position.longitude);
    } on TimeoutException {
      throw Exception(
          'Konum alınamadı. Yeniden dene veya haritadan bir bölge seç.');
    }
  }
}
