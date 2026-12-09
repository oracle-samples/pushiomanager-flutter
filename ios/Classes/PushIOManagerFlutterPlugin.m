/**
* Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
*
* Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
*/

#import "PushIOManagerFlutterPlugin.h"
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
#import <CXMobileSDK/CXMobileSDK.h>
#else
#import <CX_Mobile_SDK/CX_Mobile_SDK.h>
#endif
#if !__has_include(<CXMobileSDK/CXMobileSDK.h>)
#import <CX_Mobile_SDK/ORACoreConfig.h>
#endif
#import "NSDictionary+PIOConvert.h"
#import "NSArray+PIOConvert.h"
#import <UserNotifications/UserNotifications.h>
#import <UIKit/UIKit.h>

// ORAConfigSetting is forward-declared by the framework, which omits its metadata header.
@protocol PIOFlutterConfigMetadata <NSObject>
- (NSString *)keyName;
- (NSString *)keyDescription;
- (NSString *)getDefaultValue;
@end

@interface PIOFlutterPendingOperation : NSObject
@property (strong, nonatomic) NSMapTable<PushIOManagerFlutterPlugin *, NSMutableArray<FlutterResult> *> *resultsByOwner;
@property (copy, nonatomic) NSArray *matchingArguments;
@property (nonatomic) BOOL waitingForAPNs;
@property (nonatomic) BOOL receivedAPNsToken;
@end

@implementation PIOFlutterPendingOperation
@end

@interface PushIOManagerFlutterPlugin ()<PIODeepLinkDelegate>
@property (strong, nonatomic) FlutterMethodChannel *channel;
@property (strong, nonatomic) NSHashTable<PushIOManagerFlutterPlugin *> *engineInstances;
@property (strong, nonatomic) NSMutableDictionary<NSString *, PIOFlutterPendingOperation *> *pendingOperations;
@property (strong, nonatomic) NSMutableArray<PIOFlutterPendingOperation *> *queuedRegistrations;
@property (strong, nonatomic) dispatch_queue_t registrationQueue;
@end


@implementation PushIOManagerFlutterPlugin
+ (instancetype)sharedInstance {
    static PushIOManagerFlutterPlugin *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [PushIOManagerFlutterPlugin new];
        // SDK delegates are process-wide; each Flutter engine owns its channel.
        sharedInstance.engineInstances = [NSHashTable weakObjectsHashTable];
        sharedInstance.pendingOperations = [NSMutableDictionary new];
        sharedInstance.queuedRegistrations = [NSMutableArray new];
        sharedInstance.registrationQueue = dispatch_queue_create("com.pushio.flutter.registration", DISPATCH_QUEUE_SERIAL);

#if !__has_include(<CXMobileSDK/CXMobileSDK.h>)
        ORACoreConfig *config = [[ORACoreConfig alloc] init];
        [config setConfigValue:@"rsys" forKey:kORAModules];
#endif

        [sharedInstance setUpDeeplinkHandler];
        [[NSNotificationCenter defaultCenter] addObserver:sharedInstance selector:@selector(onDeepLinkReceived:) name:PIORsysWebURLResolvedNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:sharedInstance selector:@selector(onMessageCenterUpdate:) name:PIOMessageCenterUpdateNotification object:nil];
    });
    return sharedInstance;
}

-(void) setUpDeeplinkHandler {
    
   BOOL isDeepLinkHandlerSet=  [[NSUserDefaults standardUserDefaults] boolForKey:@"PIODeeplinkHandler"];
    if(isDeepLinkHandlerSet) {
        [[PushIOManager sharedInstance] setDeeplinkDelegate:self];
    }
}
    
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    FlutterMethodChannel* flutterChannel = [FlutterMethodChannel
                                     methodChannelWithName:@"pushiomanager_flutter"
                                     binaryMessenger:[registrar messenger]];
    
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    PushIOManagerFlutterPlugin *instance = [PushIOManagerFlutterPlugin new];
    instance.channel = flutterChannel;
    [shared.engineInstances addObject:instance];
    [registrar addMethodCallDelegate:instance channel:flutterChannel];
    [registrar publish:instance];

    static dispatch_once_t applicationDelegateOnce;
    dispatch_once(&applicationDelegateOnce, ^{
        [registrar addApplicationDelegate:shared];
    });
    [registrar addSceneDelegate:instance];
    
    if ([UNUserNotificationCenter currentNotificationCenter].delegate == nil) {
        [UNUserNotificationCenter currentNotificationCenter].delegate = shared;
    }
    [shared setup];
}

- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    [shared.engineInstances removeObject:self];
    NSMutableArray *cancelledResults = [NSMutableArray new];
    @synchronized (shared) {
        NSArray *operations = [shared.pendingOperations.allValues arrayByAddingObjectsFromArray:shared.queuedRegistrations];
        for (PIOFlutterPendingOperation *operation in operations) {
            NSArray<FlutterResult> *results = [operation.resultsByOwner objectForKey:self];
            if (results) {
                [cancelledResults addObjectsFromArray:results];
                [operation.resultsByOwner removeObjectForKey:self];
                if (operation.resultsByOwner.count == 0) {
                    [shared.queuedRegistrations removeObjectIdenticalTo:operation];
                }
                // The SDK slot stays reserved until its uncorrelated callback returns.
            }
        }
    }
    for (FlutterResult result in cancelledResults) {
        result([FlutterError errorWithCode:@"engine_detached" message:@"Flutter engine detached during the operation." details:nil]);
    }
    [self.channel setMethodCallHandler:nil];
    self.channel = nil;
}

- (PIOFlutterPendingOperation *)beginOperation:(NSString *)name owner:(PushIOManagerFlutterPlugin *)owner result:(FlutterResult)result matchingArguments:(NSArray *)matchingArguments {
    @synchronized (self) {
        BOOL isRegistration = [name isEqualToString:@"registration"];
        PIOFlutterPendingOperation *tail = isRegistration ? self.queuedRegistrations.lastObject : nil;
        PIOFlutterPendingOperation *operation = tail ?: self.pendingOperations[name];
        BOOL startsOperation = operation == nil;
        BOOL matchesOperation = [matchingArguments isEqual:operation.matchingArguments];
        BOOL queuesOperation = isRegistration && !startsOperation && !matchesOperation;
        if (startsOperation || queuesOperation) {
            operation = [PIOFlutterPendingOperation new];
            operation.resultsByOwner = [NSMapTable weakToStrongObjectsMapTable];
            operation.matchingArguments = matchingArguments;
            if (isRegistration) {
                int64_t seconds = [PushIOManager sharedInstance].delayRegistration ? 10 : 5;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC),
                               self.registrationQueue, ^{
                    FlutterError *error = [FlutterError errorWithCode:@"registration_failed"
                        message:@"Timed out waiting for iOS registration."
                        details:@{@"reason": @"callback_timeout"}];
                    [self finishOperation:operation name:name response:error];
                });
            }
            if (queuesOperation) {
                [self.queuedRegistrations addObject:operation];
            } else {
                self.pendingOperations[name] = operation;
            }
        }
        if (startsOperation || queuesOperation || matchesOperation) {
            NSMutableArray<FlutterResult> *results = [operation.resultsByOwner objectForKey:owner];
            if (results == nil) {
                results = [NSMutableArray new];
                [operation.resultsByOwner setObject:results forKey:owner];
            }
            [results addObject:[result copy]];
            return startsOperation ? operation : nil;
        }
    }
    result([FlutterError errorWithCode:[name stringByAppendingString:@"_in_progress"] message:@"A native SDK operation is already pending." details:nil]);
    return nil;
}

- (void)finishOperation:(PIOFlutterPendingOperation *)operation name:(NSString *)name response:(id)response {
    NSArray<NSArray<FlutterResult> *> *resultsByOwner;
    PIOFlutterPendingOperation *nextRegistration = nil;
    @synchronized (self) {
        BOOL active = self.pendingOperations[name] == operation;
        if (active) {
            [self.pendingOperations removeObjectForKey:name];
        } else {
            if (![name isEqualToString:@"registration"] ||
                [self.queuedRegistrations indexOfObjectIdenticalTo:operation] == NSNotFound) return;
            [self.queuedRegistrations removeObjectIdenticalTo:operation];
        }
        resultsByOwner = operation.resultsByOwner.objectEnumerator.allObjects;
        [operation.resultsByOwner removeAllObjects];
        operation.matchingArguments = nil;
        if (active && [name isEqualToString:@"registration"] && self.queuedRegistrations.count > 0) {
            nextRegistration = self.queuedRegistrations.firstObject;
            [self.queuedRegistrations removeObjectAtIndex:0];
            self.pendingOperations[name] = nextRegistration;
        }
    }
    for (NSArray<FlutterResult> *results in resultsByOwner) {
        for (FlutterResult result in results) result(response);
    }
    if (nextRegistration) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self startRegistration:nextRegistration];
        });
    }
}

- (void)broadcastMethod:(NSString *)method arguments:(id)arguments {
    for (PushIOManagerFlutterPlugin *instance in self.engineInstances.allObjects) {
        [instance.channel invokeMethod:method arguments:arguments];
    }
}

