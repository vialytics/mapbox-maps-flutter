package com.mapbox.maps.mapbox_maps

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.mapbox.geojson.Point
import com.mapbox.maps.MapView
import com.mapbox.maps.plugin.locationcomponent.OnIndicatorPositionChangedListener
import com.mapbox.maps.plugin.locationcomponent.location
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sqrt

/**
 * Streams the location puck's *rendered* position to Dart.
 *
 * The puck does not sit on the last location it was given: the SDK eases it
 * toward each new fix, so at any instant it is drawn somewhere between the
 * previous fix and the newest one. Anything the app draws attached to the puck
 * — a live track line, an annotation, a camera anchor — therefore has to follow
 * the *rendered* position, not the raw fix, or it drifts ahead of the puck by
 * up to one fix interval.
 *
 * [OnIndicatorPositionChangedListener] is the SDK's answer to that; this
 * controller exposes it over an `EventChannel`. The listener is only registered
 * while Dart is listening, so a map that never asks for the stream pays
 * nothing.
 */
class PuckRenderPositionController(
  private val mapView: MapView
) : EventChannel.StreamHandler {

  private val mainHandler = Handler(Looper.getMainLooper())
  private var channel: EventChannel? = null
  private var sink: EventChannel.EventSink? = null
  private var lastEmitted: Point? = null
  private var lastEmittedAt: Long = 0

  private val listener = OnIndicatorPositionChangedListener { point -> onIndicatorPosition(point) }

  fun setup(messenger: BinaryMessenger, channelSuffix: String) {
    channel = EventChannel(
      messenger,
      "com.mapbox.maps.flutter/$channelSuffix/puck-render"
    ).also { it.setStreamHandler(this) }
  }

  fun dispose() {
    detachListener()
    channel?.setStreamHandler(null)
    channel = null
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    sink = events
    lastEmitted = null
    lastEmittedAt = 0
    // Remove first: a re-listen without an intervening cancel would otherwise
    // register the same listener twice and double every callback.
    mapView.location.removeOnIndicatorPositionChangedListener(listener)
    mapView.location.addOnIndicatorPositionChangedListener(listener)
  }

  override fun onCancel(arguments: Any?) {
    detachListener()
  }

  private fun detachListener() {
    mapView.location.removeOnIndicatorPositionChangedListener(listener)
    sink = null
  }

  private fun onIndicatorPosition(point: Point) {
    if (Looper.myLooper() == Looper.getMainLooper()) {
      emit(point)
    } else {
      mainHandler.post { emit(point) }
    }
  }

  private fun emit(point: Point) {
    val currentSink = sink ?: return
    // Monotonic: a wall clock can step backwards on an NTP correction, and a
    // negative interval would suppress every emission until the clock caught
    // up — i.e. the puck would silently stop reporting.
    val now = SystemClock.elapsedRealtime()
    val previous = lastEmitted
    if (previous != null) {
      if (now - lastEmittedAt < MIN_INTERVAL_MS) return
      if (metersBetween(previous, point) < MIN_DISTANCE_METERS) return
    }
    lastEmitted = point
    lastEmittedAt = now
    currentSink.success(mapOf("lng" to point.longitude(), "lat" to point.latitude()))
  }

  /**
   * Equirectangular approximation. Exact enough two orders of magnitude below
   * the sub-metre threshold it gates, and avoids pulling in a geo dependency
   * for one comparison.
   */
  private fun metersBetween(from: Point, to: Point): Double {
    val meanLatRad = Math.toRadians((from.latitude() + to.latitude()) / 2)
    val dLat = (to.latitude() - from.latitude()) * METERS_PER_DEGREE_LAT
    val dLng = (to.longitude() - from.longitude()) * METERS_PER_DEGREE_LAT * abs(cos(meanLatRad))
    return sqrt(dLat * dLat + dLng * dLng)
  }

  private companion object {
    /**
     * The puck re-renders every frame — far more often than a GeoJSON source
     * can usefully be rewritten. Emissions are rate-limited, and suppressed
     * entirely while the puck is effectively stationary, so a standing vehicle
     * produces no channel traffic at all.
     */
    const val MIN_INTERVAL_MS = 100L
    const val MIN_DISTANCE_METERS = 0.25
    const val METERS_PER_DEGREE_LAT = 111_320.0
  }
}
