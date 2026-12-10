package `in`.uniscope.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hand-rolled native channels — permission_handler's platform channel never
 * binds on this project's AGP 9 / Kotlin 2.3 toolchain (plugin registers
 * without error, but the Dart side still gets MissingPluginException on
 * every call). Bypassing plugins entirely here is simpler than chasing that
 * incompatibility, and the same reasoning applies to the call foreground
 * service (see CallForegroundService.kt).
 *
 * - `uniscope/permissions`: runtime mic + notification permission, open settings.
 * - `uniscope/call`: start/stop the ongoing-call foreground service, keep the
 *   screen awake during a call, and deliver the "End call" tap from the
 *   notification back to Flutter.
 * - `uniscope/referral` (UNI-43): the https://uniscope.in/r/CODE link that
 *   opened the app (App Links), plus Google Play's install referrer, which
 *   carries the invite code from the website's Play Store link.
 */
class MainActivity : FlutterActivity() {
    private val permissionsChannelName = "uniscope/permissions"
    private val callChannelName = "uniscope/call"

    private val micRequestCode = 4201
    private val notifRequestCode = 4202
    private var pendingMicResult: MethodChannel.Result? = null

    private var callChannel: MethodChannel? = null
    private var referralChannel: MethodChannel? = null

    // Turns the screen off while the phone is held to the ear during a call
    // (cheek-tap protection). The OS drives it from the proximity sensor —
    // we just hold the wake lock for the duration of the call.
    private var proximityLock: PowerManager.WakeLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, permissionsChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestMicrophone" -> {
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                    } else {
                        pendingMicResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            micRequestCode,
                        )
                    }
                }
                "requestNotifications" -> {
                    // Android 13+ only — below that the notification shows without a runtime grant.
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            notifRequestCode,
                        )
                    }
                    result.success(null)
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", packageName, null)
                        },
                    )
                    result.success(null)
                }
                // Opens the system's notification settings for one channel (so the
                // user can switch "Allow playing sound" on), or the app-wide
                // notification settings when no channel id is given.
                "openChannelSettings" -> {
                    val channelId = call.argument<String>("channelId")
                    val intent = if (channelId != null) {
                        Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                        }
                    } else {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        }
                    }
                    try {
                        startActivity(intent)
                    } catch (_: Exception) {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                            },
                        )
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        callChannel =MethodChannel(messenger, callChannelName).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "startCallService" -> {
                        val intent = Intent(this, CallForegroundService::class.java).apply {
                            action = CallForegroundService.ACTION_START
                            putExtra(CallForegroundService.EXTRA_PEER, call.argument<String>("peer"))
                            call.argument<Number>("startedAtMillis")?.let {
                                putExtra(CallForegroundService.EXTRA_STARTED_AT, it.toLong())
                            }
                        }
                        ContextCompat.startForegroundService(this, intent)
                        result.success(null)
                    }
                    "stopCallService" -> {
                        startService(
                            Intent(this, CallForegroundService::class.java)
                                .setAction(CallForegroundService.ACTION_STOP),
                        )
                        result.success(null)
                    }
                    "setProximityScreenOff" -> {
                        val on = call.arguments as? Boolean ?: false
                        setProximityScreenOff(on)
                        result.success(null)
                    }
                    "keepScreenOn" -> {
                        val on = call.arguments as? Boolean ?: false
                        runOnUiThread {
                            if (on) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(null)
                    }
                    // Short in-call warning tone (the "1 minute left" beep).
                    // STREAM_VOICE_CALL so it mixes with the live call audio
                    // and follows the in-call volume. Best-effort — a device
                    // that can't build a ToneGenerator just gets no tone.
                    "beep" -> {
                        playWarningBeep()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // UNI-43 Refer & Earn.
        referralChannel = MethodChannel(messenger, "uniscope/referral").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    // The referral link this launch started from, if any.
                    "getInitialLink" -> result.success(referralLinkFrom(intent))
                    "getInstallReferrer" -> readInstallReferrer(result)
                    else -> result.notImplemented()
                }
            }
        }

        // A cold start via the notification's "End call" action.
        maybeReportEndFromNotification(intent)
    }

    /** Only https links on our own domain under /r/ — anything else is ignored. */
    private fun referralLinkFrom(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (intent.action != Intent.ACTION_VIEW || data.scheme != "https") return null
        val host = data.host ?: return null
        if (host != "uniscope.in" && host != "www.uniscope.in") return null
        return if (data.path?.startsWith("/r/") == true) data.toString() else null
    }

    /** Google Play's install referrer (string or null), answered exactly once. */
    private fun readInstallReferrer(result: MethodChannel.Result) {
        var answered = false
        fun answer(value: String?) {
            if (answered) return
            answered = true
            runOnUiThread { result.success(value) }
        }
        val client = try {
            InstallReferrerClient.newBuilder(this).build()
        } catch (_: Exception) {
            answer(null)
            return
        }
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    val value = if (responseCode == InstallReferrerClient.InstallReferrerResponse.OK) {
                        try { client.installReferrer.installReferrer } catch (_: Exception) { null }
                    } else {
                        null // not installed from Play, or Play unavailable
                    }
                    try { client.endConnection() } catch (_: Exception) {}
                    answer(value)
                }

                override fun onInstallReferrerServiceDisconnected() {
                    answer(null)
                }
            })
        } catch (_: Exception) {
            answer(null)
        }
    }

    private fun playWarningBeep() {
        try {
            val tone = ToneGenerator(AudioManager.STREAM_VOICE_CALL, 90)
            tone.startTone(ToneGenerator.TONE_PROP_BEEP, 200)
            // Release after the tone has finished playing (releasing mid-tone
            // clips it on some devices).
            window.decorView.postDelayed({ tone.release() }, 350)
        } catch (_: Exception) {
            // best-effort: no tone rather than a crash
        }
    }

    private fun setProximityScreenOff(on: Boolean) {
        if (on) {
            if (proximityLock?.isHeld == true) return
            val pm = getSystemService(POWER_SERVICE) as PowerManager
            if (!pm.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) return
            proximityLock = pm.newWakeLock(
                PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                "uniscope:call-proximity",
            ).also { it.acquire(60 * 60 * 1000L) }
        } else {
            proximityLock?.let { if (it.isHeld) it.release() }
            proximityLock = null
        }
    }

    override fun onDestroy() {
        setProximityScreenOff(false)
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        maybeReportEndFromNotification(intent)
        // App already running and a referral link was tapped.
        referralLinkFrom(intent)?.let { referralChannel?.invokeMethod("onLink", it) }
    }

    private fun maybeReportEndFromNotification(intent: Intent?) {
        if (intent?.getBooleanExtra(CallForegroundService.EXTRA_END_FROM_NOTIFICATION, false) == true) {
            intent.removeExtra(CallForegroundService.EXTRA_END_FROM_NOTIFICATION)
            callChannel?.invokeMethod("endCall", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == micRequestCode) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingMicResult?.success(granted)
            pendingMicResult = null
        } else {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }
}