- (void)setup {

    [PushIOManager sharedInstance].notificationPresentationOptions = UNNotificationPresentationOptionAlert | UNNotificationPresentationOptionBadge | UNNotificationPresentationOptionSound;


}
- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    if ([@"getPlatformVersion" isEqualToString:call.method]) {
        result([@"iOS " stringByAppendingString:[[UIDevice currentDevice] systemVersion]]);
    } else if ([@"setDelayRegistration" isEqualToString:call.method]) {
        [self setDelayRegistration:call withResult:result];
    }else if ([@"isDelayRegistration" isEqualToString:call.method]) {
       [self isDelayRegistration:call withResult:result];
   } else if ([@"configure" isEqualToString:call.method]) {
        [self configure:call withResult:result];
    } else if ([@"registerForAllRemoteNotificationTypes" isEqualToString:call.method]) {
        [self registerForAllRemoteNotificationTypes:call withResult:result];
    } else if ([@"registerApp" isEqualToString:call.method]) {
        [self registerApp:call withResult:result];
    } else if ([@"registerUserId" isEqualToString:call.method]) {
        [self registerUserId:call withResult:result];
    } else if ([@"setLogLevel" isEqualToString:call.method]) {
        [self setLogLevel:call withResult:result];
    } else if ([@"registerForAllRemoteNotificationTypesWithCategories" isEqualToString:call.method]) {
        [self registerForAllRemoteNotificationTypesWithCategories:call withResult:result];
        } else if ([@"registerForNotificationAuthorizations" isEqualToString:call.method]) {
            [self registerForNotificationAuthorizations:call withResult:result];
        } else if ([@"unregisterApp" isEqualToString:call.method]) {
        [self unregisterApp:call withResult:result];
    } else if ([@"trackEngagement" isEqualToString:call.method]) {
        [self trackEngagement:call withResult:result];
    } else if ([@"resetEngagementContext" isEqualToString:call.method]) {
        [self resetEngagementContext:call withResult:result];
    } else if ([@"setMessageCenterEnabled" isEqualToString:call.method]) {
        [self setMessageCenterEnabled:call withResult:result];
    } else if ([@"isMessageCenterEnabled" isEqualToString:call.method]) {
        [self isMessageCenterEnabled:call withResult:result];
    } else if ([@"trackMessageCenterMessageStatus" isEqualToString:call.method] ||
               [@"setMCMessageReadStatusEnabled" isEqualToString:call.method] ||
               [@"isMCMessageReadStatusEnabled" isEqualToString:call.method] ||
               [@"getMessageCenterUnreadCount" isEqualToString:call.method]) {
        [self handleMessageReadStatus:call withResult:result];
    } else if ([@"setInAppMessageVideoAutoPlay" isEqualToString:call.method] ||
               [@"setInAppMessageVideoAutoDismiss" isEqualToString:call.method] ||
               [@"getInAppMessageVideoAutoPlayStatus" isEqualToString:call.method] ||
               [@"getInAppMessageVideoAutoDismissStatus" isEqualToString:call.method]) {
        [self handleInAppVideoSetting:call withResult:result];
    } else if ([@"fetchMessagesForMessageCenter" isEqualToString:call.method]) {
        [self fetchMessagesForMessageCenter:call withResult:result];
    } else if ([@"fetchRichContentForMessage" isEqualToString:call.method]) {
        [self fetchRichContentForMessage:call withResult:result];
    } else if ([@"setInAppFetchEnabled" isEqualToString:call.method]) {
        [self setInAppFetchEnabled:call withResult:result];
    } else if ([@"getAPIKey" isEqualToString:call.method]) {
        [self getAPIKey:call withResult:result];
    } else if ([@"getAccountToken" isEqualToString:call.method]) {
        [self getAccountToken:call withResult:result];
    } else if ([@"getDeviceID" isEqualToString:call.method]) {
        [self getDeviceID:call withResult:result];
    } else if ([@"getEngagementMaxAge" isEqualToString:call.method]) {
        [self getEngagementMaxAge:call withResult:result];
    } else if ([@"getEngagementTimeStamp" isEqualToString:call.method]) {
        [self getEngagementTimeStamp:call withResult:result];
    } else if ([@"getPreferences" isEqualToString:call.method]) {
        [self getPreferences:call withResult:result];
    } else if ([@"getPreference" isEqualToString:call.method]) {
        [self getPreference:call withResult:result];
    } else if ([@"trackEvent" isEqualToString:call.method]) {
        [self trackEvent:call withResult:result];
    } else if ([@"trackConversionEvent" isEqualToString:call.method]) {
        [self trackConversionEvent:call withResult:result];
    } else if ([@"declarePreference" isEqualToString:call.method]) {
        [self declarePreference:call withResult:result];
    } else if ([@"setBooleanPreference" isEqualToString:call.method]) {
        [self setBooleanPreference:call withResult:result];
    } else if ([@"setStringPreference" isEqualToString:call.method]) {
        [self setStringPreference:call withResult:result];
    } else if ([@"setNumberPreference" isEqualToString:call.method]) {
        [self setNumberPreference:call withResult:result];
    } else if ([@"removePreference" isEqualToString:call.method]) {
        [self removePreference:call withResult:result];
    } else if ([@"clearAllPreferences" isEqualToString:call.method]) {
        [self clearAllPreferences:call withResult:result];
    } else if ([@"setBadgeCount" isEqualToString:call.method]) {
        [self setBadgeCount:call withResult:result];
    } else if ([@"resetBadgeCount" isEqualToString:call.method]) {
        [self resetBadgeCount:call withResult:result];
    } else if ([@"getBadgeCount" isEqualToString:call.method]) {
        [self getBadgeCount:call withResult:result];
    } else if ([@"clearInAppMessages" isEqualToString:call.method]) {
        [self clearInAppMessages:call withResult:result];
    } else if ([@"resetMessageCenter" isEqualToString:call.method]) {
        [self resetMessageCenter:call withResult:result];
    } else if ([@"trackMessageCenterOpenEngagement" isEqualToString:call.method]) {
        [self trackMessageCenterOpenEngagement:call withResult:result];
    } else if ([@"trackMessageCenterDisplayEngagement" isEqualToString:call.method]) {
        [self trackMessageCenterDisplayEngagement:call withResult:result];
    } else if ([@"onMessageCenterViewVisible" isEqualToString:call.method]) {
        [self onMessageCenterViewVisible:call withResult:result];
    } else if ([@"onMessageCenterViewFinish" isEqualToString:call.method]) {
        [self onMessageCenterViewFinish:call withResult:result];
    } else if ([@"isSDKConfigured" isEqualToString:call.method]) {
        [self isSDKConfigured:call withResult:result];
    } else if ([@"setLoggingEnabled" isEqualToString:call.method]) {
        [self setLoggingEnabled:call withResult:result];
    } else if ([@"isLoggingEnabled" isEqualToString:call.method]) {
        [self isLoggingEnabled:call withResult:result];
    } else if ([@"getRegisteredUserId" isEqualToString:call.method]) {
        [self getRegisteredUserId:call withResult:result];
    } else if ([@"unregisterUserId" isEqualToString:call.method]) {
        [self unregisterUserId:call withResult:result];
    } else if ([@"frameworkVersion" isEqualToString:call.method]) {
        [self frameworkVersion:call withResult:result];
    } else if ([@"setExternalDeviceTrackingID" isEqualToString:call.method]) {
        [self setExternalDeviceTrackingID:call withResult:result];
    } else if ([@"getExternalDeviceTrackingID" isEqualToString:call.method]) {
        [self getExternalDeviceTrackingID:call withResult:result];
    } else if ([@"setAdvertisingID" isEqualToString:call.method]) {
        [self setAdvertisingID:call withResult:result];
    } else if ([@"getAdvertisingID" isEqualToString:call.method]) {
        [self getAdvertisingID:call withResult:result];
    } else if ([@"setExecuteRsysWebUrl" isEqualToString:call.method]) {
        [self setExecuteRsysWebUrl:call withResult:result];
    } else if ([@"getExecuteRsysWebUrl" isEqualToString:call.method]) {
        [self getExecuteRsysWebUrl:call withResult:result];
    } else if ([@"setConfigType" isEqualToString:call.method]) {
        [self setConfigType:call withResult:result];
    } else if ([@"configType" isEqualToString:call.method]) {
        [self configType:call withResult:result];
    } else if ([@"resetAllData" isEqualToString:call.method]) {
        [self resetAllData:call withResult:result];
    } else if ([@"isResponsysPush" isEqualToString:call.method]) {
        [self isResponsysPush:call withResult:result];
    } else if ([@"getLibVersion" isEqualToString:call.method]) {
        [self getLibVersion:call withResult:result];
    } else if ([@"setInterceptDeepLink" isEqualToString:call.method]) {
        [self setInterceptDeepLink:call withResult:result];
    }else if ([@"setDelayRichPushDisplay" isEqualToString:call.method]) {
        [self setDelayRichPushDisplay:call withResult:result];
    }else if ([@"showRichPushMessage" isEqualToString:call.method]) {
        [self showRichPushMessage:call withResult:result];
    }else if ([@"isRichPushDelaySet" isEqualToString:call.method]) {
        [self isRichPushDelaySet:call withResult:result];
    }else if ([@"setInAppMessageBannerHeight" isEqualToString:call.method]) {
        [self setInAppMessageBannerHeight:call withResult:result];
    }else if ([@"getInAppMessageBannerHeight" isEqualToString:call.method]) {
        [self getInAppMessageBannerHeight:call withResult:result];
    }else if ([@"setStatusBarHiddenForIAMBannerInterstitial" isEqualToString:call.method]) {
        [self setStatusBarHiddenForIAMBannerInterstitial:call withResult:result];
    }else if ([@"isStatusBarHiddenForIAMBannerInterstitial" isEqualToString:call.method]) {
        [self isStatusBarHiddenForIAMBannerInterstitial:call withResult:result];
    }else if ([@"setInAppCustomCloseButton" isEqualToString:call.method]) {
        [self setInAppCustomCloseButton:call withResult:result];
    } else if ([@"onGeoRegionEntered" isEqualToString:call.method]) {
        [self didEnterGeoRegion:call withResult:result];
    } else if ([@"onGeoRegionExited" isEqualToString:call.method]) {
        [self didExitGeoRegion:call withResult:result];
    } else if ([@"onBeaconRegionEntered" isEqualToString:call.method]) {
        [self didEnterBeaconRegion:call withResult:result];
    } else if ([@"onBeaconRegionExited" isEqualToString:call.method]) {
        [self didExitBeaconRegion:call withResult:result];
    } else if ([@"setDeviceToken" isEqualToString:call.method]) {
        [self setDeviceToken:call withResult:result];
    } else if ([@"getDataContainerModuleID" isEqualToString:call.method]) {
        [self getDataContainerModuleID:call withResult:result];
    } else if ([@"getDataContainerConfig" isEqualToString:call.method]) {
        [self getDataContainerConfig:call withResult:result];
    } else if ([@"getDataContainerValue" isEqualToString:call.method]) {
        [self getDataContainerValue:call withResult:result];
    } else if ([@"putDataContainerValue" isEqualToString:call.method]) {
        [self putDataContainerValue:call withResult:result];
    } else if ([@"loadDataContainerFromConfigFile" isEqualToString:call.method]) {
        [self loadDataContainerFromConfigFile:call withResult:result];
    } else if ([@"coreCollectorTriggerEvent" isEqualToString:call.method]) {
        [self coreCollectorTriggerEvent:call withResult:result];
    } else if ([@"coreCollectorTriggerEventImmediately" isEqualToString:call.method]) {
        [self coreCollectorTriggerEventImmediately:call withResult:result];
    } else if ([@"coreCollectorScheduleSend" isEqualToString:call.method]) {
        [self coreCollectorScheduleSend:call withResult:result];
    } else if ([@"coreCollectorScheduleSendAll" isEqualToString:call.method]) {
        [self coreCollectorScheduleSendAll:call withResult:result];
    } else if ([@"coreCollectorPauseEventTransmission" isEqualToString:call.method]) {
        [self coreCollectorPauseEventTransmission:call withResult:result];
    } else if ([@"coreCollectorResumeEventTransmission" isEqualToString:call.method]) {
        [self coreCollectorResumeEventTransmission:call withResult:result];
    } else if ([@"coreCollectorIsRunning" isEqualToString:call.method]) {
        [self coreCollectorIsRunning:call withResult:result];
    } else if ([@"coreCollectorGetSettingValue" isEqualToString:call.method]) {
        [self coreCollectorGetSettingValue:call withResult:result];
    } else if ([@"coreCollectorGetEventsCount" isEqualToString:call.method]) {
        [self coreCollectorGetEventsCount:call withResult:result];
    } else if ([@"coreCollectorSetSDKEnabled" isEqualToString:call.method]) {
        [self coreCollectorSetSDKEnabled:call withResult:result];
    } else if ([@"coreCollectorIsSDKEnabled" isEqualToString:call.method]) {
        [self coreCollectorIsSDKEnabled:call withResult:result];
    } else if ([@"coreCollectorIsAppInForeground" isEqualToString:call.method]) {
        [self coreCollectorIsAppInForeground:call withResult:result];
    } else if ([@"coreCollectorIsTaskQueueSuspended" isEqualToString:call.method]) {
        [self coreCollectorIsTaskQueueSuspended:call withResult:result];
    } else if ([@"analyticsTriggerApplicationStartEvent" isEqualToString:call.method]) {
        [self analyticsTriggerApplicationStartEvent:call withResult:result];
    } else if ([@"analyticsTriggerApplicationEnterBackgroundEvent" isEqualToString:call.method]) {
        [self analyticsTriggerApplicationEnterBackgroundEvent:call withResult:result];
    } else if ([@"analyticsTriggerApplicationEnterForegroundEvent" isEqualToString:call.method]) {
        [self analyticsTriggerApplicationEnterForegroundEvent:call withResult:result];
    } else if ([@"analyticsTriggerApplicationTerminateEvent" isEqualToString:call.method]) {
        [self analyticsTriggerApplicationTerminateEvent:call withResult:result];
    } else if ([@"analyticsTriggerApplicationErrorEvent" isEqualToString:call.method]) {
        [self analyticsTriggerApplicationErrorEvent:call withResult:result];
    } else if ([@"analyticsTriggerAdClick" isEqualToString:call.method]) {
        [self analyticsTriggerAdClick:call withResult:result];
    } else if ([@"analyticsTriggerConversion" isEqualToString:call.method]) {
        [self analyticsTriggerConversion:call withResult:result];
    } else if ([@"analyticsTriggerScreenView" isEqualToString:call.method]) {
        [self analyticsTriggerScreenView:call withResult:result];
    } else if ([@"analyticsTriggerContentView" isEqualToString:call.method]) {
        [self analyticsTriggerContentView:call withResult:result];
    } else if ([@"analyticsTriggerButtonClick" isEqualToString:call.method]) {
        [self analyticsTriggerButtonClick:call withResult:result];
    } else if ([@"analyticsTriggerMediaEvent" isEqualToString:call.method]) {
        [self analyticsTriggerMediaEvent:call withResult:result];
    } else if ([@"analyticsTriggerMediaEventWithMeta" isEqualToString:call.method]) {
        [self analyticsTriggerMediaEventWithMeta:call withResult:result];
    } else if ([@"analyticsTriggerNotificationEvent" isEqualToString:call.method]) {
        [self analyticsTriggerNotificationEvent:call withResult:result];
    } else if ([@"analyticsTriggerAdImpression" isEqualToString:call.method]) {
        [self analyticsTriggerAdImpression:call withResult:result];
    } else if ([@"analyticsTriggerSearch" isEqualToString:call.method]) {
        [self analyticsTriggerSearch:call withResult:result];
    } else if ([@"analyticsTriggerEvent" isEqualToString:call.method]) {
        [self analyticsTriggerEvent:call withResult:result];
    } else if ([@"analyticsTriggerEventImmediately" isEqualToString:call.method]) {
        [self analyticsTriggerEventImmediately:call withResult:result];
    } else if ([@"analyticsTriggerProductEvent" isEqualToString:call.method]) {
        [self analyticsTriggerProductEvent:call withResult:result];
    } else if ([@"analyticsTriggerProductEventWithMeta" isEqualToString:call.method]) {
        [self analyticsTriggerProductEventWithMeta:call withResult:result];
    } else if ([@"analyticsTriggerCartEvent" isEqualToString:call.method]) {
        [self analyticsTriggerCartEvent:call withResult:result];
    } else if ([@"analyticsTriggerDragAndDropEvent" isEqualToString:call.method]) {
        [self analyticsTriggerDragAndDropEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoLoadEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoLoadEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoLoadMetaEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoLoadMetaEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoPlayEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoPlayEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoResumeEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoResumeEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoPauseEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoPauseEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoSeekEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoSeekEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoCompletionEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoCompletionEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoVolumeChangeEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoVolumeChangeEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoQuartileEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoQuartileEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoBeaconEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoBeaconEvent:call withResult:result];
    } else if ([@"analyticsTriggerVideoErrorEvent" isEqualToString:call.method]) {
        [self analyticsTriggerVideoErrorEvent:call withResult:result];
    } else if ([@"analyticsSetUserParameter" isEqualToString:call.method]) {
        [self analyticsSetUserParameter:call withResult:result];
    } else if ([@"analyticsSetUserParameters" isEqualToString:call.method]) {
        [self analyticsSetUserParameters:call withResult:result];
    } else if ([@"analyticsGetSettingValue" isEqualToString:call.method]) {
        [self analyticsGetSettingValue:call withResult:result];
    } else if ([@"analyticsAppendSessionParamsToUrl" isEqualToString:call.method]) {
        [self analyticsAppendSessionParamsToUrl:call withResult:result];
    } else if ([@"analyticsAppendSessionParamsToUrlAsync" isEqualToString:call.method]) {
        [self analyticsAppendSessionParamsToUrlAsync:call withResult:result];
    } else if ([@"analyticsOpenUrl" isEqualToString:call.method]) {
        [self analyticsOpenUrl:call withResult:result];
    } else if ([@"oraLoggerSetLogLevel" isEqualToString:call.method]) {
        [self oraLoggerSetLogLevel:call withResult:result];
    }  else if ([@"excludeUserIdFromUBI" isEqualToString:call.method]) {
        [self excludeUserIdFromUBI:call withResult:result];
    } else if ([@"setReferences" isEqualToString:call.method]) {
        [self setReferences:call withResult:result];
    } else if ([@"setReference" isEqualToString:call.method]) {
        [self setReference:call withResult:result];
    } else if ([@"removeReference" isEqualToString:call.method]) {
        [self removeReference:call withResult:result];
    } else if ([@"removeAllReferences" isEqualToString:call.method]) {
        [self removeAllReferences:call withResult:result];
    } else if ([@"setCurrentActiveReference" isEqualToString:call.method]) {
        [self setCurrentActiveReference:call withResult:result];
    } else if ([@"getCurrentActiveReference" isEqualToString:call.method]) {
        [self getCurrentActiveReference:call withResult:result];
    } else if ([@"enableFileLogging" isEqualToString:call.method]) {
        [self enableFileLogging:call withResult:result];
    } else if ([@"shareSDKLogFile" isEqualToString:call.method]) {
        [self shareSDKLogFile:call withResult:result];
    } else if ([@"getDataContainerSettings" isEqualToString:call.method] ||
               [@"validateDataContainerSetting" isEqualToString:call.method] ||
               [@"coreCollectorSetSetting" isEqualToString:call.method] ||
               [@"coreCollectorAddEventListener" isEqualToString:call.method] ||
               [@"coreCollectorRemoveEventListener" isEqualToString:call.method] ||
               [@"analyticsTriggerActivityStartEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerFragmentStartEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerActivityResumeEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerFragmentResumeEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerActivityPauseEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerFragmentPauseEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerActivityStopEvent" isEqualToString:call.method] ||
               [@"analyticsTriggerFragmentStopEvent" isEqualToString:call.method] ||
               [@"analyticsSetSetting" isEqualToString:call.method] ||
               [@"analyticsSetSessionInfo" isEqualToString:call.method] ||
               [@"analyticsEnableORAInWebView" isEqualToString:call.method] ||
               [@"getExcludeUserIdFromUBI" isEqualToString:call.method]) {
        result([FlutterError errorWithCode:@"unsupported_operation"
            message:@"This API has no equivalent public implementation in the bundled iOS SDK." details:call.method]);
    }
     else {
        result(FlutterMethodNotImplemented);
    }
}

