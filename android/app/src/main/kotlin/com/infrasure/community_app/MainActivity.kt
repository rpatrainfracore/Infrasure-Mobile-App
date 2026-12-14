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
import android.graphics.Canvas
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
import androidx.core.content.pm.ShortcutManagerCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * UPI intent payments: lists the phone's UPI apps and hands a upi://pay link to the one the user picks.
 * Launcher: always Infrasure; old per-society activity-aliases are switched off (see resetLauncher). A client's own
 * launcher icon comes only from a white-label build (its own app ID and icon), never by switching icons in this APK.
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
            } else if (call.method == "setHideRecents") {
                hideRecents(call.argument<Boolean>("on") == true)
                result.success(null)
            } else if (call.method == "disableShortcut") {
                val id = call.argument<String>("id")
                if (id != null) ShortcutManagerCompat.disableShortcuts(this, listOf("society_$id"), "Sign in again in Infrasure")
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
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
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        resetLauncher(inFront = true)
        applyRecentsColor()
        // The society's choice as of the last run, in place before Flutter draws anything.
        hideRecents(getSharedPreferences("launcher", MODE_PRIVATE).getBoolean("hide", false))
    }

    override fun onDestroy() {
        hideRecents(false, save = false)
        super.onDestroy()
    }

    // --- Recents: normal by default (the app's own screenshot, screenshots allowed). With "Hide app in Recents" on,
    // never the app's content (dues, names): a card in the society's colour. Screenshots are blocked (secure window)
    // while the app is in front; the window stops being secure as it goes away, because a secure window makes the
    // launcher draw a black card instead of the society's colour. ---
    private var hide = false

    private fun hideRecents(on: Boolean, save: Boolean = true) {
        if (save) getSharedPreferences("launcher", MODE_PRIVATE).edit().putBoolean("hide", on).apply()
        if (on == hide) return
        hide = on
        secure(on)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!on)
        if (on) {
            // Sent only by the system (protected broadcast).
            ContextCompat.registerReceiver(this, systemDialogs, IntentFilter("android.intent.action.CLOSE_SYSTEM_DIALOGS"), ContextCompat.RECEIVER_EXPORTED)
        } else {
            unregisterReceiver(systemDialogs)
        }
    }

    private fun secure(on: Boolean) {
        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    private fun away(v: Boolean) {
        if (!hide) return
        secure(!v)
        launcher?.invokeMethod("away", v)
    }

    // In Recents the app stays resumed and shows live (only its focus goes, as with the notification shade), so
    // Recents opening, by button or gesture, is told apart by the system's "recentapps" broadcast.
    private val systemDialogs = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val reason = intent.getStringExtra("reason")
            if (reason == "recentapps" || reason == "homekey") away(true)
        }
    }

    // Back from Recents without leaving: the focus returns, not onResume.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) away(false)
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

    // Hiding on, paused (another app, Home; not the notification shade): the app covers itself in the brand's colour.
    override fun onPause() {
        super.onPause()
        away(true)
    }

    override fun onResume() {
        super.onResume()
        away(false)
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
     * The home screen always shows Infrasure: its entry on, every other alias off. Phones that showed a society's
     * icon before switch back without the app ever losing its icon: Infrasure goes on first, and the entry this task
     * was opened from (while [inFront]) waits until the app is in the background.
     */
    // TODO(next major version): delete the old society aliases from AndroidManifest.xml (and this reset with them),
    // once installs from before this version have opened the app once.
    private fun resetLauncher(inFront: Boolean) {
        val pkg = MainActivity::class.java.name.substringBeforeLast('.')
        val openedFrom = intent?.component?.className
        getSharedPreferences("launcher", MODE_PRIVATE).edit().remove("brand").apply() // the old per-society choice
        for (b in launcherBrands) {
            val cn = ComponentName(this, "$pkg.Launcher$b")
            val want = b == "Infrasure"
            if (!want && inFront && cn.className == openedFrom) continue
            val on = when (packageManager.getComponentEnabledSetting(cn)) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
                else -> want // the manifest default: only Infrasure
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
