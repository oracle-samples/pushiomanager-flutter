import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pushiomanager_flutter/conversion_event.dart';
import 'package:pushiomanager_flutter/interactive_notification.dart';
import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pushiomanager_flutter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'iOS authorization encodes categories and buttons for the native channel',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await PushIOManager.registerForNotificationAuthorizations(7, [
        InteractiveNotificationCategory('offers', [
          InteractiveNotificationButton('open', 'FG', 'Open'),
        ]),
      ]);

      expect(calls.single.method, 'registerForNotificationAuthorizations');
      expect(calls.single.arguments, {
        'authOptions': 7,
        'categories': [
          {
            'orcl_category': 'offers',
            'orcl_btns': [
              {'id': 'open', 'action': 'FG', 'label': 'Open'},
            ],
          },
        ],
      });
    },
  );

  test(
    'authorization still rejects unsupported platforms without a native call',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await expectLater(
        PushIOManager.registerForNotificationAuthorizations(7, []),
        throwsA(isA<PlatformException>()),
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'iOS authorization encodes absent button lists as empty actions',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await PushIOManager.registerForNotificationAuthorizations(7, [
        InteractiveNotificationCategory('constructed', null),
        InteractiveNotificationCategory.fromJson({'orcl_category': 'missing'}),
        InteractiveNotificationCategory.fromJson({
          'orcl_category': 'null',
          'orcl_btns': null,
        }),
      ]);

      expect(calls.single.method, 'registerForNotificationAuthorizations');
      expect(calls.single.arguments, {
        'authOptions': 7,
        'categories': [
          {'orcl_category': 'constructed', 'orcl_btns': []},
          {'orcl_category': 'missing', 'orcl_btns': []},
          {'orcl_category': 'null', 'orcl_btns': []},
        ],
      });
    },
  );

  test('all video APIs require metadata and accept nullable event metadata',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final video = ORAVideoMeta('qa-clip', 'video');
    final operations = {
      'Load': ORADataCollector.triggerVideoLoadEvent,
      'LoadMeta': ORADataCollector.triggerVideoLoadMetaEvent,
      'Play': ORADataCollector.triggerVideoPlayEvent,
      'Resume': ORADataCollector.triggerVideoResumeEvent,
      'Pause': ORADataCollector.triggerVideoPauseEvent,
      'Seek': ORADataCollector.triggerVideoSeekEvent,
      'Completion': ORADataCollector.triggerVideoCompletionEvent,
      'VolumeChange': ORADataCollector.triggerVideoVolumeChangeEvent,
      'Quartile': ORADataCollector.triggerVideoQuartileEvent,
      'Beacon': ORADataCollector.triggerVideoBeaconEvent,
      'Error': ORADataCollector.triggerVideoErrorEvent,
    };
    for (final operation in operations.entries) {
      calls.clear();
      if (Platform.isAndroid) {
        await operation.value(null, video);
        expect(calls.single.method, 'analyticsTriggerVideo${operation.key}Event');
        expect(calls.single.arguments,
            {'eventMeta': null, 'videoMeta': video.toJson()});
      } else {
        await expectLater(operation.value(null, video),
            throwsA(isA<PlatformException>().having(
                (error) => error.code, 'code', 'API not supported')));
      }
      final dynamic invalid = null;
      expect(() => operation.value(null, invalid), throwsA(isA<TypeError>()));
      expect(calls, hasLength(Platform.isAndroid ? 1 : 0));
    }
  });

  const nativeMetrics = {
    TargetPlatform.iOS: {
      EngagementType.LAUNCH: 0,
      EngagementType.ACTIVE_SESSION: 1,
      EngagementType.INAPP_PURCHASE: 2,
      EngagementType.PREMIUM_CONTENT: 3,
      EngagementType.SOCIAL: 4,
      EngagementType.OTHER: 6,
      EngagementType.PURCHASE: 7,
    },
    TargetPlatform.android: {
      EngagementType.LAUNCH: 1,
      EngagementType.ACTIVE_SESSION: 2,
      EngagementType.INAPP_PURCHASE: 3,
      EngagementType.PREMIUM_CONTENT: 4,
      EngagementType.SOCIAL: 5,
      EngagementType.OTHER: 6,
      EngagementType.PURCHASE: 7,
    },
  };

  const androidOnlyEngagementTypes = [
    EngagementType.LIKE,
    EngagementType.SAVE,
    EngagementType.REVIEW,
    EngagementType.VIEW_IN_AR,
    EngagementType.MORE_LIKE_THIS,
    EngagementType.COMPLETE_THE_LOOK,
  ];

  test('Android engagement types use metrics 8 through 13', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    for (var i = 0; i < androidOnlyEngagementTypes.length; i++) {
      calls.clear();
      await PushIOManager.trackEngagement(androidOnlyEngagementTypes[i],
          properties: {'item': 'qa'});
      expect(calls.single.method, 'trackEngagement');
      expect(calls.single.arguments, {
        'metric': i + 8,
        'properties': {'item': 'qa'},
      });
    }
  });

  test('iOS forwards Android-only engagement metrics and propagates invalid_metric',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      throw PlatformException(code: 'invalid_metric');
    });
    for (final type in androidOnlyEngagementTypes) {
      await expectLater(
        PushIOManager.trackEngagement(type),
        throwsA(isA<PlatformException>()
            .having((error) => error.code, 'code', 'invalid_metric')),
      );
    }
    expect(calls.map((call) => call.method), everyElement('trackEngagement'));
    expect(calls.map((call) => call.arguments['metric']), [8, 9, 10, 11, 12, 13]);
  });

  const nativeLogLevels = {
    TargetPlatform.android: {
      LogLevel.NONE: 7,
      LogLevel.ERROR: 6,
      LogLevel.WARN: 5,
      LogLevel.INFO: 4,
      LogLevel.DEBUG: 3,
      LogLevel.VERBOSE: 2,
    },
    TargetPlatform.iOS: {
      LogLevel.NONE: 0,
      LogLevel.ERROR: 1,
      LogLevel.WARN: 2,
      LogLevel.INFO: 3,
      LogLevel.DEBUG: 4,
      LogLevel.VERBOSE: 5,
    },
  };

  for (final platform in nativeLogLevels.entries) {
    test(
      '${platform.key} sends native logging thresholds including NONE',
      () async {
        debugDefaultTargetPlatformOverride = platform.key;
        for (final level in platform.value.entries) {
          calls.clear();
          await PushIOManager.setLogLevel(level.key);
          expect(calls.single.method, 'setLogLevel');
          expect(calls.single.arguments, level.value, reason: '${level.key}');
        }
      },
    );
  }

  for (final platform in nativeMetrics.entries) {
    test(
      '${platform.key} sends native conversion metrics without mutating JSON',
      () async {
        debugDefaultTargetPlatformOverride = platform.key;

        for (final metric in platform.value.entries) {
          calls.clear();
          final event = ConversionEvent('order-1', 10.5, 2, metric.key, {
            'item': 'book',
          });
          final original = event.toJson();

          await PushIOManager.trackConversionEvent(event);
          await PushIOManager.trackConversionEvent(event);

          expect(calls, hasLength(2));
          for (final call in calls) {
            expect(call.method, 'trackConversionEvent');
            expect(call.arguments, {
              'orderId': 'order-1',
              'orderTotal': 10.5,
              'orderQuantity': 2,
              'conversionType': metric.value,
              'customProperties': {'item': 'book'},
            }, reason: '${metric.key}');
          }
          expect(event.conversionType, metric.key);
          expect(event.toJson(), original);
        }
      },
    );
  }

  test('IAM callback accepts a sparse native URL map', () async {
    Map<String, String>? received;
    PushIOManager.setIAMUrlResolveLinkHandler(
      (response) => received = response,
    );

    final reply = await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('setIAMUrlResolveLinkHandler', {
          'deeplinkUrl': 'myapp://offer/1',
        }),
      ),
      null,
    );

    expect(const StandardMethodCodec().decodeEnvelope(reply!), isNull);
    expect(received, {'deeplinkUrl': 'myapp://offer/1'});
    expect(received!['weblinkUrl'], isNull);
  });

  test('preference lists preserve null, empty, and JSON responses', () async {
    for (final response in [null, [], '[]']) {
      messenger.setMockMethodCallHandler(channel, (_) async => response);
      expect(
        await PushIOManager.getPreferences(),
        response == null ? isNull : isEmpty,
      );
    }
  });

  test('every callback setter installs the native callback handler', () async {
    dynamic received;
    final registrations = <String, void Function()>{
      'setIAMUrlResolveLinkHandler': () =>
          PushIOManager.setIAMUrlResolveLinkHandler(
            (value) => received = value,
          ),
      'setNotificationDeepLinkHandler': () =>
          PushIOManager.setNotificationDeepLinkHandler(
            (value) => received = value,
          ),
      'setAppOpenLinkHandler': () =>
          PushIOManager.setAppOpenLinkHandler((value) => received = value),
      'onMessageCenterUpdate': () =>
          PushIOManager.onMessageCenterUpdate((value) => received = value),
    };
    for (final registration in registrations.entries) {
      channel.setMethodCallHandler(null);
      received = null;
      registration.value();
      final payload = registration.key == 'setIAMUrlResolveLinkHandler'
          ? {'deeplinkUrl': 'app://offer'}
          : registration.key == 'setAppOpenLinkHandler'
          ? {'link': 'app://offer'}
          : 'app://offer';
      final reply = await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(registration.key, payload),
        ),
        null,
      );
      expect(const StandardMethodCodec().decodeEnvelope(reply!), isNull);
      expect(
        received,
        registration.key == 'setIAMUrlResolveLinkHandler'
            ? {'deeplinkUrl': 'app://offer'}
            : 'app://offer',
      );
    }
  });
}