- (void)getDataContainerModuleID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    ORABaseDataContainer *container = [args[@"container"] isEqualToString:@"core"]
        ? [ORACoreDataContainer new] : [ORAInfinityDataContainer new];
    result([container getModuleId]);
}

- (void)getDataContainerConfig:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments isKindOfClass:[NSDictionary class]] ? call.arguments : nil;
    id module = args[@"container"];
    id key = args[@"key"];
    if (![module isKindOfClass:[NSString class]] ||
        (![(NSString *)module isEqualToString:@"core"] && ![(NSString *)module isEqualToString:@"infinity"]) ||
        ![key isKindOfClass:[NSString class]]) {
        result([FlutterError errorWithCode:@"invalid_argument"
            message:@"container must be core or infinity and key must be a string." details:nil]);
        return;
    }

    @try {
        ORABaseDataContainer *container = [module isEqualToString:@"core"]
            ? [ORACoreDataContainer new] : [ORAInfinityDataContainer new];
        id<PIOFlutterConfigMetadata> setting = (id)[container getConfig:key];
        if (setting == nil) {
            result(nil);
            return;
        }
        if (![setting respondsToSelector:@selector(keyName)] ||
            ![setting respondsToSelector:@selector(keyDescription)] ||
            ![setting respondsToSelector:@selector(getDefaultValue)]) {
            result([FlutterError errorWithCode:@"data_container_error"
                message:@"The SDK configuration object does not expose the required metadata." details:nil]);
            return;
        }
        NSString *keyName = [setting keyName];
        NSString *keyDescription = [setting keyDescription];
        NSString *defaultValue = [setting getDefaultValue];
        if (![keyName isKindOfClass:[NSString class]] ||
            ![keyDescription isKindOfClass:[NSString class]] ||
            (defaultValue != nil && ![defaultValue isKindOfClass:[NSString class]])) {
            result([FlutterError errorWithCode:@"data_container_error"
                message:@"The SDK returned invalid configuration metadata." details:nil]);
            return;
        }
        result(@{@"keyName": keyName, @"keyDescription": keyDescription,
            @"configType": [NSNull null], @"defaultValue": defaultValue ?: (id)[NSNull null]});
    } @catch (NSException *exception) {
        result([FlutterError errorWithCode:@"data_container_error"
            message:exception.reason details:exception.name]);
    }
}

