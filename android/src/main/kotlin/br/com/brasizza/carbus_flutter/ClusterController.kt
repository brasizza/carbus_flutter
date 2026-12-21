package br.com.brasizza.carbus_flutter

import android.app.Activity
import android.app.ActivityOptions
import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Handler
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Display
import app.jconfig.carbus.cluster.ClusterNavigation
import java.lang.ref.WeakReference

/**
 * Puts one of the app's activities on the instrument cluster, and takes it back.
 *
 * Two halves, as jconfig-carbus describes it ("Instrument cluster" in its usage docs):
 *  1. the signal: [ClusterNavigation.toCluster] asks the cluster to hand its navigation area to
 *     an app (head unit only; the `carlan` domain must be connected);
 *  2. the window: the activity is started on the cluster's display with
 *     `ActivityOptions.setLaunchDisplayId`.
 *
 * On the emulator there is no cluster and no signal, but an emulator secondary display
 * (Extended controls > Displays) works as a stand-in for step 2.
 *
 * Main thread only.
 */
internal class ClusterController(private val context: Context, private val main: Handler) {

    fun displays(): List<Map<String, Any?>> = displayManager().displays.map { display ->
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        display.getRealMetrics(metrics)
        mapOf(
            "id" to display.displayId,
            "name" to display.name,
            "width" to metrics.widthPixels,
            "height" to metrics.heightPixels,
            "densityDpi" to metrics.densityDpi,
            "isDefault" to (display.displayId == Display.DEFAULT_DISPLAY),
            "likelyCluster" to looksLikeCluster(display),
        )
    }

    /** The requested display, or the best guess: a non-default display named like a cluster first. */
    fun pickDisplay(requested: Int?): Display? {
        val all = displayManager().displays
        if (requested != null) return all.firstOrNull { it.displayId == requested }
        val others = all.filter { it.displayId != Display.DEFAULT_DISPLAY }
        return others.firstOrNull(::looksLikeCluster) ?: others.firstOrNull()
    }

    /**
     * Sends the "navigation area to the cluster" signal. Binds `carlan` the first time and waits
     * up to [timeoutMs] for it to connect. [done] gets whether the signal went out.
     */
    fun signalToCluster(timeoutMs: Long, done: (Boolean) -> Unit) {
        val nav = navigation ?: ClusterNavigation.create(context).also {
            it.bind()
            navigation = it
        }
        val deadline = SystemClock.uptimeMillis() + timeoutMs
        main.post(object : Runnable {
            override fun run() {
                when {
                    nav.connected -> done(nav.toCluster())
                    SystemClock.uptimeMillis() >= deadline -> done(false)
                    else -> main.postDelayed(this, 100)
                }
            }
        })
    }

    /**
     * Gives the navigation area back to the centre display. False when never signalled.
     *
     * [resetHandshake]: also forget the [ClusterNavigation], so the next [signalToCluster] sends
     * its one-off opening signals again. Needed when the car turns off: the cluster restarts with
     * the car and forgets the handshake, while this process (and the old instance, which thinks
     * it already announced itself) survives the head unit's sleep.
     */
    fun signalToCenter(resetHandshake: Boolean = false): Boolean {
        val sent = navigation?.toCenter() ?: false
        if (resetHandshake) navigation = null
        return sent
    }

    /**
     * Starts [activityClass] (a class of this app, declared in its manifest) on [displayId],
     * passing [args] to its Dart entrypoint. Throws SecurityException when the display does not
     * accept the app's activities.
     */
    fun launch(activityClass: String, displayId: Int, args: List<String>) {
        val intent = Intent()
            .setClassName(context, activityClass)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putStringArrayListExtra(DART_ENTRYPOINT_ARGS, ArrayList(args))
        val options = ActivityOptions.makeBasic().setLaunchDisplayId(displayId)
        context.startActivity(intent, options.toBundle())
    }

    /** Closes the activity currently on a secondary display, if any. */
    fun finishClusterActivity(): Boolean {
        val activity = clusterActivity?.get() ?: return false
        clusterActivity = null
        if (!activity.isFinishing) activity.finish()
        return true
    }

    private fun displayManager(): DisplayManager =
        context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager

    private fun looksLikeCluster(display: Display): Boolean {
        if (display.displayId == Display.DEFAULT_DISPLAY) return false
        val name = display.name.lowercase()
        return CLUSTER_NAMES.any { it in name }
    }

    companion object {
        /** FlutterActivity reads its Dart entrypoint arguments from this extra. */
        const val DART_ENTRYPOINT_ARGS = "dart_entrypoint_args"

        private val CLUSTER_NAMES = listOf("cluster", "meter", "instrument", "ic_", "dashboard")

        /**
         * The cluster signals. Static, like [clusterActivity]: show runs on the control screen's
         * engine, but hide may come from the cluster's own engine (it sees the car turn off), and
         * both must reach the instance that did the handshake. Main thread only.
         */
        @Volatile
        private var navigation: ClusterNavigation? = null

        /**
         * The activity the plugin saw attach on a non-default display. Static because the
         * control screen's engine (which calls hide) and the cluster's engine (whose plugin
         * instance sees the activity) are different plugin instances.
         */
        @Volatile
        var clusterActivity: WeakReference<Activity>? = null

        fun displayIdOf(activity: Activity): Int =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                activity.display?.displayId ?: Display.DEFAULT_DISPLAY
            } else {
                @Suppress("DEPRECATION")
                activity.windowManager.defaultDisplay.displayId
            }
    }
}
