import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

/// Durable local-first order store. Local writes always succeed independently
/// of network availability; cloud upload is deliberately gated until a
/// dedicated Dogar Firebase project is configured.
class PosOfflineStore {
  static const _ordersKey = 'dogar_pos_orders_v2';
  static const _cloudEnabledKey = 'dogar_pos_cloud_sync_enabled';
  static const _configKey = 'dogar_pos_config_v1';

  static Future<void> saveConfiguration(Map<String, dynamic> config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_configKey, jsonEncode(config));
  }

  static Future<Map<String, dynamic>> loadConfiguration() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_configKey);
    if (raw == null) return {};
    try { return Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) { return {}; }
  }

  static Future<List<Map<String, dynamic>>> loadOrders() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_ordersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveOrders(List<Map<String, dynamic>> orders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ordersKey, jsonEncode(orders));
    await syncPending();
  }

  static Future<bool> get cloudSyncEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_cloudEnabledKey) ?? true;
  }

  static Future<void> setCloudSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cloudEnabledKey, enabled);
    if (enabled) await syncPending();
  }

  static Future<int> syncPending() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_cloudEnabledKey) ?? true)) return 0;
    if (Firebase.apps.isEmpty) return 0;

    // The existing source currently points at the Committee Plus Firebase
    // project. Never upload restaurant/customer data to that unrelated project.
    final projectId = Firebase.app().options.projectId;
    if (projectId == 'committee-plus' || projectId.isEmpty) return 0;

    final rows = await loadOrders();
    var synced = 0;
    for (final row in rows) {
      final id = (row['localId'] ?? '').toString();
      if (id.isEmpty || row['syncStatus'] == 'synced') continue;
      try {
        final document = FirebaseFirestore.instance.collection('dogar_pos_orders').doc(id);
        await document.set(row, SetOptions(merge: true));
        await document.get(const GetOptions(source: Source.server));
        row['syncStatus'] = 'synced';
        synced++;
      } catch (_) {
        // Keep the order locally queued; next app start/save retries it.
      }
    }
    await prefs.setString(_ordersKey, jsonEncode(rows));
    return synced;
  }

  static Future<bool> exportBackup(Map<String, dynamic> snapshot) async {
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert({
      'format': 'dogar-pos-backup-v1',
      'createdAt': DateTime.now().toIso8601String(),
      ...snapshot,
    })));
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Dogar POS backup',
      fileName: 'dogar-pos-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: bytes,
    );
    return savedPath != null;
  }

  static Future<Map<String, dynamic>?> importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final bytes = result.files.single.bytes;
    if (bytes == null) throw Exception('Backup file read nahi ho saki.');
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'dogar-pos-backup-v1') {
      throw Exception('Ye valid Dogar POS backup file nahi hai.');
    }
    return decoded;
  }

  static Future<void> restoreOrders(List<Map<String, dynamic>> orders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ordersKey, jsonEncode(orders));
  }
}
