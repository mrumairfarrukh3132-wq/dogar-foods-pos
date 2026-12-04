import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Local-only storage. Operational data stays on this device; backups are portable.
class PosOfflineStore {
  static const _folderName = 'RestaurantPOS';
  static const _ordersFile = 'orders.json';
  static const _configFile = 'configuration.json';

  static Future<Directory> dataDirectory() async {
    // App-private persistent storage survives back navigation and process termination.
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/$_folderName');
    if (!await dir.exists()) await dir.create(recursive: true);
    // One-time migration from the earlier external app-files folder, if it contains user data.
    try {
      final legacyBase = await getExternalStorageDirectory();
      if (legacyBase != null) {
        final legacy = Directory('${legacyBase.path}/$_folderName');
        if (await legacy.exists()) {
          for (final name in [_ordersFile, _configFile]) {
            final oldFile = File('${legacy.path}/$name');
            final newFile = File('${dir.path}/$name');
            if (await oldFile.exists() && !await newFile.exists()) {
              await oldFile.copy(newFile.path);
            }
          }
        }
      }
    } catch (_) {}
    return dir;
  }

  static Future<File> _file(String name) async {
    final dir = await dataDirectory();
    return File('${dir.path}/$name');
  }

  static Future<void> _writeJson(String name, Object value) async {
    final file = await _file(name);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(value), flush: true);
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
  }

  static Future<dynamic> _readJson(String name) async {
    try {
      final file = await _file(name);
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (_) { return null; }
  }

  static Future<void> saveConfiguration(Map<String, dynamic> config) =>
      _writeJson(_configFile, config);

  static Future<Map<String, dynamic>> loadConfiguration() async {
    final value = await _readJson(_configFile);
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  static Future<List<Map<String, dynamic>>> loadOrders() async {
    final value = await _readJson(_ordersFile);
    if (value is! List) return [];
    return value.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<void> saveOrders(List<Map<String, dynamic>> orders) =>
      _writeJson(_ordersFile, orders);

  // Internet/cloud sync intentionally disabled in offline-only mode.
  static Future<bool> get cloudSyncEnabled async => false;
  static Future<void> setCloudSyncEnabled(bool enabled) async {}
  static Future<int> syncPending() async => 0;

  static Future<bool> exportBackup(Map<String, dynamic> snapshot) async {
    final directory = await dataDirectory();
    final bytes = Uint8List.fromList(utf8.encode(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'restaurant-pos-backup-v1',
        'createdAt': DateTime.now().toIso8601String(),
        'sourceDataFolder': directory.path,
        ...snapshot,
      }),
    ));
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Restaurant POS backup',
      fileName: 'restaurant-pos-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: bytes,
    );
    return savedPath != null;
  }

  static Future<Map<String, dynamic>?> importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['json'],
      withData: true, allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final bytes = result.files.single.bytes;
    if (bytes == null) throw Exception('Backup file read nahi ho saki.');
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map ||
        (decoded['format'] != 'restaurant-pos-backup-v1' &&
         decoded['format'] != 'dogar-pos-backup-v1')) {
      throw Exception('Ye valid Restaurant POS backup file nahi hai.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  static Future<void> restoreOrders(List<Map<String, dynamic>> orders) =>
      _writeJson(_ordersFile, orders);
}
