import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const firstChannel = MethodChannel('plugins.flutter.io.41');
  const secondChannel = MethodChannel('plugins.flutter.io.42');
  late Map<int, List<MethodCall>> calls;
  late MapboxMap first;
  late MapboxMap second;

  setUp(() {
    calls = {41: [], 42: []};
    for (final entry in {41: firstChannel, 42: secondChannel}.entries) {
      messenger.setMockMethodCallHandler(entry.value, (call) async {
        calls[entry.key]!.add(call);
        return null;
      });
    }
    first = MapboxMap.fromNativeController(41);
    second = MapboxMap.fromNativeController(42);
  });

  tearDown(() {
    first.dispose();
    second.dispose();
    messenger.setMockMethodCallHandler(firstChannel, null);
    messenger.setMockMethodCallHandler(secondChannel, null);
  });

  test('limits and clears each map independently', () async {
    await first.setFrameRateLimit(30);
    await second.setFrameRateLimit(20);
    await first.setFrameRateLimit(null);
    expect(
      calls[41]!.map((c) => c.method),
      everyElement('mapView#setFrameRateLimit'),
    );
    expect(calls[41]!.map((c) => c.arguments), [30, null]);
    expect(calls[42]!.single.method, 'mapView#setFrameRateLimit');
    expect(calls[42]!.single.arguments, 20);
  });

  test('rejects invalid limits before sending a platform call', () async {
    for (final fps in [0, -1, 0x80000000]) {
      await expectLater(first.setFrameRateLimit(fps), throwsArgumentError);
    }
    expect(calls[41], isEmpty);
    expect(calls[42], isEmpty);
  });
}
