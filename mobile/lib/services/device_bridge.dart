import 'dart:io';
import 'package:flutter/services.dart';

class DeviceBridge {
  static const channel = MethodChannel('sharespace/device');
  static Future<String> documentsDirectory() async =>
      (await channel.invokeMethod<String>('documentsDirectory'))!;
  static Future<void> shareListing(String title, String url) =>
      channel.invokeMethod<void>('shareListing', {'title': title, 'url': url});
  static Future<void> listen(void Function(String) onLink) async {
    if (!Platform.isAndroid) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'openListing' && call.arguments is String) {
        onLink(call.arguments as String);
      }
    });
    final initial = await channel.invokeMethod<String>('initialLink');
    if (initial != null) onLink(initial);
  }

  static void stopListening() {
    if (Platform.isAndroid) channel.setMethodCallHandler(null);
  }
}

String? listingIdFromLink(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  String? id;
  if (uri.scheme == 'sharespace' &&
      uri.host == 'ilan' &&
      uri.pathSegments.length == 1) {
    id = uri.pathSegments.single;
  }
  if (uri.scheme == 'https' &&
      uri.host == 'sharespace-integration-api.onrender.com' &&
      uri.pathSegments.length == 2 &&
      uri.pathSegments.first == 'ilan') {
    id = uri.pathSegments.last;
  }
  return id != null &&
          RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
              .hasMatch(id)
      ? id
      : null;
}
