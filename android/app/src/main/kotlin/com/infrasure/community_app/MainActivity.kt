package com.infrasure.community_app

import android.app.ActivityManager
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * UPI intent payments: lists the phone's UPI apps and hands a upi://pay link to the one the user picks.
 * Launcher: Infrasure's icon, or the connected client's when this APK has one made from the client's current ERP
 * logo (tool/sync_client_icons.py bakes them in as activity-aliases). The app only says which one it wants
 * ("setLauncherIcon"); resetLauncher switches, and only while the app is in the background.
 * Biometric unlock (local_auth) needs a FragmentActivity; a keystore key per society notices new fingerprints / faces.
 */
class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null

    // The UPI app's answer comes back here (registered before the activity starts, as the Activity Result API needs).
    private val upiLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        val r = pending ?: return@registerForActivityResult
        pending = null
        r.success(responseOf(res.data))
    }

    // "Use phone PIN": the system's own screen-lock check answers here.
    private var pinPending: MethodChannel.Result? = null
    private val pinLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        val r = pinPending ?: return@registerForActivityResult
        pinPending = null
        r.success(res.resultCode == RESULT_OK)
    }

    /** True when the PIN / pattern / password was confirmed, false if not, null when the phone has no screen lock. */
    @Suppress("DEPRECATION") // BiometricPrompt has no PIN-only mode before Android 11; this works on every version
    private fun confirmPin(reason: String?, result: MethodChannel.Result) {
        val i = getSystemService(KeyguardManager::class.java)?.createConfirmDeviceCredentialIntent(reason, null)
        if (i == null) return result.success(null)
        pinPending?.success(false)
        pinPending = result
        try {
            pinLauncher.launch(i)
        } catch (e: ActivityNotFoundException) {
            pinPending = null
            result.success(null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/upi").setMethodCallHandler { call, result ->
            when (call.method) {
                "listUpiApps" -> result.success(listUpiApps())
                "startPayment" -> startPayment(call.argument<String>("package"), call.argument<String>("uri"), result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/biokey").setMethodCallHandler { call, result ->
            if (call.method == "pin") return@setMethodCallHandler confirmPin(call.argument<String>("reason"), result)
            val id = call.argument<String>("id")
            if (id == null) {
                result.error("bad_request", "No society id", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "create" -> result.success(createBioKey(id))
                "state" -> result.success(bioKeyState(id))
                "delete" -> {
                    deleteBioKey(id)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        launcher = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/launcher")
        launcher!!.setMethodCallHandler { call, result ->
            if (call.method == "setRecentsColor") {
                val color = (call.argument<Number>("color") ?: 0).toInt() or 0xFF000000.toInt() // the card must be opaque
                getSharedPreferences("launcher", MODE_PRIVATE).edit().putInt("recents", color).apply()
                applyRecentsColor()
                result.success(null)
            } else if (call.method == "setLauncherIcon") {
                // "Infrasure" or a baked-in client alias; applied when the app next goes to the background (onStop).
                val wanted = (call.argument<String>("alias") ?: "Infrasure").removePrefix("Launcher")
                getSharedPreferences("launcher", MODE_PRIVATE).edit().putString("icon", if (wanted in launcherBrands) wanted else "Infrasure").apply()
                result.success(null)
            } else if (call.method == "pinShortcut") {
                result.success(pinShortcut(call.argument("id"), call.argument("label"), call.argument("logo")))
            } else if (call.method == "disableShortcut") {
                val id = call.argument<String>("id")
                if (id != null) ShortcutManagerCompat.disableShortcuts(this, listOf("society_$id"), "Sign in again in Infrasure")
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    // --- home-screen shortcut for a society without a launcher icon in this APK ---
    /** Asks the launcher to pin a shortcut that opens the app, with [logo] (a downloaded society logo) as its icon. */
    private fun pinShortcut(id: String?, label: String?, logo: String?): Boolean {
        if (id == null || label == null || logo == null || !ShortcutManagerCompat.isRequestPinShortcutSupported(this)) return false
        // Only a logo the app downloaded itself (path_provider's documents folder, logos/).
        val logos = File(dataDir, "app_flutter/logos").canonicalPath + File.separator
        val file = File(logo)
        if (!file.canonicalPath.startsWith(logos)) return false
        val bmp = BitmapFactory.decodeFile(file.path) ?: return false
        val shortcut = ShortcutInfoCompat.Builder(this, "society_$id")
            .setShortLabel(label.take(25))
            .setLongLabel(label)
            .setIcon(IconCompat.createWithAdaptiveBitmap(adaptiveIcon(bmp)))
            .setIntent(Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN))
            .build()
        return try {
            ShortcutManagerCompat.requestPinShortcut(this, shortcut, null)
        } catch (e: IllegalStateException) {
            false // the app is not in front
        }
    }

    /**
     * A 108dp adaptive-icon layer: the logo inside the safe zone, on the colour of its own edge (a tile logo) or white
     * (a mark on a clear background).
     */
    private fun adaptiveIcon(logo: Bitmap): Bitmap {
        val size = 432
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        var r = 0L; var g = 0L; var b = 0L; var n = 0L
        val w = logo.width; val h = logo.height
        for (i in 0 until 64) { // samples a ring 12% in from the edge
            val t = i / 64.0 * 2 * Math.PI
            val x = (w / 2 + Math.cos(t) * w * .38).toInt().coerceIn(0, w - 1)
            val y = (h / 2 + Math.sin(t) * h * .38).toInt().coerceIn(0, h - 1)
            val p = logo.getPixel(x, y)
            if (Color.alpha(p) > 240) { r += Color.red(p); g += Color.green(p); b += Color.blue(p); n++ }
        }
        canvas.drawColor(if (n > 48) Color.rgb((r / n).toInt(), (g / n).toInt(), (b / n).toInt()) else Color.WHITE)
        val side = size * 60 / 108 // inside the 66dp safe zone
        val left = (size - side) / 2
        canvas.drawBitmap(logo, null, Rect(left, left, left + side, left + side), Paint(Paint.FILTER_BITMAP_FLAG))
        return out
    }

    /** The launcher aliases in the manifest (".LauncherInfrasure" -> "Infrasure"), Infrasure, the one in use, first. */
    private val launcherBrands: List<String> by lazy {
        val pkg = MainActivity::class.java.name.substringBeforeLast('.')
        val flags = PackageManager.GET_ACTIVITIES or PackageManager.MATCH_DISABLED_COMPONENTS
        val info = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, flags)
        }
        info.activities.orEmpty().map { it.name }.filter { it.startsWith("$pkg.Launcher") }
            .map { it.removePrefix("$pkg.Launcher") }.sortedBy { it != "Infrasure" }
    }

    // --- biometric key: valid until the phone's fingerprints / faces change ---
    private fun keyAlias(id: String) = "infrasure_bio_$id"

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun createBioKey(id: String): Boolean = try {
        val spec = KeyGenParameterSpec.Builder(keyAlias(id), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
            .build()
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(spec)
            generateKey()
        }
        true
    } catch (e: Exception) {
        false // no biometric enrolled, or no keystore: changes simply go unnoticed
    }

    /** "ok", "changed" (a fingerprint or face was added or removed since the key was made) or "missing". */
    private fun bioKeyState(id: String): String = try {
        val key = keyStore().getKey(keyAlias(id), null) as? SecretKey
        if (key == null) "missing" else {
            try {
                Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key)
                "ok"
            } catch (e: KeyPermanentlyInvalidatedException) {
                "changed"
            } catch (e: android.security.keystore.UserNotAuthenticatedException) {
                "ok" // usable once the user authenticates: the key is intact
            }
        }
    } catch (e: Exception) {
        "missing"
    }

    private fun deleteBioKey(id: String) {
        try {
            keyStore().deleteEntry(keyAlias(id))
        } catch (e: Exception) {
        }
    }

    // Switching launcher components while in front can restart the app on some phones; in the background it cannot be seen.
    // --- Recents: never the app's content (dues, names), a card in the society's colour instead ---
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        resetLauncher(inFront = true)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        applyRecentsColor()
        // Sent only by the system (protected broadcast).
        ContextCompat.registerReceiver(this, systemDialogs, IntentFilter("android.intent.action.CLOSE_SYSTEM_DIALOGS"), ContextCompat.RECEIVER_EXPORTED)
    }

    override fun onDestroy() {
        unregisterReceiver(systemDialogs)
        super.onDestroy()
    }

    // In Recents the app stays resumed and shows live (only its focus goes, as with the notification shade), so
    // Recents opening, by button or gesture, is told apart by the system's "recentapps" broadcast.
    private val systemDialogs = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val reason = intent.getStringExtra("reason")
            if (reason == "recentapps" || reason == "homekey") launcher?.invokeMethod("away", true)
        }
    }

    // Back from Recents without leaving: the focus returns, not onResume.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) launcher?.invokeMethod("away", false)
    }

    private fun applyRecentsColor() {
        if (Build.VERSION.SDK_INT < 33) return
        val prefs = getSharedPreferences("launcher", MODE_PRIVATE)
        if (!prefs.contains("recents")) return // the theme's colour until the app sends the brand's
        val c = prefs.getInt("recents", 0)
        setTaskDescription(
            ActivityManager.TaskDescription.Builder()
                .setBackgroundColor(c).setStatusBarColor(c).setNavigationBarColor(c).setPrimaryColor(c)
                .build(),
        )
    }

    private var launcher: MethodChannel? = null

    // Paused (another app, Home; not the notification shade): the app covers itself in the brand's colour.
    // Before Android 13 the screenshot can't be turned off, so meanwhile the window is secure: Recents shows a blank
    // card (screenshots inside the app still work).
    override fun onPause() {
        super.onPause()
        launcher?.invokeMethod("away", true)
        if (Build.VERSION.SDK_INT < 33) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onResume() {
        super.onResume()
        launcher?.invokeMethod("away", false)
        if (Build.VERSION.SDK_INT < 33) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    // True from Home / Recents until the app is back: only then may the launcher icon change.
    private var leaving = false

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        leaving = true
    }

    override fun onStart() {
        super.onStart()
        leaving = false
    }

    override fun onStop() {
        super.onStop()
        // Only when the resident leaves the app (Home, Recents, Back out), never while a UPI app is open to answer
        // a payment: turning off the entry this task was opened from can end the task.
        if ((!leaving && !isFinishing) || pending != null) return
        leaving = false
        resetLauncher(inFront = false)
    }

    /**
     * The home screen shows one launcher entry: the icon the app last asked for ("icon" pref: Infrasure's by default,
     * or the connected client's), every other alias off. The wanted entry goes on first, so the app never loses its
     * icon. While [inFront] and this task was opened from some other entry, nothing changes yet: turning that entry
     * off can end the task, so it waits for onStop. Phones that showed an old society's icon switch back the same way.
     */
    // TODO(next major version): delete LauncherGreenMeadows, LauncherLakeview and LauncherDhruvi (old per-society entries
    // that only carry Infrasure's icon now) from AndroidManifest.xml, once installs from before this version have run.
    private fun resetLauncher(inFront: Boolean) {
        val pkg = MainActivity::class.java.name.substringBeforeLast('.')
        val prefs = getSharedPreferences("launcher", MODE_PRIVATE)
        prefs.edit().remove("brand").apply() // the old per-society choice
        val wanted = (prefs.getString("icon", null) ?: "Infrasure").let { if (it in launcherBrands) it else "Infrasure" }
        val openedFrom = intent?.component?.className
        if (inFront && openedFrom != null && openedFrom.startsWith("$pkg.Launcher") && openedFrom != "$pkg.Launcher$wanted") return
        for (b in launcherBrands) {
            val cn = ComponentName(this, "$pkg.Launcher$b")
            val want = b == wanted
            val on = when (packageManager.getComponentEnabledSetting(cn)) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
                else -> b == "Infrasure" // the manifest default: only Infrasure
            }
            if (on != want) {
                val state = if (want) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                packageManager.setComponentEnabledSetting(cn, state, PackageManager.DONT_KILL_APP)
            }
        }
    }

    private fun upiApps(): List<ResolveInfo> {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))
        return if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(intent, 0)
        }
    }

    private fun listUpiApps(): List<Map<String, Any?>> = upiApps()
        .distinctBy { it.activityInfo.packageName }
        .map { mapOf("package" to it.activityInfo.packageName, "label" to it.loadLabel(packageManager).toString(), "icon" to iconPng(it.loadIcon(packageManager))) }
        .sortedBy { (it["label"] as String).lowercase() }

    /** The app icon as a small PNG (96 px), or null if it cannot be drawn. */
    private fun iconPng(d: Drawable): ByteArray? = try {
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, size, size)
        d.draw(Canvas(bmp))
        ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            out.toByteArray()
        }
    } catch (e: Exception) {
        null
    }

    private fun startPayment(pkg: String?, uri: String?, result: MethodChannel.Result) {
        // Only payment links built by the app, only to an installed UPI app.
        if (pkg == null || uri == null || !uri.startsWith("upi://pay?") || upiApps().none { it.activityInfo.packageName == pkg }) {
            result.error("bad_request", "Not a UPI app or not a UPI payment link", null)
            return
        }
        pending?.success(null) // an earlier payment that never reported back counts as not completed
        pending = result
        try {
            upiLauncher.launch(Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage(pkg))
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("no_app", e.message, null)
        }
    }

    /** The app's "response" extra; some apps send the fields as separate extras instead, so those are joined the same way. */
    private fun responseOf(data: Intent?): String? {
        val extras = data?.extras ?: return null
        extras.getString("response")?.let { return it }
        val parts = extras.keySet().mapNotNull { k ->
            @Suppress("DEPRECATION")
            val v = extras.get(k)
            if (v is String) "$k=${Uri.encode(v)}" else null
        }
        return if (parts.isEmpty()) null else parts.joinToString("&")
    }
}
