package com.coser.coser

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.coser/audio_session"
    private val eventChannelName = "com.coser/audio_interruptions"
    private val ttsSupportChannelName = "com.coser/tts_support"

    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var eventSink: EventChannel.EventSink? = null

    private var isPlayingTts = false
    private val wavPlaybackLock = Any()
    private val wavPlaybackGeneration = AtomicInteger(0)
    private var activeAudioTrack: AudioTrack? = null
    private var activeWavThread: Thread? = null
    private var pendingWavResult: MethodChannel.Result? = null

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        val mode = audioManager?.mode
        if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE) {
            runOnUiThread { eventSink?.success("incomingCall") }
            return@OnAudioFocusChangeListener
        }
        // Only treat permanent audio focus loss as an external interruption.
        // Transient focus transitions immediately after SpeechRecognizer teardown
        // or short system notifications must not abort automatic TTS playback.
        if (focusChange == AudioManager.AUDIOFOCUS_LOSS) {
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsSupportChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "diagnoseLocale" -> {
                        val localeTag = call.argument<String>("locale") ?: ""
                        val preferredEngine = call.argument<String>("engine")
                        diagnoseTtsLocale(localeTag, preferredEngine, result)
                    }
                    "openInstallTtsData" -> {
                        val enginePackage = call.argument<String>("engine")
                        result.success(openInstallTtsData(enginePackage))
                    }
                    "openTtsSettings" -> {
                        result.success(openTtsSettings())
                    }
                    "playWavBytes" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_AUDIO", "Audio payload is empty.", null)
                        } else {
                            playWavBytes(bytes, result)
                        }
                    }
                    "stopWavPlayback" -> {
                        stopWavPlayback()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun diagnoseTtsLocale(
        localeTag: String,
        preferredEngine: String?,
        result: MethodChannel.Result,
    ) {
        val normalizedTag = localeTag.replace('_', '-')
        var responded = false

        fun finishOnce(payload: Map<String, Any?>) {
            if (!responded) {
                responded = true
                runOnUiThread { result.success(payload) }
            }
        }

        // First probe the active/default engine to inspect installed engines and locale status.
        var primaryTts: TextToSpeech? = null
        primaryTts = TextToSpeech(
            applicationContext,
            { initStatus ->
                val tts = primaryTts
                if (initStatus != TextToSpeech.SUCCESS || tts == null) {
                    tts?.shutdown()
                    finishOnce(
                        mapOf(
                            "status" to "engineUnavailable",
                            "resolvedLocale" to null,
                            "recommendedEngine" to null,
                            "defaultEngine" to null,
                            "installedEngines" to emptyList<String>(),
                            "hasOfflineVoice" to false,
                            "canInstallData" to canResolveIntent(
                                Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)
                            ),
                        )
                    )
                    return@TextToSpeech
                }

                val defaultEngine = tts.defaultEngine
                val installedEngines = tts.engines?.mapNotNull { it.name } ?: emptyList()
                val activeEngine = preferredEngine ?: defaultEngine
                val primaryEval = evaluateEngineLocale(tts, normalizedTag)
                tts.shutdown()

                if (primaryEval.status == "available") {
                    finishOnce(
                        mapOf(
                            "status" to "available",
                            "resolvedLocale" to primaryEval.resolvedLocale,
                            "recommendedEngine" to activeEngine,
                            "defaultEngine" to defaultEngine,
                            "installedEngines" to installedEngines,
                            "hasOfflineVoice" to primaryEval.hasOfflineVoice,
                            "canInstallData" to canResolveInstallData(activeEngine),
                        )
                    )
                    return@TextToSpeech
                }

                // If the active engine lacks the locale, probe alternative installed engines
                // (prioritizing Google Speech Recognition & Synthesis if installed).
                val altEngines = installedEngines
                    .filter { it != activeEngine }
                    .sortedBy { if (it == "com.google.android.tts") 0 else 1 }

                if (altEngines.isEmpty()) {
                    finishOnce(
                        mapOf(
                            "status" to primaryEval.status,
                            "resolvedLocale" to primaryEval.resolvedLocale,
                            "recommendedEngine" to activeEngine,
                            "defaultEngine" to defaultEngine,
                            "installedEngines" to installedEngines,
                            "hasOfflineVoice" to primaryEval.hasOfflineVoice,
                            "canInstallData" to canResolveInstallData(activeEngine),
                        )
                    )
                    return@TextToSpeech
                }

                probeAlternativeEngines(
                    engines = altEngines,
                    index = 0,
                    localeTag = normalizedTag,
                    bestMissingEngine = if (primaryEval.status == "missingData") activeEngine else null,
                    defaultEngine = defaultEngine,
                    installedEngines = installedEngines,
                    fallbackStatus = primaryEval.status,
                    fallbackEngine = activeEngine,
                    onDone = ::finishOnce,
                )
            },
            preferredEngine,
        )
    }

    private data class EngineLocaleEval(
        val status: String,
        val resolvedLocale: String?,
        val hasOfflineVoice: Boolean,
    )

    private fun evaluateEngineLocale(tts: TextToSpeech, localeTag: String): EngineLocaleEval {
        val baseLang = localeTag.split('-').firstOrNull()?.lowercase(Locale.ROOT) ?: ""
        val requestedLocale = Locale.forLanguageTag(localeTag)
        val baseLocale = if (baseLang.isNotEmpty()) Locale(baseLang) else requestedLocale

        val exactCode = tts.isLanguageAvailable(requestedLocale)
        val baseCode = tts.isLanguageAvailable(baseLocale)
        val voices = try {
            tts.voices?.toList() ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }

        // Find voices strictly matching the same language (never a different language).
        val matchingVoices = voices.filter { v ->
            v.locale?.language?.equals(baseLang, ignoreCase = true) == true
        }
        val installedOfflineVoices = matchingVoices.filter { v ->
            !v.isNetworkConnectionRequired &&
                !(v.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) ?: false)
        }
        val installedAnyVoices = matchingVoices.filter { v ->
            !(v.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) ?: false)
        }

        val bestVoice = installedOfflineVoices.firstOrNull {
            it.locale.toLanguageTag().equals(localeTag, ignoreCase = true)
        } ?: installedOfflineVoices.firstOrNull()
            ?: installedAnyVoices.firstOrNull {
                it.locale.toLanguageTag().equals(localeTag, ignoreCase = true)
            } ?: installedAnyVoices.firstOrNull()

        if (exactCode >= TextToSpeech.LANG_AVAILABLE) {
            return EngineLocaleEval(
                status = "available",
                resolvedLocale = bestVoice?.locale?.toLanguageTag() ?: localeTag,
                hasOfflineVoice = installedOfflineVoices.isNotEmpty(),
            )
        }
        if (baseCode >= TextToSpeech.LANG_AVAILABLE) {
            return EngineLocaleEval(
                status = "available",
                resolvedLocale = bestVoice?.locale?.toLanguageTag() ?: baseLang,
                hasOfflineVoice = installedOfflineVoices.isNotEmpty(),
            )
        }
        if (installedAnyVoices.isNotEmpty()) {
            return EngineLocaleEval(
                status = "available",
                resolvedLocale = bestVoice?.locale?.toLanguageTag() ?: localeTag,
                hasOfflineVoice = installedOfflineVoices.isNotEmpty(),
            )
        }
        if (exactCode == TextToSpeech.LANG_MISSING_DATA ||
            baseCode == TextToSpeech.LANG_MISSING_DATA ||
            matchingVoices.isNotEmpty()
        ) {
            return EngineLocaleEval(
                status = "missingData",
                resolvedLocale = null,
                hasOfflineVoice = false,
            )
        }
        return EngineLocaleEval(
            status = "notSupported",
            resolvedLocale = null,
            hasOfflineVoice = false,
        )
    }

    private fun probeAlternativeEngines(
        engines: List<String>,
        index: Int,
        localeTag: String,
        bestMissingEngine: String?,
        defaultEngine: String?,
        installedEngines: List<String>,
        fallbackStatus: String,
        fallbackEngine: String?,
        onDone: (Map<String, Any?>) -> Unit,
    ) {
        if (index >= engines.size) {
            val status = if (bestMissingEngine != null) "missingData" else fallbackStatus
            val recEngine = bestMissingEngine ?: fallbackEngine
            onDone(
                mapOf(
                    "status" to status,
                    "resolvedLocale" to null,
                    "recommendedEngine" to recEngine,
                    "defaultEngine" to defaultEngine,
                    "installedEngines" to installedEngines,
                    "hasOfflineVoice" to false,
                    "canInstallData" to canResolveInstallData(recEngine),
                )
            )
            return
        }

        val enginePkg = engines[index]
        var probeTts: TextToSpeech? = null
        probeTts = TextToSpeech(
            applicationContext,
            { status ->
                val tts = probeTts
                if (status == TextToSpeech.SUCCESS && tts != null) {
                    val eval = evaluateEngineLocale(tts, localeTag)
                    tts.shutdown()
                    if (eval.status == "available") {
                        onDone(
                            mapOf(
                                "status" to "available",
                                "resolvedLocale" to eval.resolvedLocale,
                                "recommendedEngine" to enginePkg,
                                "defaultEngine" to defaultEngine,
                                "installedEngines" to installedEngines,
                                "hasOfflineVoice" to eval.hasOfflineVoice,
                                "canInstallData" to canResolveInstallData(enginePkg),
                            )
                        )
                        return@TextToSpeech
                    }
                    val nextMissing = bestMissingEngine
                        ?: if (eval.status == "missingData") enginePkg else null
                    probeAlternativeEngines(
                        engines = engines,
                        index = index + 1,
                        localeTag = localeTag,
                        bestMissingEngine = nextMissing,
                        defaultEngine = defaultEngine,
                        installedEngines = installedEngines,
                        fallbackStatus = fallbackStatus,
                        fallbackEngine = fallbackEngine,
                        onDone = onDone,
                    )
                } else {
                    tts?.shutdown()
                    probeAlternativeEngines(
                        engines = engines,
                        index = index + 1,
                        localeTag = localeTag,
                        bestMissingEngine = bestMissingEngine,
                        defaultEngine = defaultEngine,
                        installedEngines = installedEngines,
                        fallbackStatus = fallbackStatus,
                        fallbackEngine = fallbackEngine,
                        onDone = onDone,
                    )
                }
            },
            enginePkg,
        )
    }

    private fun canResolveIntent(intent: Intent): Boolean {
        return intent.resolveActivity(packageManager) != null
    }

    private fun canResolveInstallData(enginePackage: String?): Boolean {
        if (!enginePackage.isNullOrBlank()) {
            val targeted = Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).apply {
                setPackage(enginePackage)
            }
            if (canResolveIntent(targeted)) return true
        }
        return canResolveIntent(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)) ||
            canResolveIntent(Intent("com.android.settings.TTS_SETTINGS"))
    }

    private fun openInstallTtsData(enginePackage: String?): Boolean {
        val candidates = mutableListOf<Intent>()
        if (!enginePackage.isNullOrBlank()) {
            candidates.add(
                Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).apply {
                    setPackage(enginePackage)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            )
        }
        candidates.add(
            Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        )
        candidates.add(
            Intent("com.android.settings.TTS_SETTINGS").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        )
        candidates.add(
            Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        )
        candidates.add(
            Intent(Settings.ACTION_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        )
        for (intent in candidates) {
            if (canResolveIntent(intent)) {
                try {
                    startActivity(intent)
                    return true
                } catch (_: Exception) {
                    // Try next fallback intent.
                }
            }
        }
        return false
    }

    private fun openTtsSettings(): Boolean {
        val candidates = listOf(
            Intent("com.android.settings.TTS_SETTINGS").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
            Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
            Intent(Settings.ACTION_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
        )
        for (intent in candidates) {
            if (canResolveIntent(intent)) {
                try {
                    startActivity(intent)
                    return true
                } catch (_: Exception) {
                    // Try next fallback.
                }
            }
        }
        return false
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

    private data class ParsedPcm(
        val pcmOffset: Int,
        val pcmLength: Int,
        val sampleRate: Int,
        val channelCount: Int,
        val bitsPerSample: Int,
    )

    private fun parseWavOrRawPcm(bytes: ByteArray): ParsedPcm {
        // Default for Gemini 3.8 TTS raw PCM streaming (24 kHz, 16-bit mono).
        var sampleRate = 24000
        var channels = 1
        var bitsPerSample = 16
        if (bytes.size >= 44 &&
            bytes[0] == 'R'.code.toByte() &&
            bytes[1] == 'I'.code.toByte() &&
            bytes[2] == 'F'.code.toByte() &&
            bytes[3] == 'F'.code.toByte() &&
            bytes[8] == 'W'.code.toByte() &&
            bytes[9] == 'A'.code.toByte() &&
            bytes[10] == 'V'.code.toByte() &&
            bytes[11] == 'E'.code.toByte()
        ) {
            var offset = 12
            val bb = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            while (offset + 8 <= bytes.size) {
                val chunkId = String(bytes, offset, 4, Charsets.US_ASCII)
                val chunkSize = bb.getInt(offset + 4).coerceAtLeast(0)
                val dataStart = offset + 8
                if (chunkId == "fmt " && dataStart + 16 <= bytes.size) {
                    channels = bb.getShort(dataStart + 2).toInt().coerceIn(1, 2)
                    sampleRate = bb.getInt(dataStart + 4).coerceIn(8000, 48000)
                    bitsPerSample = bb.getShort(dataStart + 14).toInt()
                } else if (chunkId == "data") {
                    val available = (bytes.size - dataStart).coerceAtLeast(0)
                    val len = if (chunkSize > 0) chunkSize.coerceAtMost(available) else available
                    return ParsedPcm(dataStart, len, sampleRate, channels, bitsPerSample)
                }
                offset = dataStart + chunkSize + (chunkSize % 2)
            }
        }
        return ParsedPcm(0, bytes.size, sampleRate, channels, bitsPerSample)
    }

    private fun playWavBytes(bytes: ByteArray, result: MethodChannel.Result) {
        stopWavPlayback()
        val generation = wavPlaybackGeneration.incrementAndGet()
        val parsed = parseWavOrRawPcm(bytes)
        if (parsed.pcmLength <= 0 || parsed.bitsPerSample != 16) {
            result.error("UNSUPPORTED_AUDIO", "Only 16-bit PCM/WAV audio is supported.", null)
            return
        }

        val channelMask = if (parsed.channelCount == 2) {
            AudioFormat.CHANNEL_OUT_STEREO
        } else {
            AudioFormat.CHANNEL_OUT_MONO
        }
        val minBuf = AudioTrack.getMinBufferSize(
            parsed.sampleRate,
            channelMask,
            AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(4096)

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(parsed.sampleRate)
            .setChannelMask(channelMask)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .build()

        val track = try {
            AudioTrack.Builder()
                .setAudioAttributes(attrs)
                .setAudioFormat(format)
                .setBufferSizeInBytes(minBuf)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        } catch (e: Exception) {
            result.error("AUDIO_TRACK_ERROR", e.message ?: "Failed creating AudioTrack", null)
            return
        }

        synchronized(wavPlaybackLock) {
            activeAudioTrack = track
            pendingWavResult = result
        }

        val thread = Thread {
            var completedNormally = false
            try {
                track.play()
                var written = 0
                val end = parsed.pcmOffset + parsed.pcmLength
                val chunkSize = minBuf.coerceAtLeast(4096)
                while (written < parsed.pcmLength && wavPlaybackGeneration.get() == generation) {
                    val toWrite = (end - (parsed.pcmOffset + written)).coerceAtMost(chunkSize)
                    val res = track.write(bytes, parsed.pcmOffset + written, toWrite)
                    if (res <= 0) break
                    written += res
                }
                if (wavPlaybackGeneration.get() == generation) {
                    try {
                        track.stop()
                    } catch (_: Exception) {
                    }
                    completedNormally = true
                }
            } catch (e: Exception) {
                if (wavPlaybackGeneration.get() == generation) {
                    finishWavResult(generation, error = e.message ?: "Playback failed")
                }
            } finally {
                synchronized(wavPlaybackLock) {
                    if (activeAudioTrack === track) {
                        activeAudioTrack = null
                    }
                }
                try {
                    track.release()
                } catch (_: Exception) {
                }
                if (completedNormally) {
                    finishWavResult(generation, error = null)
                }
            }
        }
        synchronized(wavPlaybackLock) {
            activeWavThread = thread
        }
        thread.start()
    }

    private fun finishWavResult(generation: Int, error: String?) {
        val resToComplete: MethodChannel.Result? = synchronized(wavPlaybackLock) {
            if (wavPlaybackGeneration.get() != generation) {
                null
            } else {
                val r = pendingWavResult
                pendingWavResult = null
                r
            }
        }
        if (resToComplete != null) {
            runOnUiThread {
                if (error != null) {
                    resToComplete.error("PLAYBACK_FAILED", error, null)
                } else {
                    resToComplete.success(true)
                }
            }
        }
    }

    private fun stopWavPlayback() {
        wavPlaybackGeneration.incrementAndGet()
        val trackToStop: AudioTrack?
        val resToCancel: MethodChannel.Result?
        synchronized(wavPlaybackLock) {
            trackToStop = activeAudioTrack
            activeAudioTrack = null
            resToCancel = pendingWavResult
            pendingWavResult = null
            activeWavThread = null
        }
        try {
            trackToStop?.pause()
            trackToStop?.flush()
            trackToStop?.stop()
        } catch (_: Exception) {
        }
        if (resToCancel != null) {
            runOnUiThread {
                resToCancel.success(false)
            }
        }
    }

    override fun onDestroy() {
        stopWavPlayback()
        releaseAudioSession()
        super.onDestroy()
    }
}
