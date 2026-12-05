import 'dart:convert';
import 'package:flutter/services.dart';

class DogarBluetoothKot {
  static const MethodChannel _channel = MethodChannel('com.dogarfoods.pos/bluetooth_kot');

  static Future<List<Map<String, String>>> pairedDevices() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('pairedDevices') ?? const [];
    return raw.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return {'name': map['name']?.toString() ?? 'Bluetooth device', 'address': map['address']?.toString() ?? ''};
    }).where((item) => item['address']!.isNotEmpty).toList();
  }

  static Future<void> sendKot({required String mac, required Map<String, dynamic> order}) async {
    await _channel.invokeMethod<bool>('sendKot', {
      'mac': mac,
      'payload': jsonEncode({'type': 'KOT', 'version': 1, 'sentAt': DateTime.now().toIso8601String(), 'order': order}),
    });
  }
}
