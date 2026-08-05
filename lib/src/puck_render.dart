part of mapbox_maps_flutter;

/// The coordinate the location puck is currently *drawn* at.
///
/// Distinct from the last location the puck was given: the SDK eases the puck
/// toward each new fix, so between fixes it renders somewhere in between.
class PuckRenderPosition {
  /// Creates a rendered puck position.
  const PuckRenderPosition({required this.lng, required this.lat});

  /// Longitude, in decimal degrees (WGS84).
  final double lng;

  /// Latitude, in decimal degrees (WGS84).
  final double lat;

  /// Decodes a position emitted by the platform side.
  static PuckRenderPosition decode(Object result) {
    final map = (result as Map).cast<String, Object?>();
    return PuckRenderPosition(
      lng: (map['lng']! as num).toDouble(),
      lat: (map['lat']! as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PuckRenderPosition && other.lng == lng && other.lat == lat;

  @override
  int get hashCode => Object.hash(lng, lat);

  @override
  String toString() => 'PuckRenderPosition(lng: $lng, lat: $lat)';
}

/// Streams the rendered position of a single map's location puck.
///
/// Obtain the stream scoped to a map via [MapboxMap.onPuckRenderPosition].
class PuckRenderPositionStream {
  /// Creates a stream controller for one map.
  ///
  /// [binaryMessenger] is used for platform channel communication.
  /// [channelSuffix] is the per-map channel suffix and must match the suffix
  /// used on the platform side.
  PuckRenderPositionStream({
    required this.binaryMessenger,
    required this.channelSuffix,
  }) {
    _channel = EventChannel(
      'com.mapbox.maps.flutter/${channelSuffix.toString()}/puck-render',
      const StandardMethodCodec(),
      binaryMessenger,
    );
  }

  /// The messenger used for platform channel communication.
  final BinaryMessenger binaryMessenger;

  /// The per-map channel suffix.
  final int channelSuffix;

  late final EventChannel _channel;

  Stream<PuckRenderPosition>? _stream;

  /// Emits the puck's rendered position as it moves.
  ///
  /// The platform side only observes the puck while this stream has a
  /// listener, and rate-limits emissions; a stationary puck emits nothing.
  Stream<PuckRenderPosition> get stream =>
      _stream ??= _channel
          .receiveBroadcastStream()
          .map((event) => PuckRenderPosition.decode(event as Object));
}
