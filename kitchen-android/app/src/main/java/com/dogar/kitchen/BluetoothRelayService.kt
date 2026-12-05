package com.dogar.kitchen

import android.app.*
import android.bluetooth.*
import android.content.Intent
import android.os.Build
import android.os.IBinder
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.CopyOnWriteArraySet
import kotlin.concurrent.thread

class BluetoothRelayService : Service() {
    companion object {
        const val ACTION_SEND_TEST = "com.dogar.kitchen.SEND_TEST"
        private const val CHANNEL = "dogar_bt_network"
        private val SERVICE_UUID: UUID = UUID.fromString("7f4a1000-5c2b-4d8a-9c10-6e5b8d7a1000")
    }
    private val sockets = CopyOnWriteArraySet<BluetoothSocket>()
    private var adapter: BluetoothAdapter? = null
    @Volatile private var running = false
    private var role = "RELAY"
    private var targetMac = ""
    override fun onCreate() {
        super.onCreate()
        adapter = BluetoothAdapter.getDefaultAdapter()
        createChannel()
        startForeground(7, notification("Starting Bluetooth relay"))
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_SEND_TEST) {
            broadcastLine("{\"type\":\"TEST_KOT\",\"message\":\"Dogar Kitchen Bluetooth test\",\"time\":${System.currentTimeMillis()}}")
            return START_STICKY
        }
        role = intent?.getStringExtra("role") ?: role
        targetMac = intent?.getStringExtra("target_mac") ?: targetMac
        if (!running) {
            running = true
            startServer()
            if (targetMac.isNotBlank()) connectToNext(targetMac)
            updateNotification("$role Bluetooth relay active")
        }
        return START_STICKY
    }
    private fun startServer() {
        thread(name = "dogar-bt-server") {
            try {
                val server = adapter?.listenUsingRfcommWithServiceRecord("DogarKitchen", SERVICE_UUID) ?: return@thread
                while (running) {
                    val socket = server.accept()
                    sockets.add(socket)
                    updateNotification("Bluetooth link connected")
                    readLoop(socket)
                }
                server.close()
            } catch (_: Exception) { updateNotification("Bluetooth server waiting") }
        }
    }
    private fun connectToNext(mac: String) {
        thread(name = "dogar-bt-client") {
            try {
                val device = adapter?.getRemoteDevice(mac)
                val socket = device?.createRfcommSocketToServiceRecord(SERVICE_UUID)
                socket?.connect()
                if (socket != null) {
                    sockets.add(socket)
                    updateNotification("Connected to next floor")
                    readLoop(socket)
                }
            } catch (_: Exception) { updateNotification("Connect failed: check pairing and MAC") }
        }
    }
    private fun readLoop(socket: BluetoothSocket) {
        thread(name = "dogar-bt-reader") {
            try {
                val reader = BufferedReader(InputStreamReader(socket.inputStream))
                while (running && socket.isConnected) {
                    val line = reader.readLine() ?: break
                    forward(line, socket)
                }
            } catch (_: Exception) {
            } finally {
                sockets.remove(socket)
                try { socket.close() } catch (_: Exception) {}
                updateNotification("A Bluetooth link disconnected")
            }
        }
    }
    private fun forward(line: String, source: BluetoothSocket?) {
        sockets.forEach { target ->
            if (target !== source) {
                try {
                    val out: OutputStream = target.outputStream
                    out.write((line + "\n").toByteArray(Charsets.UTF_8))
                    out.flush()
                } catch (_: Exception) {
                    sockets.remove(target)
                    try { target.close() } catch (_: Exception) {}
                }
            }
        }
    }
    private fun broadcastLine(line: String) = forward(line, null)
    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "Dogar Bluetooth Network", NotificationManager.IMPORTANCE_LOW))
        }
    }
    private fun notification(message: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        return builder.setContentTitle("Dogar Kitchen").setContentText(message).setSmallIcon(android.R.drawable.stat_sys_data_bluetooth).build()
    }
    private fun updateNotification(message: String) {
        try { getSystemService(NotificationManager::class.java).notify(7, notification(message)) } catch (_: Exception) {}
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        running = false
        sockets.forEach { try { it.close() } catch (_: Exception) {} }
        sockets.clear()
        super.onDestroy()
    }
}
