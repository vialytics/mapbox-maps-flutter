import CoreLocation
import Flutter
import QuartzCore
@_spi(Experimental) import MapboxMaps

/// Streams the location puck's *rendered* position to Dart.
///
/// The puck does not sit on the last location it was given: the SDK eases it
/// toward each new fix, so at any instant it is drawn somewhere between the
/// previous fix and the newest one. Anything the app draws attached to the
/// puck — a live track line, an annotation, a camera anchor — therefore has to
/// follow the *rendered* position, not the raw fix, or it drifts ahead of the
/// puck by up to one fix interval.
///
/// ``LocationManager/onPuckRender`` is the SDK's answer to that; this
/// controller exposes it over an `EventChannel`. The subscription to the SDK
/// only exists while Dart is listening, so a map that never asks for the
/// stream pays nothing.
final class PuckRenderPositionController: NSObject, FlutterStreamHandler {
    /// The puck re-renders on the display link — far more often than a GeoJSON
    /// source can usefully be rewritten. Emissions are therefore rate-limited,
    /// and suppressed entirely while the puck is effectively stationary, so a
    /// standing vehicle produces no channel traffic at all.
    private static let minInterval: TimeInterval = 0.1
    private static let minDistanceMeters: CLLocationDistance = 0.25

    private let mapView: MapView
    private var channel: FlutterEventChannel?
    private var cancelable: AnyCancelable?
    private var sink: FlutterEventSink?
    private var lastEmitted: CLLocationCoordinate2D?
    private var lastEmittedAt: TimeInterval = 0

    init(withMapView mapView: MapView) {
        self.mapView = mapView
    }

    func setup(messenger: SuffixBinaryMessenger) {
        let channel = FlutterEventChannel(
            name: "com.mapbox.maps.flutter/\(messenger.suffix)/puck-render",
            binaryMessenger: messenger.messenger)
        channel.setStreamHandler(self)
        self.channel = channel
    }

    func tearDown() {
        cancelable = nil
        sink = nil
        channel?.setStreamHandler(nil)
        channel = nil
    }

    func onListen(
        withArguments arguments: Any?,
        eventSink events: @escaping FlutterEventSink
    ) -> FlutterError? {
        sink = events
        lastEmitted = nil
        lastEmittedAt = 0
        cancelable = mapView.location.onPuckRender.observe { [weak self] data in
            self?.emit(data)
        }
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        cancelable = nil
        sink = nil
        return nil
    }

    /// `onPuckRender` is delivered on the display link, i.e. already on the
    /// main thread, which is also where a `FlutterEventSink` has to be called.
    /// Hopping defensively rather than asserting it: an event sink invoked off
    /// the platform thread is undefined behaviour, and this is the cheaper side
    /// of that bet.
    private func emit(_ data: PuckRenderingData) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.emit(data) }
            return
        }
        guard let sink else { return }
        let coordinate = data.location.coordinate
        // Monotonic: a wall clock can step backwards on an NTP correction, and
        // a negative interval would suppress every emission until the clock
        // caught up — i.e. the puck would silently stop reporting.
        let now = CACurrentMediaTime()

        if let last = lastEmitted {
            guard now - lastEmittedAt >= Self.minInterval else { return }
            let moved = CLLocation(latitude: last.latitude, longitude: last.longitude)
                .distance(from: CLLocation(
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude))
            guard moved >= Self.minDistanceMeters else { return }
        }

        lastEmitted = coordinate
        lastEmittedAt = now
        sink(["lng": coordinate.longitude, "lat": coordinate.latitude])
    }
}
