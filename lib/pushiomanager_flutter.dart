// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

// ignore_for_file: await_only_futures

library pushiomanager_flutter;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pushiomanager_flutter/beacon_region.dart';
import 'package:pushiomanager_flutter/conversion_event.dart';
import 'package:pushiomanager_flutter/custom_close_button.dart';
import 'package:pushiomanager_flutter/geo_region.dart';
import 'package:pushiomanager_flutter/interactive_notification.dart';
import 'package:pushiomanager_flutter/messagecenter_message.dart';
import 'package:pushiomanager_flutter/preference.dart';
import 'package:pushiomanager_flutter/utils.dart';
import 'package:pushiomanager_flutter/ora_event_meta.dart';
import 'package:pushiomanager_flutter/ora_event_media.dart';
import 'package:pushiomanager_flutter/ora_video_meta.dart';
import 'package:pushiomanager_flutter/ora_product.dart';
import 'package:pushiomanager_flutter/ora_product_meta.dart';

export 'package:pushiomanager_flutter/ora_event_meta.dart';
export 'package:pushiomanager_flutter/ora_event_media.dart';
export 'package:pushiomanager_flutter/ora_video_meta.dart';
export 'package:pushiomanager_flutter/ora_product.dart';
export 'package:pushiomanager_flutter/ora_product_meta.dart';


typedef void NotificationDeepLinkHandler(String? url);

typedef void AppOpenLinkHandler(dynamic response);
typedef void InAppMessageUrlResolveLinkHandler(Map<String, String>? response);
typedef void MessageCenterUpdateHandler(String? messageCenter);

enum PreferenceType { STRING, NUMBER, BOOLEAN }

enum EngagementType {
  LAUNCH,
  ACTIVE_SESSION,
  INAPP_PURCHASE,
  PREMIUM_CONTENT,
  SOCIAL,
  PURCHASE,
  OTHER,
  // Android only.
  LIKE,
  SAVE,
  REVIEW,
  VIEW_IN_AR,
  MORE_LIKE_THIS,
  COMPLETE_THE_LOOK
}

enum LogLevel { NONE, ERROR, WARN, INFO, DEBUG, VERBOSE }

class ORAConfigSetting {
  final String keyName;
  final String keyDescription;
  final String? configType;
  final String? defaultValue;

  ORAConfigSetting(this.keyName, this.keyDescription,
      {this.configType, this.defaultValue});

  static ORAConfigSetting fromJson(dynamic json) {
    return ORAConfigSetting(json['keyName'], json['keyDescription'],
        configType: json['configType'], defaultValue: json['defaultValue']);
  }

  Map<String, dynamic> toJson() => {
        'keyName': keyName,
        'keyDescription': keyDescription,
        'configType': configType,
        'defaultValue': defaultValue,
      };
}

abstract class ORABaseDataContainer {
  final String _container;

  ORABaseDataContainer._(this._container);

  Future<T?> _invokeMethod<T>(String method,
      [Map<String, dynamic>? arguments]) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return await PushIOManager._channel.invokeMethod<T>(method, {
        'container': _container,
        ...?arguments,
      });
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  Future<String?> getModuleID() async {
    return await _invokeMethod<String>('getDataContainerModuleID');
  }

  Future<ORAConfigSetting?> getConfig(String key) async {
    final config = await _invokeMethod('getDataContainerConfig', {'key': key});
    return config == null ? null : ORAConfigSetting.fromJson(config);
  }

  Future<String?> getValue(ORAConfigSetting setting) async {
    return await _invokeMethod<String>(
        'getDataContainerValue', {'key': setting.keyName});
  }

  Future<bool?> putValue(ORAConfigSetting setting, String value) async {
    return await _invokeMethod<bool>(
        'putDataContainerValue', {'key': setting.keyName, 'value': value});
  }

  Future<List<ORAConfigSetting>?> getSupportedSettings() async {
    final List? settings = await _invokeMethod('getDataContainerSettings');
    return settings?.map((dynamic setting) {
      return ORAConfigSetting.fromJson(setting);
    }).toList();
  }

  Future<bool?> isValid(ORAConfigSetting setting, String value) async {
    return await _invokeMethod<bool>(
        'validateDataContainerSetting', {'key': setting.keyName, 'value': value});
  }

  Future<void> loadFromConfigFile() async {
    await _invokeMethod<void>('loadDataContainerFromConfigFile');
  }
}

class ORACoreDataContainer extends ORABaseDataContainer {
  ORACoreDataContainer() : super._('core');
}

class ORAInfinityDataContainer extends ORABaseDataContainer {
  ORAInfinityDataContainer() : super._('infinity');
}

