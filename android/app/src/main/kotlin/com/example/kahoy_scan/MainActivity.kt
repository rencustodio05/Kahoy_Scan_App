package com.example.kahoy_scan

import android.Manifest
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val manager by lazy { getSystemService(LOCATION_SERVICE) as LocationManager }
    private val provider = LocationManager.GPS_PROVIDER
    private val timeout = Runnable { finishLocationRead() }
    private val estimateTimeout = Runnable { finishLocationRead() }
    private var listening = false
    private var listeningForEstimate = false
    private var readResult: MethodChannel.Result? = null
    private var readingAtShutter = false
    private var recentFix: Location? = null
    private var bestFix: Location? = null
    private var deviceEstimate: Location? = null

    private val listener = object : LocationListener {
        override fun onLocationChanged(location: Location) {
            if (location.provider != provider) {
                considerEstimate(location)
                return
            }
            if (!isFresh(location)) return
            recentFix = location
            if (readResult != null) consider(location)
        }

        override fun onProviderDisabled(provider: String) {
            if (provider == this@MainActivity.provider &&
                (readingAtShutter || readResult == null || !listeningForEstimate)) {
                finishLocationRead()
            }
        }

        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Required by LocationListener on older Android versions")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kahoy_scan/capture_location")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepare" -> {
                        if (readResult == null && startLocationUpdates()) {
                            handler.removeCallbacks(timeout)
                            handler.postDelayed(timeout, 120_000L)
                        }
                        result.success(null)
                    }
                    "read" -> readLocation(call.argument<Boolean>("atShutter") == true, result)
                    "cancel" -> {
                        finishLocationRead()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startLocationUpdates(): Boolean {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            return false
        }
        return try {
            if (!manager.isProviderEnabled(provider)) return false
            if (!listening) {
                manager.requestLocationUpdates(provider, 1000L, 0f, listener, Looper.getMainLooper())
                listening = true
            }
            true
        } catch (_: SecurityException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        }
    }

    private fun readLocation(atShutter: Boolean, result: MethodChannel.Result) {
        if (readResult != null ||
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED
        ) {
            result.success(null)
            return
        }
        val gpsAvailable = startLocationUpdates()
        readResult = result
        readingAtShutter = atShutter
        if (atShutter && !gpsAvailable) {
            finishLocationRead()
            return
        }
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, if (atShutter) 12_000L else 60_000L)

        // The device may already have a current GPS fix from another foreground app.
        val cachedFix = try {
            manager.getLastKnownLocation(provider)
        } catch (_: SecurityException) {
            null
        }
        val fixes = listOfNotNull(recentFix, cachedFix).filter { isFresh(it) }
        val fix = if (atShutter) {
            fixes.maxByOrNull { it.elapsedRealtimeNanos }
        } else {
            fixes.minByOrNull { it.accuracy }
        }
        fix?.let(::consider)
        if (readResult == null || atShutter) return

        startDeviceEstimate()
        if (!gpsAvailable && !listeningForEstimate) finishLocationRead()
    }

    private fun startDeviceEstimate() {
        val providers = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(LocationManager.FUSED_PROVIDER, LocationManager.NETWORK_PROVIDER)
        } else {
            listOf(LocationManager.NETWORK_PROVIDER)
        }
        for (candidate in providers) {
            try {
                if (!manager.isProviderEnabled(candidate)) continue
                manager.requestLocationUpdates(candidate, 1_000L, 0f, listener, Looper.getMainLooper())
                listeningForEstimate = true
                manager.getLastKnownLocation(candidate)?.let(::considerEstimate)
            } catch (_: SecurityException) {
                continue
            } catch (_: IllegalArgumentException) {
                continue
            }
        }
    }

    private fun considerEstimate(location: Location) {
        if (readResult == null || readingAtShutter || !isFresh(location, 30_000_000_000L)) return
        if (deviceEstimate == null) handler.postDelayed(estimateTimeout, 6_000L)
        if (location.accuracy < (deviceEstimate?.accuracy ?: Float.POSITIVE_INFINITY)) {
            deviceEstimate = location
        }
    }

    private fun isFresh(location: Location, maxAgeNanos: Long = 8_000_000_000L): Boolean {
        val ageNanos = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
        return ageNanos in 0..maxAgeNanos && location.hasAccuracy() &&
            location.accuracy.isFinite() && location.accuracy > 0
    }

    private fun consider(location: Location) {
        if (location.accuracy < (bestFix?.accuracy ?: Float.POSITIVE_INFINITY)) bestFix = location
        if (readingAtShutter || location.accuracy <= 25) finishLocationRead()
    }

    private fun finishLocationRead() {
        handler.removeCallbacks(timeout)
        handler.removeCallbacks(estimateTimeout)
        if (listening || listeningForEstimate) {
            listening = false
            listeningForEstimate = false
            manager.removeUpdates(listener)
        }
        val result = readResult
        readResult = null
        readingAtShutter = false
        val isEstimate = bestFix == null && deviceEstimate != null
        val fix = bestFix ?: deviceEstimate
        bestFix = null
        deviceEstimate = null
        recentFix = null
        result?.success(fix?.let {
            mapOf(
                "latitude" to it.latitude,
                "longitude" to it.longitude,
                "accuracyMeters" to it.accuracy.toDouble(),
                    "isEstimate" to isEstimate,
            )
        })
    }

    override fun onStop() {
        finishLocationRead()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        finishLocationRead()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kahoy_scan/capture_location")
            .setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
