import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_sample_app/main.dart';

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

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets('sample configures the SDK and reports success', (tester) async {
    await tester.pumpWidget(MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Flutter Sample App'), findsOneWidget);
    expect(find.text('REGISTER'), findsOneWidget);
    await tester.tap(find.text('CONFIGURE'));
    await tester.pump();

    final configureCalls = calls.where((call) => call.method == 'configure');
    expect(configureCalls, hasLength(1));
    expect(configureCalls.single.arguments, 'pushio_config.json');
    expect(find.text('Configuration successful'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'iOS Register waits for notification permission before registering',
    (tester) async {
      final permission = Completer<void>();
      final registration = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'registerForAllRemoteNotificationTypes') {
          await permission.future;
        }
        if (call.method == 'registerApp') await registration.future;
        return null;
      });
      await tester.pumpWidget(MyApp());
      final button = find.widgetWithText(ElevatedButton, 'REGISTER');
      await tester.ensureVisible(button);
      calls.clear();
      await tester.tap(button);
      await tester.pump();

      expect(calls.map((call) => call.method), [
        'registerForAllRemoteNotificationTypes',
      ]);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);

      permission.complete();
      await tester.pump();
      expect(calls.map((call) => call.method), [
        'registerForAllRemoteNotificationTypes',
        'registerApp',
      ]);
      expect(find.text('Registering with Responsys…'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      registration.complete();
      await tester.pump();
      expect(find.text('App Registration Successful'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final timeout in [true, false]) {
    testWidgets(
      timeout
          ? 'iOS Register explains a missing callback without retrying'
          : 'iOS Register reports a native registration failure',
      (tester) async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'registerApp') {
            throw PlatformException(
              code: 'registration_failed',
              message: timeout
                  ? 'Timed out waiting for iOS registration.'
                  : 'Registration rejected',
              details: timeout ? {'reason': 'callback_timeout'} : null,
            );
          }
          return null;
        });
        await tester.pumpWidget(MyApp());
        final button = find.widgetWithText(ElevatedButton, 'REGISTER');
        await tester.ensureVisible(button);
        calls.clear();
        await tester.tap(button);
        await tester.pumpAndSettle();

        expect(calls.map((call) => call.method), [
          'registerForAllRemoteNotificationTypes',
          'registerApp',
        ]);
        expect(
          find.text(
            timeout
                ? 'The registration callback timed out. This device may already be registered with Responsys.'
                : 'App Registration failed: Registration rejected',
          ),
          findsOneWidget,
        );
        expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
