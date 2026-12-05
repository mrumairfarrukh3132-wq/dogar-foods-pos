package com.dogar.kitchen

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.widget.*

class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var mac: EditText
    private var role = "RELAY"
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24,24,24,24)
            gravity = Gravity.CENTER_HORIZONTAL
        }
        root.addView(TextView(this).apply { text = "DOGAR KITCHEN"; textSize = 26f; gravity = Gravity.CENTER; setPadding(0,0,0,12) })
        root.addView(TextView(this).apply { text = "Offline Bluetooth KOT Network"; textSize = 15f; gravity = Gravity.CENTER })
        val roles = RadioGroup(this).apply { orientation = RadioGroup.VERTICAL }
        roles.addView(RadioButton(this).apply { text = "Relay Phone (1st / 2nd / 3rd Floor)"; id = 101; isChecked = true })
        roles.addView(RadioButton(this).apply { text = "Kitchen Receiver (4th Floor)"; id = 102 })
        roles.setOnCheckedChangeListener { _, id -> role = if (id == 102) "KITCHEN" else "RELAY" }
        root.addView(roles)
        mac = EditText(this).apply { hint = "Next phone Bluetooth MAC (optional)"; textSize = 14f }
        root.addView(mac)
        val start = Button(this).apply { text = "Start Bluetooth Network" }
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
                putExtra("target_mac", mac.text.toString().trim())
            }
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
            status.text = "Service requested: $role"
        }
        root.addView(start)
        val send = Button(this).apply { text = "Send Test KOT Message" }
        send.setOnClickListener {
            val i = Intent(this, BluetoothRelayService::class.java).apply { action = BluetoothRelayService.ACTION_SEND_TEST }
            startService(i)
        }
        root.addView(send)
        status = TextView(this).apply { text = "Not connected"; textSize = 15f; setPadding(0,18,0,0) }
        root.addView(status)
        root.addView(TextView(this).apply {
            text = "Pair nearby phones in Android Bluetooth settings first. Enter the next phone MAC to connect toward the kitchen. This is an initial connection-test build; POS/KOT integration is a later step."
            textSize = 13f; setPadding(0,20,0,0)
        })
        setContentView(root)
        if (!hasPermissions()) requestNeededPermissions()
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