- (void)getDataContainerValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    ORABaseDataContainer *container = [args[@"container"] isEqualToString:@"core"]
        ? [ORACoreDataContainer new] : [ORAInfinityDataContainer new];
    ORAConfigSetting *setting = [container getConfig:args[@"key"]];
    result(setting == nil ? nil : [container getValueForKey:setting]);
}

- (void)putDataContainerValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    ORABaseDataContainer *container = [args[@"container"] isEqualToString:@"core"]
        ? [ORACoreDataContainer new] : [ORAInfinityDataContainer new];
    ORAConfigSetting *setting = [container getConfig:args[@"key"]];
    BOOL saved = setting != nil && [container putValue:args[@"value"] forKey:setting];
    result(saved ? @YES : @NO);
}

- (void)loadDataContainerFromConfigFile:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    ORABaseDataContainer *container = [args[@"container"] isEqualToString:@"core"]
        ? [ORACoreDataContainer new] : [ORAInfinityDataContainer new];
    [container loadFromConfigFile];
    result(nil);
}

- (void)coreCollectorTriggerEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    [[ORACoreDataCollector sharedCollector] triggerEvent:args[@"event"]];
    result(nil);
}

- (void)coreCollectorTriggerEventImmediately:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    [[ORACoreDataCollector sharedCollector] triggerEventImmediately:args[@"event"]];
    result(nil);
}

- (void)coreCollectorScheduleSend:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[ORACoreDataCollector sharedCollector] scheduleSend];
    result(nil);
}

- (void)coreCollectorScheduleSendAll:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[ORACoreDataCollector sharedCollector] scheduleSendAll];
    result(nil);
}

- (void)coreCollectorPauseEventTransmission:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[ORACoreDataCollector sharedCollector] pauseEventTransmission];
    result(nil);
}

- (void)coreCollectorResumeEventTransmission:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[ORACoreDataCollector sharedCollector] resumeEventTransmission];
    result(nil);
}

- (void)coreCollectorIsRunning:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[ORACoreDataCollector sharedCollector] isRunning]));
}

- (void)coreCollectorGetSettingValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    id value = [[ORACoreDataCollector sharedCollector] valueForConfigKey:args[@"key"]];
    result(value == nil || value == [NSNull null] ? nil : [value description]);
}

- (void)coreCollectorGetEventsCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[ORACoreDataCollector sharedCollector] eventsCount]));
}

- (void)coreCollectorSetSDKEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    [[ORACoreDataCollector sharedCollector] setSDKEnabled:[args[@"enabled"] boolValue]];
    result(nil);
}

- (void)coreCollectorIsSDKEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[ORACoreDataCollector sharedCollector] isSDKEnabled]));
}

- (void)coreCollectorIsAppInForeground:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[ORACoreDataCollector sharedCollector] isAppInForeground]));
}

- (void)coreCollectorIsTaskQueueSuspended:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[ORACoreDataCollector sharedCollector] isTaskQueueSuspended]));
}

- (void)analyticsTriggerApplicationStartEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForApplication:args[@"applicationName"]
        startWithCustomParams:args[@"customData"]]);
}

- (void)analyticsTriggerApplicationEnterBackgroundEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForApplication:args[@"applicationName"]
        didEnterBackgroundWithCustomParams:args[@"customData"]]);
}

- (void)analyticsTriggerApplicationEnterForegroundEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForApplication:args[@"applicationName"]
        willEnterForegroundWithCustomParams:args[@"customData"]]);
}

- (void)analyticsTriggerApplicationTerminateEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForApplication:args[@"applicationName"]
        terminateWithCustomParams:args[@"customData"]]);
}

- (void)analyticsTriggerApplicationErrorEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForApplication:args[@"applicationName"]
        withErrorMessage:args[@"errorMessage"] customParams:args[@"customData"]]);
}

- (void)analyticsTriggerAdClick:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerAdClick:args[@"adName"] customParam:args[@"customParams"]]);
}

- (void)analyticsTriggerConversion:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerConversion:args[@"conversionName"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerScreenView:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerScreenViewWithName:args[@"screenName"] screenId:args[@"screenId"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerContentView:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerContentViewWithName:args[@"contentName"] contentId:args[@"contentId"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerButtonClick:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerButtonClickWithName:args[@"buttonName"] buttonId:args[@"buttonId"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerMediaEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerMediaEvent:args[@"mediaName"] mediaType:args[@"mediaType"] mediaEventType:args[@"mediaEventType"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerMediaEventWithMeta:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSDictionary *media = [args[@"media"] oraValues];
    result([[ORADataCollector sharedCollector] triggerMediaEvent:media[@"mediaName"] mediaType:media[@"mediaType"]
        mediaEventType:media[@"mediaEventType"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerNotificationEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForNotification:args[@"notificationMessage"] withCustomParams:args[@"customData"]]);
}

- (void)analyticsTriggerAdImpression:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerAdImpression:args[@"adNames"] customParam:args[@"customParams"]]);
}

- (void)analyticsTriggerSearch:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerSearch:args[@"searchPhrase"] searchResult:[args[@"searchResult"] intValue] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventWithName:args[@"eventName"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerEventImmediately:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    [[ORADataCollector sharedCollector] triggerEventImmediately:args[@"event"]];
    result(nil);
}

- (void)analyticsTriggerProductEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerProductEvent:[args[@"product"] oraProduct] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerProductEventWithMeta:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForProduct:[args[@"productMeta"] oraProductMeta] contentGroup:args[@"contentGroup"] eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerCartEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSMutableArray<ORAProduct *> *products = [NSMutableArray new];
    for (NSDictionary *product in args[@"products"]) {
        [products addObject:[product oraProduct]];
    }
    result([[ORADataCollector sharedCollector] triggerCartEvent:products invoiceNumber:args[@"invoiceNumber"] customParams:args[@"customParams"]]);
}

- (void)analyticsTriggerDragAndDropEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForDragAndDrop:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoLoadEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoLoad:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoLoadMetaEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoLoadMeta:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoPlayEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoPlay:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoResumeEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoResume:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoPauseEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoPause:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoSeekEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoSeek:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoCompletionEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoCompletion:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoVolumeChangeEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoVolumeChange:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoQuartileEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoQuartile:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoBeaconEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoBeacon:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsTriggerVideoErrorEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result([[ORADataCollector sharedCollector] triggerEventForVideoError:[args[@"videoMeta"] oraVideoMeta]
        eventMeta:[args[@"eventMeta"] oraEventMeta]]);
}

- (void)analyticsSetUserParameter:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result(@([[ORADataCollector sharedCollector] setUserParameter:args[@"value"] forKey:args[@"key"]]));
}

- (void)analyticsSetUserParameters:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    result(@([[ORADataCollector sharedCollector] setUserParameters:args[@"parameters"]]));
}

- (void)analyticsGetSettingValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    id value = [[ORADataCollector sharedCollector] valueForConfigKey:args[@"key"]];
    result(value == nil || value == [NSNull null] ? nil : [value description]);
}

- (void)analyticsAppendSessionParamsToUrl:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSURL *url = [args[@"url"] length] > 0 ? [NSURL URLWithString:args[@"url"]] : nil;
    if (url == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"A valid URL is required." details:nil]);
        return;
    }
    result([[[ORADataCollector sharedCollector] appendSessionParamsToUrl:url] absoluteString]);
}

- (void)analyticsAppendSessionParamsToUrlAsync:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSURL *url = [args[@"url"] length] > 0 ? [NSURL URLWithString:args[@"url"]] : nil;
    if (url == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"A valid URL is required." details:nil]);
        return;
    }
    result([[[ORADataCollector sharedCollector] appendSessionParamsToUrl:url] absoluteString]);
}

- (void)analyticsOpenUrl:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSURL *url = [NSURL URLWithString:args[@"url"]];
    if (url == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"A valid URL is required." details:nil]);
        return;
    }
    [[ORADataCollector sharedCollector] openURL:url];
    result(nil);
}

- (void)oraLoggerSetLogLevel:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSDictionary *levels = @{@"NONE": @(NSIntegerMax), @"ERROR": @(5), @"WARN": @(4),
        @"INFO": @(3), @"DEBUG": @(2), @"VERBOSE": @(1)};

    [ORALogger setLogLevel:[levels[args[@"level"]] integerValue]];
    result(nil);
}



- (void)excludeUserIdFromUBI:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] excludeUserIDForUBI:[call.arguments boolValue]];
    result(nil);
}

- (void)setReferences:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSError *error = nil;
    [[PushIOManager sharedInstance] setReferences:args[@"references"] userId:args[@"userId"] error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

- (void)setReference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *args = [call.arguments oraValues];
    NSError *error = nil;
    [[PushIOManager sharedInstance] setReference:args[@"reference"] userId:args[@"userId"] error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

- (void)removeReference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSError *error = nil;
    [[PushIOManager sharedInstance] removeReference:call.arguments error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

- (void)removeAllReferences:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSError *error = nil;
    [[PushIOManager sharedInstance] removeAllReferences:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

- (void)setCurrentActiveReference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSError *error = nil;
    [[PushIOManager sharedInstance] setCurrentActiveReference:call.arguments error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

- (void)getCurrentActiveReference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result([[PushIOManager sharedInstance] getCurrentActiveReference]);
}

- (void)enableFileLogging:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] enableFileLogging:[call.arguments boolValue]];
    result(nil);
}

- (void)shareSDKLogFile:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] shareSDKLogFile];
    result(nil);
}

