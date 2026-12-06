package com.dogarfoods.pos

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.UUID
import kotlin.concurrent.thread

// Bluetooth KOT bridge: RFCOMM connection and kitchen status listener.
class MainActivity : FlutterActivity() {
    private val channelName = "com.dogarfoods.pos/bluetooth_kot"
    private val eventName = "com.dogarfoods.pos/bluetooth_kot_events"
    private val serviceUuid = UUID.fromString("7f4a1000-5c2b-4d8a-9c10-6e5b8d7a1000")
    @Volatile private var liveSocket: BluetoothSocket? = null
    @Volatile private var liveMac: String? = null
    @Volatile private var eventSink: EventChannel.EventSink? = null
    private val socketLock = Any()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 31 &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), 77)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventName).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { eventSink = events; flushPendingStatuses() }
            override fun onCancel(arguments: Any?) { eventSink = null }
        })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "pairedDevices" -> {
                    try {
                        val adapter = BluetoothAdapter.getDefaultAdapter()
                        if (adapter == null) { result.error("NO_BLUETOOTH", "Bluetooth is not supported", null); return@setMethodCallHandler }
                        if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                            result.error("NO_PERMISSION", "Bluetooth permission allow karein aur dobara try karein", null); return@setMethodCallHandler
                        }
                        result.success(adapter.bondedDevices.map { mapOf("name" to (it.name ?: "Bluetooth device"), "address" to it.address) })
                    } catch (e: Exception) { result.error("PAIRED_DEVICES_FAILED", e.message, null) }
                }
                "sendKot" -> {
                    val mac = call.argument<String>("mac")?.trim().orEmpty()
                    val payload = call.argument<String>("payload").orEmpty()
                    if (mac.isBlank() || payload.isBlank()) { result.error("INVALID_ARGS", "Device aur KOT data required", null); return@setMethodCallHandler }
                    if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                        result.error("NO_PERMISSION", "Bluetooth Connect permission allow karein", null); return@setMethodCallHandler
                    }
                    thread(name = "dogar-pos-kot-send") {
                        try {
                            val adapter = BluetoothAdapter.getDefaultAdapter() ?: throw IllegalStateException("Bluetooth unavailable")
                            if (!adapter.isEnabled) throw IllegalStateException("Bluetooth ON karein")
                            val socket = synchronized(socketLock) {
                                val existing = liveSocket
                                if (existing != null && existing.isConnected && liveMac == mac) {
                                    existing
                                } else {
                                    try { existing?.close() } catch (_: Exception) {}
                                    val created = adapter.getRemoteDevice(mac).createRfcommSocketToServiceRecord(serviceUuid)
                                    adapter.cancelDiscovery()
                                    created.connect()
                                    liveSocket = created
                                    liveMac = mac
                                    listenForKitchenStatus(created)
                                    created
                                }
                            }
                            socket.outputStream.write((payload + "\n").toByteArray(Charsets.UTF_8))
                            socket.outputStream.flush()
                            runOnUiThread { result.success(true) }
                        } catch (e: Exception) {
                            synchronized(socketLock) { try { liveSocket?.close() } catch (_: Exception) {}; liveSocket = null; liveMac = null }
                            runOnUiThread { result.error("KOT_SEND_FAILED", e.message ?: "Bluetooth send failed", null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun listenForKitchenStatus(socket: BluetoothSocket) {
        thread(name = "dogar-pos-kot-status") {
            try {
                val reader = BufferedReader(InputStreamReader(socket.inputStream))
                while (socket.isConnected) {
                    val line = reader.readLine() ?: break
                    try {
                        val json = JSONObject(line)
                        if (json.optString("type") == "KOT_STATUS") {
                            val data = mapOf(
                                "orderId" to json.optString("orderId"),
                                "orderNo" to json.optInt("orderNo"),
                                "status" to json.optString("status"),
                                "updatedAt" to json.optString("updatedAt"),
                                "note" to json.optString("note")
                            )
                            val saved = JSONObject().apply {
                                put("orderId", data["orderId"])
                                put("orderNo", data["orderNo"])
                                put("status", data["status"])
                                put("updatedAt", data["updatedAt"])
                                put("note", data["note"])
                            }.toString()
                            getSharedPreferences("dogar_kot_status_queue", MODE_PRIVATE).edit()
                                .putString(data["orderId"].toString(), saved).apply()
                            runOnUiThread { flushPendingStatuses() }
                        }
                    } catch (_: Exception) {}
                }
            } catch (_: Exception) {
            } finally {
                synchronized(socketLock) {
                    if (liveSocket === socket) { liveSocket = null; liveMac = null }
                }
            }
        }
    }

    private fun flushPendingStatuses() {
        val sink = eventSink ?: return
        val prefs = getSharedPreferences("dogar_kot_status_queue", MODE_PRIVATE)
        prefs.all.forEach { (key, value) ->
            if (value is String) {
                try {
                    val json = JSONObject(value)
                    sink.success(mapOf(
                        "orderId" to json.optString("orderId"),
                        "orderNo" to json.optInt("orderNo"),
                        "status" to json.optString("status"),
                        "updatedAt" to json.optString("updatedAt"),
                        "note" to json.optString("note")
                    ))
                    prefs.edit().remove(key).apply()
                } catch (_: Exception) {}
            }
        }
    }

    override fun onDestroy() {
        try { liveSocket?.close() } catch (_: Exception) {}
        liveSocket = null
        super.onDestroy()
    }
}
