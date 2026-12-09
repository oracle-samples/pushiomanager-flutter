import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_sample_app/main.dart';
import 'package:flutter_sample_app/message_center.dart';
import 'package:pushiomanager_flutter/messagecenter_message.dart';
import 'package:visibility_detector/visibility_detector.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pushiomanager_flutter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final originalInterval = VisibilityDetectorController.instance.updateInterval;
  Completer<Map<String, String>>? pendingContent;
  Completer<void>? pendingConfiguration;
  Completer<void>? pendingUserId;
  Completer<List<dynamic>?>? pendingMessages;

  setUp(() {
    calls.clear();
    pendingContent = null;
    pendingConfiguration = null;
    pendingUserId = null;
    pendingMessages = null;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'fetchRichContentForMessage') {
        return pendingContent!.future;
      }
      if (call.method == 'configure' && pendingConfiguration != null) {
        await pendingConfiguration!.future;
        return null;
      }
      if (call.method == 'registerUserId' && pendingUserId != null) {
        await pendingUserId!.future;
        return null;
      }
      if (call.method == 'fetchMessagesForMessageCenter') {
        return pendingMessages!.future;
      }
      if (call.method == 'onGeoRegionEntered') {
        return {'regionType': 'GEOFENCE_ENTRY', 'regionID': 'id1'};
      }
      if (call.method == 'onBeaconRegionEntered') {
        return {'regionType': 'BEACON_ENTRY', 'regionID': 'beaconId'};
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    VisibilityDetectorController.instance.updateInterval = originalInterval;
  });

  testWidgets('event and preference buttons invoke their SDK action once', (
    tester,
  ) async {
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();

    for (final label in [
      'TRACK EVENT - BROWSED',
      'TRACK EVENT - ADD TO CART',
      'SET STRING PREFERENCE',
      'SET NUMBER PREFERENCE',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(find.text(label));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: label);
      if (label.startsWith('TRACK EVENT')) {
        final events = calls.where((call) => call.method == 'trackEvent');
        expect(events, hasLength(1));
        expect(
          events.single.arguments['eventName'],
          label.endsWith('BROWSED') ? r'$Browsed' : r'$AddedItemToCart',
        );
      } else {
        expect(
          calls.where((call) => call.method == 'declarePreference'),
          hasLength(1),
        );
        final setter = label == 'SET STRING PREFERENCE'
            ? 'setStringPreference'
            : 'setNumberPreference';
        expect(calls.where((call) => call.method == setter), hasLength(1));
      }
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('badge input rejects oversized numbers and sends valid counts', (
    tester,
  ) async {
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();
    final badgeField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Enter Badge Count',
    );
    await tester.ensureVisible(badgeField);
    for (final invalid in ['999999999999999999999999999999', '2147483648']) {
      await tester.enterText(badgeField, invalid);
      await tester.tap(find.text('SET BADGE COUNT'));
      await tester.pump();

      expect(
        find.text('Enter a valid non-negative badge count'),
        findsOneWidget,
      );
      expect(calls.where((call) => call.method == 'setBadgeCount'), isEmpty);
      expect(tester.takeException(), isNull);
    }

    for (final entry in {'12': 12, '2147483647': 2147483647, '': 0}.entries) {
      calls.clear();
      await tester.enterText(badgeField, entry.key);
      await tester.tap(find.text('SET BADGE COUNT'));
      await tester.pump();
      final badgeCalls = calls.where((call) => call.method == 'setBadgeCount');
      expect(badgeCalls, hasLength(1));
      expect(badgeCalls.single.arguments, {
        'badgeCount': entry.value,
        'forceSetBadge': true,
      });
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('blank user IDs show validation without a native call', (
    tester,
  ) async {
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();
    final userIdField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Enter user ID',
    );
    await tester.ensureVisible(userIdField);
    for (final value in ['', '   ']) {
      await tester.enterText(userIdField, value);
      await tester.ensureVisible(find.text('REGISTER USER ID'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('REGISTER USER ID'));
      await tester.pump();

      expect(find.text('Enter a user ID'), findsOneWidget);
      expect(calls.where((call) => call.method == 'registerUserId'), isEmpty);
      expect(tester.takeException(), isNull);
    }
  });

  for (final fail in [false, true]) {
    testWidgets(
      'user ID update shows native ${fail ? 'failure' : 'success'} feedback',
      (tester) async {
        pendingUserId = Completer<void>();
        await tester.pumpWidget(MyApp());
        await tester.pumpAndSettle();
        final userIdField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.hintText == 'Enter user ID',
        );
        await tester.ensureVisible(userIdField);
        await tester.enterText(userIdField, ' user-1 ');
        await tester.ensureVisible(find.text('REGISTER USER ID'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('REGISTER USER ID'));
        await tester.pump();
        final updates = calls.where((call) => call.method == 'registerUserId');
        expect(updates, hasLength(1));
        expect(updates.single.arguments, ' user-1 ');
        expect(find.byType(SnackBar), findsNothing);

        if (fail) {
          pendingUserId!.completeError(
            PlatformException(code: 'Unable to save UserId'),
          );
        } else {
          pendingUserId!.complete();
        }
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            fail
                ? 'Unable to register user ID:'
                : 'User ID registered successfully',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'disposed home ignores late user ID ${fail ? 'failure' : 'success'}',
      (tester) async {
        pendingUserId = Completer<void>();
        await tester.pumpWidget(MyApp());
        await tester.pumpAndSettle();
        final userIdField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.hintText == 'Enter user ID',
        );
        await tester.ensureVisible(userIdField);
        await tester.enterText(userIdField, 'user-1');
        await tester.ensureVisible(find.text('REGISTER USER ID'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('REGISTER USER ID'));
        await tester.pump();
        expect(
          calls.where((call) => call.method == 'registerUserId'),
          hasLength(1),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        if (fail) {
          pendingUserId!.completeError(
            PlatformException(code: 'Unable to save UserId'),
          );
        } else {
          pendingUserId!.complete();
        }
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final region in [
    {
      'button': 'TRACK GEOFENCE ENTRY',
      'method': 'onGeoRegionEntered',
      'message': 'GEOFENCE_ENTRY with ID - id1 successfully reported',
    },
    {
      'button': 'TRACK BEACON ENTRY',
      'method': 'onBeaconRegionEntered',
      'message': 'BEACON_ENTRY with ID - beaconId successfully reported',
    },
  ]) {
    testWidgets('${region['method']} displays the returned region fields', (
      tester,
    ) async {
      await tester.pumpWidget(MyApp());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(region['button']!));
      await tester.tap(find.text(region['button']!));
      await tester.pumpAndSettle();

      expect(
        calls.where((call) => call.method == region['method']),
        hasLength(1),
      );
      expect(find.text(region['message']!), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('home page opens the fetched inbox', (tester) async {
    pendingMessages = Completer<List<dynamic>?>();
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('GET MESSAGES'));
    await tester.tap(find.text('GET MESSAGES'));
    await tester.pump();
    pendingMessages!.complete([
      {'messageID': 'm1', 'message': 'Fetched inbox message'},
    ]);
    await tester.pumpAndSettle();

    expect(find.byType(MessageCenterPage), findsOneWidget);
    expect(find.text('Fetched inbox message'), findsOneWidget);
    expect(
      calls.where((call) => call.method == 'onMessageCenterViewVisible'),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('home page displays an inbox fetch error', (tester) async {
    pendingMessages = Completer<List<dynamic>?>();
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('GET MESSAGES'));
    await tester.tap(find.text('GET MESSAGES'));
    await tester.pump();
    expect(
      calls.where((call) => call.method == 'fetchMessagesForMessageCenter'),
      hasLength(1),
    );
    pendingMessages!.completeError(PlatformException(code: 'fetch_failed'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Error fetching messages:'), findsOneWidget);
    expect(find.byType(MessageCenterPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final fail in [false, true]) {
    testWidgets(
      'disposed home ignores late configuration ${fail ? 'errors' : 'success'}',
      (tester) async {
        pendingConfiguration = Completer<void>();
        await tester.pumpWidget(MyApp());
        await tester.pumpAndSettle();
        await tester.tap(find.text('CONFIGURE'));
        await tester.pump();
        expect(calls.where((call) => call.method == 'configure'), hasLength(1));

        await tester.pumpWidget(const SizedBox.shrink());
        if (fail) {
          pendingConfiguration!.completeError(
            PlatformException(code: 'configure_failed'),
          );
        } else {
          pendingConfiguration!.complete();
        }
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'disposed home ignores late inbox ${fail ? 'errors' : 'messages'}',
      (tester) async {
        pendingMessages = Completer<List<dynamic>?>();
        await tester.pumpWidget(MyApp());
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('GET MESSAGES'));
        await tester.tap(find.text('GET MESSAGES'));
        await tester.pump();
        expect(
          calls.where((call) => call.method == 'fetchMessagesForMessageCenter'),
          hasLength(1),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        if (fail) {
          pendingMessages!.completeError(
            PlatformException(code: 'fetch_failed'),
          );
        } else {
          pendingMessages!.complete([
            {'messageID': 'm1', 'message': 'Late inbox message'},
          ]);
        }
        await tester.pumpAndSettle();

        expect(find.byType(MessageCenterPage), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('inbox renders messages without optional images or text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MessageCenterPage(
          messages: [
            MessageCenterMessage.fromJson({
              'messageID': 'm1',
              'message': 'Body',
            }),
            MessageCenterMessage.fromJson({'messageID': 'm2'}),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsNWidgets(2));
    expect(find.text('Body'), findsOneWidget);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('active inbox displays fetched rich content', (tester) async {
    pendingContent = Completer<Map<String, String>>();
    await tester.pumpWidget(
      MaterialApp(
        home: MessageCenterPage(
          messages: [
            MessageCenterMessage.fromJson({
              'messageID': 'm1',
              'message': 'Body',
            }),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Body'));
    await tester.pump();
    pendingContent!.complete({'messageID': 'm1', 'richContent': 'Rich body'});
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Rich body'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      calls.where((call) => call.method == 'trackMessageCenterOpenEngagement'),
      hasLength(1),
    );
  });

  for (final fail in [false, true]) {
    testWidgets('disposed inbox ignores late ${fail ? 'errors' : 'content'}', (
      tester,
    ) async {
      pendingContent = Completer<Map<String, String>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MessageCenterPage(
                    messages: [
                      MessageCenterMessage.fromJson({
                        'messageID': 'm1',
                        'message': 'Body',
                      }),
                    ],
                  ),
                ),
              ),
              child: const Text('Inbox'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Inbox'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Body'));
      await tester.pump();
      expect(
        calls.where((call) => call.method == 'fetchRichContentForMessage'),
        hasLength(1),
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      if (fail) {
        pendingContent!.completeError(PlatformException(code: 'fetch_failed'));
      } else {
        pendingContent!.complete({
          'messageID': 'm1',
          'richContent': 'Late body',
        });
      }
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
      expect(
        calls.where(
          (call) => call.method == 'trackMessageCenterOpenEngagement',
        ),
        isEmpty,
      );
    });
  }
}
