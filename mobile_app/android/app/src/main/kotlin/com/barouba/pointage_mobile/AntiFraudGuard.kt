package com.barouba.pointage_mobile

import android.Manifest
import android.accessibilityservice.AccessibilityServiceInfo
import android.annotation.SuppressLint
import android.app.AppOpsManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.core.content.ContextCompat
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/**
 * Moteur natif Android multi-couches contre la falsification GPS (Fake GPS),
 * les modules Hide-Mock-Location, le Root/LSPosed/Frida et les émulateurs.
 */
class AntiFraudGuard(private val context: Context) {

    private val locationManager =
        context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val bgExecutor = Executors.newSingleThreadExecutor()

    @Volatile private var gnssVisible = 0
    @Volatile private var gnssUsedInFix = 0
    @Volatile private var gnssMeanCn0 = 0.0
    @Volatile private var lastGnssMs = 0L
    @Volatile private var gnssCallback: Any? = null

    fun startGnssMonitor() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val hasFine = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasFine || locationManager == null || gnssCallback != null) return

        try {
            val cb = object : GnssStatus.Callback() {
                override fun onSatelliteStatusChanged(status: GnssStatus) {
                    val count = status.satelliteCount
                    var used = 0
                    var sumCn0 = 0.0
                    var cn0Count = 0
                    for (i in 0 until count) {
                        if (status.usedInFix(i)) used++
                        val cn0 = status.getCn0DbHz(i)
                        if (cn0 > 0f) {
                            sumCn0 += cn0
                            cn0Count++
                        }
                    }
                    gnssVisible = count
                    gnssUsedInFix = used
                    gnssMeanCn0 = if (cn0Count > 0) sumCn0 / cn0Count else 0.0
                    lastGnssMs = System.currentTimeMillis()
                }
            }
            @SuppressLint("MissingPermission")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                locationManager.registerGnssStatusCallback(context.mainExecutor, cb)
            } else {
                @Suppress("DEPRECATION")
                locationManager.registerGnssStatusCallback(cb, mainHandler)
            }
            gnssCallback = cb
        } catch (_: Throwable) {
        }
    }

    fun stopGnssMonitor() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val cb = gnssCallback as? GnssStatus.Callback ?: return
        try {
            locationManager?.unregisterGnssStatusCallback(cb)
        } catch (_: Throwable) {
        } finally {
            gnssCallback = null
        }
    }

    fun inspectAsync(sampleFreshLocations: Boolean, onDone: (Map<String, Any?>) -> Unit) {
        bgExecutor.execute {
            val result = inspectSync(sampleFreshLocations)
            mainHandler.post { onDone(result) }
        }
    }

    @SuppressLint("MissingPermission")
    private fun inspectSync(sampleFresh: Boolean): Map<String, Any?> {
        val nowMs = System.currentTimeMillis()
        val hasFine = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val hasCoarse = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED

        var gpsLoc: Location? = null
        var netLoc: Location? = null
        var fusedLoc: Location? = null
        var passiveLoc: Location? = null

        if ((hasFine || hasCoarse) && locationManager != null) {
            gpsLoc = safeLastKnown(LocationManager.GPS_PROVIDER)
            netLoc = safeLastKnown(LocationManager.NETWORK_PROVIDER)
            passiveLoc = safeLastKnown(LocationManager.PASSIVE_PROVIDER)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                fusedLoc = safeLastKnown(LocationManager.FUSED_PROVIDER)
            }

            if (sampleFresh) {
                val freshGps = requestSingleNativeFix(LocationManager.GPS_PROVIDER, 2200)
                if (freshGps != null) gpsLoc = freshGps
                val freshNet = requestSingleNativeFix(LocationManager.NETWORK_PROVIDER, 2000)
                if (freshNet != null) netLoc = freshNet
            }
        }

        val mockSources = mutableListOf<String>()
        val providersMap = mapOf(
            "gps" to gpsLoc,
            "network" to netLoc,
            "fused" to fusedLoc,
            "passive" to passiveLoc
        )
        for ((name, loc) in providersMap) {
            if (loc != null && isLocationMocked(loc)) {
                mockSources.add("provider:$name")
            }
        }

        val gpsNetDist: Double? = if (gpsLoc != null && netLoc != null) {
            gpsLoc.distanceTo(netLoc).toDouble()
        } else {
            null
        }

        val pkgAudit = scanInstalledPackages()
        val rootAudit = checkRootHooksAndIntegrity()
        val emuAudit = checkEmulator()
        val devOptsEnabled = isDeveloperOptionsEnabled()
        val isCloned = checkAppClonerPath()

        val result = HashMap<String, Any?>()
        result["anyProviderIsMock"] = mockSources.isNotEmpty()
        result["mockProviderSources"] = mockSources
        result["gpsNetworkDistanceMeters"] = gpsNetDist

        if (gpsLoc != null) {
            result["gpsLat"] = gpsLoc.latitude
            result["gpsLon"] = gpsLoc.longitude
            result["gpsAccuracy"] = gpsLoc.accuracy.toDouble()
            result["gpsHasAltitude"] = gpsLoc.hasAltitude()
            result["gpsAltitude"] = gpsLoc.altitude
            result["gpsSpeed"] = gpsLoc.speed.toDouble()
            result["gpsBearing"] = gpsLoc.bearing.toDouble()
            result["gpsTimeMs"] = gpsLoc.time
            result["gpsAgeMs"] = (nowMs - gpsLoc.time).coerceAtLeast(0L)
            result["gpsIsMock"] = isLocationMocked(gpsLoc)
        }
        if (netLoc != null) {
            result["netLat"] = netLoc.latitude
            result["netLon"] = netLoc.longitude
            result["netAccuracy"] = netLoc.accuracy.toDouble()
            result["netTimeMs"] = netLoc.time
            result["netAgeMs"] = (nowMs - netLoc.time).coerceAtLeast(0L)
            result["netIsMock"] = isLocationMocked(netLoc)
        }

        result["gnssSatellitesVisible"] = gnssVisible
        result["gnssSatellitesUsedInFix"] = gnssUsedInFix
        result["gnssMeanCn0DbHz"] = gnssMeanCn0
        result["gnssAgeMs"] = if (lastGnssMs > 0L) (nowMs - lastGnssMs).coerceAtLeast(0L) else -1L

        result["developerOptionsEnabled"] = devOptsEnabled
        result["installedMockApps"] = pkgAudit.mockApps
        result["activeMockApps"] = pkgAudit.activeMockApps
        result["installedRootHookApps"] = pkgAudit.rootHookApps

        result["isRootedOrHooked"] = rootAudit.isTampered || pkgAudit.rootHookApps.isNotEmpty()
        result["rootReasons"] = (rootAudit.reasons + pkgAudit.rootHookApps.map { "pkg:$it" }).distinct()
        result["softRootSignals"] = rootAudit.softSignals
        result["isEmulator"] = emuAudit.first
        result["emulatorReason"] = emuAudit.second
        result["isClonedApp"] = isCloned
        return result
    }

    private fun safeLastKnown(provider: String): Location? {
        return try {
            if (locationManager?.isProviderEnabled(provider) == true || provider == LocationManager.PASSIVE_PROVIDER) {
                @SuppressLint("MissingPermission")
                locationManager?.getLastKnownLocation(provider)
            } else {
                null
            }
        } catch (_: Throwable) {
            null
        }
    }

    @SuppressLint("MissingPermission")
    private fun requestSingleNativeFix(provider: String, timeoutMs: Long): Location? {
        val mgr = locationManager ?: return null
        try {
            if (!mgr.isProviderEnabled(provider)) return null
        } catch (_: Throwable) {
            return null
        }

        val ref = AtomicReference<Location?>(null)
        val latch = CountDownLatch(1)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val cancelSignal = CancellationSignal()
            mainHandler.post {
                try {
                    mgr.getCurrentLocation(
                        provider,
                        cancelSignal,
                        bgExecutor
                    ) { loc ->
                        ref.set(loc)
                        latch.countDown()
                    }
                } catch (_: Throwable) {
                    latch.countDown()
                }
            }
            latch.await(timeoutMs, TimeUnit.MILLISECONDS)
            try {
                cancelSignal.cancel()
            } catch (_: Throwable) {
            }
            return ref.get()
        } else {
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    ref.set(location)
                    latch.countDown()
                    try {
                        mgr.removeUpdates(this)
                    } catch (_: Throwable) {
                    }
                }

                @Deprecated("Deprecated in Android API")
                override fun onStatusChanged(p: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(p: String) {}
                override fun onProviderDisabled(p: String) {
                    latch.countDown()
                }
            }
            mainHandler.post {
                try {
                    mgr.requestLocationUpdates(provider, 0L, 0f, listener, Looper.getMainLooper())
                } catch (_: Throwable) {
                    latch.countDown()
                }
            }
            latch.await(timeoutMs, TimeUnit.MILLISECONDS)
            mainHandler.post {
                try {
                    mgr.removeUpdates(listener)
                } catch (_: Throwable) {
                }
            }
            return ref.get()
        }
    }

    private fun isLocationMocked(loc: Location): Boolean {
        val api31Mock = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                loc.isMock
            } catch (_: Throwable) {
                false
            }
        } else {
            false
        }
        @Suppress("DEPRECATION")
        val legacyMock = try {
            loc.isFromMockProvider
        } catch (_: Throwable) {
            false
        }
        val extrasMock = try {
            val ex = loc.extras
            ex != null && (
                ex.getBoolean("mockLocation", false) ||
                ex.getBoolean("is_mock", false) ||
                ex.getBoolean("mock", false)
            )
        } catch (_: Throwable) {
            false
        }
        val provName = (loc.provider ?: "").lowercase()
        val suspiciousProviderName = provName.contains("mock") || provName.contains("fake")
        return api31Mock || legacyMock || extrasMock || suspiciousProviderName
    }

    private fun isDeveloperOptionsEnabled(): Boolean {
        return try {
            Settings.Global.getInt(
                context.contentResolver,
                Settings.Global.DEVELOPMENT_SETTINGS_ENABLED,
                0
            ) == 1
        } catch (_: Throwable) {
            false
        }
    }

    private data class PackageScanResult(
        val mockApps: List<String>,
        val activeMockApps: List<String>,
        val rootHookApps: List<String>
    )

    private fun scanInstalledPackages(): PackageScanResult {
        val pm = context.packageManager
        val mockApps = mutableListOf<String>()
        val activeMockApps = mutableListOf<String>()
        val rootHookApps = mutableListOf<String>()

        val packages: List<PackageInfo> = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong()))
            } else {
                @Suppress("DEPRECATION")
                pm.getInstalledPackages(PackageManager.GET_PERMISSIONS)
            }
        } catch (_: Throwable) {
            emptyList()
        }

        val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
        val enabledAccessibilityPkgs = getEnabledAccessibilityPackages()

        val spooferSubstrings = listOf(
            "fakegps", "fake_gps", "fake.gps", "fakelocation", "fake_location", "fake.location",
            "mocklocation", "mock_location", "mock.location", "gpsemulator", "gps_emulator",
            "gps.emulator", "gpsjoystick", "gps_joystick", "gps.joystick", "gpsspoofer",
            "fr.dvilleneuve.lockito", "com.lexa.fakegps", "com.incorporateapps.fakegps",
            "com.blogspot.newapphorizons.fakegps", "com.gsmartstudio.fakegps", "com.lkr.fakelocation",
            "com.rosteam.gpsemulator", "ru.gavrikov.mocklocations", "com.theappninjas.fakegpsjoystick",
            "org.hola.gpslocation", "com.pe.fakegpsrun", "com.evezzon.fakegps", "com.kfn.fakegps",
            "imyfone.anyto", "itoolab.anygo", "drfone.virtual", "tenorshare.ianygo",
            "com.tw.mocklocation", "com.lerist.fakelocation"
        )

        val rootHookPkgs = listOf(
            "com.topjohnwu.magisk", "io.github.huskydg.magisk", "me.weishu.kernelsu",
            "me.bmax.apatch", "de.robv.android.xposed", "org.lsposed.manager",
            "io.github.lsposed.manager", "org.meowcat.edxposed.manager", "com.saurik.substrate",
            "com.github.thepiemonkey.hidemocklocation",
            "eu.chainfire.supersu", "com.koushikdutta.superuser",
            "com.noshufou.android.su", "com.kingroot.kinguser"
        )

        for (pkgInfo in packages) {
            val pkg = pkgInfo.packageName ?: continue
            if (pkg == context.packageName) continue
            val appInfo = pkgInfo.applicationInfo ?: continue
            val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0 ||
                (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
            if (isSystem) continue

            val pkgLower = pkg.lowercase()
            val label = try {
                pm.getApplicationLabel(appInfo).toString()
            } catch (_: Throwable) {
                pkg
            }

            if (rootHookPkgs.any { pkgLower == it || pkgLower.startsWith("$it.") }) {
                rootHookApps.add("$label ($pkg)")
                continue
            }

            val reqPerms = pkgInfo.requestedPermissions ?: emptyArray()
            val hasMockPermission = reqPerms.any {
                it == "android.permission.ACCESS_MOCK_LOCATION"
            }
            val matchesSpooferName = spooferSubstrings.any { pkgLower.contains(it) }

            if (hasMockPermission || matchesSpooferName) {
                val entry = "$label ($pkg)"
                mockApps.add(entry)

                var isActivelySelected = false
                if (appOps != null) {
                    try {
                        @Suppress("DEPRECATION")
                        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            appOps.unsafeCheckOpNoThrow("android:mock_location", appInfo.uid, pkg)
                        } else {
                            appOps.checkOpNoThrow("android:mock_location", appInfo.uid, pkg)
                        }
                        if (mode == AppOpsManager.MODE_ALLOWED) {
                            isActivelySelected = true
                        }
                    } catch (_: Throwable) {
                    }
                }
                if (enabledAccessibilityPkgs.contains(pkgLower)) {
                    isActivelySelected = true
                }
                if (isActivelySelected) {
                    activeMockApps.add(entry)
                }
            }
        }

        return PackageScanResult(
            mockApps = mockApps.distinct(),
            activeMockApps = activeMockApps.distinct(),
            rootHookApps = rootHookApps.distinct()
        )
    }

    private fun getEnabledAccessibilityPackages(): Set<String> {
        return try {
            val am = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
                ?: return emptySet()
            val list = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            list.mapNotNull { it.resolveInfo?.serviceInfo?.packageName?.lowercase() }.toSet()
        } catch (_: Throwable) {
            emptySet()
        }
    }

    private data class RootAuditResult(
        val isTampered: Boolean,
        val reasons: List<String>,
        val softSignals: List<String>
    )

    private fun checkRootHooksAndIntegrity(): RootAuditResult {
        val reasons = mutableListOf<String>()
        val softSignals = mutableListOf<String>()

        val suPaths = listOf(
            "/system/bin/su", "/system/xbin/su", "/sbin/su",
            "/data/local/su", "/data/local/bin/su", "/data/local/xbin/su",
            "/system/sd/xbin/su", "/system/bin/failsafe/su", "/su/bin/su",
            "/system/app/Superuser.apk",
            "/data/adb/magisk", "/data/adb/ksu", "/data/adb/ap"
        )
        for (p in suPaths) {
            try {
                if (File(p).exists()) reasons.add("bin:$p")
            } catch (_: Throwable) {
            }
        }

        // Signaux faibles OEM (fréquents sur ROM constructeur Transsion/Xiaomi/Mediatek non rootées) :
        // enregistrés en télémétrie uniquement sans bloquer un appareil sain.
        try {
            if ((Build.TAGS ?: "").contains("test-keys", ignoreCase = true)) {
                softSignals.add("build:test-keys")
            }
        } catch (_: Throwable) {
        }

        val roDebuggable = readSystemProp("ro.debuggable")
        if (roDebuggable == "1") softSignals.add("prop:ro.debuggable=1")

        val roSecure = readSystemProp("ro.secure")
        if (roSecure == "0") softSignals.add("prop:ro.secure=0")

        val isAppDebuggable = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!isAppDebuggable && (Debug.isDebuggerConnected() || Debug.waitingForDebugger())) {
            reasons.add("debugger_attached")
        }

        val suspiciousLibs = listOf(
            "frida-agent", "frida-gadget", "frida-server", "libfrida",
            "libxposed", "xposedbridge", "liblspd", "lsposed", "edxposed",
            "libsubstrate", "cydiasubstrate", "zygisk", "libriru",
            "libmagisk", "magiskhide"
        )
        try {
            File("/proc/self/maps").bufferedReader().useLines { lines ->
                lines.forEach { line ->
                    val low = line.lowercase()
                    for (lib in suspiciousLibs) {
                        if (low.contains(lib)) {
                            reasons.add("mem:$lib")
                            break
                        }
                    }
                }
            }
        } catch (_: Throwable) {
        }

        try {
            File("/proc/self/mounts").bufferedReader().useLines { lines ->
                lines.forEach { line ->
                    val low = line.lowercase()
                    if (low.contains("magisk") || low.contains("/data/adb") || low.contains("kernelsu") || low.contains("apatch")) {
                        reasons.add("mount:root_overlay")
                    }
                }
            }
        } catch (_: Throwable) {
        }

        val distinct = reasons.distinct()
        return RootAuditResult(distinct.isNotEmpty(), distinct, softSignals.distinct())
    }

    private fun readSystemProp(propName: String): String {
        return try {
            val proc = Runtime.getRuntime().exec(arrayOf("/system/bin/getprop", propName))
            BufferedReader(InputStreamReader(proc.inputStream)).use { br ->
                (br.readLine() ?: "").trim()
            }
        } catch (_: Throwable) {
            ""
        }
    }

    private fun checkEmulator(): Pair<Boolean, String?> {
        val fp = (Build.FINGERPRINT ?: "").lowercase()
        val model = (Build.MODEL ?: "").lowercase()
        val mfg = (Build.MANUFACTURER ?: "").lowercase()
        val hw = (Build.HARDWARE ?: "").lowercase()
        val prod = (Build.PRODUCT ?: "").lowercase()

        val signals = listOf(
            fp.startsWith("generic"),
            fp.startsWith("unknown"),
            fp.contains("vbox"),
            model.contains("google_sdk"),
            model.contains("emulator"),
            model.contains("android sdk built for"),
            mfg.contains("genymotion"),
            hw.contains("goldfish"),
            hw.contains("ranchu"),
            hw.contains("vbox86"),
            prod.contains("sdk_gphone"),
            prod.contains("emulator"),
            prod.contains("nox"),
            prod.contains("bluestacks")
        )
        return if (signals.any { it }) {
            true to "${Build.MANUFACTURER} ${Build.MODEL} (${Build.HARDWARE})"
        } else {
            false to null
        }
    }

    private fun checkAppClonerPath(): Boolean {
        return try {
            val path = context.filesDir.absolutePath.lowercase()
            val clonerHints = listOf("virtualapp", "parallel_space", "dualspace", "lbe_parallel", "excelliance", "dkplugin", "multiapp", "cloneapp")
            clonerHints.any { path.contains(it) } || !path.contains(context.packageName.lowercase())
        } catch (_: Throwable) {
            false
        }
    }
}