/// CX Core collector. Returned events and send requests do not confirm
/// server delivery. The native collector is shared across Flutter engines.
class ORABaseDataCollector {
  static Future<T?> _invokeMethod<T>(String method,
      [Map<String, dynamic>? arguments]) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return await PushIOManager._channel.invokeMethod<T>(method, arguments);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<Map<String, String>?> triggerEvent(
      Map<String, String> event) async {
    final response =
        await _invokeMethod('coreCollectorTriggerEvent', {'event': event});
    return response == null ? null : Map<String, String>.from(response);
  }

  static Future<Map<String, String>?> triggerEventImmediately(
      Map<String, String> event) async {
    final response = await _invokeMethod(
        'coreCollectorTriggerEventImmediately', {'event': event});
    return response == null ? null : Map<String, String>.from(response);
  }

  static Future<void> scheduleSend() async {
    await _invokeMethod<void>('coreCollectorScheduleSend');
  }

  static Future<void> scheduleSendAll() async {
    await _invokeMethod<void>('coreCollectorScheduleSendAll');
  }

  static Future<void> pauseEventTransmission() async {
    await _invokeMethod<void>('coreCollectorPauseEventTransmission');
  }

  static Future<void> resumeEventTransmission() async {
    await _invokeMethod<void>('coreCollectorResumeEventTransmission');
  }

  static Future<bool?> isRunning() async {
    return await _invokeMethod<bool>('coreCollectorIsRunning');
  }

  static Future<String?> getSettingValue(String key) async {
    return await _invokeMethod<String>('coreCollectorGetSettingValue', {'key': key});
  }

  /// Returns native validation status; the setting update is queued.
  /// The current Android implementation accepts persist but does not persist
  /// collector writes. Use ORACoreDataContainer.putValue for persistent writes.
  static Future<bool?> setSetting(String key, String value,
      {bool persist = true}) async {
    return await _invokeMethod<bool>('coreCollectorSetSetting',
        {'key': key, 'value': value, 'persist': persist});
  }

  /// Returns the native queue count, including -1 when the store is unavailable.
  static Future<int?> getEventsCount() async {
    return await _invokeMethod<int>('coreCollectorGetEventsCount');
  }

  static Future<void> setSDKEnabled(bool enabled) async {
    await _invokeMethod<void>('coreCollectorSetSDKEnabled', {'enabled': enabled});
  }

  static Future<bool?> isSDKEnabled() async {
    return await _invokeMethod<bool>('coreCollectorIsSDKEnabled');
  }

  static Future<bool?> isAppInForeground() async {
    return await _invokeMethod<bool>('coreCollectorIsAppInForeground');
  }

  static Future<bool?> isTaskQueueSuspended() async {
    return await _invokeMethod<bool>('coreCollectorIsTaskQueueSuspended');
  }

  /// Throws PlatformException with code unsupported_operation. Native event
  /// listeners must synchronously transform events, which a Dart callback over
  /// a method channel cannot safely provide.
  static Future<bool?> addEventListener(
      Map<String, String> Function(Map<String, String>) listener,
      String moduleId,
      String listenerName,
      List<String> groups,
      int priority) async {
    return await _invokeMethod<bool>('coreCollectorAddEventListener');
  }

  /// Throws unsupported_operation; Flutter does not own native event listeners.
  static Future<bool?> removeEventListener(
      String moduleId, String listenerName) async {
    return await _invokeMethod<bool>('coreCollectorRemoveEventListener');
  }
}

