import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'device_bridge.dart';

class ItemDraftStore {
  ItemDraftStore(String userId, {Future<String> Function()? directory})
      : account = userId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_'),
        _directory = directory ?? DeviceBridge.documentsDirectory;
  final String account;
  final Future<String> Function() _directory;
  String get _key => 'item_draft:$account';
  Future<Map<String, dynamic>?> load() async {
    final text = (await SharedPreferences.getInstance()).getString(_key);
    return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
  }

  Future<void> save(Map<String, dynamic> data) async {
    if (!await (await SharedPreferences.getInstance())
        .setString(_key, jsonEncode(data))) {
      throw const FileSystemException('Taslak kaydedilemedi');
    }
  }

  Future<List<String>> copyPhotos(List<String> paths) async {
    final root = Directory('${await _directory()}/sharespace_drafts/$account');
    await root.create(recursive: true);
    final saved = <String>[];
    for (var i = 0; i < paths.length; i++) {
      final file = File(paths[i]);
      if (file.absolute.path
          .startsWith('${root.absolute.path}${Platform.pathSeparator}')) {
        saved.add(file.path);
        continue;
      }
      final extension = file.path.split('.').last.toLowerCase();
      final suffix = ['jpg', 'jpeg', 'png', 'webp'].contains(extension)
          ? extension
          : 'jpg';
      final copy = await file.copy(
          '${root.path}/photo-${DateTime.now().microsecondsSinceEpoch}-$i.$suffix');
      saved.add(copy.path);
    }
    return saved;
  }

  Future<void> clear() async {
    await (await SharedPreferences.getInstance()).remove(_key);
    final root = Directory('${await _directory()}/sharespace_drafts/$account');
    if (await root.exists()) await root.delete(recursive: true);
  }
}
