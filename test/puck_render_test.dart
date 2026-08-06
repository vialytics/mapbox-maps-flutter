import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PuckRenderPosition', () {
    test('decodes the payload the platform side sends', () {
      final position = PuckRenderPosition.decode({'lng': 9.18, 'lat': 48.77});

      expect(position.lng, 9.18);
      expect(position.lat, 48.77);
    });

    test('decodes integer coordinates as doubles', () {
      // The standard message codec narrows whole numbers to int on the wire,
      // so a puck sitting exactly on a meridian would otherwise fail the cast.
      final position = PuckRenderPosition.decode({'lng': 0, 'lat': 51});

      expect(position.lng, isA<double>());
      expect(position.lng, 0.0);
      expect(position.lat, 51.0);
    });

    test('equality is by coordinate, so unchanged positions compare equal', () {
      const a = PuckRenderPosition(lng: 9.18, lat: 48.77);
      const b = PuckRenderPosition(lng: 9.18, lat: 48.77);
      const different = PuckRenderPosition(lng: 9.19, lat: 48.77);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(different));
    });
  });
}