-(void)setDelayRegistration:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    BOOL delayRegistration = [value boolValue];
    [[PushIOManager sharedInstance] setDelayRegistration:delayRegistration];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)isDelayRegistration:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isDelayRegistration = [[PushIOManager sharedInstance] delayRegistration];
    result(@(isDelayRegistration));
}

- (NSArray *)registrationConfiguration {
    PushIOManager *sdk = [PushIOManager sharedInstance];
    return @[[[sdk getAPIKey] copy] ?: (id)NSNull.null, [[sdk getAccountToken] copy] ?: (id)NSNull.null];
}

- (void)registerApp:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    NSArray *matchingArguments = @[@([call.arguments boolValue]), [shared registrationConfiguration]];
    PIOFlutterPendingOperation *operation = [shared beginOperation:@"registration" owner:self result:result matchingArguments:matchingArguments];
    if (operation) [shared startRegistration:operation];
}

- (void)startRegistration:(PIOFlutterPendingOperation *)operation {
    dispatch_async(self.registrationQueue, ^{
        @synchronized (self) {
            if (operation.resultsByOwner.count == 0) {
                [self finishOperation:operation name:@"registration" response:nil];
                return;
            }
        }
        @try {
            if (![operation.matchingArguments.lastObject isEqual:[self registrationConfiguration]]) {
                [self finishOperation:operation name:@"registration" response:[FlutterError errorWithCode:@"registration_configuration_changed" message:@"The SDK configuration changed before registration started." details:nil]];
                return;
            }
            BOOL useLocation = [operation.matchingArguments.firstObject boolValue];
            PushIOManager *sdk = [PushIOManager sharedInstance];
            NSError *regError = nil;
            void (^completion)(NSError *, NSString *) = ^(NSError *error, NSString *response) {
                [self finishOperation:operation name:@"registration" response:error ? [self flutterError:error] : response];
            };
            BOOL stored = [sdk registerApp:&regError useLocation:useLocation completionHandler:completion];
            @synchronized (self) {
                operation.waitingForAPNs = stored && !operation.receivedAPNsToken && !sdk.registrationStored;
            }
            if (!stored) {
                id error = regError ? [self flutterError:regError] : [FlutterError errorWithCode:@"registration_failed" message:@"App registration could not start." details:nil];
                [self finishOperation:operation name:@"registration" response:error];
            }
        } @catch (NSException *exception) {
            [self finishOperation:operation name:@"registration" response:[FlutterError errorWithCode:@"registration_failed" message:exception.reason details:nil]];
        }
    });
}

- (void)requestNotificationAuthorizations:(UNAuthorizationOptions)options categories:(NSArray *)categories result:(FlutterResult)result {
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    NSArray *matchingArguments = categories == nil ? @[@(options)] : nil;
    PIOFlutterPendingOperation *operation = [shared beginOperation:@"authorization" owner:self result:result matchingArguments:matchingArguments];
    if (operation == nil) return;
    @try {
        [[PushIOManager sharedInstance] registerForNotificationAuthorizations:options categories:categories completionHandler:^(NSError *error, NSString *response) {
            [shared finishOperation:operation name:@"authorization" response:error ? [shared flutterError:error] : response];
        }];
    } @catch (NSException *exception) {
        [shared finishOperation:operation name:@"authorization" response:[FlutterError errorWithCode:@"authorization_failed" message:exception.reason details:nil]];
    }
}

- (void)registerForAllRemoteNotificationTypes:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [self requestNotificationAuthorizations:UNAuthorizationOptionAlert | UNAuthorizationOptionBadge | UNAuthorizationOptionSound | UNAuthorizationOptionCarPlay categories:nil result:result];
}

- (void)registerForAllRemoteNotificationTypesWithCategories:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSArray *categories = call.arguments;
    if (categories == (id)[NSNull null]) {
        categories = nil;
    }
    NSArray *nativeCategories = [categories isKindOfClass:[NSArray class]] ? [categories notificationCategoryArray] : nil;
    if (categories != nil && nativeCategories == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Notification categories and buttons require nonempty identifiers, labels, and actions." details:nil]);
        return;
    }
    [self requestNotificationAuthorizations:UNAuthorizationOptionAlert | UNAuthorizationOptionBadge | UNAuthorizationOptionSound | UNAuthorizationOptionCarPlay categories:nativeCategories result:result];
}



- (void)registerUserId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* userId = call.arguments;
    if (userId == (id)[NSNull null]) {
        userId = nil;
    }
    [[PushIOManager sharedInstance] registerUserID:userId];
    NSString *registeredUserId = [[PushIOManager sharedInstance] getUserID];
    if (userId == registeredUserId || [userId isEqualToString:registeredUserId]) {
        [self sendPluginResult:result withResponse:nil andError:nil];
    } else {
        NSError *error = [NSError errorWithDomain:@"PIOUserIDError" code:1001 userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(@"Failed to register UserID", nil)}];
        [self sendPluginResult:result withResponse:nil andError:error];
    }
    
}


- (void)registerForNotificationAuthorizations:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments[@"authOptions"];
    if (value == (id)[NSNull null]) {
        value = nil;
    }

    NSInteger authOptions = [value integerValue];
    NSArray *categories = call.arguments[@"categories"];
    if (categories == (id)[NSNull null]) {
        categories = nil;
    }

    NSArray *nativeCategories = [categories isKindOfClass:[NSArray class]] ? [categories notificationCategoryArray] : nil;
    if (categories != nil && nativeCategories == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Notification categories and buttons require nonempty identifiers, labels, and actions." details:nil]);
        return;
    }
    [self requestNotificationAuthorizations:authOptions categories:nativeCategories result:result];
}

- (void)setLogLevel:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    NSInteger logLevel = [value integerValue];
    [[PushIOManager sharedInstance] setLogLevel:logLevel];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

- (void)configure:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* filename = call.arguments;
    if (filename == (id)[NSNull null]) {
        filename = nil;
    }

    [[PushIOManager sharedInstance] configureWithFileName:filename completionHandler:^(NSError *error, NSString *response) {
        [self sendPluginResult:result withResponse:response andError:error];
    }];
}



                                        
-(void)unregisterApp:(FlutterMethodCall *)call withResult:(FlutterResult)result {

  [[PushIOManager sharedInstance] unregisterApp:nil completionHandler:^(NSError *error, NSString *response) {
    [self sendPluginResult:result withResponse:response andError:error];
  }];
}

-(void)trackEngagement:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments[@"metric"];
    if (value == (id)[NSNull null]) {
        value = nil;
    }
  int metric = [value intValue];
  NSDictionary *properties = call.arguments[@"properties"];
    if (properties == (id)[NSNull null]) {
        properties = nil;
    }
    
    switch (metric) {
        case PUSHIO_ENGAGEMENT_METRIC_LAUNCH:
        case PUSHIO_ENGAGEMENT_METRIC_ACTIVE_SESSION:
        case PUSHIO_ENGAGEMENT_METRIC_INAPP_PURCHASE:
        case PUSHIO_ENGAGEMENT_METRIC_PREMIUM_CONTENT:
        case PUSHIO_ENGAGEMENT_METRIC_SOCIAL:
        case PUSHIO_ENGAGEMENT_METRIC_OTHER:
        case PUSHIO_ENGAGEMENT_METRIC_PURCHASE:
            break;
        default:
            result([FlutterError errorWithCode:@"invalid_metric" message:@"Engagement metric is not supported on iOS" details:nil]);
            return;
    }

  [[PushIOManager sharedInstance] trackEngagementMetric:(int)metric withProperties:properties completionHandler:^(NSError *error, NSString *response) {
    [self sendPluginResult:result withResponse:response andError:error];
  }];
}

-(void)resetEngagementContext:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] resetEngagementContext];
    [self sendPluginResult:result withResponse:nil andError:nil];
}



-(void)setMessageCenterEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    BOOL isMessageCenterEnable = [value boolValue];
    [[PushIOManager sharedInstance] setMessageCenterEnabled:isMessageCenterEnable];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)isMessageCenterEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isMessageCenterEnable = [[PushIOManager sharedInstance] isMessageCenterEnabled];
    result(@(isMessageCenterEnable));
}

- (BOOL)isBooleanArgument:(id)value {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

- (void)handleMessageReadStatus:(FlutterMethodCall *)call withResult:(FlutterResult)result {
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
    PushIOManager *sdk = [PushIOManager sharedInstance];
    if ([call.method isEqualToString:@"isMCMessageReadStatusEnabled"]) {
        result(@([sdk isMCMessageReadStatusEnabled]));
        return;
    }
    if ([call.method isEqualToString:@"getMessageCenterUnreadCount"]) {
        NSString *center = call.arguments;
        if (![center isKindOfClass:NSString.class] || center.length == 0) {
            result([FlutterError errorWithCode:@"invalid_argument" message:@"A nonempty message center name is required." details:nil]);
            return;
        }
        NSInteger count = [sdk getMessageCenterUnreadCount:center];
        if (count < 0) {
            result([FlutterError errorWithCode:@"unread_count_error" message:@"Unable to retrieve the unread count." details:nil]);
        } else {
            result(@(count));
        }
        return;
    }
    if ([call.method isEqualToString:@"setMCMessageReadStatusEnabled"]) {
        if (![self isBooleanArgument:call.arguments]) {
            result([FlutterError errorWithCode:@"invalid_argument" message:@"A Boolean setting is required." details:nil]);
            return;
        }
        [sdk setMCMessageReadStatusEnabled:[call.arguments boolValue]];
        result(nil);
        return;
    }
    NSDictionary *args = [call.arguments isKindOfClass:NSDictionary.class] ? call.arguments : nil;
    NSString *messageID = args[@"messageID"];
    NSNumber *status = args[@"status"];
    if (![messageID isKindOfClass:NSString.class] || messageID.length == 0 || ![self isBooleanArgument:status]) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"A message ID and Boolean read status are required." details:nil]);
        return;
    }
    if (![sdk isMCMessageReadStatusEnabled]) {
        result([FlutterError errorWithCode:@"feature_disabled" message:@"Enable Message Center read status before tracking it." details:nil]);
        return;
    }
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    NSString *name = @"message_status";
    PIOFlutterPendingOperation *operation = [shared beginOperation:name owner:self result:result matchingArguments:nil];
    if (!operation) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [shared finishOperation:operation name:name response:[FlutterError errorWithCode:@"callback_timeout"
            message:@"The SDK did not confirm the message read status." details:nil]];
    });
    [sdk trackMessageCenterMessageStatus:messageID readStatus:status.boolValue CompletionHandler:^(NSError *error, NSString *response) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [shared finishOperation:operation name:name response:error ? [shared flutterError:error] : nil];
        });
    }];
