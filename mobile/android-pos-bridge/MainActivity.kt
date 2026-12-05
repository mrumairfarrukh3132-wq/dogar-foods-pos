package com.dogarfoods.pos

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val channelName = "com.dogarfoods.pos/bluetooth_kot"
    private val serviceUuid = UUID.fromString("7f4a1000-5c2b-4d8a-9c10-6e5b8d7a1000")

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 31 &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), 77)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "pairedDevices" -> {
                    try {
                        val adapter = BluetoothAdapter.getDefaultAdapter()
                        if (adapter == null) { result.error("NO_BLUETOOTH", "Bluetooth is not supported", null); return@setMethodCallHandler }
                        if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                            result.error("NO_PERMISSION", "Bluetooth permission allow karein aur dobara try karein", null); return@setMethodCallHandler
                        }
                        val devices = adapter.bondedDevices.map { mapOf("name" to (it.name ?: "Bluetooth device"), "address" to it.address) }
                        result.success(devices)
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
                        var socket: BluetoothSocket? = null
                        try {
                            val adapter = BluetoothAdapter.getDefaultAdapter() ?: throw IllegalStateException("Bluetooth unavailable")
                            if (!adapter.isEnabled) throw IllegalStateException("Bluetooth ON karein")
                            socket = adapter.getRemoteDevice(mac).createRfcommSocketToServiceRecord(serviceUuid)
                            adapter.cancelDiscovery()
                            socket.connect()
                            socket.outputStream.write((payload + "\n").toByteArray(Charsets.UTF_8))
                            socket.outputStream.flush()
                            socket.close()
                            runOnUiThread { result.success(true) }
                        } catch (e: Exception) {
                            try { socket?.close() } catch (_: Exception) {}
                            runOnUiThread { result.error("KOT_SEND_FAILED", e.message ?: "Bluetooth send failed", null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
