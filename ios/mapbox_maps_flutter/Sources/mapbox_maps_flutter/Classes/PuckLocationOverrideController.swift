import Combine
import CoreLocation
import Flutter
@_spi(Experimental) import MapboxMaps

/// Lets the Dart side drive the built-in location puck by replacing the map's
/// location data model with one fed from location fixes pushed over a raw
/// method channel. Only the location source is overridden — the heading
/// (compass) source stays native.
final class PuckLocationOverrideController {
    private let mapView: MapView
    private var channel: FlutterMethodChannel?
    private let locationSubject = CurrentValueSubject<[Location]?, Never>(nil)
    private var headingProvider: AppleLocationProvider?
    private var overrideActive = false

    init(withMapView mapView: MapView) {
        self.mapView = mapView
    }

    func setup(messenger: SuffixBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name: "com.mapbox.maps.flutter/\(messenger.suffix)/location-override",
            binaryMessenger: messenger.messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            self?.onMethodCall(methodCall: call, result: result)
        }
        self.channel = channel
    }

    func tearDown() {
        channel?.setMethodCallHandler(nil)
        channel = nil
    }

    private func onMethodCall(methodCall: FlutterMethodCall, result: @escaping FlutterResult) {
        switch methodCall.method {
        case "locationOverride#enable":
            enableOverride()
            result(nil)
        case "locationOverride#push":
            pushLocation(methodCall: methodCall, result: result)
        case "locationOverride#disable":
            disableOverride()
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func enableOverride() {
        guard !overrideActive else { return }

        // Keep the compass source native while location comes from Dart.
        let headingProvider = AppleLocationProvider()
        self.headingProvider = headingProvider
        mapView.location.dataModel = LocationDataModel(
            location: locationSubject.compactMap { $0 }.eraseToAnyPublisher(),
            heading: headingProvider.onHeadingUpdate.eraseToAnyPublisher())
        overrideActive = true
    }

    private func pushLocation(methodCall: FlutterMethodCall, result: @escaping FlutterResult) {
        guard overrideActive else {
            result(FlutterError(
                code: "LOCATION_OVERRIDE_DISABLED",
                message: "pushOverrideLocation called without enableLocationOverride.",
                details: nil))
            return
        }
        guard let arguments = methodCall.arguments as? [String: Any],
              let lng = arguments["lng"] as? Double,
              let lat = arguments["lat"] as? Double
        else {
            result(FlutterError(
                code: "INVALID_ARGUMENTS",
                message: "lng and lat cannot be null",
                details: nil))
            return
        }

        let timestamp = (arguments["timestampMs"] as? NSNumber)
            .map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date()
        let location = Location(
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng),
            timestamp: timestamp,
            horizontalAccuracy: arguments["horizontalAccuracy"] as? Double,
            bearing: arguments["bearing"] as? Double)

        // The location data model requires updates on the main thread.
        onMainThread { [locationSubject] in
            locationSubject.send([location])
        }
        result(nil)
    }

    private func disableOverride() {
        guard overrideActive else { return }
        mapView.location.dataModel = LocationDataModel.createDefault()
        headingProvider = nil
        locationSubject.send(nil)
        overrideActive = false
    }

    private func onMainThread(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