#else
    result([FlutterError errorWithCode:@"unsupported_operation" message:@"Message read status requires CXMobileSDK." details:call.method]);
#endif
}

- (void)handleInAppVideoSetting:(FlutterMethodCall *)call withResult:(FlutterResult)result {
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
    PushIOManager *sdk = [PushIOManager sharedInstance];
    if ([call.method isEqualToString:@"getInAppMessageVideoAutoPlayStatus"]) {
        result(@([sdk getInAppMessageVideoAutoPlayStatus]));
    } else if ([call.method isEqualToString:@"getInAppMessageVideoAutoDismissStatus"]) {
        result(@([sdk getInAppMessageVideoAutoDismissStatus]));
    } else if (![self isBooleanArgument:call.arguments]) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"A Boolean setting is required." details:nil]);
    } else {
        BOOL enabled = [call.arguments boolValue];
        BOOL configured = [call.method isEqualToString:@"setInAppMessageVideoAutoPlay"]
            ? [sdk setInAppMessageVideoAutoPlay:enabled] : [sdk setInAppMessageVideoAutoDismiss:enabled];
        result(configured == enabled ? nil : [FlutterError errorWithCode:@"video_setting_error"
            message:@"The SDK did not apply the in-app video setting." details:call.method]);
    }
#else
    result([FlutterError errorWithCode:@"unsupported_operation" message:@"In-app video controls require CXMobileSDK." details:call.method]);
#endif
}

-(void)fetchMessagesForMessageCenter:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* messageCenter = call.arguments;
    if (messageCenter == (id)[NSNull null]) {
        messageCenter = nil;
    }

    [[PushIOManager sharedInstance] fetchMessagesForMessageCenter:messageCenter CompletionHandler:^(NSError *error, NSArray *messages) {
        if (error) {
            result([self flutterError:error]);
            return;
        }
        result([messages messageDictionary]);
    }];
}


-(void)fetchRichContentForMessage:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *messageID = call.arguments;
    if (![messageID isKindOfClass:NSString.class] || messageID.length == 0) {
        result([FlutterError errorWithCode:@"invalid_message_id" message:@"A nonempty message ID is required." details:nil]);
        return;
    }
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    PIOFlutterPendingOperation *operation = [shared beginOperation:@"rich_content" owner:self result:result matchingArguments:nil];
    if (operation == nil) return;
    @try {
        [[PushIOManager sharedInstance] fetchRichContentForMessage:messageID CompletionHandler:^(NSError *error, NSString *responseID, NSString *richContent) {
            if (responseID != nil && ![responseID isEqualToString:messageID]) return;
            id response;
            if (error) {
                response = [shared flutterError:error];
            } else {
                NSMutableDictionary *content = [NSMutableDictionary dictionaryWithObject:messageID forKey:@"messageID"];
                content[@"richContent"] = richContent;
                response = content;
            }
            [shared finishOperation:operation name:@"rich_content" response:response];
        }];
    } @catch (NSException *exception) {
        [shared finishOperation:operation name:@"rich_content" response:[FlutterError errorWithCode:@"rich_content_failed" message:exception.reason details:nil]];
    }
}

-(void)setInAppFetchEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    BOOL enableInAppMessageFetch = [value boolValue];
    [[PushIOManager sharedInstance] setInAppMessageFetchEnabled:enableInAppMessageFetch];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)getAPIKey:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *apiKey = [[PushIOManager sharedInstance] getAPIKey];
    [self sendPluginResult:result withResponse:apiKey andError:nil];
}

-(void)getAccountToken:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *accountToken = [[PushIOManager sharedInstance] getAccountToken];
    [self sendPluginResult:result withResponse:accountToken andError:nil];
}


                              
-(void)getDeviceID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *deviceID = [[PushIOManager sharedInstance] getDeviceID];
    [self sendPluginResult:result withResponse:deviceID andError:nil];
}


-(void)getEngagementMaxAge:(FlutterMethodCall *)call withResult:(FlutterResult)result {
  double engagementAge = [[PushIOManager sharedInstance] getEngagementMaxAge];
    result(@(engagementAge));
}

-(void)getEngagementTimeStamp:(FlutterMethodCall *)call withResult:(FlutterResult)result {
  NSString *engagementTimeStamp = [[PushIOManager sharedInstance] getEngagementTimeStamp];
  [self sendPluginResult:result withResponse:engagementTimeStamp andError:nil];
}


-(void)getPreferences:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *preference = [[[[PushIOManager sharedInstance] getPreferences] preferencesDictionary] JSON];
    result(preference);
}

-(void)getPreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* key = call.arguments;
    if (key == (id)[NSNull null]) {
        key = nil;
    }

    PIOPreference *preference = [[PushIOManager sharedInstance] getPreference:key];
    NSDictionary *jsonDictionary = [NSDictionary dictionaryFromPreference:preference];
    if(jsonDictionary) {
    NSString *prefrenceJSON = [jsonDictionary JSON];
       [self sendPluginResult:result withResponse:prefrenceJSON andError:nil];
    } else {
        [self sendPluginResult:result withResponse:nil andError:nil];
    }
}


-(void)trackEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* eventName = call.arguments[@"eventName"];
    NSDictionary *properties = call.arguments[@"properties"];
    if (eventName == (id)[NSNull null]) {
        result([FlutterError errorWithCode:[NSString stringWithFormat:@"%i", (int)00] message:@"Eventname can not be null" details:nil]);

        return;
    }

    if (properties == (id)[NSNull null]) {
        properties = nil;
    }
    [[PushIOManager sharedInstance] trackEvent:eventName properties:properties];
    [self sendPluginResult:result withResponse:nil andError:nil];
}


-(void)trackConversionEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *event = call.arguments;
    if (event == (id)[NSNull null]) {
        event = nil;
    }

    PIOConversionEvent *conversionEvent = [event isKindOfClass:[NSDictionary class]] ? [event conversionEvent] : nil;
    if (conversionEvent == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Provide an orderId, numeric orderTotal and conversionType, and valid optional conversion fields." details:nil]);
        return;
    }
    [[PushIOManager sharedInstance] trackConversionEvent:conversionEvent completionHandler:^(NSError *error, NSString *response) {
        [self sendPluginResult:result withResponse:response andError:error];

    }];
}


-(void)declarePreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString* key = call.arguments[@"key"];
    NSString *label = call.arguments[@"label"];
    if (key == (id)[NSNull null]) {
        key = nil;
    }
    if (label == (id)[NSNull null]) {
        label = nil;
    }
    id value = call.arguments[@"type"];
    if (value == (id)[NSNull null]) {
        result([FlutterError errorWithCode:[NSString stringWithFormat:@"%i", (int)00] message:@"Preference type can't be NULL. Should be \"STRING\" or \"NUMBER\" or \"BOOLEAN\"" details:nil]);
        return;
    }

    int type = ([value isEqualToString:@"STRING"] ? PIOPreferenceTypeString : ([value isEqualToString:@"NUMBER"] ? PIOPreferenceTypeNumeric : PIOPreferenceTypeBoolean)) ;
    NSError *error = nil;
    [[PushIOManager sharedInstance] declarePreference:key label:label type:type error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

                                        
-(void)setBooleanPreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments[@"value"];
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    NSString *key = call.arguments[@"key"];
    if (key == (id)[NSNull null]) {
        key = nil;
    }


    if ([[PushIOManager sharedInstance] setBoolPreference:[value boolValue] forKey:key]) {
        [self sendPluginResult:result withResponse:nil andError:nil];
    } else {
        NSError *error = [NSError errorWithDomain:@"PIOPreferenceError" code:1001 userInfo:@{NSLocalizedDescriptionKey: @"Unable to save Boolean preference. Declare the preference before setting its value."}];
        [self sendPluginResult:result withResponse:nil andError:error];
    }
}

-(void)setStringPreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *value = call.arguments[@"value"];
    NSString *key = call.arguments[@"key"];
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    if (key == (id)[NSNull null]) {
        key = nil;
    }

    BOOL successful = [[PushIOManager sharedInstance] setStringPreference:value forKey:key];
    if(successful) {
        [self sendPluginResult:result withResponse:nil andError:nil];
    }else {
        
        NSString *errorMessage =  [NSString stringWithFormat:@"Preference key: %@ value: %@ ignored. Unable to save preference.", key, value];
        NSError *error = [NSError errorWithDomain:@"PIOPreferenceError" code:1001 userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(errorMessage, nil)}];
        [self sendPluginResult:result withResponse:nil andError:error];
   
    }
}

-(void)setNumberPreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSNumber *value = call.arguments[@"value"];
    NSString *key = call.arguments[@"key"];
    if (key == (id)[NSNull null]) {
        key = nil;
    }
    
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    BOOL successful =  [[PushIOManager sharedInstance] setNumberPreference:value forKey:key];
    if (successful) {
        [self sendPluginResult:result withResponse:nil andError:nil];
    } else {
        
            NSString *errorMessage =  [NSString stringWithFormat:@"Preference key: %@ value: %@ ignored. Unable to save preference.", key, value];
            NSError *error = [NSError errorWithDomain:@"PIOPreferenceError" code:1001 userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(errorMessage, nil)}];
            [self sendPluginResult:result withResponse:nil andError:error];
       
    }
    

}