/// Oracle Infinity analytics. Event results do not confirm delivery.
/// Configuration writes use ORACoreDataContainer / ORAInfinityDataContainer.
/// Returned maps preserve null values produced by optional native event fields.
class ORADataCollector {
  static Future<T?> _invokeMethod<T>(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return await PushIOManager._channel.invokeMethod<T>(method, arguments);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<Map<String, String?>?> _event(
    String method,
    Map<String, dynamic> arguments,
  ) async {
    final response = await _invokeMethod(method, arguments);
    return response == null ? null : Map<String, String?>.from(response);
  }

  static Future<Map<String, String?>?> triggerApplicationStartEvent(
    String? applicationName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerApplicationStartEvent', {
      'applicationName': applicationName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerApplicationEnterBackgroundEvent(
    String? applicationName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerApplicationEnterBackgroundEvent', {
      'applicationName': applicationName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerApplicationEnterForegroundEvent(
    String? applicationName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerApplicationEnterForegroundEvent', {
      'applicationName': applicationName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerApplicationTerminateEvent(
    String? applicationName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerApplicationTerminateEvent', {
      'applicationName': applicationName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerApplicationErrorEvent(
    String? applicationName,
    String? errorMessage, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerApplicationErrorEvent', {
      'applicationName': applicationName,
      'errorMessage': errorMessage,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerActivityStartEvent(
    String? activityName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerActivityStartEvent', {
      'activityName': activityName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerFragmentStartEvent(
    String? activityName,
    String? fragmentName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerFragmentStartEvent', {
      'activityName': activityName,
      'fragmentName': fragmentName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerActivityResumeEvent(
    String? activityName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerActivityResumeEvent', {
      'activityName': activityName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerFragmentResumeEvent(
    String? activityName,
    String? fragmentName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerFragmentResumeEvent', {
      'activityName': activityName,
      'fragmentName': fragmentName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerActivityPauseEvent(
    String? activityName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerActivityPauseEvent', {
      'activityName': activityName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerFragmentPauseEvent(
    String? activityName,
    String? fragmentName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerFragmentPauseEvent', {
      'activityName': activityName,
      'fragmentName': fragmentName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerActivityStopEvent(
    String? activityName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerActivityStopEvent', {
      'activityName': activityName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerFragmentStopEvent(
    String? activityName,
    String? fragmentName, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerFragmentStopEvent', {
      'activityName': activityName,
      'fragmentName': fragmentName,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerAdClick(
    String? adName, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerAdClick', {
      'adName': adName,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerConversion(
    String? conversionName, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerConversion', {
      'conversionName': conversionName,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerScreenView(
    String? screenName,
    String? screenId, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerScreenView', {
      'screenName': screenName,
      'screenId': screenId,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerContentView(
    String? contentName,
    String? contentId, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerContentView', {
      'contentName': contentName,
      'contentId': contentId,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerButtonClick(
    String? buttonName,
    String? buttonId, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerButtonClick', {
      'buttonName': buttonName,
      'buttonId': buttonId,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerMediaEvent(
    String? mediaName,
    String? mediaType,
    String? mediaEventType, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerMediaEvent', {
      'mediaName': mediaName,
      'mediaType': mediaType,
      'mediaEventType': mediaEventType,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerMediaEventWithMeta(
    ORAEventMedia media, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerMediaEventWithMeta', {
      'media': media.toJson(),
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerNotificationEvent(
    String? activityName,
    String? notificationMessage, {
    Map<String, String>? customData,
  }) async {
    return await _event('analyticsTriggerNotificationEvent', {
      'activityName': activityName,
      'notificationMessage': notificationMessage,
      'customData': customData,
    });
  }

  static Future<Map<String, String?>?> triggerAdImpression(
    List<String>? adNames, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerAdImpression', {
      'adNames': adNames,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerSearch(
    String? searchPhrase,
    int searchResult, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerSearch', {
      'searchPhrase': searchPhrase,
      'searchResult': searchResult,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerEvent(
    String eventName, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerEvent', {
      'eventName': eventName,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerEventImmediately(
    Map<String, String> event,
  ) async {
    return await _event('analyticsTriggerEventImmediately', {'event': event});
  }

  static Future<Map<String, String?>?> triggerProductEvent(
    ORAProduct? product, {
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerProductEvent', {
      'product': product?.toJson(),
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerProductEventWithMeta(
    ORAEventMeta? eventMeta,
    String? contentGroup,
    ORAProductMeta? productMeta,
  ) async {
    return await _event('analyticsTriggerProductEventWithMeta', {
      'eventMeta': eventMeta?.toJson(),
      'contentGroup': contentGroup,
      'productMeta': productMeta?.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerCartEvent(
    List<ORAProduct> products, {
    String? invoiceNumber,
    Map<String, String>? customParams,
  }) async {
    return await _event('analyticsTriggerCartEvent', {
      'products': products.map((product) => product.toJson()).toList(),
      'invoiceNumber': invoiceNumber,
      'customParams': customParams,
    });
  }

  static Future<Map<String, String?>?> triggerDragAndDropEvent(
    ORAEventMeta? eventMeta,
  ) async {
    return await _event('analyticsTriggerDragAndDropEvent', {
      'eventMeta': eventMeta?.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoLoadEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoLoadEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoLoadMetaEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoLoadMetaEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoPlayEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoPlayEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoResumeEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoResumeEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoPauseEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoPauseEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoSeekEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoSeekEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoCompletionEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoCompletionEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoVolumeChangeEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoVolumeChangeEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoQuartileEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoQuartileEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoBeaconEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoBeaconEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  static Future<Map<String, String?>?> triggerVideoErrorEvent(
    ORAEventMeta? eventMeta,
    ORAVideoMeta videoMeta,
  ) async {
    return await _event('analyticsTriggerVideoErrorEvent', {
      'eventMeta': eventMeta?.toJson(),
      'videoMeta': videoMeta.toJson(),
    });
  }

  /// Native setters generate a userParams analytics event.
  static Future<bool?> setUserParameter(String? key, String? value) async {
    return await _invokeMethod<bool>('analyticsSetUserParameter', {
      'key': key,
      'value': value,
    });
  }

  static Future<bool?> setUserParameters(
    Map<String, String>? parameters,
  ) async {
    return await _invokeMethod<bool>('analyticsSetUserParameters', {
      'parameters': parameters,
    });
  }

  static Future<String?> getSettingValue(String key) async {
    return await _invokeMethod<String>('analyticsGetSettingValue', {
      'key': key,
    });
  }

  /// Compatibility accessor: Android describes this setter as deprecated.
  /// It returns native validation status and queues the update. The current SDK
  /// accepts persist without persisting collector writes; use the data containers
  /// for persistent configuration.
  static Future<bool?> setSetting(String key, String value,
      {bool persist = true}) async {
    return await _invokeMethod<bool>('analyticsSetSetting',
        {'key': key, 'value': value, 'persist': persist});
  }

  // Infinity and Core use the same native sender and event queue.
  static Future<void> scheduleSend() async {
    await ORABaseDataCollector.scheduleSend();
  }

  static Future<void> scheduleSendAll() async {
    await ORABaseDataCollector.scheduleSendAll();
  }

  static Future<void> pauseEventTransmission() async {
    await ORABaseDataCollector.pauseEventTransmission();
  }

  static Future<void> resumeEventTransmission() async {
    await ORABaseDataCollector.resumeEventTransmission();
  }

  static Future<bool?> isRunning() async {
    return await ORABaseDataCollector.isRunning();
  }

  static Future<int?> getEventsCount() async {
    return await ORABaseDataCollector.getEventsCount();
  }

  static Future<bool?> isTaskQueueSuspended() async {
    return await ORABaseDataCollector.isTaskQueueSuspended();
  }

  static Future<bool?> isAppInForeground() async {
    return await ORABaseDataCollector.isAppInForeground();
  }

  static Future<bool?> isSDKEnabled() async {
    return await ORABaseDataCollector.isSDKEnabled();
  }

  static Future<void> setSDKEnabled(bool enabled) async {
    await ORABaseDataCollector.setSDKEnabled(enabled);
  }

  static Future<String?> appendSessionParamsToUrl(String? url) async {
    return await _invokeMethod<String>('analyticsAppendSessionParamsToUrl', {
      'url': url,
    });
  }

  static Future<String?> appendSessionParamsToUrlAsync(String? url) async {
    return await _invokeMethod<String>(
      'analyticsAppendSessionParamsToUrlAsync',
      {'url': url},
    );
  }

  /// Throws unsupported_operation: requires an Android Activity integration.
  static Future<void> openUrl(String url) async {
    await _invokeMethod<void>('analyticsOpenUrl', {'url': url});
  }

  /// Throws unsupported_operation: requires an Android Activity integration.
  static Future<void> setSessionInfo() async {
    await _invokeMethod<void>('analyticsSetSessionInfo');
  }

  /// Throws unsupported_operation: requires a native Android WebView instance.
  static Future<void> enableORAInWebView() async {
    await _invokeMethod<void>('analyticsEnableORAInWebView');
  }
}

/// Infinity logger, independent of PushIOManager logging.
/// Native log-level queries, an enable toggle, and Java Throwable arguments are
/// unavailable. Use setLogLevel(LogLevel.NONE) to silence Infinity logging.
class ORALogger {
  static Future<void> _invokeMethod(String method,
      Map<String, dynamic> arguments) async {
    if (Platform.isAndroid || Platform.isIOS) {
      await PushIOManager._channel.invokeMethod(method, arguments);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setLogLevel(LogLevel level) async {
    await _invokeMethod('oraLoggerSetLogLevel', {'level': level.name});
  }


}

class PushIOManager {
  static MethodChannel _channel = new MethodChannel('pushiomanager_flutter');
  static NotificationDeepLinkHandler? _notificationDeepLinkHandler;
  static AppOpenLinkHandler? _appOpenLinkHandler;
  static InAppMessageUrlResolveLinkHandler? _inAppMessageUrlResolveLinkHandler;
  static PushIOManager shared = new PushIOManager();
  static MessageCenterUpdateHandler? _messageCenterUpdateHandler;

  PushIOManager() {
    _channel.setMethodCallHandler(_handleNativeCallbacks);
  }

  static Future<String?> getAPIKey() async {
    final String? apiKey = await _channel.invokeMethod('getAPIKey');
    return apiKey;
  }

  static Future<String?> getAccountToken() async {
    final String? accountToken = await _channel.invokeMethod('getAccountToken');
    return accountToken;
  }

  static Future<String?> getExternalDeviceTrackingID() async {
    final String? externalDeviceTrackingID =
        await _channel.invokeMethod('getExternalDeviceTrackingID');
    return externalDeviceTrackingID;
  }

  static Future<void> setExternalDeviceTrackingID(String edti) async {
    return await _channel.invokeMethod('setExternalDeviceTrackingID', edti);
  }

  static Future<String?> getAdvertisingID() async {
    final String? advertisingID =
        await _channel.invokeMethod('getAdvertisingID');
    return advertisingID;
  }

  static Future<void> setAdvertisingID(String adid) async {
    return await _channel.invokeMethod('setAdvertisingID', adid);
  }

  static Future<String?> getRegisteredUserId() async {
    final String? userId = await _channel.invokeMethod('getRegisteredUserId');
    return userId;
  }

  /// On Android, completes after the requested user is observed active. Await
  /// this before reading the user's inbox or changing their references. A newer
  /// registration supersedes a pending request. Fails after 30 seconds if the
  /// user is not active; native work may still complete.
  static Future<void> registerUserId(String? userId) async {
    return await _channel.invokeMethod('registerUserId', userId);
  }

  static Future<void> unregisterUserId() async {
    return await _channel.invokeMethod('unregisterUserId');
  }

  static Future<T?> _invokeAndroidMethod<T>(String method,
      [dynamic arguments]) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return await _channel.invokeMethod<T>(method, arguments);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> excludeUserIdFromUBI(bool excludeUserId) async {
    await _invokeAndroidMethod<void>('excludeUserIdFromUBI', excludeUserId);
  }

  static Future<bool?> getExcludeUserIdFromUBI() async {
    return await _invokeAndroidMethod<bool>('getExcludeUserIdFromUBI');
  }

  /// Reference mutation futures complete when the native call returns, without
  /// confirming asynchronous persistence. The explicit userId selects the user.
  static Future<void> setReferences(List<String> references, String userId) async {
    await _invokeAndroidMethod<void>(
        'setReferences', {'references': references, 'userId': userId});
  }

  /// Completes on native call submission, without confirming persistence.
  static Future<void> setReference(String reference, String userId) async {
    await _invokeAndroidMethod<void>(
        'setReference', {'reference': reference, 'userId': userId});
  }

  /// Removes a reference for the current native user; completion is submission.
  static Future<void> removeReference(String reference) async {
    await _invokeAndroidMethod<void>('removeReference', reference);
  }

  /// Removes the current user's references; completion is submission.
  static Future<void> removeAllReferences() async {
    await _invokeAndroidMethod<void>('removeAllReferences');
  }

  /// Completes on native call submission, without confirming persistence.
  static Future<void> setCurrentActiveReference(String reference) async {
    await _invokeAndroidMethod<void>('setCurrentActiveReference', reference);
  }

  static Future<String?> getCurrentActiveReference() async {
    return await _invokeAndroidMethod<String>('getCurrentActiveReference');
  }

  /// Throws unsupported_operation: the selected Android SDK has no public
  /// file-logging API. Existing Logcat logging controls remain available.
  static Future<void> enableFileLogging(bool enabled) async {
    await _invokeAndroidMethod<void>('enableFileLogging', enabled);
  }

  /// Throws unsupported_operation: the selected Android SDK cannot share logs.
  static Future<void> shareSDKLogFile() async {
    await _invokeAndroidMethod<void>('shareSDKLogFile');
  }

  static Future<void> declarePreference(
      String key, String label, PreferenceType type) async {
    return await _channel.invokeMethod('declarePreference',
        {'key': key, 'label': label, 'type': preferenceTypeToString(type)});
  }

  static Future<List<Preference>?> getPreferences() async {
    var preferences = await _channel.invokeMethod('getPreferences');

    List? preferencesList;

    if (preferences.runtimeType == String) {
      List? pref = jsonDecode(preferences);
      preferencesList = pref;
    } else {
      preferencesList = preferences;
    }

    return preferencesList?.map((dynamic payload) {
      return Preference.fromJson(payload);
    }).toList();
  }

  static Future<Preference?> getPreference(String key) async {
    var preferenceJson = await _channel.invokeMethod('getPreference', key);
    if (preferenceJson == null) {
      return null;
    }

    Map<String, dynamic> json = jsonDecode(preferenceJson);
    return Preference.fromJson(json);
  }

  static Future<void> setStringPreference(String key, String value) async {
    return await _channel
        .invokeMethod('setStringPreference', {"key": key, "value": value});
  }

  static Future<void> setNumberPreference(String key, dynamic value) async {
    return await _channel
        .invokeMethod('setNumberPreference', {"key": key, "value": value});
  }

  @Deprecated("Deprecating setBoolean Preference")
  static Future<void> setBooleanPreference(String key, bool value) async {
    return await _channel
        .invokeMethod('setBooleanPreference', {"key": key, "value": value});
  }

  static Future<void> removePreference(String key) async {
    return await _channel.invokeMethod('removePreference', key);
  }

  static Future<void> clearAllPreferences() async {
    return await _channel.invokeMethod('clearAllPreferences');
  }

  static Future<void> trackEvent(String eventName,
      {Map<String, String>? properties}) async {
    return await _channel.invokeMethod(
        'trackEvent', {"eventName": eventName, "properties": properties});
  }

  static Future<List<MessageCenterMessage>?> fetchMessagesForMessageCenter(
      String messageCenter) async {
    List? messages = await _channel.invokeMethod(
        'fetchMessagesForMessageCenter', messageCenter);

    if (messages == null) return null;

    return messages.map((dynamic payload) {
      return MessageCenterMessage.fromJson(payload);
    }).toList();
  }

  static Future<void> trackEngagement(EngagementType type,
      {Map<String, String>? properties}) async {
    int engagementMetric = engagementTypeToInt(type);



    if (Platform.isIOS) {
      engagementMetric =
          ((engagementMetric < 6) ? (engagementMetric - 1) : engagementMetric);
    }

    return await _channel.invokeMethod('trackEngagement',
        {"metric": engagementMetric, "properties": properties});
  }

  static Future<void> setLogLevel(LogLevel logLevel) async {
    return await _channel.invokeMethod('setLogLevel', loglevelToInt(logLevel));
  }

  static Future<void> setLoggingEnabled(bool isEnabled) async {
    return await _channel.invokeMethod('setLoggingEnabled', isEnabled);
  }

  static Future<void> overwriteApiKey(String apiKey) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('overwriteApiKey', apiKey);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> overwriteAccountToken(String accountToken) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('overwriteAccountToken', accountToken);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setDelayRegistration(bool delayRegistration) async {
    if (Platform.isIOS) {
      return await _channel.invokeMethod(
          'setDelayRegistration', delayRegistration);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<bool?> isDelayRegistration() async {
    if (Platform.isIOS) {
      dynamic response = await _channel.invokeMethod('isDelayRegistration');
      return response as bool?;
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> configure(String configFileName) async {
    return await _channel.invokeMethod('configure', configFileName);
  }

  static Future<void> registerApp({bool useLocation = false}) async {
    return await _channel.invokeMethod('registerApp', useLocation);
  }

  static Future<void> registerAppForPush(
      bool enablePushNotifications, bool useLocation) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('registerAppForPush', {
        'enablePushNotifications': enablePushNotifications,
        'useLocation': useLocation
      });
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> registerForAllRemoteNotificationTypes() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return await _channel
          .invokeMethod('registerForAllRemoteNotificationTypes');
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> registerForAllRemoteNotificationTypesWithCategories(
      List<InteractiveNotificationCategory>? categories) async {
    if (Platform.isIOS) {
      return await _channel.invokeMethod(
          'registerForAllRemoteNotificationTypesWithCategories',
          categories?.map((e) => e.toJson()).toList());
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> registerForNotificationAuthorizations(
      int authOptions, List<InteractiveNotificationCategory> categories) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _channel
          .invokeMethod('registerForNotificationAuthorizations', {
        "authOptions": authOptions,
        "categories": categories.map((category) => category.toJson()).toList()
      });
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> unregisterApp() async {
    return await _channel.invokeMethod('unregisterApp');
  }

  static Future<String?> getDeviceID() async {
    return await _channel.invokeMethod('getDeviceID');
  }

  static Future<String?> getLibVersion() async {
    return await _channel.invokeMethod('getLibVersion');
  }

  static Future<void> setDefaultSmallIcon(int resourceId) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('setDefaultSmallIcon', resourceId);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setDefaultLargeIcon(int resourceId) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('setDefaultLargeIcon', resourceId);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setNotificationSmallIcon(String resourceName) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod(
          'setNotificationSmallIcon', resourceName);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setNotificationLargeIcon(String resourceName) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod(
          'setNotificationLargeIcon', resourceName);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<bool> isMessageCenterEnabled() async {
    dynamic response = await _channel.invokeMethod('isMessageCenterEnabled');
    return response as bool;
  }

  static Future<void> setMessageCenterEnabled(bool isEnabled) async {
    return await _channel.invokeMethod('setMessageCenterEnabled', isEnabled);
  }

  static Future<void> setMCMessageReadStatusEnabled(bool enable) {
    return _channel.invokeMethod<void>('setMCMessageReadStatusEnabled', enable);
  }

  static Future<bool> isMCMessageReadStatusEnabled() async {
    return (await _channel.invokeMethod<bool>('isMCMessageReadStatusEnabled'))!;
  }

  static Future<void> trackMessageCenterMessageStatus(
      String messageID, bool readStatus) {
    return _channel.invokeMethod<void>('trackMessageCenterMessageStatus', {
      'messageID': messageID,
      'status': readStatus,
    });
  }

  static Future<int> getMessageCenterUnreadCount(String messageCenterName) async {
    return (await _channel.invokeMethod<int>(
        'getMessageCenterUnreadCount', messageCenterName))!;
  }

  static Future<Map<String, String>> fetchRichContentForMessage(
      String messageID) async {
    Map<dynamic, dynamic> response =
        await (_channel.invokeMethod('fetchRichContentForMessage', messageID));
    return response.cast<String, String>();
  }

  static Future<void> setInAppFetchEnabled(bool isEnabled) async {
    return await _channel.invokeMethod('setInAppFetchEnabled', isEnabled);
  }

  static Future<void> setCrashLoggingEnabled(bool isEnabled) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('setCrashLoggingEnabled', isEnabled);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<bool?> isCrashLoggingEnabled() async {
    if (Platform.isAndroid) {
      dynamic response = await _channel.invokeMethod('isCrashLoggingEnabled');
      return response as bool?;
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setDeviceToken(String deviceToken) async {
    return await _channel.invokeMethod('setDeviceToken', deviceToken);
  }

  static Future<void> setMessageCenterBadgingEnabled(bool isEnabled) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod(
          'setMessageCenterBadgingEnabled', isEnabled);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> setBadgeCount(int badgeCount,
      {bool forceSetBadge = false}) async {
    return await _channel.invokeMethod('setBadgeCount',
        {'badgeCount': badgeCount, 'forceSetBadge': forceSetBadge});
  }

  static Future<int?> getBadgeCount() async {
    dynamic response = await _channel.invokeMethod('getBadgeCount');
    return response as int?;
  }

  static Future<void> resetBadgeCount({bool forceSetBadge = false}) async {
    return await _channel
        .invokeMethod('resetBadgeCount', {'forceSetBadge': forceSetBadge});
  }

  static Future<void> resetMessageCenter() async {
    return await _channel.invokeMethod('resetMessageCenter');
  }

  static Future<void> onMessageCenterViewVisible() async {
    return await _channel.invokeMethod('onMessageCenterViewVisible');
  }

  static Future<void> onMessageCenterViewFinish() async {
    return await _channel.invokeMethod('onMessageCenterViewFinish');
  }

  static Future<void> trackMessageCenterOpenEngagement(String messageID) async {
    return await _channel.invokeMethod(
        'trackMessageCenterOpenEngagement', messageID);
  }

  static Future<void> trackMessageCenterDisplayEngagement(
      String messageID) async {
    return await _channel.invokeMethod(
        'trackMessageCenterDisplayEngagement', messageID);
  }

  static Future<void> clearInAppMessages() async {
    return await _channel.invokeMethod('clearInAppMessages');
  }

  static Future<void> clearInteractiveNotificationCategories() async {
    if (Platform.isAndroid) {
      return await _channel
          .invokeMethod('clearInteractiveNotificationCategories');
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> deleteInteractiveNotificationCategory(
      String categoryID) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod(
          'deleteInteractiveNotificationCategory', categoryID);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<InteractiveNotificationCategory>
      getInteractiveNotificationCategory(String categoryID) async {
    if (Platform.isAndroid) {
      dynamic response = await _channel.invokeMethod(
          'getInteractiveNotificationCategory', categoryID);
      return InteractiveNotificationCategory.fromJson(
          response.cast<String, dynamic>());
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<void> addInteractiveNotificationCategory(
      InteractiveNotificationCategory notificationCategory) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod(
          'addInteractiveNotificationCategory', notificationCategory.toJson());
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<bool?> isResponsysPush(
      Map<String, dynamic> notification) async {
    dynamic response =
        await _channel.invokeMethod('isResponsysPush', notification);
    return response as bool?;
  }

  static Future<void> handleMessage(Map<String, dynamic> notification) async {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod('handleMessage', notification);
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<Map<String, String>> onGeoRegionEntered(
      GeoRegion region) async {
    Map<dynamic, dynamic> response =
        await _channel.invokeMethod('onGeoRegionEntered', region.toJson());
    return response.cast<String, String>();
  }

  static Future<Map<String, String>> onGeoRegionExited(GeoRegion region) async {
    Map<dynamic, dynamic> response =
        await _channel.invokeMethod('onGeoRegionExited', region.toJson());
    return response.cast<String, String>();
  }

  static Future<Map<String, String>> onBeaconRegionEntered(
      BeaconRegion region) async {
    Map<dynamic, dynamic> response =
        await _channel.invokeMethod('onBeaconRegionEntered', region.toJson());
    return response.cast<String, String>();
  }

  static Future<Map<String, String>> onBeaconRegionExited(
      BeaconRegion region) async {
    Map<dynamic, dynamic> response =
        await (_channel.invokeMethod('onBeaconRegionExited', region.toJson()));
    return response.cast<String, String>();
  }

  static Future<bool?> getExecuteRsysWebUrl() async {
    dynamic response = await _channel.invokeMethod('getExecuteRsysWebUrl');
    return response as bool?;
  }

  static Future<String?> getConversionUrl() async {
    if (Platform.isAndroid) {
      dynamic response = await _channel.invokeMethod('getConversionUrl');
      return response as String?;
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<String?> getRIAppId() async {
    if (Platform.isAndroid) {
      dynamic response = await _channel.invokeMethod('getRIAppId');
      return response as String?;
    } else {
      throw PlatformException(code: "API not supported");
    }
  }

  static Future<String?> getEngagementTimeStamp() async {
    dynamic response = await _channel.invokeMethod('getEngagementTimeStamp');
    return response as String?;
  }

  static Future<int?> getEngagementMaxAge() async {
    dynamic response = await _channel.invokeMethod('getEngagementMaxAge');
    return response.toInt();
  }

  static Future<void> resetEngagementContext() async {
    return await _channel.invokeMethod('resetEngagementContext');
  }

  static Future<void> setDelayRichPushDisplay(bool isEnabled) async {
    return await _channel.invokeMethod('setDelayRichPushDisplay', isEnabled);
  }

  static Future<void> showRichPushMessage() async {
    return await _channel.invokeMethod('showRichPushMessage');
  }

  static Future<bool?> isRichPushDelaySet() async {
    dynamic response = await _channel.invokeMethod('isRichPushDelaySet');
    return response as bool?;
  }

  static Future<void> trackConversionEvent(ConversionEvent event) async {
    final payload = event.toJson();
    final metric = payload['conversionType'] as int;
    if (defaultTargetPlatform == TargetPlatform.iOS && metric < 6) {
      payload['conversionType'] = metric - 1;
    }
    return await _channel.invokeMethod('trackConversionEvent', payload);
  }

  static Future<void> setExecuteRsysWebUrl(bool booleanValue) async {
    return await _channel.invokeMethod('setExecuteRsysWebUrl', booleanValue);
  }

  static Future<void> setInterceptDeepLink(bool booleanValue) async {
    return await _channel.invokeMethod('setInterceptDeepLink', booleanValue);
  }

  static void setIAMUrlResolveLinkHandler(
      InAppMessageUrlResolveLinkHandler handler) {
    _channel.setMethodCallHandler(shared._handleNativeCallbacks);
    _inAppMessageUrlResolveLinkHandler = handler;
  }

  static void setNotificationDeepLinkHandler(
      NotificationDeepLinkHandler handler) {
    _channel.setMethodCallHandler(shared._handleNativeCallbacks);
    _notificationDeepLinkHandler = handler;
  }

  static void setAppOpenLinkHandler(AppOpenLinkHandler handler) {
    _channel.setMethodCallHandler(shared._handleNativeCallbacks);
    _appOpenLinkHandler = handler;
  }

  Future<void> _handleNativeCallbacks(MethodCall call) async {
    if (call.method == 'setIAMUrlResolveLinkHandler') {
      if (_inAppMessageUrlResolveLinkHandler != null) {
        _inAppMessageUrlResolveLinkHandler!(
            call.arguments.cast<String, String>());
      }
    } else if (call.method == 'setNotificationDeepLinkHandler') {
      if (_notificationDeepLinkHandler != null) {
        _notificationDeepLinkHandler!(call.arguments as String?);
      }
    } else if (call.method == 'setAppOpenLinkHandler') {
      if (_appOpenLinkHandler != null) {
        if (Platform.isAndroid) {
          _appOpenLinkHandler!(call.arguments.cast<String, String>());
        } else {
          _appOpenLinkHandler!(call.arguments['link'] as String?);
        }
      }
    } else if (call.method == 'onMessageCenterUpdate') {
      if (_messageCenterUpdateHandler != null) {
        _messageCenterUpdateHandler!(call.arguments as String?);
      }
    }
  }

  static Future<void> setInAppMessageBannerHeight(double height) async {
    return await _channel.invokeMethod('setInAppMessageBannerHeight', height);
  }

  static Future<void> setInAppMessageVideoAutoPlay(bool enable) {
    return _channel.invokeMethod<void>('setInAppMessageVideoAutoPlay', enable);
  }

  static Future<bool> getInAppMessageVideoAutoPlayStatus() async {
    return (await _channel.invokeMethod<bool>('getInAppMessageVideoAutoPlayStatus'))!;
  }

  static Future<void> setInAppMessageVideoAutoDismiss(bool enable) {
    return _channel.invokeMethod<void>('setInAppMessageVideoAutoDismiss', enable);
  }

  static Future<bool> getInAppMessageVideoAutoDismissStatus() async {
    return (await _channel.invokeMethod<bool>('getInAppMessageVideoAutoDismissStatus'))!;
  }

  static Future<double?> getInAppMessageBannerHeight() async {
    dynamic response =
        await _channel.invokeMethod('getInAppMessageBannerHeight');
    return response as double?;
  }

  static Future<void> setStatusBarHiddenForIAMBannerInterstitial(
      bool statusbarHidden) async {
    return await _channel.invokeMethod(
        'setStatusBarHiddenForIAMBannerInterstitial', statusbarHidden);
  }

  static Future<bool?> isStatusBarHiddenForIAMBannerInterstitial() async {
    dynamic response = await _channel
        .invokeMethod('isStatusBarHiddenForIAMBannerInterstitial');
    return response as bool?;
  }

  static void onMessageCenterUpdate(MessageCenterUpdateHandler handler) {
    _channel.setMethodCallHandler(shared._handleNativeCallbacks);
    _messageCenterUpdateHandler = handler;
  }

  static Future<void> setInAppCustomCloseButton(
      PIOInAppCloseButton customCloseButton) async {
    return await _channel.invokeMethod(
        'setInAppCustomCloseButton', customCloseButton.toJson());
  }
}
