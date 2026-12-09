With version 7.2.3 of the Responsys Flutter plugin, you can integrate Oracle UBI Analytics in your mobile app, from opening a screen to completing a purchase. Attach product IDs, quantities, playback positions, or your own string properties to give each event context. You can also control whether events include the registered Responsys user ID.

## Setup

1. Complete the native SDK setup for your Flutter app. Save the following example as `oracle.json`. Replace `YOUR_ACCOUNT_GUID` with your Oracle Infinity account GUID and set `ora_dc_collection_url` to your collection endpoint. Keep both the `ORACORE` and `ORAINFINITY` sections because the startup code below loads both modules. Your app uses its existing `pushio_config.json` for push configuration. [Oracle Core configuration](https://docs.oracle.com/en/cloud/saas/marketing/infinity-develop/sdks/core-module-android/installation_guide.html) · [Oracle Infinity configuration](https://docs.oracle.com/en/cloud/saas/marketing/infinity-develop/docs/sdk/infinity/android/android_overview.htm)

   ```json
   {
     "config_version": "1.0",
     "ORACORE": {
       "ora_dc_end_point_config": [
         {
           "ora_dc_collection_url": "https://dc.oracleinfinity.io/v3/",
           "ora_dc_account_guid": "YOUR_ACCOUNT_GUID",
           "ora_dc_retry_count": "2"
         }
       ],
       "ora_dc_send_interval_millis": "10000"
     },
     "ORAINFINITY": {
       "ora_dc_video_load_auto_enabled": "true"
     }
   }
   ```

2. **Android.** From the Flutter project root, create `android/app/src/main/assets/` if needed. Copy the file to `android/app/src/main/assets/oracle.json` so Gradle packages it at the root of the app’s native assets.
3. **iOS.** Open `ios/Runner.xcworkspace` in Xcode. Drag `oracle.json` into the **Runner** group, copy it into the project, and select the **Runner** app target. Under **Runner → Build Phases → Copy Bundle Resources**, verify that `oracle.json` appears once. This places the file in the app’s main bundle.
4. **Load the configuration at startup.** In your existing `main()`, initialize Flutter and await both configuration loads before recording events. The example uses `MyApp` as the app’s existing root widget. Rebuild and relaunch each app after adding the native resources. When shipping new configuration values to existing installs, increase `config_version`. [Oracle configuration versioning](https://docs.oracle.com/en/cloud/saas/marketing/infinity-develop/docs/sdk/core/ios/using_the_core_module_ios.htm)

   ```dart
   import 'package:flutter/widgets.dart';
   import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';

   Future<void> main() async {
     WidgetsFlutterBinding.ensureInitialized();
     await ORACoreDataContainer().loadFromConfigFile();
     await ORAInfinityDataContainer().loadFromConfigFile();
     runApp(const MyApp());
   }
   ```

## UBI API reference

Run each example inside an `async` function with the imports below.

```dart
import 'dart:io' show Platform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';
```

### Application lifecycle

<details>
<summary><code>ORADataCollector.triggerApplicationStartEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerApplicationStartEvent(
  String? applicationName, {
  Map<String, String>? customData,
});
```

Record an application launch.

```dart
final data = <String, String>{'app_edition': 'retail'};
await ORADataCollector.triggerApplicationStartEvent(
  'Trail Shop',
  customData: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerApplicationEnterBackgroundEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerApplicationEnterBackgroundEvent(
  String? applicationName, {
  Map<String, String>? customData,
});
```

Record when the app moves into the background.

```dart
final data = <String, String>{'app_edition': 'retail'};
await ORADataCollector.triggerApplicationEnterBackgroundEvent(
  'Trail Shop',
  customData: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerApplicationEnterForegroundEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerApplicationEnterForegroundEvent(
  String? applicationName, {
  Map<String, String>? customData,
});
```

Record when the app returns to the foreground.

```dart
final data = <String, String>{'app_edition': 'retail'};
await ORADataCollector.triggerApplicationEnterForegroundEvent(
  'Trail Shop',
  customData: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerApplicationTerminateEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerApplicationTerminateEvent(
  String? applicationName, {
  Map<String, String>? customData,
});
```

Record an application termination when the app receives that lifecycle callback.

```dart
final data = <String, String>{'app_edition': 'retail'};
await ORADataCollector.triggerApplicationTerminateEvent(
  'Trail Shop',
  customData: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerApplicationErrorEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerApplicationErrorEvent(
  String? applicationName,
  String? errorMessage, {
  Map<String, String>? customData,
});
```

Record an application error with a message that identifies the failure.

```dart
final data = <String, String>{'screen': 'catalog'};
await ORADataCollector.triggerApplicationErrorEvent(
  'Trail Shop',
  'Catalog refresh timed out',
  customData: data,
);
```

</details>

### Android activity and fragment lifecycle

<details>
<summary><code>ORADataCollector.triggerActivityStartEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerActivityStartEvent(
  String? activityName, {
  Map<String, String>? customData,
});
```

Record when an Android activity starts.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'flow': 'shopping'};
  await ORADataCollector.triggerActivityStartEvent(
    'ShopActivity',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerFragmentStartEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerFragmentStartEvent(
  String? activityName,
  String? fragmentName, {
  Map<String, String>? customData,
});
```

Record when a fragment starts within its Android activity.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'department': 'outdoors'};
  await ORADataCollector.triggerFragmentStartEvent(
    'ShopActivity',
    'CatalogFragment',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerActivityResumeEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerActivityResumeEvent(
  String? activityName, {
  Map<String, String>? customData,
});
```

Record when an Android activity resumes.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'flow': 'shopping'};
  await ORADataCollector.triggerActivityResumeEvent(
    'ShopActivity',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerFragmentResumeEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerFragmentResumeEvent(
  String? activityName,
  String? fragmentName, {
  Map<String, String>? customData,
});
```

Record when a fragment resumes within its Android activity.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'department': 'outdoors'};
  await ORADataCollector.triggerFragmentResumeEvent(
    'ShopActivity',
    'CatalogFragment',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerActivityPauseEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerActivityPauseEvent(
  String? activityName, {
  Map<String, String>? customData,
});
```

Record when an Android activity pauses.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'flow': 'shopping'};
  await ORADataCollector.triggerActivityPauseEvent(
    'ShopActivity',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerFragmentPauseEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerFragmentPauseEvent(
  String? activityName,
  String? fragmentName, {
  Map<String, String>? customData,
});
```

Record when a fragment pauses within its Android activity.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'department': 'outdoors'};
  await ORADataCollector.triggerFragmentPauseEvent(
    'ShopActivity',
    'CatalogFragment',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerActivityStopEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerActivityStopEvent(
  String? activityName, {
  Map<String, String>? customData,
});
```

Record when an Android activity stops.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'flow': 'shopping'};
  await ORADataCollector.triggerActivityStopEvent(
    'ShopActivity',
    customData: data,
  );
}
```

</details>

<details>
<summary><code>ORADataCollector.triggerFragmentStopEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerFragmentStopEvent(
  String? activityName,
  String? fragmentName, {
  Map<String, String>? customData,
});
```

Record when a fragment stops within its Android activity.

```dart
if (Platform.isAndroid) {
  final data = <String, String>{'department': 'outdoors'};
  await ORADataCollector.triggerFragmentStopEvent(
    'ShopActivity',
    'CatalogFragment',
    customData: data,
  );
}
```

</details>

### Navigation, engagement, and custom events

<details>
<summary><code>ORADataCollector.triggerScreenView</code></summary>

```dart
static Future<Map<String, String?>?> triggerScreenView(
  String? screenName,
  String? screenId, {
  Map<String, String>? customParams,
});
```

Record a screen view by name and ID.

```dart
final data = <String, String>{'department': 'outdoors'};
await ORADataCollector.triggerScreenView(
  'Catalog', 'catalog',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerContentView</code></summary>

```dart
static Future<Map<String, String?>?> triggerContentView(
  String? contentName,
  String? contentId, {
  Map<String, String>? customParams,
});
```

Record a view of a specific article or other piece of content.

```dart
final data = <String, String>{'section': 'gear_guides'};
await ORADataCollector.triggerContentView(
  'Boot fitting guide',
  'guide-42',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerButtonClick</code></summary>

```dart
static Future<Map<String, String?>?> triggerButtonClick(
  String? buttonName,
  String? buttonId, {
  Map<String, String>? customParams,
});
```

Record a tap on a named button using its ID.

```dart
final data = <String, String>{'screen': 'product'};
await ORADataCollector.triggerButtonClick(
  'View size guide',
  'size-guide-button',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerDragAndDropEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerDragAndDropEvent(
  ORAEventMeta? eventMeta,
);
```

Record a completed drag-and-drop interaction with its source and destination.

```dart
final event = ORAEventMeta(
  '/wishlist',
  'Moved an item to Saved for later',
  customParams: {'source': 'favorites', 'destination': 'saved_for_later'},
);
await ORADataCollector.triggerDragAndDropEvent(event);
```

</details>

<details>
<summary><code>ORADataCollector.triggerSearch</code></summary>

```dart
static Future<Map<String, String?>?> triggerSearch(
  String? searchPhrase,
  int searchResult, {
  Map<String, String>? customParams,
});
```

Record a search phrase and the number of results returned.

```dart
final data = <String, String>{'screen': 'catalog'};
await ORADataCollector.triggerSearch(
  'waterproof boots', 12,
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerAdClick</code></summary>

```dart
static Future<Map<String, String?>?> triggerAdClick(
  String? adName, {
  Map<String, String>? customParams,
});
```

Record a click on a named advertisement.

```dart
final data = <String, String>{'placement': 'home_banner'};
await ORADataCollector.triggerAdClick(
  'Spring trail sale',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerAdImpression</code></summary>

```dart
static Future<Map<String, String?>?> triggerAdImpression(
  List<String>? adNames, {
  Map<String, String>? customParams,
});
```

Record which advertisements appeared in a placement.

```dart
final ads = <String>['Spring trail sale', 'New hiking gear'];
final data = <String, String>{'placement': 'home_carousel'};
await ORADataCollector.triggerAdImpression(ads, customParams: data);
```

</details>

<details>
<summary><code>ORADataCollector.triggerConversion</code></summary>

```dart
static Future<Map<String, String?>?> triggerConversion(
  String? conversionName, {
  Map<String, String>? customParams,
});
```

Record completion of a named conversion, such as a newsletter signup.

```dart
final data = <String, String>{'source': 'checkout'};
await ORADataCollector.triggerConversion(
  'Newsletter signup',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerNotificationEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerNotificationEvent(
  String? activityName,
  String? notificationMessage, {
  Map<String, String>? customData,
});
```

Record a notification message, with the activity name used on Android.

```dart
final data = <String, String>{'category': 'gear_guides'};
await ORADataCollector.triggerNotificationEvent(
  'ShopActivity',
  'New trail guide available',
  customData: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerEvent(
  String eventName, {
  Map<String, String>? customParams,
});
```

Record an app-defined action by name with additional event properties.

```dart
final data = <String, String>{'channel': 'copy_link'};
await ORADataCollector.triggerEvent(
  'Wishlist shared',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerEventImmediately</code></summary>

```dart
static Future<Map<String, String?>?> triggerEventImmediately(
  Map<String, String> event,
);
```

Submit a raw event for immediate transmission (the iOS call returns `null`).

```dart
final event = <String, String>{
  'dcsuri': '/checkout/confirmation',
  'ora_ev': 'checkout_completed',
};
await ORADataCollector.triggerEventImmediately(event);
```

</details>

### Products and purchases

<details>
<summary><code>ORADataCollector.triggerProductEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerProductEvent(
  ORAProduct? product, {
  Map<String, String>? customParams,
});
```

Record a single product action, such as adding an item to the cart.

```dart
final boots = ORAProduct('a', 'boot-42', 'BOOT-42-BRN', 1, 89.95,
    name: 'Trail boots');
final data = <String, String>{'source': 'product_detail'};
await ORADataCollector.triggerProductEvent(boots, customParams: data);
```

</details>

<details>
<summary><code>ORADataCollector.triggerProductEventWithMeta</code></summary>

```dart
static Future<Map<String, String?>?> triggerProductEventWithMeta(
  ORAEventMeta? eventMeta,
  String? contentGroup,
  ORAProductMeta? productMeta,
);
```

Record a product action with its event context, content group, and product details.

```dart
final event = ORAEventMeta(
  '/shop/footwear',
  'Viewed hiking boots',
  customParams: {'collection': 'spring'},
);
final products = ORAProductMeta(
  'v',
  productId: ['boot-42', 'boot-45'],
  productSku: ['BOOT-42-BRN', 'BOOT-45-GRN'],
  productName: ['Trail boots', 'Ridge boots'],
  productUnit: ['1', '1'],
);
await ORADataCollector.triggerProductEventWithMeta(event, 'Footwear', products);
```

</details>

<details>
<summary><code>ORADataCollector.triggerCartEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerCartEvent(
  List<ORAProduct> products, {
  String? invoiceNumber,
  Map<String, String>? customParams,
});
```

Record a cart transaction with its line items and optional invoice number.

```dart
final products = <ORAProduct>[
  ORAProduct('p', 'boot-42', 'BOOT-42-BRN', 1, 89.95, name: 'Trail boots'),
  ORAProduct('p', 'sock-7', 'SOCK-07-GRN', 2, 20.00, name: 'Trail socks'),
];
final data = <String, String>{'currency': 'USD'};
await ORADataCollector.triggerCartEvent(
  products,
  invoiceNumber: 'INV-1042',
  customParams: data,
);
```

</details>

### Media and video

<details>
<summary><code>ORADataCollector.triggerMediaEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerMediaEvent(
  String? mediaName,
  String? mediaType,
  String? mediaEventType, {
  Map<String, String>? customParams,
});
```

Record an interaction with a named media item, such as playing an audio clip.

```dart
final data = <String, String>{'screen': 'gear_guides'};
await ORADataCollector.triggerMediaEvent(
  'Trail tips',
  'audio',
  'play',
  customParams: data,
);
```

</details>

<details>
<summary><code>ORADataCollector.triggerMediaEventWithMeta</code></summary>

```dart
static Future<Map<String, String?>?> triggerMediaEventWithMeta(
  ORAEventMedia media, {
  Map<String, String>? customParams,
});
```

Record a media interaction using an `ORAEventMedia` object.

```dart
final media = ORAEventMedia('Trail tips', 'audio', 'pause');
final data = <String, String>{'screen': 'gear_guides'};
await ORADataCollector.triggerMediaEventWithMeta(media, customParams: data);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoLoadEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoLoadEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when the player loads a video.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Loaded boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipExtension: 'mp4',
);
await ORADataCollector.triggerVideoLoadEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoLoadMetaEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoLoadMetaEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when the player reads the video metadata.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Loaded boot fitting video metadata');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipDurationInSeconds: '120',
  clipResolution: '1920x1080',
);
await ORADataCollector.triggerVideoLoadMetaEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoPlayEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoPlayEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when playback starts.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Started boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipDurationInSeconds: '120',
);
await ORADataCollector.triggerVideoPlayEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoResumeEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoResumeEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when playback resumes after a pause.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Resumed boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipCurrentDurationInSeconds: '38',
);
await ORADataCollector.triggerVideoResumeEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoPauseEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoPauseEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when playback pauses.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Paused boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipCurrentDurationInSeconds: '38',
);
await ORADataCollector.triggerVideoPauseEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoSeekEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoSeekEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when the viewer seeks to a different playback position.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Skipped to lacing instructions');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipCurrentDurationInSeconds: '72',
);
await ORADataCollector.triggerVideoSeekEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoCompletionEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoCompletionEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when playback reaches the end.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Finished boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipDurationInSeconds: '120',
);
await ORADataCollector.triggerVideoCompletionEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoVolumeChangeEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoVolumeChangeEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record a change in the player volume.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Muted boot fitting video');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipVolume: '0',
);
await ORADataCollector.triggerVideoVolumeChangeEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoQuartileEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoQuartileEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record when playback reaches a quarter, half, or three quarters of the video.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Reached the first playback quartile');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipDurationInSeconds: '120',
  clipCurrentDurationInSeconds: '30',
  clipPercentage: '25',
);
await ORADataCollector.triggerVideoQuartileEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoBeaconEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoBeaconEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record a playback progress reading at a point chosen by the app.

```dart
final event = ORAEventMeta('/guides/boot-fit', 'Sampled playback position');
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipCurrentDurationInSeconds: '54',
  clipPercentage: '45',
);
await ORADataCollector.triggerVideoBeaconEvent(event, video);
```

</details>

<details>
<summary><code>ORADataCollector.triggerVideoErrorEvent</code></summary>

```dart
static Future<Map<String, String?>?> triggerVideoErrorEvent(
  ORAEventMeta? eventMeta,
  ORAVideoMeta videoMeta,
);
```

Record a playback error and attach details that identify the failure.

```dart
final event = ORAEventMeta(
  '/guides/boot-fit',
  'Boot fitting video failed to decode',
  customParams: {'player_error': 'decode_failed'},
);
final video = ORAVideoMeta(
  'boot-fit-guide',
  'video',
  clipExtension: 'mp4',
);
await ORADataCollector.triggerVideoErrorEvent(event, video);
```

</details>

### Registered user ID

<details>
<summary><code>PushIOManager.excludeUserIdFromUBI</code></summary>

```dart
static Future<void> excludeUserIdFromUBI(bool excludeUserId);
```

Pass `true` to exclude the registered Responsys user ID from UBI events, or `false` to allow its inclusion.

```dart
await PushIOManager.excludeUserIdFromUBI(true);
```

</details>

<details>
<summary><code>PushIOManager.getExcludeUserIdFromUBI</code></summary>

```dart
static Future<bool?> getExcludeUserIdFromUBI();
```

On Android, reads whether the registered user ID is excluded from UBI events.

```dart
if (Platform.isAndroid) {
  final excluded = await PushIOManager.getExcludeUserIdFromUBI();
  print(excluded);
}
```

</details>

### Configuration settings

`ORACoreDataContainer()` and `ORAInfinityDataContainer()` both provide the following instance methods. Use the container that owns the setting.

<details>
<summary><code>ORABaseDataContainer.getModuleID</code></summary>

```dart
Future<String?> getModuleID();
```

Returns the native module identifier for the selected container.

```dart
final infinity = ORAInfinityDataContainer();
final moduleId = await infinity.getModuleID();
print(moduleId);
```

</details>

<details>
<summary><code>ORABaseDataContainer.getConfig</code></summary>

```dart
Future<ORAConfigSetting?> getConfig(String key);
```

Looks up a setting’s metadata by key and returns `null` if the module does not recognize it.

```dart
final core = ORACoreDataContainer();
final setting = await core.getConfig('ora_dc_send_interval_millis');
if (setting != null) {
  print(setting.keyDescription);
}
```

</details>

<details>
<summary><code>ORABaseDataContainer.getValue</code></summary>

```dart
Future<String?> getValue(ORAConfigSetting setting);
```

Reads the stored value for a setting or its default when no value has been saved.

```dart
final core = ORACoreDataContainer();
final setting = await core.getConfig('ora_dc_send_interval_millis');
if (setting != null) {
  final intervalMillis = await core.getValue(setting);
  print(intervalMillis);
}
```

</details>

<details>
<summary><code>ORABaseDataContainer.putValue</code></summary>

```dart
Future<bool?> putValue(ORAConfigSetting setting, String value);
```

Validates and saves a setting, returning `true` when the value is stored.

```dart
final core = ORACoreDataContainer();
final setting = await core.getConfig('ora_dc_send_interval_millis');
if (setting != null) {
  final saved = await core.putValue(setting, '120000');
  print(saved);
}
```

</details>

<details>
<summary><code>ORABaseDataContainer.getSupportedSettings</code></summary>

```dart
Future<List<ORAConfigSetting>?> getSupportedSettings();
```

On Android, lists the settings the selected module supports.

```dart
if (Platform.isAndroid) {
  final core = ORACoreDataContainer();
  final settings = await core.getSupportedSettings();
  for (final setting in settings ?? <ORAConfigSetting>[]) {
    print(setting.keyName);
  }
}
```

</details>

<details>
<summary><code>ORABaseDataContainer.isValid</code></summary>

```dart
Future<bool?> isValid(ORAConfigSetting setting, String value);
```

On Android, checks whether the module accepts a proposed value before you save it.

```dart
if (Platform.isAndroid) {
  final core = ORACoreDataContainer();
  final setting = await core.getConfig('ora_dc_send_interval_millis');
  if (setting != null) {
    final valid = await core.isValid(setting, '120000');
    print(valid);
  }
}
```

</details>

<details>
<summary><code>ORABaseDataContainer.loadFromConfigFile</code></summary>

```dart
Future<void> loadFromConfigFile();
```

Loads the selected module’s settings from the app’s bundled `oracle.json`.

```dart
await ORACoreDataContainer().loadFromConfigFile();
await ORAInfinityDataContainer().loadFromConfigFile();
```

</details>

### Analytics logging

<details>
<summary><code>ORALogger.setLogLevel</code></summary>

```dart
static Future<void> setLogLevel(LogLevel level);
```

Sets the log level for the Infinity Analytics. Both Android and iOS support NONE, ERROR, WARN, INFO, DEBUG, and VERBOSE. Use NONE to turn off logging, WARN to log warnings and errors, or VERBOSE to get the most detail when troubleshooting.

```dart
await ORALogger.setLogLevel(LogLevel.WARN);
```

</details>

### CX Core events and collector controls

<details>
<summary><code>ORABaseDataCollector.triggerEvent</code></summary>

```dart
static Future<Map<String, String>?> triggerEvent(Map<String, String> event);
```

Queues a Core event from string key-value pairs and returns the event map on Android or `null` on iOS.

```dart
final event = <String, String>{
  'dcsuri': '/catalog',
  'wt.ti': 'Catalog opened',
};
await ORABaseDataCollector.triggerEvent(event);
```

</details>

<details>
<summary><code>ORABaseDataCollector.triggerEventImmediately</code></summary>

```dart
static Future<Map<String, String>?> triggerEventImmediately(
    Map<String, String> event);
```

Processes a Core event immediately and returns the event map on Android or `null` on iOS.

```dart
final event = <String, String>{
  'dcsuri': '/checkout/complete',
  'wt.ti': 'Order confirmed',
};
await ORABaseDataCollector.triggerEventImmediately(event);
```

</details>

<details>
<summary><code>ORABaseDataCollector.scheduleSend</code></summary>

```dart
static Future<void> scheduleSend();
```

Requests a send of one batch of queued events.

```dart
await ORABaseDataCollector.scheduleSend();
```

</details>

<details>
<summary><code>ORABaseDataCollector.scheduleSendAll</code></summary>

```dart
static Future<void> scheduleSendAll();
```

Requests a send of all events currently in the queue.

```dart
await ORABaseDataCollector.scheduleSendAll();
```

</details>

<details>
<summary><code>ORABaseDataCollector.pauseEventTransmission</code></summary>

```dart
static Future<void> pauseEventTransmission();
```

Pauses automatic transmission of queued events.

```dart
await ORABaseDataCollector.pauseEventTransmission();
```

</details>

<details>
<summary><code>ORABaseDataCollector.resumeEventTransmission</code></summary>

```dart
static Future<void> resumeEventTransmission();
```

Resumes automatic event transmission after a pause.

```dart
await ORABaseDataCollector.resumeEventTransmission();
```

</details>

<details>
<summary><code>ORABaseDataCollector.isRunning</code></summary>

```dart
static Future<bool?> isRunning();
```

Reports whether the event sender is running.

```dart
final isSenderRunning = await ORABaseDataCollector.isRunning();
print(isSenderRunning);
```

</details>

<details>
<summary><code>ORABaseDataCollector.getEventsCount</code></summary>

```dart
static Future<int?> getEventsCount();
```

Returns the number of stored events, or `-1` on Android if the event store is unavailable.

```dart
final queuedEvents = await ORABaseDataCollector.getEventsCount();
print(queuedEvents);
```

</details>

<details>
<summary><code>ORABaseDataCollector.isTaskQueueSuspended</code></summary>

```dart
static Future<bool?> isTaskQueueSuspended();
```

Reports whether the native collector’s task queue is suspended.

```dart
final isSuspended = await ORABaseDataCollector.isTaskQueueSuspended();
print(isSuspended);
```

</details>

<details>
<summary><code>ORABaseDataCollector.isAppInForeground</code></summary>

```dart
static Future<bool?> isAppInForeground();
```

Reports whether the SDK considers the app to be in the foreground.

```dart
final isForeground = await ORABaseDataCollector.isAppInForeground();
print(isForeground);
```

</details>

<details>
<summary><code>ORABaseDataCollector.isSDKEnabled</code></summary>

```dart
static Future<bool?> isSDKEnabled();
```

Reads the shared SDK enable flag.

```dart
final isEnabled = await ORABaseDataCollector.isSDKEnabled();
print(isEnabled);
```

</details>

<details>
<summary><code>ORABaseDataCollector.setSDKEnabled</code></summary>

```dart
static Future<void> setSDKEnabled(bool enabled);
```

Sets the shared SDK enable flag and pauses or resumes event transmission.

```dart
await ORABaseDataCollector.setSDKEnabled(false);
```

</details>

<details>
<summary><code>ORABaseDataCollector.getSettingValue</code></summary>

```dart
static Future<String?> getSettingValue(String key);
```

Reads the current value of a Core configuration key.

```dart
const key = 'ora_dc_send_interval_millis';
final value = await ORABaseDataCollector.getSettingValue(key);
print(value);
```

</details>

<details>
<summary><code>ORABaseDataCollector.setSetting</code></summary>

```dart
static Future<bool?> setSetting(String key, String value, {bool persist = true});
```

This Android-only setter validates and queues a Core setting change for the current run, even when `persist` is true.

```dart
if (Platform.isAndroid) {
  const key = 'ora_dc_send_interval_millis';
  const value = '60000';
  await ORABaseDataCollector.setSetting(key, value, persist: false);
}
```

</details>

### Analytics user parameters, collector controls, and session URLs

Analytics and Core share the same sender, queue, and SDK enable flag.

<details>
<summary><code>ORADataCollector.setUserParameter</code></summary>

```dart
static Future<bool?> setUserParameter(String? key, String? value);
```

Queues a `userParams` event with one user attribute.

```dart
await ORADataCollector.setUserParameter('membership', 'standard');
```

</details>

<details>
<summary><code>ORADataCollector.setUserParameters</code></summary>

```dart
static Future<bool?> setUserParameters(
  Map<String, String>? parameters,
);
```

Queues one `userParams` event containing the supplied user attributes.

```dart
final attributes = <String, String>{
  'membership': 'standard',
  'language': 'en',
};
await ORADataCollector.setUserParameters(attributes);
```

</details>

<details>
<summary><code>ORADataCollector.scheduleSend</code></summary>

```dart
static Future<void> scheduleSend();
```

Requests a send of one batch of queued events.

```dart
await ORADataCollector.scheduleSend();
```

</details>

<details>
<summary><code>ORADataCollector.scheduleSendAll</code></summary>

```dart
static Future<void> scheduleSendAll();
```

Requests a send of all events currently in the queue.

```dart
await ORADataCollector.scheduleSendAll();
```

</details>

<details>
<summary><code>ORADataCollector.pauseEventTransmission</code></summary>

```dart
static Future<void> pauseEventTransmission();
```

Pauses automatic transmission of queued events.

```dart
await ORADataCollector.pauseEventTransmission();
```

</details>

<details>
<summary><code>ORADataCollector.resumeEventTransmission</code></summary>

```dart
static Future<void> resumeEventTransmission();
```

Resumes automatic event transmission after a pause.

```dart
await ORADataCollector.resumeEventTransmission();
```

</details>

<details>
<summary><code>ORADataCollector.isRunning</code></summary>

```dart
static Future<bool?> isRunning();
```

Reports whether the event sender is running.

```dart
final isSenderRunning = await ORADataCollector.isRunning();
print(isSenderRunning);
```

</details>

<details>
<summary><code>ORADataCollector.getEventsCount</code></summary>

```dart
static Future<int?> getEventsCount();
```

Returns the number of stored events, or `-1` on Android if the event store is unavailable.

```dart
final queuedEvents = await ORADataCollector.getEventsCount();
print(queuedEvents);
```

</details>

<details>
<summary><code>ORADataCollector.isTaskQueueSuspended</code></summary>

```dart
static Future<bool?> isTaskQueueSuspended();
```

Reports whether the native collector’s task queue is suspended.

```dart
final isSuspended = await ORADataCollector.isTaskQueueSuspended();
print(isSuspended);
```

</details>

<details>
<summary><code>ORADataCollector.isAppInForeground</code></summary>

```dart
static Future<bool?> isAppInForeground();
```

Reports whether the SDK considers the app to be in the foreground.

```dart
final isForeground = await ORADataCollector.isAppInForeground();
print(isForeground);
```

</details>

<details>
<summary><code>ORADataCollector.isSDKEnabled</code></summary>

```dart
static Future<bool?> isSDKEnabled();
```

Reads the shared SDK enable flag.

```dart
final isEnabled = await ORADataCollector.isSDKEnabled();
print(isEnabled);
```

</details>

<details>
<summary><code>ORADataCollector.setSDKEnabled</code></summary>

```dart
static Future<void> setSDKEnabled(bool enabled);
```

Sets the shared SDK enable flag and pauses or resumes event transmission.

```dart
await ORADataCollector.setSDKEnabled(false);
```

</details>

<details>
<summary><code>ORADataCollector.getSettingValue</code></summary>

```dart
static Future<String?> getSettingValue(String key);
```

Reads the current value of a collector configuration key.

```dart
const key = 'ora_dc_video_load_auto_enabled';
final value = await ORADataCollector.getSettingValue(key);
print(value);
```

</details>

<details>
<summary><code>ORADataCollector.setSetting</code></summary>

```dart
static Future<bool?> setSetting(String key, String value, {bool persist = true});
```

This deprecated Android-only setter validates and queues a change for the current run, even when `persist` is true.

```dart
if (Platform.isAndroid) {
  const key = 'ora_dc_video_load_auto_enabled';
  const value = 'false';
  await ORADataCollector.setSetting(key, value, persist: false);
}
```

</details>

<details>
<summary><code>ORADataCollector.appendSessionParamsToUrl</code></summary>

```dart
static Future<String?> appendSessionParamsToUrl(String? url);
```

Adds the current analytics session parameters to a URL before loading it in a web view.

```dart
final url = Uri.https('shop.example.com', '/checkout');
final checkoutUrl = await ORADataCollector.appendSessionParamsToUrl(url.toString());
if (checkoutUrl == null) return;
```

</details>

<details>
<summary><code>ORADataCollector.appendSessionParamsToUrlAsync</code></summary>

```dart
static Future<String?> appendSessionParamsToUrlAsync(String? url);
```

Gets a URL with the current analytics session parameters, using the asynchronous native API on Android.

```dart
final url = Uri.https('shop.example.com', '/checkout');
final checkoutUrl = await ORADataCollector.appendSessionParamsToUrlAsync(url.toString());
if (checkoutUrl == null) return;
```

</details>

<details>
<summary><code>ORADataCollector.openUrl</code></summary>

```dart
static Future<void> openUrl(String url);
```

This iOS-only method opens a URL in the browser with the current analytics session parameters.

```dart
if (Platform.isIOS) {
  final url = Uri.https('shop.example.com', '/checkout');
  await ORADataCollector.openUrl(url.toString());
}
```

</details>

### Methods unavailable in Flutter

<details>
<summary><code>ORABaseDataCollector.addEventListener</code></summary>

```dart
static Future<bool?> addEventListener(
    Map<String, String> Function(Map<String, String>) listener,
    String moduleId,
    String listenerName,
    List<String> groups,
    int priority);
```

Native event listeners must transform events synchronously, so this Flutter call throws `unsupported_operation` on both platforms.

```dart
try {
  await ORABaseDataCollector.addEventListener(
    (event) => {...event, 'screen': 'catalog'},
    'store',
    'addScreen',
    ['catalog'],
    1,
  );
} on PlatformException catch (error) {
  if (error.code != 'unsupported_operation') rethrow;
}
```

</details>

<details>
<summary><code>ORABaseDataCollector.removeEventListener</code></summary>

```dart
static Future<bool?> removeEventListener(String moduleId, String listenerName);
```

Flutter cannot remove a native-owned listener and throws `unsupported_operation` on both platforms.

```dart
try {
  await ORABaseDataCollector.removeEventListener('store', 'addScreen');
} on PlatformException catch (error) {
  if (error.code != 'unsupported_operation') rethrow;
}
```

</details>

<details>
<summary><code>ORADataCollector.setSessionInfo</code></summary>

```dart
static Future<void> setSessionInfo();
```

Importing session information from an Android activity requires native integration, and this Flutter call throws `unsupported_operation` on both platforms.

```dart
try {
  await ORADataCollector.setSessionInfo();
} on PlatformException catch (error) {
  if (error.code != 'unsupported_operation') rethrow;
}
```

</details>

<details>
<summary><code>ORADataCollector.enableORAInWebView</code></summary>

```dart
static Future<void> enableORAInWebView();
```

Installing the analytics JavaScript bridge requires a native WebView, and this Flutter call throws `unsupported_operation` on both platforms.

```dart
try {
  await ORADataCollector.enableORAInWebView();
} on PlatformException catch (error) {
  if (error.code != 'unsupported_operation') rethrow;
}
```

</details>
