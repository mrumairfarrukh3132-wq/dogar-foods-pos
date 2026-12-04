import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Local-only storage. Operational data stays on this device; backups are portable.
class PosOfflineStore {
  static const _folderName = 'Dogar POS';
  static const _ordersFile = 'Database/orders.json';
  static const _configFile = 'Database/configuration.json';
  static const _backupFolder = 'Backups';
  static const _managedFolders = <String>['Database', 'Backups', 'Daily Reports', 'Sales Reports', 'Item Reports', 'Bills', 'KOT Records', 'Restaurant Logo', 'Exported Data', 'Restore History'];

  static Future<Directory> dataDirectory() async {
    // App-private persistent storage survives back navigation and process termination.
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/$_folderName');
    if (!await dir.exists()) await dir.create(recursive: true);
    for (final folder in _managedFolders) {
      final child = Directory('${dir.path}/$folder');
      if (!await child.exists()) await child.create(recursive: true);
    }
    // Migrate the previous app-support folder without deleting its source.
    final previous = Directory('${base.path}/RestaurantPOS');
    if (previous.path != dir.path && await previous.exists()) {
      for (final name in [_ordersFile, _configFile]) {
        final oldFile = File('${previous.path}/${name.split('/').last}');
        final newFile = File('${dir.path}/$name');
        if (await oldFile.exists() && !await newFile.exists()) { await newFile.parent.create(recursive: true); await oldFile.copy(newFile.path); }
      }
    }
    // One-time migration from the earlier external app-files folder, if it contains user data.
    try {
      final legacyBase = await getExternalStorageDirectory();
      if (legacyBase != null) {
        final legacy = Directory('${legacyBase.path}/$_folderName');
        if (await legacy.exists()) {
          for (final name in [_ordersFile, _configFile]) {
            final oldFile = File('${legacy.path}/${name.split('/').last}');
            final newFile = File('${dir.path}/$name');
            if (await oldFile.exists() && !await newFile.exists()) {
              await newFile.parent.create(recursive: true);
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
    final file = File('${dir.path}/$name');
    await file.parent.create(recursive: true);
    return file;
  }

  static Future<void> _writeJson(String name, Object value) async {
    final file = await _file(name);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(value), flush: true);
    // On Android/Linux rename replaces the target atomically after the flushed temp write.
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


  /// Writes a timestamped, verified local snapshot. Keeps the newest 30 copies.
  static Future<File> createAutomaticBackup(Map<String, dynamic> snapshot) async {
    final root = await dataDirectory();
    final dir = Directory('${root.path}/$_backupFolder');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').replaceAll('.', '-');
    final file = File('${dir.path}/dogar-pos-auto-$stamp.json');
    final temp = File('${file.path}.tmp');
    final payload = <String, dynamic>{
      'format': 'dogar-pos-backup-v1',
      'createdAt': DateTime.now().toIso8601String(),
      ...snapshot,
    };
    await temp.writeAsString(const JsonEncoder.withIndent('  ').convert(payload), flush: true);
    // Verify the temporary file before publishing it as a completed backup.
    final decoded = jsonDecode(await temp.readAsString());
    if (decoded is! Map || decoded['format'] != 'dogar-pos-backup-v1') {
      throw Exception('Automatic backup verification failed.');
    }
    await temp.rename(file.path);
    final backups = await listAutomaticBackups();
    if (backups.length > 30) {
      for (final old in backups.skip(30)) {
        try { await File(old['path'] as String).delete(); } catch (_) {}
      }
    }
    return file;
  }

  static Future<List<Map<String, dynamic>>> listAutomaticBackups() async {
    final root = await dataDirectory();
    final dir = Directory('${root.path}/$_backupFolder');
    if (!await dir.exists()) return [];
    final files = await dir.list().where((e) => e is File && e.path.endsWith('.json')).cast<File>().toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files.map((file) => <String, dynamic>{
      'name': file.uri.pathSegments.last,
      'path': file.path,
      'size': file.lengthSync(),
      'modified': file.lastModifiedSync().toIso8601String(),
    }).toList();
  }

  static Future<Map<String, dynamic>> localStorageSummary() async {
    final root = await dataDirectory();
    final backups = await listAutomaticBackups();
    final config = await loadConfiguration();
    final orders = await loadOrders();
    return {
      'folder': root.path,
      'backupCount': backups.length,
      'latestBackup': backups.isEmpty ? null : backups.first['modified'],
      'orders': orders.length,
      'configured': config.isNotEmpty,
    };
  }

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

  static Future<Map<String, dynamic>?> importBackup({String? localPath}) async {
    Uint8List? bytes;
    if (localPath != null) {
      bytes = await File(localPath).readAsBytes();
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['json'],
        withData: true, allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return null;
      bytes = result.files.single.bytes;
    }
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
