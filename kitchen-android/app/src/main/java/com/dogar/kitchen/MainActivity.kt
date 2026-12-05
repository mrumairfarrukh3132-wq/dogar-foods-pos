package com.dogar.kitchen

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.widget.*
import org.json.JSONObject

class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var mac: EditText
    private lateinit var kotList: LinearLayout
    private val role = BuildConfig.APP_ROLE
    private var receiverRegistered = false
    private val displayedKotIds = mutableSetOf<String>()
    private val kotReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val raw = intent?.getStringExtra("payload") ?: return
            showKot(raw)
        }
    }

    private fun showKot(raw: String) {
        try {
            val root = JSONObject(raw)
            val order = root.optJSONObject("order") ?: return
            val id = order.optString("localId", "kot-" + order.optInt("no"))
            if (!displayedKotIds.add(id)) return
            val no = order.optInt("no")
            val items = order.optJSONObject("items")
            val lines = if (items == null) "" else items.keys().asSequence().map { key -> "${items.optInt(key)} × $key" }.joinToString("\n")
            val currentStatus = getSharedPreferences("dogar_kot_queue", MODE_PRIVATE).getString("status_$id", "Received") ?: "Received"
            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(16,16,16,16)
                setBackgroundColor(0xFFFFF3E0.toInt())
            }
            card.addView(TextView(this).apply {
                text = "KOT #$no\n${order.optString("type")} • ${order.optString("hall")} • Table ${order.optString("table")}\nOrder Taker: ${order.optString("served")}\n$lines"
                textSize = 17f
            })
            val statusLabel = TextView(this).apply {
                text = "STATUS: $currentStatus"
                textSize = 16f
                setPadding(0,12,0,8)
            }
            card.addView(statusLabel)
            val actions = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            listOf("Preparing", "Ready", "Served").forEach { nextStatus ->
                actions.addView(Button(this).apply {
                    text = nextStatus
                    textSize = 9f
                    setPadding(2,4,2,4)
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                    setOnClickListener {
                        val update = JSONObject().apply {
                            put("type", "KOT_STATUS")
                            put("orderId", id)
                            put("orderNo", no)
                            put("status", nextStatus)
                            put("updatedAt", System.currentTimeMillis().toString())
                        }.toString()
                        getSharedPreferences("dogar_kot_queue", MODE_PRIVATE).edit().putString("status_$id", nextStatus).apply()
                        statusLabel.text = "STATUS: $nextStatus • POS ko bhej diya ja raha hai"
                        val serviceIntent = Intent(this@MainActivity, BluetoothRelayService::class.java).apply {
                            action = BluetoothRelayService.ACTION_SEND_STATUS
                            putExtra("payload", update)
                        }
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(serviceIntent) else startService(serviceIntent)
                    }
                })
            }
            card.addView(actions)
            kotList.addView(card, 0)
            kotList.addView(TextView(this).apply { text = " "; textSize = 8f }, 1)
            status.text = "New KOT #$no received"
        } catch (_: Exception) { }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(20,20,20,16)
            gravity = Gravity.CENTER_HORIZONTAL
        }
        root.addView(TextView(this).apply { text = if (role == "KITCHEN") "DOGAR KITCHEN" else "DOGAR RELAY"; textSize = 26f; gravity = Gravity.CENTER; setPadding(0,0,0,10) })
        root.addView(TextView(this).apply { text = "Offline Bluetooth KOT Network"; textSize = 15f; gravity = Gravity.CENTER })
        mac = EditText(this).apply { hint = "Next floor paired phone MAC (relay only)"; textSize = 14f }
        if (role == "RELAY") root.addView(mac)
        val start = Button(this).apply { text = if (role == "KITCHEN") "Start Kitchen Receiver" else "Start Relay" }
        start.setOnClickListener {
            if (!hasPermissions()) { requestNeededPermissions(); return@setOnClickListener }
            val adapter = BluetoothAdapter.getDefaultAdapter()
            if (adapter == null) { status.text = "Bluetooth not supported"; return@setOnClickListener }
            if (!adapter.isEnabled) {
                startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                status.text = "Bluetooth ON karein, phir Start dabayein"
                return@setOnClickListener
            }
            val i = Intent(this, BluetoothRelayService::class.java).apply {
                putExtra("role", role)
                putExtra("target_mac", if (role == "RELAY") mac.text.toString().trim() else "")
            }
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
            status.text = "Receiver start ho raha hai • Bluetooth ON rakhein"
        }
        root.addView(start)
        status = TextView(this).apply { text = "Bluetooth service abhi start nahi hui"; textSize = 14f; setPadding(0,12,0,12) }
        root.addView(status)
        if (role == "KITCHEN") {
            root.addView(TextView(this).apply { text = "RECEIVED KOT ORDERS"; textSize = 18f; setPadding(0,8,0,8) })
            val scroll = ScrollView(this)
            kotList = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
            scroll.addView(kotList)
            root.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        } else {
            root.addView(TextView(this).apply {
                text = "Relay phone: paired next-floor phone ka MAC address likhein. Is phone ko hamesha power aur Bluetooth ON ke sath rakhein."
                textSize = 13f; setPadding(0,12,0,0)
            })
        }
        setContentView(root)
        if (role == "KITCHEN") {
            getSharedPreferences("dogar_kot_queue", MODE_PRIVATE).all
                .filterKeys { !it.startsWith("status_") }.values.filterIsInstance<String>()
                .forEach { showKot(it) }
            intent?.getStringExtra("payload")?.let { showKot(it) }
        }
        if (!hasPermissions()) requestNeededPermissions()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (role == "KITCHEN") intent?.getStringExtra("payload")?.let { showKot(it) }
    }

    override fun onResume() {
        super.onResume()
        if (role == "KITCHEN" && !receiverRegistered) {
            val filter = IntentFilter(BluetoothRelayService.ACTION_KOT_RECEIVED)
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(kotReceiver, filter, Context.RECEIVER_NOT_EXPORTED) else registerReceiver(kotReceiver, filter)
            receiverRegistered = true
        }
    }

    override fun onPause() {
        if (receiverRegistered) {
            unregisterReceiver(kotReceiver)
            receiverRegistered = false
        }
        super.onPause()
    }

    private fun hasPermissions(): Boolean {
        if (Build.VERSION.SDK_INT < 31) return true
        return checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestNeededPermissions() {
        if (Build.VERSION.SDK_INT >= 31) requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.POST_NOTIFICATIONS), 44)
    }
}
