package com.coser.coser

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.coser/audio_session"
    private val eventChannelName = "com.coser/audio_interruptions"

    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var eventSink: EventChannel.EventSink? = null

    private var isPlayingTts = false

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        val mode = audioManager?.mode
        if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE) {
            runOnUiThread { eventSink?.success("incomingCall") }
            return@OnAudioFocusChangeListener
        }
        // Only treat permanent audio focus loss (or transient loss during TTS playback)
        // as an external interruption. Do NOT interrupt SpeechRecognizer when it
        // acquires recording focus for itself.
        if (focusChange == AudioManager.AUDIOFOCUS_LOSS ||
            (isPlayingTts && focusChange == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        ) {
            runOnUiThread { eventSink?.success("audioFocusLost") }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "configureForRecording" -> {
                        configureForRecording()
                        result.success(buildCapabilitiesMap())
                    }
                    "configureForLoudspeakerPlayback" -> {
                        configureForLoudspeakerPlayback()
                        result.success(buildCapabilitiesMap())
                    }
                    "releaseAudioSession" -> {
                        releaseAudioSession()
                        result.success(null)
                    }
                    "queryCapabilities" -> {
                        result.success(buildCapabilitiesMap())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun configureForRecording() {
        val am = audioManager ?: return
        isPlayingTts = false
        // Abandon any prior TTS playback audio focus so SpeechRecognizer can
        // acquire recording focus cleanly without triggering focus-loss callbacks.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { am.abandonAudioFocusRequest(it) }
            focusRequest = null
        }
        am.mode = AudioManager.MODE_NORMAL
        if (!isBluetoothOutputConnected(am)) {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = false
        }
    }

    private fun configureForLoudspeakerPlayback() {
        val am = audioManager ?: return
        isPlayingTts = true
        requestAudioFocus(AudioAttributes.USAGE_MEDIA)
        if (!isBluetoothOutputConnected(am) && !isWiredHeadsetConnected(am)) {
            am.mode = AudioManager.MODE_NORMAL
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = true
        }
    }

    private fun releaseAudioSession() {
        val am = audioManager ?: return
        isPlayingTts = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { am.abandonAudioFocusRequest(it) }
            focusRequest = null
        }
        am.mode = AudioManager.MODE_NORMAL
    }

    private fun requestAudioFocus(usage: Int) {
        val am = audioManager ?: return
        val attrs = AudioAttributes.Builder()
            .setUsage(usage)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attrs)
            .setAcceptsDelayedFocusGain(false)
            .setOnAudioFocusChangeListener(focusChangeListener)
            .build()
        focusRequest = req
        am.requestAudioFocus(req)
    }

    private fun isBluetoothOutputConnected(am: AudioManager): Boolean {
        val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return devices.any {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    it.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
        }
    }

    private fun isWiredHeadsetConnected(am: AudioManager): Boolean {
        val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return devices.any {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        }
    }

    private fun buildCapabilitiesMap(): Map<String, Any> {
        val am = audioManager
        val btConnected = am != null && isBluetoothOutputConnected(am)
        val wiredConnected = am != null && isWiredHeadsetConnected(am)
        @Suppress("DEPRECATION")
        val speakerOn = am?.isSpeakerphoneOn == true || (!btConnected && !wiredConnected)
        val route = when {
            btConnected -> "bluetooth"
            wiredConnected -> "wiredHeadset"
            speakerOn -> "loudspeaker"
            else -> "earpiece"
        }
        return mapOf(
            "activeRoute" to route,
            "isBluetoothConnected" to btConnected,
            "isLoudspeakerActive" to speakerOn,
            "echoCancellationSupported" to AcousticEchoCanceler.isAvailable(),
            "noiseSuppressionSupported" to NoiseSuppressor.isAvailable(),
        )
    }

    override fun onDestroy() {
        releaseAudioSession()
        super.onDestroy()
    }
}
