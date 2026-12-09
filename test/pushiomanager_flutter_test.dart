// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';

void main() {
  const MethodChannel channel = MethodChannel('pushiomanager_flutter');
  const nativeSdkVersion = 'native-sdk-version';

  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      calls.add(methodCall);
      return methodCall.method == 'getLibVersion' ? nativeSdkVersion : null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('getLibVersion returns the native SDK version', () async {
    expect(await PushIOManager.getLibVersion(), nativeSdkVersion);
    expect(calls.single.method, 'getLibVersion');
    expect(calls.single.arguments, isNull);
  });

  test('getAPIKey', () async {
    expect(await PushIOManager.getAPIKey(), null);
  });

  test('getAccountToken', () async {
    expect(await PushIOManager.getAccountToken(), null);
  });

  test('getPreferences', () async {
    expect(await PushIOManager.getPreferences(), null);
  });

  test('getPreference', () async {
    expect(await PushIOManager.getPreference("key"), null);
  });
}
