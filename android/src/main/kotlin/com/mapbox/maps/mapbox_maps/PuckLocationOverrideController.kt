package com.mapbox.maps.mapbox_maps

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.mapbox.geojson.Point
import com.mapbox.maps.MapView
import com.mapbox.maps.plugin.locationcomponent.DefaultLocationProvider
import com.mapbox.maps.plugin.locationcomponent.LocationConsumer
import com.mapbox.maps.plugin.locationcomponent.LocationProvider
import com.mapbox.maps.plugin.locationcomponent.location
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Lets the Dart side drive the built-in location puck by installing a custom
 * [LocationProvider] on the map's location component and forwarding location
 * fixes pushed over a raw method channel.
 */
class PuckLocationOverrideController(
  private val mapView: MapView,
  private val context: Context
) : MethodChannel.MethodCallHandler {

  private val mainHandler = Handler(Looper.getMainLooper())
  private val overrideProvider = PuckOverrideLocationProvider()
  private var previousProvider: LocationProvider? = null
  private var overrideActive = false
  private var channel: MethodChannel? = null

  fun setup(messenger: BinaryMessenger, channelSuffix: String) {
    channel = MethodChannel(
      messenger,
      "com.mapbox.maps.flutter/$channelSuffix/location-override"
    ).also { it.setMethodCallHandler(this) }
  }

  fun dispose() {
    channel?.setMethodCallHandler(null)
    channel = null
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "locationOverride#enable" -> {
        enableOverride()
        result.success(null)
      }
      "locationOverride#push" -> pushLocation(call, result)
      "locationOverride#disable" -> {
        disableOverride()
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  private fun enableOverride() {
    if (overrideActive) {
      return
    }
    previousProvider = mapView.location.getLocationProvider()
    mapView.location.setLocationProvider(overrideProvider)
    overrideActive = true
  }

  private fun pushLocation(call: MethodCall, result: MethodChannel.Result) {
    if (!overrideActive) {
      result.error(
        "LOCATION_OVERRIDE_DISABLED",
        "pushOverrideLocation called without enableLocationOverride.",
        null
      )
      return
    }
    val lng = call.argument<Double>("lng")
    val lat = call.argument<Double>("lat")
    if (lng == null || lat == null) {
      result.error("INVALID_ARGUMENTS", "lng and lat cannot be null", null)
      return
    }
    val horizontalAccuracy = call.argument<Double>("horizontalAccuracy")
    val bearing = call.argument<Double>("bearing")
    runOnMainThread {
      overrideProvider.pushLocation(Point.fromLngLat(lng, lat), bearing, horizontalAccuracy)
    }
    result.success(null)
  }

  private fun disableOverride() {
    if (!overrideActive) {
      return
    }
    val restoredProvider = previousProvider ?: DefaultLocationProvider(context)
    mapView.location.setLocationProvider(restoredProvider)
    previousProvider = null
    overrideProvider.reset()
    overrideActive = false
  }

  private fun runOnMainThread(action: () -> Unit) {
    if (Looper.myLooper() == Looper.getMainLooper()) {
      action()
    } else {
      mainHandler.post(action)
    }
  }

  /**
   * A [LocationProvider] fed exclusively by [pushLocation]. The last known
   * fix is replayed to consumers registering late so a re-created puck
   * appears at its previous position immediately.
   */
  private class PuckOverrideLocationProvider : LocationProvider {
    private val consumers = mutableSetOf<LocationConsumer>()
    private var lastPoint: Point? = null
    private var lastBearing: Double? = null
    private var lastHorizontalAccuracy: Double? = null

    fun pushLocation(point: Point, bearing: Double?, horizontalAccuracy: Double?) {
      lastPoint = point
      bearing?.let { lastBearing = it }
      horizontalAccuracy?.let { lastHorizontalAccuracy = it }
      consumers.forEach { consumer -> forward(consumer, point, bearing, horizontalAccuracy) }
    }

    fun reset() {
      lastPoint = null
      lastBearing = null
      lastHorizontalAccuracy = null
    }

    override fun registerLocationConsumer(locationConsumer: LocationConsumer) {
      consumers.add(locationConsumer)
      lastPoint?.let { point ->
        forward(locationConsumer, point, lastBearing, lastHorizontalAccuracy)
      }
    }

    override fun unRegisterLocationConsumer(locationConsumer: LocationConsumer) {
      consumers.remove(locationConsumer)
    }

    private fun forward(
      consumer: LocationConsumer,
      point: Point,
      bearing: Double?,
      horizontalAccuracy: Double?
    ) {
      consumer.onLocationUpdated(point)
      bearing?.let { consumer.onBearingUpdated(it) }
      horizontalAccuracy?.let { consumer.onHorizontalAccuracyRadiusUpdated(it) }
    }
  }
}
