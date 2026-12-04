import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Local-only SQLite storage. Portable JSON snapshots are stored alongside it.
class PosOfflineStore {
  static const _folderName = 'Dogar POS';
  static const _backupFolder = 'Backups';
  static const _managedFolders = <String>[
    'Database', 'Backups', 'Daily Reports', 'Sales Reports', 'Item Reports',
    'Bills', 'KOT Records', 'Restaurant Logo', 'Exported Data', 'Restore History',
  ];

  static Database? _db;
  static Future<Database>? _opening;
  static Future<void> _backupQueue = Future<void>.value();

  static Future<Directory> dataDirectory() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/$_folderName');
    if (!await dir.exists()) await dir.create(recursive: true);
    for (final folder in _managedFolders) {
      final child = Directory('${dir.path}/$folder');
      if (!await child.exists()) await child.create(recursive: true);
    }

    // Preserve data from the previous JSON-only release. Never delete the source.
    final previous = Directory('${base.path}/RestaurantPOS');
    if (previous.path != dir.path && await previous.exists()) {
      for (final name in ['orders.json', 'configuration.json']) {
        final oldFile = File('${previous.path}/$name');
        final newFile = File('${dir.path}/Database/$name');
        if (await oldFile.exists() && !await newFile.exists()) {
          await oldFile.copy(newFile.path);
        }
      }
    }
    try {
      final externalBase = await getExternalStorageDirectory();
      if (externalBase != null) {
        for (final legacyName in ['RestaurantPOS', _folderName]) {
          final legacy = Directory('${externalBase.path}/$legacyName');
          if (await legacy.exists()) {
            for (final name in ['orders.json', 'configuration.json']) {
              final oldFile = File('${legacy.path}/$name');
              final newFile = File('${dir.path}/Database/$name');
              if (await oldFile.exists() && !await newFile.exists()) {
                await oldFile.copy(newFile.path);
              }
            }
          }
        }
      }
    } catch (_) {}
    return dir;
  }

  static Future<Database> _database() async {
    if (_db != null) return _db!;
    if (_opening != null) return _opening!;
    _opening = _openDatabase();
    try {
      _db = await _opening!;
      return _db!;
    } finally {
      _opening = null;
    }
  }

  static Future<Database> _openDatabase() async {
    final root = await dataDirectory();
    final path = '${root.path}/Database/dogar_pos.db';
    Future<Database> createFreshDatabase() => openDatabase(
      path,
      version: 1,
      onCreate: (database, version) async {
        await database.execute('CREATE TABLE app_config (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)');
        await database.execute('CREATE TABLE orders (local_id TEXT PRIMARY KEY, order_no INTEGER, created_at TEXT, payload TEXT NOT NULL)');
        await database.execute('CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      },
    );

    Database? candidate;
    try {
      candidate = await createFreshDatabase();
      await _migrateLegacyJson(candidate, root);
      return candidate;
    } catch (error) {
      // Close any partially opened handle before preserving the damaged database.
      try { await candidate?.close(); } catch (_) {}
      // Keep a copy of a damaged DB before attempting recovery. Never overwrite backups.
      final damaged = File(path);
      if (!await damaged.exists()) rethrow;
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final preservedPath = '$path.corrupt-$stamp';
      try {
        await damaged.rename(preservedPath);
        for (final suffix in ['-wal', '-shm']) {
          final sidecar = File('$path$suffix');
          if (await sidecar.exists()) await sidecar.rename('$preservedPath$suffix');
        }
      } catch (_) {
        rethrow;
      }
      final db = await createFreshDatabase();
      final recovered = await _restoreLatestValidBackupInto(db, root);
      if (recovered) {
        await db.insert('app_meta', {
          'key': 'legacy_json_migrated',
          'value': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await db.insert('app_meta', {
        'key': 'automatic_recovery',
        'value': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _migrateLegacyJson(db, root);
      return db;
    }
  }

  static Future<bool> _restoreLatestValidBackupInto(Database db, Directory root) async {
    final dir = Directory('${root.path}/$_backupFolder');
    if (!await dir.exists()) return false;
    final files = await dir.list().where((e) => e is File && e.path.endsWith('.json')).cast<File>().toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final file in files) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map ||
            (decoded['format'] != 'dogar-pos-backup-v1' && decoded['format'] != 'restaurant-pos-backup-v1') ||
            decoded['orders'] is! List) continue;
        final config = Map<String, dynamic>.from(decoded)
          ..remove('format')
          ..remove('createdAt')
          ..remove('orders')
          ..remove('sourceDataFolder');
        if (config.isNotEmpty) {
          await db.insert('app_config', {'id': 1, 'payload': jsonEncode(config)}, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        final batch = db.batch();
        final rows = decoded['orders'] as List;
        for (var i = 0; i < rows.length; i++) {
          final row = Map<String, dynamic>.from(rows[i] as Map);
          final localId = row['localId']?.toString() ?? 'recovered-$i-${row['no'] ?? 0}';
          batch.insert('orders', {
            'local_id': localId,
            'order_no': (row['no'] as num?)?.toInt() ?? 0,
            'created_at': row['createdAt']?.toString() ?? '',
            'payload': jsonEncode(row),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
        return true;
      } catch (_) {
        // A damaged/incomplete backup is skipped; try the next older verified file.
      }
    }
    return false;
  }

  static Future<void> _migrateLegacyJson(Database db, Directory root) async {
    final migrated = await db.query('app_meta', where: 'key = ?', whereArgs: ['legacy_json_migrated'], limit: 1);
    if (migrated.isNotEmpty) return;

    var migrationComplete = true;
    final configFile = File('${root.path}/Database/configuration.json');
    if (await configFile.exists()) {
      try {
        final value = jsonDecode(await configFile.readAsString());
        if (value is Map) {
          await db.insert('app_config', {'id': 1, 'payload': jsonEncode(value)}, conflictAlgorithm: ConflictAlgorithm.replace);
        } else {
          migrationComplete = false;
        }
      } catch (_) {
        migrationComplete = false;
      }
    }

    final ordersFile = File('${root.path}/Database/orders.json');
    if (await ordersFile.exists()) {
      try {
        final value = jsonDecode(await ordersFile.readAsString());
        if (value is List) {
          final batch = db.batch();
          for (var i = 0; i < value.length; i++) {
            final row = Map<String, dynamic>.from(value[i] as Map);
            final localId = row['localId']?.toString() ?? 'legacy-$i-${row['no'] ?? 0}';
            batch.insert('orders', {
              'local_id': localId,
              'order_no': (row['no'] as num?)?.toInt() ?? 0,
              'created_at': row['createdAt']?.toString() ?? '',
              'payload': jsonEncode(row),
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        } else {
          migrationComplete = false;
        }
      } catch (_) {
        migrationComplete = false;
      }
    }
    // Do not mark a failed migration as complete; retry next launch and retain source JSON.
    if (migrationComplete) {
      await db.insert('app_meta', {'key': 'legacy_json_migrated', 'value': DateTime.now().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  static Future<void> saveConfiguration(Map<String, dynamic> config) async {
    final db = await _database();
    await db.insert('app_config', {'id': 1, 'payload': jsonEncode(config)}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<Map<String, dynamic>> loadConfiguration() async {
    final db = await _database();
    final rows = await db.query('app_config', where: 'id = ?', whereArgs: [1], limit: 1);
    if (rows.isEmpty) return {};
    final value = jsonDecode(rows.first['payload'] as String);
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  static Future<List<Map<String, dynamic>>> loadOrders() async {
    final db = await _database();
    final rows = await db.query('orders', orderBy: 'created_at DESC');
    return rows.map((row) => Map<String, dynamic>.from(jsonDecode(row['payload'] as String) as Map)).toList();
  }

  static Future<void> saveOrders(List<Map<String, dynamic>> orders) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.delete('orders');
      final batch = txn.batch();
      for (var i = 0; i < orders.length; i++) {
        final row = orders[i];
        final localId = row['localId']?.toString() ?? 'row-$i-${row['no'] ?? 0}';
        batch.insert('orders', {
          'local_id': localId,
          'order_no': (row['no'] as num?)?.toInt() ?? 0,
          'created_at': row['createdAt']?.toString() ?? '',
          'payload': jsonEncode(row),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  // Internet/cloud sync is intentionally removed from this offline-only build.
  static Future<bool> get cloudSyncEnabled async => false;
  static Future<void> setCloudSyncEnabled(bool enabled) async {}
  static Future<int> syncPending() async => 0;

  /// Serializes backup writes so timer and user-triggered snapshots cannot collide.
  static Future<File> createAutomaticBackup(Map<String, dynamic> snapshot) {
    final result = Completer<File>();
    final queued = _backupQueue.then((_) async {
      try {
        result.complete(await _writeAutomaticBackup(snapshot));
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    _backupQueue = queued;
    return result.future;
  }

  /// Writes a timestamped, verified local snapshot. Keeps the newest 30 copies.
  static Future<File> _writeAutomaticBackup(Map<String, dynamic> snapshot) async {
    final root = await dataDirectory();
    final dir = Directory('${root.path}/$_backupFolder');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch.toString();
    final file = File('${dir.path}/dogar-pos-auto-$stamp.json');
    final temp = File('${file.path}.tmp');
    final payload = <String, dynamic>{
      'format': 'dogar-pos-backup-v1',
      'createdAt': DateTime.now().toIso8601String(),
      ...snapshot,
    };
    await temp.writeAsString(const JsonEncoder.withIndent('  ').convert(payload), flush: true);
    final decoded = jsonDecode(await temp.readAsString());
    if (decoded is! Map ||
        decoded['format'] != 'dogar-pos-backup-v1' ||
        decoded['orders'] is! List ||
        decoded['createdAt'] is! String) {
      throw Exception('Automatic backup verification failed: required data is missing.');
    }
    await temp.rename(file.path);
    if (!await file.exists() || await file.length() == 0) {
      throw Exception('Backup final file device par verify nahi hui.');
    }
    final finalDecoded = jsonDecode(await file.readAsString());
    if (finalDecoded is! Map ||
        finalDecoded['format'] != 'dogar-pos-backup-v1' ||
        finalDecoded['orders'] is! List ||
        finalDecoded['createdAt'] is! String) {
      throw Exception('Final backup file verification failed.');
    }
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
    final items = <Map<String, dynamic>>[];
    for (final file in files) {
      items.add({
        'name': file.uri.pathSegments.last,
        'path': file.path,
        'size': await file.length(),
        'modified': (await file.lastModified()).toIso8601String(),
      });
    }
    items.sort((a, b) => (b['modified'] as String).compareTo(a['modified'] as String));
    return items;
  }

  static Future<void> deleteAutomaticBackup(String path) async {
    final root = await dataDirectory();
    final backupRoot = Directory('${root.path}/$_backupFolder').absolute.path;
    final target = File(path).absolute;
    if (!target.path.startsWith('$backupRoot/')) {
      throw Exception('Sirf Dogar POS backup folder ki file delete ki ja sakti hai.');
    }
    if (await target.exists()) await target.delete();
  }

  static Future<bool> exportCsv(String fileName, String csv) async {
    final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Dogar POS report',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['csv'],
      bytes: bytes,
    );
    return savedPath != null;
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
      dialogTitle: 'Save Dogar POS backup',
      fileName: 'dogar-pos-backup-${DateTime.now().millisecondsSinceEpoch}.json',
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
         decoded['format'] != 'dogar-pos-backup-v1') ||
        decoded['orders'] is! List) {
      throw Exception('Ye valid Dogar POS backup file nahi hai.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  static Future<void> restoreOrders(List<Map<String, dynamic>> orders) =>
      saveOrders(orders);
}
