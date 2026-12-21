package br.com.brasizza.carbus_flutter

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import app.jconfig.carbus.carinfo.CarInfoProxy
import app.jconfig.carbus.log.CarBusLog
import app.jconfig.carbus.log.CarBusLogger
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.lang.ref.WeakReference
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Flutter bridge over jconfig-carbus.
 *
 * - `carbus_flutter/methods`: initialize, status, read, readItem(s) and the mock-only setters.
 * - `carbus_flutter/telemetry`: a polled telemetry stream (the CAR_INFO proxy has no
 *   subscribe, so the library itself polls; see TelemetryController in jconfig-carbus).
 *
 * Threading: the vendor proxy must be initialised on the main thread; every bus read and every
 * mock write runs on one background thread ([io]), so the mock's maps are only touched there
 * and binder calls never block the UI thread. Results go back to Flutter on the main thread.
 *
 * Version 0.1 is read-only on the real car: nothing here writes to the head unit.
 */
class CarbusFlutterPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val main = Handler(Looper.getMainLooper())
    private var io: ExecutorService? = null

    @Volatile
    private var session: CarbusSession? = null
    private var initializing = false
    private val pendingInit = mutableListOf<MethodChannel.Result>()

    private var cluster: ClusterController? = null
    private var activity: android.app.Activity? = null

    private var sink: EventChannel.EventSink? = null
    private var intervalMs = DEFAULT_INTERVAL_MS
    private val readInFlight = AtomicBoolean(false)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        // One io thread for every engine: the shared mock car is not thread-safe.
        io = sharedIo
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(this)
        cluster = ClusterController(context, main)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        stopPolling()
        io = null // shared with other engines: never shut down
        session = null
    }

    // region Method channel

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initialize" -> initialize(call, result)
            "status" -> result.success(session?.status() ?: CarbusSession.notInitializedStatus())
            "read" -> withSession(result) { s -> runIo(result) { s.readTelemetry() } }
            "readItem" -> withItem(call, result) { s, module, id ->
                runIo(result) { s.bus.getItemValueOrNull(module, id) }
            }
            "readItems" -> withItem(call, result) { s, module, id ->
                runIo(result) { s.bus.getItemValues(module, id).toList() }
            }
            "setMockItem" -> withItem(call, result) { s, module, id ->
                val value = call.argument<Int>("value")
                when {
                    value == null -> badArguments(result, "value")
                    !s.isMock -> notMock(result)
                    else -> runIo(result) {
                        s.bus.sendItemValue(module, id, value)
                        null
                    }
                }
            }
            "setMockItems" -> withItem(call, result) { s, module, id ->
                val values = call.argument<List<Int>>("values")
                when {
                    values == null -> badArguments(result, "values")
                    !s.isMock -> notMock(result)
                    else -> runIo(result) {
                        s.bus.sendItemValues(module, id, values.toIntArray())
                        null
                    }
                }
            }
            "setMockAdas" -> withSession(result) { s ->
                val present = call.argument<Boolean>("present")
                when {
                    present == null -> badArguments(result, "present")
                    !s.isMock -> notMock(result)
                    else -> runIo(result) {
                        s.setMockAdas(present)
                        null
                    }
                }
            }
            "clusterDisplays" -> result.success(cluster?.displays() ?: emptyList<Any>())
            "clusterShow" -> withSession(result) { s -> clusterShow(call, result, s) }
            "clusterHide" -> clusterHide(call.argument<Boolean>("resetHandshake") ?: false, result)
            "resetMock" -> withSession(result) { s ->
                if (!s.isMock) {
                    notMock(result)
                } else {
                    runIo(result) {
                        s.resetMock()
                        null
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun initialize(call: MethodCall, result: MethodChannel.Result) {
        val requested = CarbusMode.from(call.argument<String>("mode"))
        val timeoutMs = call.argument<Number>("connectTimeoutMs")?.toLong() ?: DEFAULT_CONNECT_TIMEOUT_MS
        // Release builds send false: a real car must never get simulated numbers.
        val allowFallback = call.argument<Boolean>("allowMockFallback") ?: true
        if (call.argument<Boolean>("debugLogging") == true) {
            CarBusLog.logger = CarBusLogger.ANDROID
        }

        val current = session
        if (current != null && (requested == CarbusMode.AUTO || requested == current.mode)) {
            result.success(current.status())
            return
        }

        pendingInit += result
        if (initializing) return
        initializing = true

        val emulator = isEmulator()
        if (requested == CarbusMode.MOCK || (requested == CarbusMode.AUTO && emulator)) {
            finishInit(CarbusSession.mock(fellBack = false, emulator = emulator))
            return
        }

        // Without the vendor client in the APK the proxy can never connect: fail loudly instead
        // of reading zeros (headUnit) or waiting for the timeout (auto).
        if (!CarbusSession.vendorClientBundled) {
            Log.e(TAG, "vdbus-client is not packaged in this APK ($VENDOR_HINT)")
            if (requested == CarbusMode.HEAD_UNIT || !allowFallback) {
                failInit("VENDOR_CLIENT_MISSING", "vdbus-client is not packaged in this APK. $VENDOR_HINT")
            } else {
                finishInit(CarbusSession.mock(fellBack = true, emulator = emulator))
            }
            return
        }

        connectHeadUnit()
        val deadline = SystemClock.uptimeMillis() + timeoutMs
        main.post(object : Runnable {
            override fun run() {
                val connected = proxyConnected.get() || CarInfoProxy.isServiceConnected()
                when {
                    connected -> finishInit(CarbusSession.headUnit(emulator))
                    SystemClock.uptimeMillis() >= deadline -> finishInit(
                        if (requested == CarbusMode.AUTO && allowFallback) {
                            CarbusSession.mock(fellBack = true, emulator = emulator)
                        } else {
                            // Head-unit mode, or auto without fallback (release): keep the real
                            // proxy even if it is not connected yet; status().connected tells the app.
                            CarbusSession.headUnit(emulator)
                        }
                    )
                    else -> main.postDelayed(this, CONNECT_POLL_MS)
                }
            }
        })
    }

    /** Main thread only: the vendor proxy delivers its connect callback through a main-thread handler. */
    private fun connectHeadUnit() {
        if (proxyStarted) return
        proxyStarted = true
        CarInfoProxy.registerServiceConnectListener { proxyConnected.set(true) }
        CarInfoProxy.init(context)
    }

    private fun finishInit(newSession: CarbusSession) {
        session = newSession
        initializing = false
        val status = newSession.status()
        pendingInit.forEach { it.success(status) }
        pendingInit.clear()
    }

    private fun failInit(code: String, message: String) {
        initializing = false
        pendingInit.forEach { it.error(code, message, null) }
        pendingInit.clear()
    }

    private inline fun withSession(result: MethodChannel.Result, block: (CarbusSession) -> Unit) {
        val current = session
        if (current == null) {
            result.error("NOT_INITIALIZED", "Call Carbus.initialize() first.", null)
        } else {
            block(current)
        }
    }

    private inline fun withItem(
        call: MethodCall,
        result: MethodChannel.Result,
        block: (CarbusSession, Int, Int) -> Unit
    ) {
        val module = call.argument<Int>("module")
        val id = call.argument<Int>("id")
        if (module == null || id == null) {
            badArguments(result, "module/id")
            return
        }
        withSession(result) { block(it, module, id) }
    }

    private fun runIo(result: MethodChannel.Result, block: () -> Any?) {
        val executor = io
        if (executor == null) {
            result.error("DETACHED", "The plugin is detached from the engine.", null)
            return
        }
        try {
            executor.execute {
                val outcome = runCatching { block() }
                main.post {
                    outcome.fold(
                        onSuccess = { result.success(it) },
                        onFailure = { result.error("CARBUS_ERROR", it.message ?: it.javaClass.simpleName, null) }
                    )
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("DETACHED", "The plugin is shutting down.", null)
        }
    }

    // region Instrument cluster

    private fun clusterShow(call: MethodCall, result: MethodChannel.Result, s: CarbusSession) {
        val controller = cluster ?: return result.error("DETACHED", "Plugin detached.", null)
        val activityClass = call.argument<String>("activity")
            ?: return badArguments(result, "activity")
        val args = call.argument<List<String>>("args") ?: emptyList()
        val display = controller.pickDisplay(call.argument<Int>("displayId"))
            ?: return result.error(
                "NO_CLUSTER_DISPLAY",
                "No secondary display found. On the emulator add one in Extended controls > Displays.",
                null
            )

        // Replace whatever is on the cluster now (a new theme, for example).
        controller.finishClusterActivity()

        val launch = { signalled: Boolean ->
            // Give the finished activity a moment to leave the display.
            main.postDelayed({
                try {
                    controller.launch(activityClass, display.displayId, args)
                    result.success(
                        mapOf("displayId" to display.displayId, "displayName" to display.name, "signalled" to signalled)
                    )
                } catch (e: SecurityException) {
                    result.error("LAUNCH_DENIED", "Display ${display.displayId} refused the activity: ${e.message}", null)
                } catch (e: android.content.ActivityNotFoundException) {
                    result.error("ACTIVITY_NOT_FOUND", "$activityClass is not declared in the manifest.", null)
                }
            }, RELAUNCH_DELAY_MS)
        }

        if (s.mode == CarbusMode.HEAD_UNIT) {
            controller.signalToCluster(CLUSTER_SIGNAL_TIMEOUT_MS) { signalled -> launch(signalled) }
        } else {
            launch(false)
        }
    }

    private fun clusterHide(resetHandshake: Boolean, result: MethodChannel.Result) {
        val controller = cluster ?: return result.error("DETACHED", "Plugin detached.", null)
        val closed = controller.finishClusterActivity()
        val signalled = controller.signalToCenter(resetHandshake)
        result.success(mapOf("closed" to closed, "signalled" to signalled))
    }

    // ActivityAware: remember the activity this engine runs on when it sits on a secondary
    // display, so hide() from the control screen can close it.

    override fun onAttachedToActivity(binding: ActivityPluginBinding) = track(binding.activity)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = track(binding.activity)

    override fun onDetachedFromActivityForConfigChanges() = untrack()

    override fun onDetachedFromActivity() = untrack()

    private fun track(current: android.app.Activity) {
        activity = current
        if (ClusterController.displayIdOf(current) != android.view.Display.DEFAULT_DISPLAY) {
            ClusterController.clusterActivity = WeakReference(current)
        }
    }

    private fun untrack() {
        val current = activity
        if (current != null && ClusterController.clusterActivity?.get() === current && current.isFinishing) {
            ClusterController.clusterActivity = null
        }
        activity = null
    }

    // endregion

    private fun badArguments(result: MethodChannel.Result, name: String) =
        result.error("BAD_ARGUMENTS", "Missing or invalid argument: $name", null)

    private fun notMock(result: MethodChannel.Result) =
        result.error("NOT_MOCK", "Only available in mock mode. Writes to the real car are not supported in v0.1.", null)

    // endregion

    // region Telemetry stream

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val requested = ((arguments as? Map<*, *>)?.get("intervalMs") as? Number)?.toLong()
        intervalMs = (requested ?: DEFAULT_INTERVAL_MS).coerceAtLeast(MIN_INTERVAL_MS)
        sink = events
        main.removeCallbacks(tick)
        main.post(tick)
    }

    override fun onCancel(arguments: Any?) = stopPolling()

    private fun stopPolling() {
        main.removeCallbacks(tick)
        sink = null
    }

    private val tick = object : Runnable {
        override fun run() {
            if (sink == null) return
            val current = session
            val executor = io
            if (current != null && executor != null && readInFlight.compareAndSet(false, true)) {
                try {
                    executor.execute {
                        val outcome = runCatching { current.readTelemetry() }
                        main.post {
                            readInFlight.set(false)
                            val target = sink ?: return@post
                            outcome.fold(
                                onSuccess = { target.success(it) },
                                onFailure = { target.error("CARBUS_ERROR", it.message, null) }
                            )
                        }
                    }
                } catch (e: RejectedExecutionException) {
                    readInFlight.set(false)
                    return
                }
            }
            main.postDelayed(this, intervalMs)
        }
    }

    // endregion

    /** An Android Studio emulator, where the vendor services do not exist. */
    private fun isEmulator(): Boolean =
        Build.HARDWARE == "ranchu" ||
            Build.HARDWARE == "goldfish" ||
            Build.FINGERPRINT.contains("emulator") ||
            Build.FINGERPRINT.contains("sdk_gphone") ||
            Build.PRODUCT.startsWith("sdk_")

    private companion object {
        const val TAG = "carbus_flutter"
        const val VENDOR_HINT = "Depend on com.github.filpgame.jconfig-carbus:carbus with implementation " +
            "(it brings vdbus-client), never compileOnly or a lone carbus AAR."
        const val METHOD_CHANNEL = "carbus_flutter/methods"
        const val EVENT_CHANNEL = "carbus_flutter/telemetry"
        const val DEFAULT_INTERVAL_MS = 500L
        const val MIN_INTERVAL_MS = 100L
        const val DEFAULT_CONNECT_TIMEOUT_MS = 3000L
        const val CONNECT_POLL_MS = 100L
        const val CLUSTER_SIGNAL_TIMEOUT_MS = 3000L
        const val RELAUNCH_DELAY_MS = 250L

        /** Bus reads and mock writes of every plugin instance, serialized on one daemon thread. */
        val sharedIo: ExecutorService by lazy {
            Executors.newSingleThreadExecutor { runnable ->
                Thread(runnable, "carbus-io").apply { isDaemon = true }
            }
        }

        /** CarInfoProxy is a process-wide singleton: start it once per process. */
        @Volatile
        var proxyStarted = false
        val proxyConnected = AtomicBoolean(false)
    }
}
