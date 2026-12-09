# Flutter sample app

This app demonstrates the Flutter plugin for Responsys Mobile SDK. Build and test it with **Flutter 3.38.1** (Dart 3.10.0), the same toolchain as the plugin. Run the commands below from the `example` directory. If you use FVM, the sample inherits the repository's Flutter version.

## Android setup

1. Configure an Android app and its FCM credentials in the [Responsys Mobile App Developer Console](https://docs.oracle.com/en/cloud/saas/marketing/responsys-develop-mobile/android/fcm-credentials.htm). Save its `pushio_config.json` in `android/app/src/main/assets/`.
2. [Register the app in Firebase](https://firebase.google.com/docs/android/setup) with package name `com.pushio.flutter.sample`, or change `applicationId` in `android/app/build.gradle` to your registered package. Download `google-services.json` into `android/app/` from the same Firebase project used by Responsys. The Google Services plugin is already enabled; it uses this file to initialize Firebase.
3. Download [native Android SDK 7.2.2](https://www.oracle.com/downloads/applications/cx/responsys-mobile-sdk.html). Put `oracle-cx-mobile-base-7.2.2.aar` and `oracle-cx-mobile-location-7.2.2.aar` in `android/PushIOManager/`. If you use another SDK version, update the filenames in `android/PushIOManager/build.gradle`. The sample uses Firebase Messaging 25.1.3.
4. Use JDK 17 or 21, then run `flutter pub get` and `flutter build apk --debug`. Use `flutter run -d <android-device-id>` to launch on your configured device.

Configuration files and local signing keystores are ignored. Supply your own signing configuration when distributing a release.

## iOS setup

1. Download [native iOS SDK 7.2.2 or later](https://www.oracle.com/downloads/applications/cx/responsys-mobile-sdk.html). Copy `CXMobileSDK.xcframework` into the plugin's `ios/` directory (`../ios/` from this example).
2. The sample targets iOS 15 in `ios/Podfile` and every Runner build configuration. Raise both targets if your Flutter or native SDK version requires it.
3. If you use location, copy `OracleCXLocationSDK.xcframework` into `../ios/` and add the privacy descriptions from the [location setup guide](../README.md#location-sdk).
4. Run `flutter pub get`, then `pod install` from `ios/`. Back in `example`, run `flutter build ios --release --no-codesign` to check compilation. The build does not require a Responsys configuration file.
5. To test registration and push on a device, configure your app and APNs credentials using the [Responsys setup guide](https://docs.oracle.com/en/cloud/saas/marketing/responsys-develop-mobile/ios/auth-key/). Save your configuration as `ios/Runner/pushio_config.json`. The build copies it into the app when present. Enable the [required push capabilities](../README.md#for-ios-2) and run `flutter run -d <ios-device-id>` with your signing configuration.

## iOS registration on first install

Tap **Configure**, wait for confirmation, then tap **Register** and answer the notification prompt. On iOS SDK 7.2.2, a `registerApp()` callback can be lost when APNs also starts registration. If the callback is missing for 5 seconds (10 with `delayRegistration` enabled), the bridge returns `registration_failed` with reason `callback_timeout`. The sample explains that the device may already be registered with Responsys. A confirmed native success or error is shown separately.

## Tests

Run `flutter test` from this directory. The widget tests mock the plugin channel and do not require SDK binaries, service configuration, or a connected device.