-(void)removePreference:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *key = call.arguments;
    if (key == (id)[NSNull null]) {
        key = nil;
    }
    NSError *error = nil;
    [[PushIOManager sharedInstance] removePreference:key error:&error];
    [self sendPluginResult:result withResponse:nil andError:error];
}

-(void)clearAllPreferences:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] clearAllPreferences];

    NSArray *allPrefrences = [[PushIOManager sharedInstance] getPreferences];

    if(allPrefrences == nil || allPrefrences.count == 0) {
        [self sendPluginResult:result withResponse:nil andError:nil];
    } else {
        [self sendPluginResult:result withResponse:nil andError:[NSError errorWithDomain:@"PIOPreferenceError" code:1001 userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(@"Unable to clear preferences", nil)}]];
    }
}
                                   
                                       


-(void)setBadgeCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSNumber* badgeCount = call.arguments[@"badgeCount"];
    if (badgeCount == (id)[NSNull null]) {
        result([FlutterError errorWithCode:[NSString stringWithFormat:@"%i", (int)00] message:@"Badge Count can't be empty" details:nil]);
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [[PushIOManager sharedInstance] setBadgeCount:[badgeCount integerValue] completionHandler:^(NSError *error, NSString *response) {
          [self sendPluginResult:result withResponse:response andError:error];
        }];
    });
}

-(void)resetBadgeCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[PushIOManager sharedInstance] resetBadgeCountWithCompletionHandler:^(NSError *error, NSString *response) {
            [self sendPluginResult:result withResponse:response andError:error];
        }];
    });
}

-(void)getBadgeCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
  dispatch_async(dispatch_get_main_queue(), ^{
      NSInteger badgeCount = [[PushIOManager sharedInstance] getBadgeCount];
      result(@(badgeCount));
  });
}


-(void)clearInAppMessages:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] clearInAppMessages];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)resetMessageCenter:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] clearMessageCenterMessages];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)trackMessageCenterOpenEngagement:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *messageId = call.arguments;
    if (messageId == (id)[NSNull null]) {
        messageId = nil;
    }

  [[PushIOManager sharedInstance] trackMessageCenterOpenEngagement:messageId];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)trackMessageCenterDisplayEngagement:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *messageId = call.arguments;
    if (messageId == (id)[NSNull null]) {
        messageId = nil;
    }

  [[PushIOManager sharedInstance] trackMessageCenterDisplayEngagement:messageId];
    [self sendPluginResult:result withResponse:nil andError:nil];

}

-(void)onMessageCenterViewVisible:(FlutterMethodCall *)call withResult:(FlutterResult)result {
  [[PushIOManager sharedInstance] messageCenterViewWillAppear];
    [self sendPluginResult:result withResponse:nil andError:nil];

}

-(void)onMessageCenterViewFinish:(FlutterMethodCall *)call withResult:(FlutterResult)result {
  [[PushIOManager sharedInstance] messageCenterViewWillDisappear];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

                                         
                                             

                                         
-(void)isSDKConfigured:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isSDKConfigured = [[PushIOManager sharedInstance] isSDKConfigured];
    result(@(isSDKConfigured));
}

-(void)setLoggingEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    BOOL enable = [value boolValue];
    [[PushIOManager sharedInstance] setLoggingEnabled:enable];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

//Todo cordova
-(void)isLoggingEnabled:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isLoggingEnabled = [[PushIOManager sharedInstance] isLoggingEnabled];
    result(@(isLoggingEnabled));
}

-(void)getRegisteredUserId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *userId = [[PushIOManager sharedInstance] getUserID];
    [self sendPluginResult:result withResponse:userId andError:nil];
}

-(void)unregisterUserId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] registerUserID:nil];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)frameworkVersion:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [self sendPluginResult:result withResponse:[[PushIOManager sharedInstance] frameworkVersion] andError:nil];
}

-(void)setExternalDeviceTrackingID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *externalDeviceTrackingID = call.arguments;
    if (externalDeviceTrackingID == (id)[NSNull null]) {
        externalDeviceTrackingID = nil;
    }
    [[PushIOManager sharedInstance] setExternalDeviceTrackingID:externalDeviceTrackingID];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)getExternalDeviceTrackingID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *externalDeviceTrackingID = [[PushIOManager sharedInstance] externalDeviceTrackingID];
    [self sendPluginResult:result withResponse:externalDeviceTrackingID andError:nil];
}


-(void)setAdvertisingID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *advertisingIdentifier = call.arguments;
    if (advertisingIdentifier == (id)[NSNull null]) {
        advertisingIdentifier = nil;
    }
    [[PushIOManager sharedInstance] setAdvertisingIdentifier:advertisingIdentifier];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)getAdvertisingID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [self sendPluginResult:result withResponse:[[PushIOManager sharedInstance] advertisingIdentifier] andError:nil];
}


-(void)setExecuteRsysWebUrl:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id executeRsysWebURL = call.arguments;
    if (executeRsysWebURL == (id)[NSNull null]) {
        executeRsysWebURL = nil;
    }

    [[PushIOManager sharedInstance] setExecuteRsysWebURL:[executeRsysWebURL boolValue]];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)getExecuteRsysWebUrl:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[PushIOManager sharedInstance] executeRsysWebURL]));
}

                              
                              //TODO
-(void)setConfigType:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    int configType = [value intValue];
    [[PushIOManager sharedInstance] setConfigType:configType];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)configType:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    result(@([[PushIOManager sharedInstance] configType]));
}

-(void)resetAllData:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] resetAllData];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)isResponsysPush:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *message = call.arguments;
    if (message == (id)[NSNull null]) {
        message = nil;
    }
    result(@([[PushIOManager sharedInstance] isResponsysPayload:message]));
}




-(void)getLibVersion:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *frameworkVersion = [[PushIOManager sharedInstance] frameworkVersion];
    [self sendPluginResult:result withResponse:frameworkVersion andError:nil];
}


- (void)sendPluginResult:(FlutterResult)result withResponse:(NSString *)response andError:(NSError *)error  {
    if(result) {
        if (error) {
            result([self flutterError:error]);
        } else if (response) {
            result(response);
        } else {
            result(nil);
        }
    }
}

-(void)onDeepLinkReceived:(NSNotification *)notification {

    NSMutableDictionary *resolvedURLInfo = [NSMutableDictionary new];

    resolvedURLInfo[@"deeplinkUrl"] = notification.userInfo[PIOResolvedDeeplinkURL];
    resolvedURLInfo[@"weblinkUrl"] = notification.userInfo[PIOResolvedWeblinkURL];
    resolvedURLInfo[@"requestUrl"] = notification.userInfo[PIORequestedWebURL];
    resolvedURLInfo[@"isPubwebURLType"] = ([notification.userInfo[PIORequestedWebURLIsPubWebType] boolValue] == YES)? @"YES" : @"NO";
    NSError *error = notification.userInfo[PIOErrorResolveWebURL];
    resolvedURLInfo[@"error"] = error.description;

    NSArray<PushIOManagerFlutterPlugin *> *recipients = self.engineInstances.allObjects;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (PushIOManagerFlutterPlugin *instance in recipients) {
            [instance.channel invokeMethod:@"setIAMUrlResolveLinkHandler" arguments:resolvedURLInfo];
        }
    });
}

- (void)setInterceptDeepLink:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    id value = call.arguments ;
    if (value == (id)[NSNull null]) {
        value = nil;
    }

    if ([value boolValue] == YES) {
        [[PushIOManager sharedInstance] setDeeplinkDelegate:[PushIOManagerFlutterPlugin sharedInstance]];
        [[NSUserDefaults standardUserDefaults] setBool:true forKey:@"PIODeeplinkHandler"];

    } else {
        [[PushIOManager sharedInstance] setDeeplinkDelegate:nil];
        [[NSUserDefaults standardUserDefaults] setBool:false forKey:@"PIODeeplinkHandler"];

    }

    [self sendPluginResult:result withResponse:nil andError:nil];
}
//
- (BOOL)handleOpenURL:(NSURL *)url {
    if (url == nil) {
        return NO;
    }

    BOOL isDeepLinkHandlerSet =  [[NSUserDefaults standardUserDefaults] boolForKey:@"PIODeeplinkHandler"];
    if(isDeepLinkHandlerSet && self.engineInstances.allObjects.count > 0) {
        [self broadcastMethod:@"setNotificationDeepLinkHandler" arguments:[url absoluteString]];
        return YES;
    }else{
        return NO;
    }
}

-(void)setDelayRichPushDisplay:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    [[PushIOManager sharedInstance] setDelayRichPushDisplay:[value boolValue]];

    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)showRichPushMessage:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[PushIOManager sharedInstance] showRichPushMessage];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)isRichPushDelaySet:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isRichPushDelaySet = [[PushIOManager sharedInstance] isRichPushDelaySet];
    result(@(isRichPushDelaySet));
}

-(void)setInAppCustomCloseButton:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSDictionary *customCloseBluttonInfo = call.arguments;
    if (customCloseBluttonInfo == (id)[NSNull null]) {
        customCloseBluttonInfo = nil;
    }
    UIButton *closeButton = [customCloseBluttonInfo isKindOfClass:[NSDictionary class]] ? [customCloseBluttonInfo customCloseButton] : nil;
    if(closeButton == nil){
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Provide a title or existing image, positive finite dimensions, and valid hexadecimal colors for the close button." details:nil]);
        return;
    }
    
    [[PushIOManager sharedInstance] setInAppMessageCloseButton:closeButton];
    //[[PushIOManager sharedInstance] setInAppDelegate:self];
    [self sendPluginResult:result withResponse:nil andError:nil];
}



- (FlutterError *)flutterError: (NSError *)error {
    return [FlutterError errorWithCode:[NSString stringWithFormat:@"%i", (int)error.code] message:error.localizedDescription details:nil];
}


- (void)application:(UIApplication*)application didRegisterForRemoteNotificationsWithDeviceToken:(NSData*)deviceToken {
    if ([UNUserNotificationCenter currentNotificationCenter].delegate == nil) {
        [UNUserNotificationCenter currentNotificationCenter].delegate = [PushIOManagerFlutterPlugin sharedInstance];
    }
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    @synchronized (shared) {
        PIOFlutterPendingOperation *registration = shared.pendingOperations[@"registration"];
        registration.receivedAPNsToken = YES;
        registration.waitingForAPNs = NO;
    }
    [[PushIOManager sharedInstance] didRegisterForRemoteNotificationsWithDeviceToken:deviceToken];
}

