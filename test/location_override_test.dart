import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PuckOverrideLocation', () {
    test('encode produces the full payload map', () {
      const location = PuckOverrideLocation(
        lng: 9.18,
        lat: 48.77,
        horizontalAccuracy: 3.5,
        bearing: 271.0,
        timestampMs: 1722672000000,
      );

      expect(location.encode(), {
        'lng': 9.18,
        'lat': 48.77,
        'horizontalAccuracy': 3.5,
        'bearing': 271.0,
        'timestampMs': 1722672000000,
      });
    });

    test('encode keeps missing optionals as null entries', () {
      const location = PuckOverrideLocation(
        lng: -0.1,
        lat: 51.5,
        timestampMs: 1,
      );

      expect(location.encode(), {
        'lng': -0.1,
        'lat': 51.5,
        'horizontalAccuracy': null,
        'bearing': null,
        'timestampMs': 1,
      });
    });

    test('decode restores a fully populated fix', () {
      final decoded = PuckOverrideLocation.decode(<String, Object?>{
        'lng': 9.18,
        'lat': 48.77,
        'horizontalAccuracy': 3.5,
        'bearing': 271.0,
        'timestampMs': 1722672000000,
      });

      expect(decoded.lng, 9.18);
      expect(decoded.lat, 48.77);
      expect(decoded.horizontalAccuracy, 3.5);
      expect(decoded.bearing, 271.0);
      expect(decoded.timestampMs, 1722672000000);
    });

    test('decode tolerates missing optionals and integer coordinates', () {
      final decoded = PuckOverrideLocation.decode(<String, Object?>{
        'lng': 9,
        'lat': 48,
        'timestampMs': 1,
      });

      expect(decoded.lng, 9.0);
      expect(decoded.lat, 48.0);
      expect(decoded.horizontalAccuracy, isNull);
      expect(decoded.bearing, isNull);
      expect(decoded.timestampMs, 1);
    });

    test('decode round-trips encode', () {
      const original = PuckOverrideLocation(
        lng: 13.4,
        lat: 52.5,
        bearing: 90.0,
        timestampMs: 42,
      );

      final decoded = PuckOverrideLocation.decode(original.encode());

      expect(decoded.encode(), original.encode());
    });

    test('decode throws on a degenerate payload missing coordinates', () {
      expect(
        () => PuckOverrideLocation.decode(<String, Object?>{'timestampMs': 1}),
        throwsA(isA<TypeError>()),
      );
    });
  });

  group('PuckLocationOverride channel contract', () {
    const channelSuffix = 0;
    final channel =
        MethodChannel('com.mapbox.maps.flutter/$channelSuffix/location-override');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    late PuckLocationOverride override;
    late List<MethodCall> log;

    setUp(() {
      log = <MethodCall>[];
      override = PuckLocationOverride(
        binaryMessenger: messenger,
        channelSuffix: channelSuffix,
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        log.add(call);
        return null;
      });
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('enable invokes locationOverride#enable without arguments', () async {
      await override.enable();

      expect(log, hasLength(1));
      expect(log.single.method, 'locationOverride#enable');
      expect(log.single.arguments, isNull);
    });

    test('push invokes locationOverride#push with the encoded fix', () async {
      await override.push(const PuckOverrideLocation(
        lng: 9.18,
        lat: 48.77,
        horizontalAccuracy: 3.5,
        bearing: 271.0,
        timestampMs: 1722672000000,
      ));

      expect(log, hasLength(1));
      expect(log.single.method, 'locationOverride#push');
      expect(log.single.arguments, {
        'lng': 9.18,
        'lat': 48.77,
        'horizontalAccuracy': 3.5,
        'bearing': 271.0,
        'timestampMs': 1722672000000,
      });
    });

    test('disable invokes locationOverride#disable without arguments',
        () async {
      await override.disable();

      expect(log, hasLength(1));
      expect(log.single.method, 'locationOverride#disable');
      expect(log.single.arguments, isNull);
    });

    test('push surfaces platform errors as PlatformException', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(
          code: 'LOCATION_OVERRIDE_DISABLED',
          message: 'pushOverrideLocation called without enableLocationOverride.',
        );
      });

      await expectLater(
        () => override.push(const PuckOverrideLocation(
          lng: 0,
          lat: 0,
          timestampMs: 0,
        )),
        throwsA(isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'LOCATION_OVERRIDE_DISABLED',
        )),
      );
    });
  });
}
