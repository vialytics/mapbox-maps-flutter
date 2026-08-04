part of mapbox_maps_flutter;

/// A single location fix pushed to the built-in location puck while the
/// location override is active, see [MapboxMap.enableLocationOverride].
class PuckOverrideLocation {
  /// Creates a location fix.
  const PuckOverrideLocation({
    required this.lng,
    required this.lat,
    required this.timestampMs,
    this.horizontalAccuracy,
    this.bearing,
  });

  /// Longitude, in decimal degrees (WGS84).
  final double lng;

  /// Latitude, in decimal degrees (WGS84).
  final double lat;

  /// The estimated horizontal accuracy of this fix, radial, in meters.
  final double? horizontalAccuracy;

  /// The bearing, in degrees, clockwise from north.
  ///
  /// When null the puck keeps its previous bearing.
  final double? bearing;

  /// The UTC time of this fix, in milliseconds since epoch.
  final int timestampMs;

  /// Encodes this fix into a channel-safe map.
  Map<String, Object?> encode() {
    return <String, Object?>{
      'lng': lng,
      'lat': lat,
      'horizontalAccuracy': horizontalAccuracy,
      'bearing': bearing,
      'timestampMs': timestampMs,
    };
  }

  /// Decodes a fix previously produced by [encode].
  static PuckOverrideLocation decode(Object result) {
    final map = (result as Map).cast<String, Object?>();
    return PuckOverrideLocation(
      lng: (map['lng']! as num).toDouble(),
      lat: (map['lat']! as num).toDouble(),
      horizontalAccuracy: (map['horizontalAccuracy'] as num?)?.toDouble(),
      bearing: (map['bearing'] as num?)?.toDouble(),
      timestampMs: (map['timestampMs']! as num).toInt(),
    );
  }
}

/// Drives the built-in location puck of a single map from an app-provided
/// location stream instead of the platform location services.
///
/// Obtain the instance scoped to a map via [MapboxMap.enableLocationOverride],
/// [MapboxMap.pushOverrideLocation] and [MapboxMap.disableLocationOverride].
class PuckLocationOverride {
  /// Creates a new override controller.
  ///
  /// [binaryMessenger] is used for platform channel communication.
  /// [channelSuffix] is the per-map channel suffix and must match the suffix
  /// used on the platform side.
  PuckLocationOverride({
    required this.binaryMessenger,
    required this.channelSuffix,
  }) {
    _channel = MethodChannel(
      'com.mapbox.maps.flutter/${channelSuffix.toString()}/location-override',
      const StandardMethodCodec(),
      binaryMessenger,
    );
  }

  /// The messenger used for platform channel communication.
  final BinaryMessenger binaryMessenger;

  /// The per-map channel suffix.
  final int channelSuffix;

  late final MethodChannel _channel;

  /// Installs a custom location provider on the map's location component.
  ///
  /// After this call the puck no longer follows the platform location
  /// services; it only moves when a fix is delivered via [push].
  /// The compass/heading source stays native.
  Future<void> enable() {
    return _channel.invokeMethod('locationOverride#enable');
  }

  /// Forwards a single [location] fix to the puck.
  ///
  /// Throws a [PlatformException] if the override is not enabled.
  Future<void> push(PuckOverrideLocation location) {
    return _channel.invokeMethod('locationOverride#push', location.encode());
  }

  /// Restores the platform default location provider.
  Future<void> disable() {
    return _channel.invokeMethod('locationOverride#disable');
  }
}
