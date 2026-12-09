import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pushiomanager_flutter/beacon_region.dart';
import 'package:pushiomanager_flutter/conversion_event.dart';
import 'package:pushiomanager_flutter/geo_region.dart';
import 'package:pushiomanager_flutter/messagecenter_message.dart';
import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';

void main() {
  test('Message Center preserves the legacy constructor and JSON shape', () {
    final message = MessageCenterMessage(
        'm1', null, null, null, 'offers', null, null, null, null, null, null);
    final json = message.toJson();
    expect(json.containsKey('readStatus'), isFalse);
    expect(json.containsKey('readStatusTimestamp'), isFalse);

    final decoded = MessageCenterMessage.fromJson(json);
    expect(decoded.readStatus, isNull);
    expect(decoded.readStatusTimestamp, isNull);
    expect(decoded.toJson(), json);
  });

  test('Message Center preserves read status and its timestamp', () {
    for (final status in ['R', 'U']) {
      const timestamp = '2026-12-09T10:00:00Z';
      final message = MessageCenterMessage.fromJson({
        'messageID': 'm1',
        'readStatus': status,
        'readStatusTimestamp': timestamp,
      });
      expect(message.readStatus, status);
      expect(message.readStatusTimestamp, timestamp);
      expect(message.toJson()['readStatus'], status);
      expect(message.toJson()['readStatusTimestamp'], timestamp);
    }
  });

  test('product models require a string type when decoding JSON', () {
    for (final type in [null, 1]) {
      expect(
        () => ORAProduct.fromJson({
          'type': type, 'units': 1, 'subTotal': 2.5,
        }),
        throwsA(isA<TypeError>()),
      );
      expect(() => ORAProductMeta.fromJson({'type': type}),
          throwsA(isA<TypeError>()));
    }
    expect(ORAProduct.fromJson({
      'type': 'v', 'units': 1, 'subTotal': 2.5,
    }).type, 'v');
    expect(ORAProductMeta.fromJson({'type': 'v'}).type, 'v');
  });

  for (final type in EngagementType.values) {
    test('conversion JSON preserves $type through repeated roundtrips', () {
      var event = ConversionEvent('order-1', 12.5, 2, type, {'item': 'book'});
      final original = event.toJson();

      for (var i = 0; i < 2; i++) {
        event =
            ConversionEvent.fromJson(jsonDecode(jsonEncode(event.toJson())));
        expect(event.conversionType, type);
        expect(event.toJson(), original);
      }
    });
  }

  test('conversion JSON accepts an integer total and decoded properties', () {
    final event = ConversionEvent.fromJson(jsonDecode('''{
      "orderId": "order-1", "orderTotal": 10, "orderQuantity": 2,
      "conversionType": 7, "customProperties": {"item": "book"}
    }'''));

    expect(event.orderTotal, 10.0);
    expect(event.orderTotal, isA<double>());
    expect(event.orderQuantity, 2);
    expect(event.customProperties, {'item': 'book'});
  });

  test('geofence JSON accepts integer measurements and decoded extra data', () {
    final region = GeoRegion.fromJson(jsonDecode('''{
      "geofenceId": "geo-1", "geofenceName": "shop", "zoneName": "city",
      "zoneId": "zone-1", "source": "gps", "deviceBearing": 0,
      "deviceSpeed": 5, "dwellTime": 10, "extra": {"floor": "ground"}
    }'''));

    expect(region.deviceBearing, 0.0);
    expect(region.deviceBearing, isA<double>());
    expect(region.deviceSpeed, 5.0);
    expect(region.extra, {'floor': 'ground'});
    expect(GeoRegion.fromJson(jsonDecode(jsonEncode(region.toJson()))).toJson(),
        region.toJson());
  });

  test('beacon JSON roundtrips decoded extra data', () {
    final region = BeaconRegion(
        'beacon-1',
        'shop',
        'tag',
        'near',
        'uuid',
        1,
        2,
        'eddy-1',
        'eddy-2',
        'city',
        'zone-1',
        'beacon',
        10,
        {'floor': 'ground'});

    final decoded =
        BeaconRegion.fromJson(jsonDecode(jsonEncode(region.toJson())));

    expect(decoded.toJson(), region.toJson());
  });

  test('missing optional measurements and maps remain null', () {
    final event = ConversionEvent.fromJson({'conversionType': 7});
    final geo = GeoRegion.fromJson(<String, dynamic>{});
    final beacon = BeaconRegion.fromJson(<String, dynamic>{});

    expect(event.orderTotal, isNull);
    expect(event.orderQuantity, isNull);
    expect(event.customProperties, isNull);
    expect(geo.deviceBearing, isNull);
    expect(geo.deviceSpeed, isNull);
    expect(geo.extra, isNull);
    expect(beacon.extra, isNull);
  });

  test('string maps reject non-string values instead of silently coercing them',
      () {
    expect(
        () => GeoRegion.fromJson({
              'extra': {'floor': 1}
            }),
        throwsA(isA<TypeError>()));
    expect(
        () => BeaconRegion.fromJson({
              'extra': {'floor': 1}
            }),
        throwsA(isA<TypeError>()));
    expect(
        () => ConversionEvent.fromJson({
              'conversionType': 7,
              'customProperties': {'item': 1}
            }),
        throwsA(isA<TypeError>()));
  });
}