- (void)application:(UIApplication*)application didFailToRegisterForRemoteNotificationsWithError:(NSError*)error {
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    [[PushIOManager sharedInstance] didFailToRegisterForRemoteNotificationsWithError:error];
    PIOFlutterPendingOperation *authorization, *registration;
    @synchronized (shared) {
        authorization = shared.pendingOperations[@"authorization"];
        registration = shared.pendingOperations[@"registration"];
    }
    if (authorization) [shared finishOperation:authorization name:@"authorization" response:[shared flutterError:error]];
    if (registration) {
        dispatch_async(shared.registrationQueue, ^{
            BOOL waitingForAPNs;
            @synchronized (shared) { waitingForAPNs = registration.waitingForAPNs && ![PushIOManager sharedInstance].registrationStored; }
            if (waitingForAPNs) [shared finishOperation:registration name:@"registration" response:[shared flutterError:error]];
        });
    }
}

- (BOOL)application:(UIApplication *)application didReceiveRemoteNotification:(NSDictionary *)userInfo fetchCompletionHandler:(void (^)(UIBackgroundFetchResult result))completionHandler
{
    if (![[PushIOManager sharedInstance] isResponsysPayload:userInfo]) {
        return NO;
    }
    [[PushIOManager sharedInstance] didReceiveRemoteNotification:userInfo
                                           fetchCompletionResult:UIBackgroundFetchResultNewData fetchCompletionHandler:completionHandler];
    return YES;
}

//iOS 10
-(void) userNotificationCenter:(UNUserNotificationCenter *)center
 didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)(void))completionHandler {
    if (![[PushIOManager sharedInstance] isResponsysPayload:response.notification.request.content.userInfo]) {
        if (center.delegate == self) completionHandler();
        return;
    }
    [[PushIOManager sharedInstance] userNotificationCenter:center didReceiveNotificationResponse:response withCompletionHandler:completionHandler];
}

-(void) userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions options))completionHandler {
    if (![[PushIOManager sharedInstance] isResponsysPayload:notification.request.content.userInfo]) {
        if (center.delegate == self) completionHandler(UNNotificationPresentationOptionNone);
        return;
    }
    [[PushIOManager sharedInstance] userNotificationCenter:center willPresentNotification:notification withCompletionHandler:completionHandler];
}


- (BOOL)application:(UIApplication *)application continueUserActivity:(NSUserActivity *)userActivity restorationHandler:(void (^)(NSArray *))restorationHandler {
    if (![userActivity.activityType isEqualToString:NSUserActivityTypeBrowsingWeb] || userActivity.webpageURL == nil) {
        return NO;
    }
    return [[PushIOManager sharedInstance] openURL:userActivity.webpageURL options:@{}];
}


- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    return url != nil && [[PushIOManager sharedInstance] openURL:url options:options];
}

-(BOOL)scene:(UIScene *)scene openURLContexts: (NSSet<UIOpenURLContext *>*)openURLContexts  API_AVAILABLE(ios(13.0)){
    BOOL handled = openURLContexts.count > 0;
    for (UIOpenURLContext *context in openURLContexts) {
        if (![self application:nil openURL:context.URL options:@{}]) {
            handled = NO;
        }
    }
    return handled;
}

-(BOOL)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions API_AVAILABLE(ios(13.0)){
    // The SDK's void scene hook cannot report whether it consumed the launch options.
    BOOL handled = connectionOptions.URLContexts.count > 0 || connectionOptions.userActivities.count > 0;
    if (connectionOptions.URLContexts.count > 0 && ![self scene:scene openURLContexts:connectionOptions.URLContexts]) {
        handled = NO;
    }
    for (NSUserActivity *activity in connectionOptions.userActivities) {
        if (![self application:nil continueUserActivity:activity restorationHandler:nil]) {
            handled = NO;
        }
    }
    return handled;
}

-(BOOL)scene:(UIScene *)scene continueUserActivity:(NSUserActivity *)userActivity API_AVAILABLE(ios(13.0)){
    return [self application:nil continueUserActivity:userActivity restorationHandler:nil];
}

- (BOOL)application:(UIApplication*)application
    didFinishLaunchingWithOptions:(NSDictionary*)launchOptions {
    
    [[PushIOManager sharedInstance] didFinishLaunchingWithOptions:launchOptions];
    return true;
}

- (void)applicationDidBecomeActive:(UIApplication*)application {
    
    [[PushIOManager sharedInstance] didFinishLaunchingWithOptions:nil];
}

-(void)setInAppMessageBannerHeight:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    
    if (![[PushIOManager sharedInstance] setInAppMessageBannerHeight:[value floatValue]]) {
        result([FlutterError errorWithCode:@"invalid_banner_height" message:@"Banner height must be between 100 and 200." details:nil]);
        return;
    }
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)getInAppMessageBannerHeight:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    float heightOfBanner = [[PushIOManager sharedInstance] getInAppMessageBannerHeight];
    result(@(heightOfBanner));
}

-(void)setStatusBarHiddenForIAMBannerInterstitial:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    
    [[PushIOManager sharedInstance] setStatusBarHiddenForIAMBannerInterstitial:[value boolValue]];
    [self sendPluginResult:result withResponse:nil andError:nil];
}

-(void)isStatusBarHiddenForIAMBannerInterstitial:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL hideStatusBar = [[PushIOManager sharedInstance] isStatusBarHiddenForIAMBannerInterstitial];
    result(@(hideStatusBar));
}

-(void)onMessageCenterUpdate:(NSNotification *)notification {

    NSArray *messageCenters =  (NSArray *)[notification object];

    if (messageCenters != nil && messageCenters.count > 0){
        NSString *mcString =  [messageCenters componentsJoinedByString:@","];
        [self broadcastMethod:@"onMessageCenterUpdate" arguments:mcString];
    }
}

-(void)didEnterGeoRegion:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    PIOGeoRegion *region = [value isKindOfClass:[NSDictionary class]] ? [value geoRegion] : nil;
    if (region == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Region numeric fields must be numbers and extra must be a map." details:nil]);
        return;
    }

    [[PushIOManager sharedInstance] didEnterGeoRegion:region completionHandler:^(NSError * _Nullable error, NSString * _Nullable response) {
        if(error == nil) {

            NSMutableDictionary *responseDictionary = [NSMutableDictionary dictionary];
            responseDictionary[@"regionType"] = @"GEOFENCE_ENTRY";
            responseDictionary[@"regionID"] = region.geofenceId;

            result(responseDictionary);

        } else {
            [self sendPluginResult:result withResponse:region.geofenceId andError:error];
        }


    }];
}

-(void)didExitGeoRegion:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    PIOGeoRegion *region = [value isKindOfClass:[NSDictionary class]] ? [value geoRegion] : nil;
    if (region == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Region numeric fields must be numbers and extra must be a map." details:nil]);
        return;
    }

    [[PushIOManager sharedInstance] didExitGeoRegion:region completionHandler:^(NSError * _Nullable error, NSString * _Nullable response) {

        if(error == nil) {
            NSMutableDictionary *responseDictionary = [NSMutableDictionary dictionary];
            responseDictionary[@"regionType"] = @"GEOFENCE_EXIT";
            responseDictionary[@"regionID"] = region.geofenceId;
            result(responseDictionary);
        } else {

            [self sendPluginResult:result withResponse:region.geofenceId andError:error];
        }

    }];
}

-(void)didEnterBeaconRegion:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    PIOBeaconRegion* region = [value isKindOfClass:[NSDictionary class]] ? [value beaconRegion] : nil;
    if (region == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Region numeric fields must be numbers and extra must be a map." details:nil]);
        return;
    }



    [[PushIOManager sharedInstance] didEnterBeaconRegion:region completionHandler:^(NSError * _Nullable error, NSString * _Nullable response) {
        if(error == nil) {

            NSMutableDictionary *responseDictionary = [NSMutableDictionary dictionary];
            responseDictionary[@"regionType"] = @"BEACON_ENTRY";
            responseDictionary[@"regionID"] = region.beaconId;
            result(responseDictionary);

        } else {
            [self sendPluginResult:result withResponse:region.beaconId andError:error];
        }

    }];
}


-(void)didExitBeaconRegion:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    id value = call.arguments;
    if (value == (id)[NSNull null]) {
        value = nil;
    }
    PIOBeaconRegion* region = [value isKindOfClass:[NSDictionary class]] ? [value beaconRegion] : nil;
    if (region == nil) {
        result([FlutterError errorWithCode:@"invalid_argument" message:@"Region numeric fields must be numbers and extra must be a map." details:nil]);
        return;
    }

    [[PushIOManager sharedInstance] didExitBeaconRegion:region completionHandler:^(NSError * _Nullable error, NSString * _Nullable response) {
        if(error == nil) {
            NSMutableDictionary *responseDictionary = [NSMutableDictionary dictionary];
            responseDictionary[@"regionType"] = @"BEACON_EXIT";
            responseDictionary[@"regionID"] = region.beaconId;
            result(responseDictionary);
        }  else {
            [self sendPluginResult:result withResponse:region.beaconId andError:error];
        }

    }];
}

-(void)setDeviceToken:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *deviceToken = call.arguments;
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if (![deviceToken isKindOfClass:[NSString class]] || deviceToken.length == 0 ||
        deviceToken.length % 2 != 0 || [deviceToken rangeOfCharacterFromSet:nonHex].location != NSNotFound) {
        result([FlutterError errorWithCode:@"invalid_device_token" message:@"The APNs device token must be a nonempty hexadecimal string with an even number of characters." details:nil]);
        return;
    }

    NSMutableData *tokenData = [NSMutableData dataWithCapacity:deviceToken.length / 2];
    for (NSUInteger index = 0; index < deviceToken.length; index += 2) {
        unsigned int byte;
        [[NSScanner scannerWithString:[deviceToken substringWithRange:NSMakeRange(index, 2)]] scanHexInt:&byte];
        unsigned char tokenByte = (unsigned char)byte;
        [tokenData appendBytes:&tokenByte length:1];
    }
    [[PushIOManager sharedInstance] didRegisterForRemoteNotificationsWithDeviceToken:tokenData];
    [self sendPluginResult:result withResponse:nil andError:nil];
}



               
@end


