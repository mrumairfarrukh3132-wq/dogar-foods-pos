package com.dogar.kitchen

import android.app.*
import android.bluetooth.*
import android.content.Intent
import android.media.AudioAttributes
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
        const val ACTION_SEND_STATUS = "com.dogar.kitchen.SEND_STATUS"
        const val ACTION_KOT_RECEIVED = "com.dogar.kitchen.KOT_RECEIVED"
        private const val CHANNEL = "dogar_kot_alerts_v2"
        private val SERVICE_UUID: UUID = UUID.fromString("7f4a1000-5c2b-4d8a-9c10-6e5b8d7a1000")
    }
    private val sockets = CopyOnWriteArraySet<BluetoothSocket>()
    private val seen = CopyOnWriteArraySet<String>()
    private var adapter: BluetoothAdapter? = null
    @Volatile private var running = false
    private var role = "RELAY"
    private var targetMac = ""

    override fun onCreate() {
        super.onCreate()
        adapter = BluetoothAdapter.getDefaultAdapter()
        createChannel()
        startForeground(7, serviceNotification("Bluetooth network starting"))
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_SEND_STATUS) {
            val payload = intent.getStringExtra("payload")
            if (!payload.isNullOrBlank()) broadcastLine(payload)
            return START_STICKY
        }
        if (intent?.action == ACTION_SEND_TEST) {
            broadcastLine("{\"type\":\"TEST_KOT\",\"message\":\"Dogar Bluetooth test\",\"time\":${System.currentTimeMillis()}}")
            return START_STICKY
        }
        role = intent?.getStringExtra("role") ?: role
        targetMac = intent?.getStringExtra("target_mac") ?: targetMac
        if (!running) {
            running = true
            startServer()
            if (targetMac.isNotBlank()) connectToNext(targetMac)
            updateServiceNotification("$role Bluetooth network active")
        }
        return START_STICKY
    }

    private fun startServer() {
        thread(name = "dogar-bt-server") {
            var server: BluetoothServerSocket? = null
            try {
                server = adapter?.listenUsingRfcommWithServiceRecord("DogarKitchen", SERVICE_UUID)
                while (running) {
                    val socket = server?.accept() ?: break
                    sockets.add(socket)
                    updateServiceNotification("Bluetooth device connected")
                    readLoop(socket)
                }
            } catch (_: Exception) { updateServiceNotification("Bluetooth receiver waiting") }
            finally { try { server?.close() } catch (_: Exception) {} }
        }
    }

    private fun connectToNext(mac: String) {
        thread(name = "dogar-bt-client") {
            while (running) {
                var socket: BluetoothSocket? = null
                try {
                    val device = adapter?.getRemoteDevice(mac) ?: throw IllegalStateException("Bluetooth device unavailable")
                    val connected = device.createRfcommSocketToServiceRecord(SERVICE_UUID)
                    socket = connected
                    connected.connect()
                    sockets.add(connected)
                    updateServiceNotification("Next floor connected")
                    readLoop(connected)
                    while (running && connected.isConnected && !connected.isClosed) {
                        Thread.sleep(1000)
                    }
                } catch (_: Exception) {
                    updateServiceNotification("Next floor reconnecting; check Bluetooth pairing")
                } finally {
                    if (socket != null) {
                        sockets.remove(socket)
                        try { socket.close() } catch (_: Exception) {}
                    }
                }
                if (running) Thread.sleep(3000)
            }
        }
    }

    private fun readLoop(socket: BluetoothSocket) {
        thread(name = "dogar-bt-reader") {
            try {
                val reader = BufferedReader(InputStreamReader(socket.inputStream))
                while (running && socket.isConnected) {
                    val line = reader.readLine() ?: break
                    handleIncoming(line)
                    forward(line, socket)
                }
            } catch (_: Exception) {
            } finally {
                sockets.remove(socket)
                try { socket.close() } catch (_: Exception) {}
                if (running) updateServiceNotification("Bluetooth link disconnected")
            }
        }
    }

    private fun handleIncoming(line: String) {
        if (role != "KITCHEN") return
        try {
            val json = org.json.JSONObject(line)
            if (json.optString("type") != "KOT") return
            val order = json.optJSONObject("order") ?: return
            val id = order.optString("localId", "kot-${order.optInt("no")}")
            if (!seen.add(id)) return
            val number = order.optInt("no")
            val table = order.optString("table", "—")
            val detail = "${order.optString("hall")} • Table $table • ${order.optString("branch")}"
            val items = order.optJSONObject("items")
            val itemText = if (items == null) "" else items.keys().asSequence().map { key -> "${items.optInt(key)} × $key" }.joinToString(", ")
            val body = "$detail | $itemText"
            getSharedPreferences("dogar_kot_queue", MODE_PRIVATE).edit().putString(id, line).apply()
            val notificationId = id.hashCode() and 0x7fffffff
            val openKitchen = Intent(this, MainActivity::class.java).putExtra("payload", line)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            val pending = PendingIntent.getActivity(this, notificationId, openKitchen, pendingFlags)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
            val n = builder.setContentTitle("New KOT #$number")
                .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body))
                .setSmallIcon(android.R.drawable.ic_dialog_info).setContentIntent(pending).setAutoCancel(true).build()
            getSystemService(NotificationManager::class.java).notify(notificationId, n)
            sendBroadcast(Intent(ACTION_KOT_RECEIVED).setPackage(packageName).putExtra("payload", line))
            val receivedStatus = org.json.JSONObject().apply {
                put("type", "KOT_STATUS")
                put("orderId", id)
                put("orderNo", number)
                put("status", "Received")
                put("updatedAt", System.currentTimeMillis().toString())
            }.toString()
            broadcastLine(receivedStatus)
        } catch (_: Exception) { }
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
            val channel = NotificationChannel(CHANNEL, "New Kitchen KOT", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "New order alerts from Dogar POS"
                enableVibration(true)
                setSound(android.provider.Settings.System.DEFAULT_NOTIFICATION_URI,
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun serviceNotification(message: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        return builder.setContentTitle("Dogar Bluetooth").setContentText(message)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth).build()
    }
    private fun updateServiceNotification(message: String) {
        try { getSystemService(NotificationManager::class.java).notify(7, serviceNotification(message)) } catch (_: Exception) {}
    }

    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        running = false
        sockets.forEach { try { it.close() } catch (_: Exception) {} }
        sockets.clear()
        super.onDestroy()
    }
}