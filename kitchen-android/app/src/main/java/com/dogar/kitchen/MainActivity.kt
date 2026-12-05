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
    private val role = BuildConfig.APP_ROLE

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24,24,24,24)
            gravity = Gravity.CENTER_HORIZONTAL
        }
        root.addView(TextView(this).apply { text = if (role == "KITCHEN") "DOGAR KITCHEN" else "DOGAR RELAY"; textSize = 26f; gravity = Gravity.CENTER; setPadding(0,0,0,12) })
        root.addView(TextView(this).apply { text = "Offline Bluetooth KOT Network"; textSize = 15f; gravity = Gravity.CENTER })
        mac = EditText(this).apply { hint = "Next floor phone Bluetooth MAC (optional)"; textSize = 14f }
        root.addView(mac)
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
                putExtra("target_mac", mac.text.toString().trim())
            }
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
            status.text = "Service start request bhej di gayi: $role"
        }
        root.addView(start)
        if (role == "KITCHEN") {
            root.addView(TextView(this).apply {
                text = "Kitchen KOT dashboard aur POS status integration abhi build aur field-test ka hissa hain. Is version ko final operational kitchen app na samjhein."
                textSize = 14f; setPadding(0,18,0,0)
            })
        } else {
            root.addView(TextView(this).apply {
                text = "Is phone ko relay ke taur par chalane ke liye Bluetooth pairing aur aglay floor ke phone ka MAC address configure karein."
                textSize = 14f; setPadding(0,18,0,0)
            })
        }
        status = TextView(this).apply { text = "Bluetooth service abhi start nahi hui"; textSize = 15f; setPadding(0,18,0,0) }
        root.addView(status)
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
