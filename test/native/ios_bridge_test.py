#!/usr/bin/env python3
"""Run the bridge's actual Objective-C methods against Foundation-only SDK stubs.

Requires macOS and Xcode Command Line Tools; does not build an iOS application.
"""
import pathlib
import platform
import plistlib
import re
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def method(source, selector):
    for match in re.finditer(r"^[+-]\s*\([^\n]+?\)\s*[^;{]+\{", source, re.M):
        signature = match.group()
        names = re.findall(r"(\w+)\s*:", signature)
        name = "".join(part + ":" for part in names)
        if (":" in selector and name == selector) or (
                ":" not in selector and re.match(
                    r"^[+-]\s*\([^\n]+?\)\s*" + selector + r"(?=:|\s*\{)", signature)):
            end = source.index("\n}", match.start()) + 2
            return source[match.start():end]
    raise AssertionError(f"Method missing from production source: {selector}")


STUBS = r'''
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <math.h>
#define NSLog(...) assert(!"Plugin must not write unconditional native logs")
typedef void (^FlutterResult)(id);
NSString *const PIORsysWebURLResolvedNotification = @"ResolvedURL";
NSString *const PIOMessageCenterUpdateNotification = @"MessageCenterUpdate";
NSString *const PIOResolvedDeeplinkURL = @"deeplinkURL";
NSString *const PIOResolvedWeblinkURL = @"weblinkURL";
NSString *const PIORequestedWebURL = @"requestURL";
NSString *const PIORequestedWebURLIsPubWebType = @"pubWebURL";
NSString *const PIOErrorResolveWebURL = @"resolutionError";
NSString *const kORAModules = @"modules";
@interface ORACoreConfig : NSObject
- (void)setConfigValue:(id)value forKey:(id)key;
@end
@implementation ORACoreConfig
- (void)setConfigValue:(id)value forKey:(id)key {}
@end
@interface FlutterMethodChannel : NSObject
@property NSMutableArray *methods, *payloads;
@property BOOL handlerRemoved;
+ (instancetype)methodChannelWithName:(NSString *)name binaryMessenger:(id)messenger;
- (void)invokeMethod:(NSString *)method arguments:(id)arguments;
- (void)setMethodCallHandler:(id)handler;
@end
@implementation FlutterMethodChannel
+ (instancetype)methodChannelWithName:(NSString *)name binaryMessenger:(id)messenger {
    FlutterMethodChannel *channel = [self new];
    channel.methods = [NSMutableArray new]; channel.payloads = [NSMutableArray new];
    return channel;
}
- (void)invokeMethod:(NSString *)method arguments:(id)arguments {
    [self.methods addObject:method]; [self.payloads addObject:arguments ?: NSNull.null];
}
- (void)setMethodCallHandler:(id)handler { self.handlerRemoved = handler == nil; }
@end
@protocol FlutterPluginRegistrar
- (id)messenger;
- (void)addMethodCallDelegate:(id)plugin channel:(FlutterMethodChannel *)channel;
- (void)addApplicationDelegate:(id)plugin;
- (void)addSceneDelegate:(id)plugin;
- (void)publish:(id)plugin;
@end
@interface Registrar : NSObject<FlutterPluginRegistrar>
@property id plugin, publishedPlugin, applicationDelegate;
@property FlutterMethodChannel *channel;
@end
@implementation Registrar
- (id)messenger { return self; }
- (void)addMethodCallDelegate:(id)plugin channel:(FlutterMethodChannel *)channel { self.plugin = plugin; self.channel = channel; }
- (void)addApplicationDelegate:(id)plugin { self.applicationDelegate = plugin; }
- (void)addSceneDelegate:(id)plugin {}
- (void)publish:(id)plugin { self.publishedPlugin = plugin; }
@end
@interface FlutterMethodCall : NSObject
@property NSString *method;
@property id arguments;
@end
@implementation FlutterMethodCall
@end
@interface FlutterError : NSObject
@property NSString *code;
@property NSString *message;
@property id details;
+ (instancetype)errorWithCode:(NSString *)code message:(NSString *)message details:(id)details;
@end
@implementation FlutterError
+ (instancetype)errorWithCode:(NSString *)code message:(NSString *)message details:(id)details {
    FlutterError *error = [self new]; error.code = code; error.message = message; error.details = details; return error;
}
@end
@interface PIOConversionEvent : NSObject
@property NSString *orderId;
@property double orderTotal;
@property NSInteger orderQuantity;
@property int conversionType;
@property NSDictionary *customProperties;
- (instancetype)initWithOrderId:(NSString *)orderId orderTotal:(double)orderTotal orderQuantity:(NSInteger)orderQuantity conversionType:(int)conversionType customProperties:(NSDictionary *)customProperties;
@end
@implementation PIOConversionEvent
- (instancetype)initWithOrderId:(NSString *)orderId orderTotal:(double)orderTotal orderQuantity:(NSInteger)orderQuantity conversionType:(int)conversionType customProperties:(NSDictionary *)customProperties {
    self = [super init]; self.orderId = orderId; self.orderTotal = orderTotal; self.orderQuantity = orderQuantity; self.conversionType = conversionType; self.customProperties = customProperties; return self;
}
@end
@interface PIOGeoRegion : NSObject
@property NSString *geofenceId;
@property double speed;
@property double bearing;
@property NSInteger dwellTime;
@property NSDictionary *extra;
- (instancetype)initWithGeofenceId:(NSString *)geofenceId geofenceName:(NSString *)geofenceName speed:(double)speed bearing:(double)bearing source:(NSString *)source zoneId:(NSString *)zoneId zoneName:(NSString *)zoneName dwellTime:(NSInteger)dwellTime extra:(NSDictionary *)extra;
@end
@implementation PIOGeoRegion
- (instancetype)initWithGeofenceId:(NSString *)geofenceId geofenceName:(NSString *)geofenceName speed:(double)speed bearing:(double)bearing source:(NSString *)source zoneId:(NSString *)zoneId zoneName:(NSString *)zoneName dwellTime:(NSInteger)dwellTime extra:(NSDictionary *)extra {
    self = [super init]; self.geofenceId = geofenceId; self.speed = speed; self.bearing = bearing; self.dwellTime = dwellTime; self.extra = extra; return self;
}
@end
@interface PIOBeaconRegion : NSObject
@property NSString *beaconId;
@property NSString *proximity;
@property NSString *eddyStoneId1;
@property NSString *eddyStoneId2;
@property NSInteger iBeaconMajor;
@property NSInteger iBeaconMinor;
@property NSInteger dwellTime;
@property NSDictionary *extra;
- (instancetype)initWithiBeaconUUID:(NSString *)iBeaconUUID iBeaconMajor:(NSInteger)iBeaconMajor iBeaconMinor:(NSInteger)iBeaconMinor beaconId:(NSString *)beaconId beaconName:(NSString *)beaconName beaconTag:(NSString *)beaconTag proximity:(NSString *)proximity source:(NSString *)source zoneId:(NSString *)zoneId zoneName:(NSString *)zoneName dwellTime:(NSInteger)dwellTime extra:(NSDictionary *)extra;
@end
@implementation PIOBeaconRegion
- (instancetype)initWithiBeaconUUID:(NSString *)iBeaconUUID iBeaconMajor:(NSInteger)iBeaconMajor iBeaconMinor:(NSInteger)iBeaconMinor beaconId:(NSString *)beaconId beaconName:(NSString *)beaconName beaconTag:(NSString *)beaconTag proximity:(NSString *)proximity source:(NSString *)source zoneId:(NSString *)zoneId zoneName:(NSString *)zoneName dwellTime:(NSInteger)dwellTime extra:(NSDictionary *)extra {
    self = [super init]; self.beaconId = beaconId; self.proximity = proximity; self.iBeaconMajor = iBeaconMajor; self.iBeaconMinor = iBeaconMinor; self.dwellTime = dwellTime; self.extra = extra; return self;
}
@end
// UIKit geometry and setters are recorded; rendering is exercised by app builds.
typedef NSRect CGRect;
#define CGRectMake NSMakeRect
enum { UIButtonTypeSystem, UIControlStateNormal, UIViewContentModeScaleAspectFit };
@interface UIColor : NSObject
@property CGFloat red, green, blue, alpha;
+ (instancetype)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
@end
@implementation UIColor
+ (instancetype)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    UIColor *color = [self new]; color.red = red; color.green = green; color.blue = blue; color.alpha = alpha; return color;
}
@end
@interface UIImage : NSObject
+ (instancetype)imageNamed:(NSString *)name;
@end
@implementation UIImage
+ (instancetype)imageNamed:(NSString *)name { return [name isEqual:@"test-close"] ? [self new] : nil; }
@end
@interface UILabel : NSObject
@property BOOL adjustsFontSizeToFitWidth;
@end
@implementation UILabel
@end
@interface UIButton : NSObject
@property CGRect frame;
@property UIColor *backgroundColor, *titleColor;
@property NSString *title;
@property UIImage *image;
@property UILabel *titleLabel;
@property NSInteger contentMode;
+ (instancetype)buttonWithType:(NSInteger)type;
- (void)setImage:(UIImage *)image forState:(NSInteger)state;
- (void)setTitle:(NSString *)title forState:(NSInteger)state;
- (void)setTitleColor:(UIColor *)color forState:(NSInteger)state;
@end
@implementation UIButton
+ (instancetype)buttonWithType:(NSInteger)type {
    assert(type == UIButtonTypeSystem); UIButton *button = [self new]; button.titleLabel = [UILabel new];
    button.titleColor = [UIColor colorWithRed:0 green:0 blue:1 alpha:1]; return button;
}
- (void)setImage:(UIImage *)image forState:(NSInteger)state { self.image = image; }
- (void)setTitle:(NSString *)title forState:(NSInteger)state { self.title = title; }
- (void)setTitleColor:(UIColor *)color forState:(NSInteger)state { self.titleColor = color; }
@end
@interface PIONotificationAction : NSObject
@property NSString *identifier, *title;
@property BOOL isDestructive, isForeground, isAuthenticationRequired;
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title isDestructive:(BOOL)destructive isForeground:(BOOL)foreground isAuthenticationRequired:(BOOL)authentication;
@end
@implementation PIONotificationAction
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title isDestructive:(BOOL)destructive isForeground:(BOOL)foreground isAuthenticationRequired:(BOOL)authentication {
    assert([identifier isKindOfClass:NSString.class] && identifier.length > 0);
    assert([title isKindOfClass:NSString.class] && title.length > 0);
    self = [super init]; self.identifier = identifier; self.title = title;
    self.isDestructive = destructive; self.isForeground = foreground; self.isAuthenticationRequired = authentication; return self;
}
@end
@interface PIONotificationCategory : NSObject
@property NSString *identifier;
@property NSArray *actions;
- (instancetype)initWithIdentifier:(NSString *)identifier actions:(NSArray *)actions;
@end
@implementation PIONotificationCategory
- (instancetype)initWithIdentifier:(NSString *)identifier actions:(NSArray *)actions {
    assert([identifier isKindOfClass:NSString.class] && identifier.length > 0);
    self = [super init]; self.identifier = identifier; self.actions = actions; return self;
}
@end
@class UIApplication, UIScene, UISceneSession;
typedef NSString *UIApplicationOpenURLOptionsKey;
typedef NSInteger UIBackgroundFetchResult;
enum { UIBackgroundFetchResultNewData };
typedef NSUInteger UNAuthorizationOptions, UNNotificationPresentationOptions;
enum { UNNotificationPresentationOptionNone = 0, UNNotificationPresentationOptionAlert = 1, UNNotificationPresentationOptionBadge = 2, UNNotificationPresentationOptionSound = 4 };
enum { UNAuthorizationOptionAlert = 1, UNAuthorizationOptionBadge = 2, UNAuthorizationOptionSound = 4, UNAuthorizationOptionCarPlay = 8 };
@interface UNNotificationContent : NSObject
@property NSDictionary *userInfo;
@end
@implementation UNNotificationContent
@end
@interface UNNotificationRequest : NSObject
@property UNNotificationContent *content;
@end
@implementation UNNotificationRequest
@end
@interface UNNotification : NSObject
@property UNNotificationRequest *request;
@end
@implementation UNNotification
@end
@interface UNNotificationResponse : NSObject
@property UNNotification *notification;
@end
@implementation UNNotificationResponse
@end
@interface UIOpenURLContext : NSObject
@property NSURL *URL;
@end
@implementation UIOpenURLContext
@end
@interface UISceneConnectionOptions : NSObject
@property NSSet *URLContexts, *userActivities;
@end
@implementation UISceneConnectionOptions
@end
@interface FallbackPlugin : NSObject
@property NSUInteger URLCalls, activityCalls, notificationCalls;
@property UISceneConnectionOptions *receivedOptions;
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options;
- (BOOL)scene:(UIScene *)scene openURLContexts:(NSSet *)contexts;
- (BOOL)scene:(UIScene *)scene continueUserActivity:(NSUserActivity *)activity;
- (BOOL)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options;
- (BOOL)application:(UIApplication *)app didReceiveRemoteNotification:(NSDictionary *)payload fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completion;
@end
@implementation FallbackPlugin
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options { self.URLCalls++; return YES; }
- (BOOL)scene:(UIScene *)scene openURLContexts:(NSSet *)contexts { self.URLCalls++; return YES; }
- (BOOL)scene:(UIScene *)scene continueUserActivity:(NSUserActivity *)activity { self.activityCalls++; return YES; }
- (BOOL)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options { self.receivedOptions = options; return YES; }
- (BOOL)application:(UIApplication *)app didReceiveRemoteNotification:(NSDictionary *)payload fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completion { self.notificationCalls++; completion(UIBackgroundFetchResultNewData); return YES; }
@end
@interface UNUserNotificationCenter : NSObject
@property id delegate;
+ (instancetype)currentNotificationCenter;
@end
@implementation UNUserNotificationCenter
+ (instancetype)currentNotificationCenter { static UNUserNotificationCenter *center; if (!center) center = [self new]; return center; }
@end
enum {
    PUSHIO_ENGAGEMENT_METRIC_LAUNCH = 0,
    PUSHIO_ENGAGEMENT_METRIC_ACTIVE_SESSION = 1,
    PUSHIO_ENGAGEMENT_METRIC_INAPP_PURCHASE = 2,
    PUSHIO_ENGAGEMENT_METRIC_PREMIUM_CONTENT = 3,
    PUSHIO_ENGAGEMENT_METRIC_SOCIAL = 4,
    PUSHIO_ENGAGEMENT_METRIC_OTHER = 6,
    PUSHIO_ENGAGEMENT_METRIC_PURCHASE = 7
};
@interface PIOMCMessage : NSObject
@property NSString *messageID, *subject, *message, *iconURL, *messageCenterName, *deeplinkURL, *richMessageHTML, *richMessageURL, *readStatus;
@property NSDate *sentTimestamp, *expiryTimestamp, *readStatusTimestamp;
@property NSDictionary *customKeyValuePairs;
@end
@implementation PIOMCMessage
@end
static dispatch_block_t statusTimeout;
static void captureStatusDeadline(dispatch_time_t deadline, dispatch_queue_t queue, dispatch_block_t block) {
    assert(queue == dispatch_get_main_queue());
    assert(deadline > dispatch_time(DISPATCH_TIME_NOW, 59 * NSEC_PER_SEC));
    assert(deadline <= dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    statusTimeout = [block copy];
}
@interface PushIOManager : NSObject
@property BOOL delayRegistration;
@property BOOL useLocation;
@property NSUInteger notificationPresentationOptions;
@property id deeplinkDelegate;
@property CGFloat bannerHeight;
@property NSData *deviceToken;
@property NSUInteger tokenCalls;
@property NSUInteger conversionCalls;
@property NSMutableArray<NSNumber *> *engagementMetrics;
@property NSUInteger regionCalls;
@property NSError *messageError;
@property (getter=isMCMessageReadStatusEnabled, setter=setMCMessageReadStatusEnabled:) BOOL readTracking;
@property BOOL videoPlay, videoDismiss, rejectVideo, lastReadStatus;
@property NSInteger unreadCount;
@property NSString *countCenter, *lastReadID;
@property NSUInteger statusWrites;
@property (copy) void (^statusCompletion)(NSError *, NSString *);
- (NSInteger)getMessageCenterUnreadCount:(NSString *)center;
- (void)trackMessageCenterMessageStatus:(NSString *)messageID readStatus:(BOOL)readStatus CompletionHandler:(void (^)(NSError *, NSString *))completion;
- (BOOL)setInAppMessageVideoAutoPlay:(BOOL)enabled;
- (BOOL)setInAppMessageVideoAutoDismiss:(BOOL)enabled;
- (BOOL)getInAppMessageVideoAutoPlayStatus;
- (BOOL)getInAppMessageVideoAutoDismissStatus;
@property NSArray *messages;
@property NSString *registeredUserID;
@property BOOL rejectUserID, preferenceSaved;
@property NSUInteger categoryCalls, notificationCalls, buttonCalls, URLCalls;
@property NSArray *categories;
@property NSInteger authOptions;
@property BOOL deferAuthorization, deferRegistration, deferRichContent, throwRichContent;
@property BOOL registrationStored, waitForDeviceToken;
@property (copy) NSString *apiKey, *accountToken;
@property (copy) NSArray *registeredConfiguration;
@property NSUInteger registrationRequests, richRequests, apnsFailureCalls, presentCalls, responseCalls;
@property (copy) void (^authorizationCompletion)(NSError *, NSString *);
@property (copy) void (^registrationCompletion)(NSError *, NSString *);
@property (copy) void (^richCompletion)(NSError *, NSString *, NSString *);
@property UIButton *closeButton;
+ (instancetype)sharedInstance;
- (NSString *)getAPIKey;
- (NSString *)getAccountToken;
- (BOOL)registerApp:(NSError **)error useLocation:(BOOL)useLocation completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)deviceToken;
- (void)didFailToRegisterForRemoteNotificationsWithError:(NSError *)error;
- (void)fetchRichContentForMessage:(NSString *)messageID CompletionHandler:(void (^)(NSError *, NSString *, NSString *))completion;
- (void)fetchMessagesForMessageCenter:(NSString *)messageCenter CompletionHandler:(void (^)(NSError *, NSArray *))completion;
- (void)trackConversionEvent:(PIOConversionEvent *)event completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)trackEngagementMetric:(int)metric withProperties:(NSDictionary *)properties completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)didEnterGeoRegion:(PIOGeoRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)didExitGeoRegion:(PIOGeoRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)didEnterBeaconRegion:(PIOBeaconRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)didExitBeaconRegion:(PIOBeaconRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)registerUserID:(NSString *)userID;
- (NSString *)getUserID;
- (BOOL)setBoolPreference:(BOOL)value forKey:(NSString *)key;
- (void)registerForAllRemoteNotificationTypesWithCategories:(NSArray *)categories completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)registerForNotificationAuthorizations:(NSInteger)options categories:(NSArray *)categories completionHandler:(void (^)(NSError *, NSString *))completion;
- (void)setInAppMessageCloseButton:(UIButton *)button;
- (BOOL)openURL:(NSURL *)url options:(NSDictionary *)options;
- (BOOL)isResponsysPayload:(NSDictionary *)payload;
- (void)didReceiveRemoteNotification:(NSDictionary *)payload fetchCompletionResult:(UIBackgroundFetchResult)fetchResult fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completion;
- (BOOL)setInAppMessageBannerHeight:(CGFloat)height;
- (CGFloat)getInAppMessageBannerHeight;
- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completion;
- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response withCompletionHandler:(void (^)(void))completion;
@end
@implementation PushIOManager
- (NSInteger)getMessageCenterUnreadCount:(NSString *)center { self.countCenter = center; return self.unreadCount; }
- (void)trackMessageCenterMessageStatus:(NSString *)messageID readStatus:(BOOL)readStatus CompletionHandler:(void (^)(NSError *, NSString *))completion {
    self.statusWrites++;
    self.lastReadID = messageID;
    self.lastReadStatus = readStatus;
    self.statusCompletion = completion;
}
- (BOOL)setInAppMessageVideoAutoPlay:(BOOL)enabled { if (!self.rejectVideo) self.videoPlay = enabled; return self.videoPlay; }
- (BOOL)setInAppMessageVideoAutoDismiss:(BOOL)enabled { if (!self.rejectVideo) self.videoDismiss = enabled; return self.videoDismiss; }
- (BOOL)getInAppMessageVideoAutoPlayStatus { return self.videoPlay; }
- (BOOL)getInAppMessageVideoAutoDismissStatus { return self.videoDismiss; }
+ (instancetype)sharedInstance { static PushIOManager *sdk; static dispatch_once_t once; dispatch_once(&once, ^{ sdk = [self new]; sdk.bannerHeight = 150; }); return sdk; }
- (NSString *)getAPIKey { return self.apiKey; }
- (NSString *)getAccountToken { return self.accountToken; }
- (BOOL)registerApp:(NSError **)error useLocation:(BOOL)useLocation completionHandler:(void (^)(NSError *, NSString *))completion {
    self.registrationRequests++;
    self.registeredConfiguration = @[self.apiKey ?: (id)NSNull.null, self.accountToken ?: (id)NSNull.null];
    self.registrationStored = !self.waitForDeviceToken;
    self.useLocation = useLocation;
    self.registrationCompletion = completion;
    if (!self.deferRegistration) completion(nil, nil);
    return YES;
}
- (void)didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)deviceToken { assert([deviceToken isKindOfClass:[NSData class]]); self.deviceToken = deviceToken; self.tokenCalls++; self.registrationStored = YES; }
- (void)didFailToRegisterForRemoteNotificationsWithError:(NSError *)error { self.apnsFailureCalls++; }
- (void)fetchRichContentForMessage:(NSString *)messageID CompletionHandler:(void (^)(NSError *, NSString *, NSString *))completion {
    self.richRequests++; if (self.throwRichContent) [NSException raise:@"SyntheticRichFailure" format:@"fixture"];
    self.richCompletion = completion; if (!self.deferRichContent) completion(nil, messageID, @"content");
}
- (void)fetchMessagesForMessageCenter:(NSString *)messageCenter CompletionHandler:(void (^)(NSError *, NSArray *))completion { completion(self.messageError, self.messages); }
- (void)trackConversionEvent:(PIOConversionEvent *)event completionHandler:(void (^)(NSError *, NSString *))completion { self.conversionCalls++; completion(nil, nil); }
- (void)trackEngagementMetric:(int)metric withProperties:(NSDictionary *)properties completionHandler:(void (^)(NSError *, NSString *))completion {
    [self.engagementMetrics addObject:@(metric)];
    completion(nil, properties[@"item"]);
}
- (void)didEnterGeoRegion:(PIOGeoRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion { self.regionCalls++; completion(nil, nil); }
- (void)didExitGeoRegion:(PIOGeoRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion { self.regionCalls++; completion(nil, nil); }
- (void)didEnterBeaconRegion:(PIOBeaconRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion { self.regionCalls++; completion(nil, nil); }
- (void)didExitBeaconRegion:(PIOBeaconRegion *)region completionHandler:(void (^)(NSError *, NSString *))completion { self.regionCalls++; completion(nil, nil); }
- (void)registerUserID:(NSString *)userID { if (!self.rejectUserID) self.registeredUserID = userID; }
- (NSString *)getUserID { return self.registeredUserID; }
- (BOOL)setBoolPreference:(BOOL)value forKey:(NSString *)key { return self.preferenceSaved; }
- (void)registerForAllRemoteNotificationTypesWithCategories:(NSArray *)categories completionHandler:(void (^)(NSError *, NSString *))completion { self.categoryCalls++; self.categories = categories; completion(nil, nil); }
- (void)registerForNotificationAuthorizations:(NSInteger)options categories:(NSArray *)categories completionHandler:(void (^)(NSError *, NSString *))completion { self.categoryCalls++; self.categories = categories; self.authOptions = options; self.authorizationCompletion = completion; if (!self.deferAuthorization) completion(nil, nil); }
- (void)setInAppMessageCloseButton:(UIButton *)button { self.buttonCalls++; self.closeButton = button; }
- (BOOL)openURL:(NSURL *)url options:(NSDictionary *)options { self.URLCalls++; return [url.host isEqual:@"responsys.example"]; }
- (BOOL)isResponsysPayload:(NSDictionary *)payload { return [payload[@"responsys"] boolValue]; }
- (void)didReceiveRemoteNotification:(NSDictionary *)payload fetchCompletionResult:(UIBackgroundFetchResult)fetchResult fetchCompletionHandler:(void (^)(UIBackgroundFetchResult))completion { self.notificationCalls++; completion(fetchResult); }
- (BOOL)setInAppMessageBannerHeight:(CGFloat)height { if (height < 100 || height > 200 || !isfinite(height)) return NO; self.bannerHeight = height; return YES; }
- (CGFloat)getInAppMessageBannerHeight { return self.bannerHeight; }
- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completion { self.presentCalls++; completion(self.notificationPresentationOptions); }
- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response withCompletionHandler:(void (^)(void))completion { self.responseCalls++; completion(); }
@end
@interface NSArray (PIOConvert)
- (NSArray *)messageDictionary;
- (NSArray *)notificationCategoryArray;
- (NSString *)dateToString:(NSDate *)date;
@end
'''

CHECKS = r'''
static void drainMainQueue(void) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}
static id messageSetting(PushIOManagerFlutterPlugin *plugin, NSString *method, id arguments) {
    FlutterMethodCall *call = [FlutterMethodCall new];
    call.method = method;
    call.arguments = arguments;
    __block NSUInteger callbacks = 0;
    __block id value;
    FlutterResult result = ^(id response) { callbacks++; value = response; };
    if ([method containsString:@"InAppMessageVideo"]) {
        [plugin handleInAppVideoSetting:call withResult:result];
    } else {
        [plugin handleMessageReadStatus:call withResult:result];
    }
    assert(callbacks == 1);
    return value;
}

static void checkMessageStatusAndVideo(PushIOManagerFlutterPlugin *plugin, PushIOManager *sdk) {
    PIOMCMessage *message = [PIOMCMessage new];
    message.messageID = @"id";
    message.readStatus = @"READ";
    message.readStatusTimestamp = [NSDate dateWithTimeIntervalSince1970:1710000000];
    message.sentTimestamp = message.readStatusTimestamp;
    NSDictionary *item = [@[message] messageDictionary].firstObject;
    assert([item[@"messageID"] isEqual:@"id"]);
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
    assert([item[@"readStatus"] isEqual:@"READ"] && [item[@"readStatusTimestamp"] isEqual:item[@"sentTimestamp"]]);
    message.readStatus = nil; message.readStatusTimestamp = nil;
    item = [@[message] messageDictionary].firstObject;
    assert(!item[@"readStatus"] && !item[@"readStatusTimestamp"]);

    assert([messageSetting(plugin, @"isMCMessageReadStatusEnabled", nil) isEqual:@NO]);
    NSDictionary *read = @{@"messageID": @"one", @"status": @YES};
    assert([((FlutterError *)messageSetting(plugin, @"trackMessageCenterMessageStatus", read)).code isEqual:@"feature_disabled"]);
    assert(sdk.statusWrites == 0);
    for (NSNumber *flag in @[@YES, @NO, @YES]) {
        assert(messageSetting(plugin, @"setMCMessageReadStatusEnabled", flag) == nil);
        assert([messageSetting(plugin, @"isMCMessageReadStatusEnabled", nil) isEqual:flag]);
    }
    for (id invalid in @[@1, @"true", NSNull.null]) {
        for (NSString *name in @[@"setMCMessageReadStatusEnabled", @"setInAppMessageVideoAutoPlay", @"setInAppMessageVideoAutoDismiss"]) {
            assert([((FlutterError *)messageSetting(plugin, name, invalid)).code isEqual:@"invalid_argument"]);
        }
    }
    for (id invalid in @[[NSNull null], @{}, @{@"messageID": @"", @"status": @YES}, @{@"messageID": @"one", @"status": @1}]) {
        assert([((FlutterError *)messageSetting(plugin, @"trackMessageCenterMessageStatus", invalid)).code isEqual:@"invalid_argument"]);
    }
    assert(sdk.statusWrites == 0);
    for (id invalid in @[@"", NSNull.null]) {
        assert([((FlutterError *)messageSetting(plugin, @"getMessageCenterUnreadCount", invalid)).code isEqual:@"invalid_argument"]);
    }
    for (NSNumber *count in @[@0, @4]) {
        sdk.unreadCount = count.integerValue;
        assert([messageSetting(plugin, @"getMessageCenterUnreadCount", @"Primary") isEqual:count]);
        assert([sdk.countCenter isEqual:@"Primary"]);
    }
    sdk.unreadCount = -1;
    assert([((FlutterError *)messageSetting(plugin, @"getMessageCenterUnreadCount", @"Primary")).code isEqual:@"unread_count_error"]);

    FlutterMethodCall *call = [FlutterMethodCall new];
    call.method = @"trackMessageCenterMessageStatus"; call.arguments = read;
    __block NSUInteger callbacks = 0;
    [plugin handleMessageReadStatus:call withResult:^(id value) { assert(value == nil); callbacks++; }];
    assert(callbacks == 0 && sdk.statusWrites == 1 && sdk.lastReadStatus && [sdk.lastReadID isEqual:@"one"]);
    dispatch_block_t firstDeadline = statusTimeout;
    void (^firstCompletion)(NSError *, NSString *) = sdk.statusCompletion;
    NSDictionary *unread = @{@"messageID": @"two", @"status": @NO};
    assert([((FlutterError *)messageSetting(plugin, call.method, unread)).code isEqual:@"message_status_in_progress"]);
    assert(sdk.statusWrites == 1);
    firstCompletion(nil, @"recorded"); drainMainQueue();
    assert(callbacks == 1);
    call.arguments = unread;
    [plugin handleMessageReadStatus:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"42"]); callbacks++; }];
    assert(!sdk.lastReadStatus && [sdk.lastReadID isEqual:@"two"] && sdk.statusWrites == 2);
    firstDeadline(); firstCompletion(nil, @"late"); drainMainQueue(); assert(callbacks == 1);
    NSError *error = [NSError errorWithDomain:@"status" code:42 userInfo:nil];
    sdk.statusCompletion(error, nil); sdk.statusCompletion(nil, @"duplicate"); drainMainQueue(); assert(callbacks == 2);
    [plugin handleMessageReadStatus:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"callback_timeout"]); callbacks++; }];
    statusTimeout(); sdk.statusCompletion(nil, @"late"); drainMainQueue(); assert(callbacks == 3);

    for (NSNumber *flag in @[@YES, @NO]) {
        NSNumber *other = flag.boolValue ? @NO : @YES;
        assert(messageSetting(plugin, @"setInAppMessageVideoAutoPlay", flag) == nil);
        assert(messageSetting(plugin, @"setInAppMessageVideoAutoDismiss", other) == nil);
        assert([messageSetting(plugin, @"getInAppMessageVideoAutoPlayStatus", nil) isEqual:flag]);
        assert([messageSetting(plugin, @"getInAppMessageVideoAutoDismissStatus", nil) isEqual:other]);
    }
    sdk.rejectVideo = YES;
    assert([((FlutterError *)messageSetting(plugin, @"setInAppMessageVideoAutoPlay", @YES)).code isEqual:@"video_setting_error"]);
#else
    assert(!item[@"readStatus"] && !item[@"readStatusTimestamp"]);
    assert([((FlutterError *)messageSetting(plugin, @"getMessageCenterUnreadCount", @"Primary")).code isEqual:@"unsupported_operation"]);
    assert([((FlutterError *)messageSetting(plugin, @"setInAppMessageVideoAutoPlay", @YES)).code isEqual:@"unsupported_operation"]);
#endif
}

int main(void) {
    @autoreleasepool {
        id previousInterception = [[NSUserDefaults standardUserDefaults] objectForKey:@"PIODeeplinkHandler"];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"PIODeeplinkHandler"];
        PushIOManagerFlutterPlugin *plugin = [PushIOManagerFlutterPlugin new];
        PushIOManager *sdk = [PushIOManager sharedInstance];
        FlutterMethodCall *call = [FlutterMethodCall new];
        checkMessageStatusAndVideo(plugin, sdk);
        sdk.engagementMetrics = [NSMutableArray new];
        for (int metric = 8; metric <= 13; metric++) {
            call.arguments = @{@"metric": @(metric)};
            __block NSUInteger replies = 0;
            [plugin trackEngagement:call withResult:^(id result) {
                assert([result isKindOfClass:FlutterError.class] && [((FlutterError *)result).code isEqual:@"invalid_metric"]);
                replies++;
            }];
            assert(replies == 1 && sdk.engagementMetrics.count == 0);
        }
        NSArray *supportedMetrics = @[@0, @1, @2, @3, @4, @6, @7];
        for (NSNumber *metric in supportedMetrics) {
            call.arguments = @{@"metric": metric, @"properties": @{@"item": @"qa"}};
            __block NSUInteger replies = 0;
            [plugin trackEngagement:call withResult:^(id result) {
                assert([result isEqual:@"qa"]);
                replies++;
            }];
            assert(replies == 1);
        }
        assert([sdk.engagementMetrics isEqual:supportedMetrics]);
        for (NSNumber *flag in @[@NO, @YES]) {
            call.arguments = flag;
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            [plugin registerApp:call withResult:^(id response) { assert(response == nil); dispatch_semaphore_signal(done); }];
            assert(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
            assert(sdk.useLocation == flag.boolValue);
        }
        NSDictionary *geo = @{@"geofenceId": @"g", @"geofenceName": @"geo", @"deviceSpeed": @55.0, @"deviceBearing": @20.0, @"dwellTime": NSNull.null, @"extra": NSNull.null};
        PIOGeoRegion *region = [geo geoRegion];
        assert(region.speed == 55 && region.bearing == 20 && region.dwellTime == 0 && region.extra == nil);
        region = [@{@"deviceSpeed": @0, @"deviceBearing": NSNull.null, @"dwellTime": @0} geoRegion];
        assert(region && region.speed == 0 && region.bearing == 0 && region.dwellTime == 0);
        assert([@{@"deviceSpeed": @"fast"} geoRegion] == nil);
        PIOBeaconRegion *beacon = [@{@"beaconId": @"b", @"beaconName": @"beacon", @"beaconProximity": @"Near", @"iBeaconMajor": NSNull.null, @"iBeaconMinor": NSNull.null, @"dwellTime": NSNull.null, @"extra": NSNull.null, @"eddyStoneId1": @"e1"} beaconRegion];
        assert([beacon.proximity isEqual:@"Near"] && beacon.iBeaconMajor == 0 && beacon.iBeaconMinor == 0 && beacon.dwellTime == 0 && beacon.extra == nil && [beacon.eddyStoneId1 isEqual:@"e1"]);
        beacon = [@{@"iBeaconMajor": @12, @"iBeaconMinor": @34, @"dwellTime": @5} beaconRegion];
        assert(beacon.iBeaconMajor == 12 && beacon.iBeaconMinor == 34 && beacon.dwellTime == 5);
        NSDictionary *validEvent = @{@"orderId": @"o", @"orderTotal": @0, @"orderQuantity": NSNull.null, @"conversionType": @7, @"customProperties": NSNull.null};
        PIOConversionEvent *event = [validEvent conversionEvent];
        assert(event && event.orderTotal == 0 && event.orderQuantity == 0 && event.customProperties.count == 0);
        for (NSString *key in @[@"orderId", @"orderTotal", @"conversionType"]) {
            NSMutableDictionary *invalid = [validEvent mutableCopy]; invalid[key] = NSNull.null;
            assert([invalid conversionEvent] == nil);
            call.arguments = invalid; __block id response; __block int replies = 0;
            [plugin trackConversionEvent:call withResult:^(id result) { response = result; replies++; }];
            assert(replies == 1 && [response isKindOfClass:[FlutterError class]] && sdk.conversionCalls == 0);
        }
        call.arguments = validEvent;
        [plugin trackConversionEvent:call withResult:^(id result) { assert(result == nil); }];
        assert(sdk.conversionCalls == 1);
        NSArray *selectors = @[@"didEnterGeoRegion:withResult:", @"didExitGeoRegion:withResult:", @"didEnterBeaconRegion:withResult:", @"didExitBeaconRegion:withResult:"];
        for (id invalid in @[@{@"dwellTime": @"bad"}, @{@"extra": @1}, NSNull.null]) {
            call.arguments = invalid;
            for (NSString *name in selectors) {
                __block int replies = 0;
                FlutterResult result = ^(id response) { assert([response isKindOfClass:[FlutterError class]]); replies++; };
                IMP implementation = [plugin methodForSelector:NSSelectorFromString(name)];
                ((void (*)(id, SEL, FlutterMethodCall *, FlutterResult))implementation)(plugin, NSSelectorFromString(name), call, result);
                assert(replies == 1 && sdk.regionCalls == 0);
            }
        }
        call.arguments = @"00fF7a";
        __block int tokenReplies = 0;
        [plugin setDeviceToken:call withResult:^(id response) { assert(response == nil); tokenReplies++; }];
        const unsigned char expected[] = {0x00, 0xff, 0x7a};
        assert(tokenReplies == 1 && sdk.tokenCalls == 1 && [sdk.deviceToken isEqual:[NSData dataWithBytes:expected length:sizeof(expected)]]);
        for (id invalid in @[@"", @"0", @"gg", @"0g", @"ff ff", @"0x12", NSNull.null, @1]) {
            call.arguments = invalid; __block int replies = 0;
            [plugin setDeviceToken:call withResult:^(id response) { assert([response isKindOfClass:[FlutterError class]]); assert([((FlutterError *)response).code isEqual:@"invalid_device_token"]); replies++; }];
            assert(replies == 1 && sdk.tokenCalls == 1);
        }
        sdk.messageError = [NSError errorWithDomain:@"message_center" code:42 userInfo:@{NSLocalizedDescriptionKey: @"Message Center is disabled"}];
        call.arguments = @"Primary"; __block int replies = 0;
        [plugin fetchMessagesForMessageCenter:call withResult:^(id response) { assert([response isKindOfClass:[FlutterError class]]); assert([((FlutterError *)response).code isEqual:@"42"]); replies++; }];
        assert(replies == 1);
        sdk.messageError = nil; sdk.messages = @[];
        [plugin fetchMessagesForMessageCenter:call withResult:^(id response) { assert([response isEqual:@[]]); }];

        call.arguments = @"test-user";
        [plugin registerUserId:call withResult:^(id response) { assert(response == nil); }];
        assert([sdk.registeredUserID isEqual:@"test-user"]);
        call.arguments = NSNull.null;
        [plugin registerUserId:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.registeredUserID == nil);
        sdk.rejectUserID = YES;
        call.arguments = @"rejected-user";
        [plugin registerUserId:call withResult:^(id response) { assert([response isKindOfClass:FlutterError.class]); }];
        sdk.rejectUserID = NO;
        call.arguments = @{@"key": @"offers", @"value": @NO};
        for (NSNumber *saved in @[@NO, @YES]) {
            sdk.preferenceSaved = saved.boolValue; __block int replies = 0;
            [plugin setBooleanPreference:call withResult:^(id response) {
                assert(saved.boolValue ? response == nil : [response isKindOfClass:FlutterError.class]); replies++;
            }];
            assert(replies == 1);
        }

        NSDictionary *button = @{@"id": @"open", @"action": @"FG", @"label": @"Open"};
        NSDictionary *category = @{@"orcl_category": @"offers", @"orcl_btns": @[button]};
        PIONotificationCategory *nativeCategory = [category notificationCategory];
        PIONotificationAction *nativeAction = nativeCategory.actions.firstObject;
        assert([nativeCategory.identifier isEqual:@"offers"] && [nativeAction.identifier isEqual:@"open"] &&
               [nativeAction.title isEqual:@"Open"] && nativeAction.isForeground && !nativeAction.isDestructive);
        assert(([@{@"orcl_category": @"empty", @"orcl_btns": NSNull.null} notificationCategory].actions.count == 0));
        assert([@{@"orcl_category": @"empty"} notificationCategory].actions.count == 0);
        NSMutableArray *invalidCategories = [NSMutableArray arrayWithArray:@[
            NSNull.null, @1, @{@"orcl_category": @"offers", @"orcl_btns": @1},
            @{@"orcl_category": @"offers", @"orcl_btns": @[NSNull.null]}]];
        for (id invalid in @[NSNull.null, @"", @1]) {
            [invalidCategories addObject:@{@"orcl_category": invalid, @"orcl_btns": @[]}];
            for (NSString *field in @[@"id", @"label", @"action"]) {
                NSMutableDictionary *invalidButton = [button mutableCopy]; invalidButton[field] = invalid;
                [invalidCategories addObject:@{@"orcl_category": @"offers", @"orcl_btns": @[invalidButton]}];
            }
        }
        for (id invalid in invalidCategories) {
            NSArray *categories = @[category, invalid];
            assert([categories notificationCategoryArray] == nil);
            for (NSString *selector in @[@"registerForAllRemoteNotificationTypesWithCategories:withResult:", @"registerForNotificationAuthorizations:withResult:"]) {
                call.arguments = [selector hasPrefix:@"registerForNotificationAuthorizations"] ? (id)@{@"authOptions": @7, @"categories": categories} : categories;
                __block int replies = 0;
                FlutterResult result = ^(id response) { assert([response isKindOfClass:FlutterError.class]); replies++; };
                IMP implementation = [plugin methodForSelector:NSSelectorFromString(selector)];
                ((void (*)(id, SEL, FlutterMethodCall *, FlutterResult))implementation)(plugin, NSSelectorFromString(selector), call, result);
                assert(replies == 1 && sdk.categoryCalls == 0);
            }
        }
        call.arguments = @[category];
        [plugin registerForAllRemoteNotificationTypesWithCategories:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.categoryCalls == 1 && sdk.categories.count == 1);
        call.arguments = @{@"authOptions": @7, @"categories": @[category]};
        [plugin registerForNotificationAuthorizations:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.categoryCalls == 2 && sdk.categories.count == 1);
        call.arguments = NSNull.null;
        [plugin registerForAllRemoteNotificationTypesWithCategories:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.categoryCalls == 3 && sdk.categories == nil);

        NSDictionary *titleOnly = @{@"title": @"Close", @"width": NSNull.null, @"height": NSNull.null, @"titleColor": NSNull.null};
        UIButton *closeButton = [titleOnly customCloseButton];
        assert(closeButton.frame.size.width == 44 && closeButton.frame.size.height == 44 && closeButton.titleColor.alpha == 1);
        call.arguments = titleOnly;
        [plugin setInAppCustomCloseButton:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.buttonCalls == 1);
        NSMutableArray *invalidButtons = [NSMutableArray arrayWithArray:@[@{}, @{@"imageName": @"missing"}, @{@"title": @1}]];
        for (NSString *field in @[@"width", @"height"]) {
            for (id value in @[@0, @-1, @(INFINITY), @(NAN), @"wide"]) {
                NSMutableDictionary *invalid = [titleOnly mutableCopy]; invalid[field] = value; [invalidButtons addObject:invalid];
            }
        }
        for (NSString *field in @[@"titleColor", @"backgroundColor"]) {
            for (id value in @[@"", @"12", @"#GGG", @"#12345", @"12#3456", @1]) {
                NSMutableDictionary *invalid = [titleOnly mutableCopy]; invalid[field] = value; [invalidButtons addObject:invalid];
            }
        }
        for (NSDictionary *invalid in invalidButtons) {
            assert([invalid customCloseButton] == nil); call.arguments = invalid; __block int replies = 0;
            [plugin setInAppCustomCloseButton:call withResult:^(id response) { assert([response isKindOfClass:FlutterError.class]); replies++; }];
            assert(replies == 1 && sdk.buttonCalls == 1);
        }
        for (NSString *color in @[@"#abc", @"#Fabc", @"AABBCC", @"#FFAABBCC"]) {
            UIButton *button = [@{@"title": @"Close", @"width": @72, @"height": @40, @"titleColor": color} customCloseButton];
            assert(button.frame.size.width == 72 && button.frame.size.height == 40 && button.titleColor.alpha == 1);
            assert(fabs(button.titleColor.red - 170.0 / 255) < 0.0001);
        }
        assert([@{@"imageName": @"test-close"} customCloseButton].image != nil);

        NSURL *unrelatedURL = [NSURL URLWithString:@"https://other.example/route"];
        NSURL *responsysURL = [NSURL URLWithString:@"https://responsys.example/pub/acc"];
        assert(![plugin application:nil openURL:unrelatedURL options:@{}]);
        assert([plugin application:nil openURL:responsysURL options:@{}]);
        assert(![plugin application:nil openURL:nil options:@{}]);
        NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:@"com.example.handoff"];
        NSUInteger callsBeforeActivity = sdk.URLCalls;
        assert(![plugin application:nil continueUserActivity:activity restorationHandler:nil]);
        assert(![plugin scene:nil continueUserActivity:activity]);
        assert(sdk.URLCalls == callsBeforeActivity);
        activity = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
        assert(![plugin scene:nil continueUserActivity:activity]);
        activity.webpageURL = unrelatedURL;
        assert(![plugin scene:nil continueUserActivity:activity]);
        activity.webpageURL = responsysURL;
        assert([plugin scene:nil continueUserActivity:activity]);
        assert(![plugin scene:nil willConnectToSession:nil options:nil]);
        UISceneConnectionOptions *options = [UISceneConnectionOptions new];
        assert(![plugin scene:nil willConnectToSession:nil options:options]);
        UIOpenURLContext *context = [UIOpenURLContext new]; context.URL = unrelatedURL;
        options.URLContexts = [NSSet setWithObject:context];
        assert(![plugin scene:nil willConnectToSession:nil options:options]);
        context.URL = responsysURL;
        assert([plugin scene:nil willConnectToSession:nil options:options]);
        options.URLContexts = nil; options.userActivities = [NSSet setWithObject:activity];
        assert([plugin scene:nil willConnectToSession:nil options:options]);
        activity.webpageURL = unrelatedURL;
        assert(![plugin scene:nil willConnectToSession:nil options:options]);
        __block int completions = 0;
        assert(![plugin application:nil didReceiveRemoteNotification:@{@"other_provider": @YES} fetchCompletionHandler:^(UIBackgroundFetchResult result) { completions++; }]);
        assert(sdk.notificationCalls == 0 && completions == 0);
        assert([plugin application:nil didReceiveRemoteNotification:@{@"responsys": @YES} fetchCompletionHandler:^(UIBackgroundFetchResult result) { completions++; }]);
        assert(sdk.notificationCalls == 1 && completions == 1);
        NSData *shortToken = [NSData dataWithBytes:expected length:sizeof(expected)];
        [plugin application:nil didRegisterForRemoteNotificationsWithDeviceToken:shortToken];
        assert([sdk.deviceToken isEqual:shortToken]);

        // Flutter stops at a handler's YES; scene connection passes nil options to later handlers.
        FallbackPlugin *fallback = [FallbackPlugin new];
        NSArray *delegates = @[plugin, fallback];
        for (NSURL *url in @[unrelatedURL, responsysURL]) {
            for (id delegate in delegates) {
                if ([delegate application:nil openURL:url options:@{}]) break;
            }
        }
        assert(fallback.URLCalls == 1);
        for (NSURL *url in @[unrelatedURL, responsysURL]) {
            activity.webpageURL = url;
            for (id delegate in delegates) {
                if ([delegate scene:nil continueUserActivity:activity]) break;
            }
            BOOL handled = NO;
            for (id delegate in delegates) {
                if ([delegate scene:nil willConnectToSession:nil options:(handled ? nil : options)]) handled = YES;
            }
            assert(fallback.receivedOptions == ([url isEqual:unrelatedURL] ? options : nil));
        }
        assert(fallback.activityCalls == 1);
        NSUInteger notificationsBeforeFallback = sdk.notificationCalls;
        for (id delegate in delegates) {
            if ([delegate application:nil didReceiveRemoteNotification:@{@"other_provider": @YES} fetchCompletionHandler:^(UIBackgroundFetchResult result) { completions++; }]) break;
        }
        assert(fallback.notificationCalls == 1 && sdk.notificationCalls == notificationsBeforeFallback && completions == 2);

        UIOpenURLContext *otherContext = [UIOpenURLContext new]; otherContext.URL = unrelatedURL;
        context.URL = responsysURL;
        NSSet *mixedContexts = [NSSet setWithObjects:context, otherContext, nil];
        NSUInteger fallbackURLCalls = fallback.URLCalls;
        for (id delegate in delegates) {
            if ([delegate scene:nil openURLContexts:mixedContexts]) break;
        }
        assert(fallback.URLCalls == fallbackURLCalls + 1);
        options.URLContexts = mixedContexts; options.userActivities = nil;
        BOOL handled = NO;
        for (id delegate in delegates) {
            if ([delegate scene:nil willConnectToSession:nil options:(handled ? nil : options)]) handled = YES;
        }
        assert(fallback.receivedOptions == options);
        options.URLContexts = [NSSet setWithObject:context];
        activity.webpageURL = unrelatedURL;
        options.userActivities = [NSSet setWithObject:activity];
        assert(![plugin scene:nil willConnectToSession:nil options:options]);
        activity.webpageURL = responsysURL;
        assert([plugin scene:nil willConnectToSession:nil options:options]);

        for (id height in @[@50, @99, @201, @(NAN), @(INFINITY), NSNull.null]) {
            call.arguments = height;
            CGFloat previousHeight = sdk.bannerHeight;
            __block NSUInteger replies = 0;
            [plugin setInAppMessageBannerHeight:call withResult:^(id response) {
                assert([response isKindOfClass:FlutterError.class]);
                assert([((FlutterError *)response).code isEqual:@"invalid_banner_height"]);
                replies++;
            }];
            assert(replies == 1 && sdk.bannerHeight == previousHeight);
        }
        for (NSNumber *height in @[@100, @150, @200]) {
            call.arguments = height;
            __block NSUInteger replies = 0;
            [plugin setInAppMessageBannerHeight:call withResult:^(id response) { assert(response == nil); replies++; }];
            assert(replies == 1 && sdk.bannerHeight == height.doubleValue);
        }

        Registrar *first = [Registrar new], *second = [Registrar new];
        [PushIOManagerFlutterPlugin registerWithRegistrar:first];
        PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
        assert(first.plugin == first.publishedPlugin && first.plugin != shared);
        assert(first.applicationDelegate == shared);
        assert([UNUserNotificationCenter currentNotificationCenter].delegate == shared);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIOMessageCenterUpdateNotification object:@[@"Primary"]];
        assert(first.channel.methods.count == 1);
        [PushIOManagerFlutterPlugin registerWithRegistrar:second];
        assert(second.plugin == second.publishedPlugin && first.plugin != second.plugin);
        assert(second.applicationDelegate == nil);
        NSUInteger tokenCalls = sdk.tokenCalls;
        for (Registrar *registrar in @[first, second]) {
            [registrar.applicationDelegate application:nil didRegisterForRemoteNotificationsWithDeviceToken:shortToken];
        }
        assert(sdk.tokenCalls == tokenCalls + 1);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIOMessageCenterUpdateNotification object:@[@"Offers"]];
        assert(first.channel.methods.count == 2 && second.channel.methods.count == 1);
        call.arguments = @YES;
        [first.plugin setInterceptDeepLink:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.deeplinkDelegate == shared);
        assert([sdk.deeplinkDelegate handleOpenURL:responsysURL]);
        assert(first.channel.methods.count == 3 && second.channel.methods.count == 2);
        assert([first.channel.methods.lastObject isEqual:@"setNotificationDeepLinkHandler"]);
        assert([second.channel.payloads.lastObject isEqual:responsysURL.absoluteString]);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIORsysWebURLResolvedNotification object:nil
            userInfo:@{PIOResolvedDeeplinkURL: @"app://offer", PIORequestedWebURLIsPubWebType: @YES}];
        drainMainQueue();
        assert(first.channel.methods.count == 4 && second.channel.methods.count == 3);
        assert([first.channel.methods.lastObject isEqual:@"setIAMUrlResolveLinkHandler"]);
        [first.publishedPlugin detachFromEngineForRegistrar:first];
        assert(first.channel.handlerRemoved);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIOMessageCenterUpdateNotification object:@[@"Primary"]];
        assert(first.channel.methods.count == 4 && second.channel.methods.count == 4);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIORsysWebURLResolvedNotification object:nil userInfo:@{}];
        [second.publishedPlugin detachFromEngineForRegistrar:second];
        Registrar *replacement = [Registrar new];
        [PushIOManagerFlutterPlugin registerWithRegistrar:replacement];
        drainMainQueue();
        assert(first.channel.methods.count == 4 && second.channel.methods.count == 4);
        assert(replacement.channel.methods.count == 0);
        [[NSNotificationCenter defaultCenter] postNotificationName:PIOMessageCenterUpdateNotification object:@[@"Primary"]];
        assert(replacement.channel.methods.count == 1 && second.channel.methods.count == 4);
        call.arguments = @NO;
        [replacement.plugin setInterceptDeepLink:call withResult:^(id response) { assert(response == nil); }];
        assert(sdk.deeplinkDelegate == nil && ![shared handleOpenURL:responsysURL]);
        [replacement.publishedPlugin detachFromEngineForRegistrar:replacement];
        call.arguments = @YES;
        [shared setInterceptDeepLink:call withResult:^(id response) { assert(response == nil); }];
        assert(![sdk.deeplinkDelegate handleOpenURL:responsysURL]);
        __weak id releasedPlugin;
        @autoreleasepool {
            Registrar *temporary = [Registrar new];
            [PushIOManagerFlutterPlugin registerWithRegistrar:temporary];
            releasedPlugin = temporary.plugin;
        }
        assert(releasedPlugin == nil && shared.engineInstances.allObjects.count == 0);
        if (previousInterception) [[NSUserDefaults standardUserDefaults] setObject:previousInterception forKey:@"PIODeeplinkHandler"];
        else [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"PIODeeplinkHandler"];
        puts("PASS: bridge conversions, notification validation, identity/preference failures, close buttons, lifecycle ownership, mixed URL batches, engine callback lifetime, rejected banner heights, token forwarding without logging");
    }
    return 0;
}
'''


ASYNC_CHECKS = r'''
static void checkAsyncOperations(void) {
    PushIOManager *sdk = [PushIOManager sharedInstance];
    PushIOManagerFlutterPlugin *shared = [PushIOManagerFlutterPlugin sharedInstance];
    Registrar *a = [Registrar new], *b = [Registrar new];
    [PushIOManagerFlutterPlugin registerWithRegistrar:a];
    [PushIOManagerFlutterPlugin registerWithRegistrar:b];
    FlutterMethodCall *call = [FlutterMethodCall new];
    NSError *failure = [NSError errorWithDomain:@"SyntheticAPNs" code:53 userInfo:nil];
    __block NSUInteger first = 0, second = 0, joined = 0;
    sdk.deferAuthorization = YES;
    [a.plugin registerForAllRemoteNotificationTypes:call withResult:^(id value) { assert([value isEqual:@"token"]); first++; }];
    assert(first == 0 && sdk.authOptions == 15);
    NSUInteger requests = sdk.categoryCalls;
    [b.plugin registerForAllRemoteNotificationTypes:call withResult:^(id value) { assert([value isEqual:@"token"]); joined++; }];
    assert(joined == 0 && sdk.categoryCalls == requests);
    call.arguments = @[@1];
    [b.plugin registerForAllRemoteNotificationTypesWithCategories:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"invalid_argument"]); second++; }];
    call.arguments = @{@"authOptions": @7};
    [b.plugin registerForNotificationAuthorizations:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"authorization_in_progress"]); second++; }];
    assert(second == 2 && sdk.categoryCalls == requests);
    void (^oldAuth)(NSError *, NSString *) = sdk.authorizationCompletion;
    oldAuth(nil, @"token"); oldAuth(nil, @"again"); assert(first == 1 && joined == 1);
    second = 0;
    [b.plugin registerForNotificationAuthorizations:call withResult:^(id value) { assert([value isEqual:@"current"]); second++; }];
    assert(sdk.authOptions == 7);
    oldAuth(failure, nil); assert(second == 0);
    sdk.authorizationCompletion(nil, @"current"); assert(second == 1);
    call.arguments = @[@{@"orcl_category": @"offers", @"orcl_btns": @[@{@"id": @"open", @"label": @"Open", @"action": @"FG"}]}];
    first = 0;
    [a.plugin registerForAllRemoteNotificationTypesWithCategories:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); first++; }];
    assert(sdk.authOptions == 15 && sdk.categories.count == 1);
    sdk.authorizationCompletion(failure, nil); sdk.authorizationCompletion(failure, nil); assert(first == 1);

    sdk.deferRegistration = YES;
    for (NSNumber *delay in @[@NO, @YES]) {
        call.arguments = delay;
        [a.plugin setDelayRegistration:call withResult:^(id value) { assert(value == nil); }];
        call.arguments = @NO;
        int64_t expectedSeconds = delay.boolValue ? 10 : 5;
        dispatch_semaphore_t finished = dispatch_semaphore_create(0);
        __block NSUInteger replies = 0;
        NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
        [a.plugin registerApp:call withResult:^(id value) {
            assert(NSProcessInfo.processInfo.systemUptime - start >= expectedSeconds);
            assert([value isKindOfClass:FlutterError.class]);
            FlutterError *error = value;
            assert([error.code isEqualToString:@"registration_failed"]);
            assert([error.details[@"reason"] isEqualToString:@"callback_timeout"]);
            replies++;
            dispatch_semaphore_signal(finished);
        }];
        assert(dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, (expectedSeconds + 2) * NSEC_PER_SEC)) == 0);
        sdk.registrationCompletion(nil, @"late registration success");
        assert(replies == 1 && shared.pendingOperations[@"registration"] == nil);
    }
    sdk.delayRegistration = NO;

    // APNs failure completes authorization and token-waiting app registration.
    sdk.deferRegistration = YES; sdk.waitForDeviceToken = YES;
    first = 0; second = 0; joined = 0; call.arguments = @NO;
    NSUInteger registrations = sdk.registrationRequests;
    [a.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); first++; }];
    [b.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); joined++; }];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(first == 0 && joined == 0 && sdk.registrationRequests == registrations + 1);
    void (^oldRegistration)(NSError *, NSString *) = sdk.registrationCompletion;
    call.arguments = @{@"authOptions": @7};
    [b.plugin registerForNotificationAuthorizations:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); second++; }];
    oldAuth = sdk.authorizationCompletion;
    [shared application:nil didFailToRegisterForRemoteNotificationsWithError:failure];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(first == 1 && second == 1 && joined == 1 && sdk.apnsFailureCalls == 1);
    oldAuth(nil, @"late"); oldRegistration(nil, nil); assert(first == 1 && second == 1 && joined == 1);

    // An unrelated APNs refresh failure must not fail a stored backend request.
    sdk.waitForDeviceToken = NO; first = 0; joined = 0; call.arguments = @NO;
    sdk.apiKey = @"fixture-key"; sdk.accountToken = @"fixture-account";
    registrations = sdk.registrationRequests;
    [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"stored-success"]); first++; }];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(sdk.registrationRequests == registrations + 1 && sdk.registrationStored);
    [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"stored-success"]); first++; }];
    [b.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"stored-success"]); joined++; }];
    [shared application:nil didFailToRegisterForRemoteNotificationsWithError:failure];
    dispatch_sync(shared.registrationQueue, ^{});
    oldRegistration(nil, @"stale");
    assert(first == 0 && joined == 0 && sdk.registrationRequests == registrations + 1);
    sdk.registrationCompletion(nil, @"stored-success"); sdk.registrationCompletion(failure, nil);
    assert(first == 2 && joined == 1);

    NSArray *firstConfiguration = @[@"fixture-key", @"fixture-account"];
    NSArray *nextRequests = @[@[@NO, @[@"other-key", @"fixture-account"]],
                              @[@NO, @[@"fixture-key", @"other-account"]],
                              @[@YES, firstConfiguration]];
    for (NSArray *nextRequest in nextRequests) {
        NSArray *nextConfiguration = nextRequest[1];
        first = second = joined = 0;
        registrations = sdk.registrationRequests;
        sdk.apiKey = firstConfiguration[0]; sdk.accountToken = firstConfiguration[1];
        call.arguments = @NO;
        [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"first-configuration"]); first++; }];
        dispatch_sync(shared.registrationQueue, ^{});
        assert([sdk.registeredConfiguration isEqual:firstConfiguration] && !sdk.useLocation);
        oldRegistration = sdk.registrationCompletion;
        sdk.apiKey = nextConfiguration[0]; sdk.accountToken = nextConfiguration[1];
        call.arguments = nextRequest[0];
        [b.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"next-configuration"]); second++; }];
        [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"next-configuration"]); joined++; }];
        dispatch_sync(shared.registrationQueue, ^{});
        assert(first == 0 && second == 0 && joined == 0 && sdk.registrationRequests == registrations + 1);
        oldRegistration(nil, @"first-configuration");
        drainMainQueue();
        dispatch_sync(shared.registrationQueue, ^{});
        assert(first == 1 && second == 0 && joined == 0 && sdk.registrationRequests == registrations + 2);
        assert([sdk.registeredConfiguration isEqual:nextConfiguration] && sdk.useLocation == [nextRequest[0] boolValue]);
        oldRegistration(failure, nil);
        sdk.registrationCompletion(nil, @"next-configuration");
        sdk.registrationCompletion(failure, nil);
        assert(first == 1 && second == 1 && joined == 1);
    }

    first = second = joined = 0;
    __block NSUInteger detached = 0;
    registrations = sdk.registrationRequests;
    sdk.apiKey = firstConfiguration[0]; sdk.accountToken = firstConfiguration[1];
    call.arguments = @NO;
    [a.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); first++; }];
    dispatch_sync(shared.registrationQueue, ^{});
    sdk.apiKey = @"stale-key";
    [b.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"engine_detached"]); detached++; }];
    [a.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"registration_configuration_changed"]); second++; }];
    sdk.apiKey = firstConfiguration[0];
    [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"latest-configuration"]); joined++; }];
    [b.plugin detachFromEngineForRegistrar:b];
    assert(first == 0 && second == 0 && joined == 0 && detached == 1 && sdk.registrationRequests == registrations + 1);
    sdk.registrationCompletion(failure, nil);
    for (NSUInteger attempt = 0; attempt < 20 && sdk.registrationRequests < registrations + 2; attempt++) {
        drainMainQueue();
        dispatch_sync(shared.registrationQueue, ^{});
    }
    assert(first == 1 && second == 1 && joined == 0 && detached == 1 && sdk.registrationRequests == registrations + 2);
    assert([sdk.registeredConfiguration isEqual:firstConfiguration]);
    sdk.registrationCompletion(nil, @"latest-configuration");
    assert(joined == 1 && detached == 1 && shared.pendingOperations[@"registration"] == nil);
    b = [Registrar new]; [PushIOManagerFlutterPlugin registerWithRegistrar:b];

    // A token-waiting request transitions to backend work without remaining APNs-owned.
    sdk.waitForDeviceToken = YES; first = 0; call.arguments = @NO;
    [a.plugin registerApp:call withResult:^(id value) { assert([value isEqual:@"after-token"]); first++; }];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(shared.pendingOperations[@"registration"].waitingForAPNs);
    [shared application:nil didRegisterForRemoteNotificationsWithDeviceToken:[NSData dataWithBytes:"t" length:1]];
    assert(sdk.registrationStored && !shared.pendingOperations[@"registration"].waitingForAPNs);
    [shared application:nil didFailToRegisterForRemoteNotificationsWithError:failure];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(first == 0);
    sdk.registrationCompletion(nil, @"after-token"); sdk.registrationCompletion(failure, nil);
    assert(first == 1); sdk.waitForDeviceToken = NO;

    first = 0; joined = 0; registrations = sdk.registrationRequests;
    [a.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"engine_detached"]); first++; }];
    [b.plugin registerApp:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); joined++; }];
    dispatch_sync(shared.registrationQueue, ^{});
    assert(first == 0 && joined == 0 && sdk.registrationRequests == registrations + 1);
    [a.plugin detachFromEngineForRegistrar:a];
    assert(first == 1 && joined == 0);
    sdk.registrationCompletion(failure, nil); sdk.registrationCompletion(nil, @"late");
    assert(first == 1 && joined == 1 && shared.pendingOperations[@"registration"] == nil);
    a = [Registrar new]; [PushIOManagerFlutterPlugin registerWithRegistrar:a];

    // Detach cancels the result, but reserves its SDK slot until completion.
    first = 0; call.arguments = @{@"authOptions": @7};
    [a.plugin registerForNotificationAuthorizations:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"engine_detached"]); first++; }];
    oldAuth = sdk.authorizationCompletion;
    [a.plugin detachFromEngineForRegistrar:a]; assert(first == 1);
    requests = sdk.categoryCalls;
    call.arguments = @{@"authOptions": @8};
    [b.plugin registerForNotificationAuthorizations:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"authorization_in_progress"]); }];
    assert(sdk.categoryCalls == requests); oldAuth(nil, @"cancelled");
    second = 0;
    [b.plugin registerForNotificationAuthorizations:call withResult:^(id value) { second++; }];
    oldAuth(nil, @"stale"); assert(second == 0);
    sdk.authorizationCompletion(nil, @"current"); assert(second == 1);
    a = [Registrar new]; [PushIOManagerFlutterPlugin registerWithRegistrar:a];

    sdk.deferRichContent = YES; requests = sdk.richRequests;
    for (id invalid in @[@"", NSNull.null]) {
        call.arguments = invalid; __block NSUInteger replies = 0;
        [a.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"invalid_message_id"]); replies++; }];
        assert(replies == 1 && sdk.richRequests == requests);
    }
    first = 0; second = 0; call.arguments = @"first";
    [a.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([value[@"messageID"] isEqual:@"first"] && [value[@"richContent"] isEqual:@"body"]); first++; }];
    void (^oldRich)(NSError *, NSString *, NSString *) = sdk.richCompletion;
    call.arguments = @"second";
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"rich_content_in_progress"]); second++; }];
    assert(first == 0 && second == 1 && sdk.richRequests == requests + 1);
    oldRich(nil, @"other", @"wrong"); assert(first == 0);
    oldRich(nil, @"first", @"body"); oldRich(nil, @"first", @"repeat"); assert(first == 1);
    second = 0;
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"53"]); second++; }];
    oldRich(nil, @"first", @"stale"); assert(second == 0);
    sdk.richCompletion(failure, nil, nil); assert(second == 1);
    call.arguments = @"retry"; second = 0;
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([value[@"messageID"] isEqual:@"retry"] && value[@"richContent"] == nil); second++; }];
    sdk.richCompletion(nil, @"retry", nil); assert(second == 1);
    sdk.throwRichContent = YES; __block NSUInteger thrown = 0;
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"rich_content_failed"]); thrown++; }];
    assert(thrown == 1); sdk.throwRichContent = NO;
    call.arguments = @"detached"; first = 0;
    [a.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"engine_detached"]); first++; }];
    oldRich = sdk.richCompletion;
    [a.plugin detachFromEngineForRegistrar:a]; assert(first == 1);
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([((FlutterError *)value).code isEqual:@"rich_content_in_progress"]); }];
    oldRich(nil, @"detached", @"ignored"); assert(first == 1);
    call.arguments = @"next"; second = 0;
    [b.plugin fetchRichContentForMessage:call withResult:^(id value) { assert([value[@"messageID"] isEqual:@"next"]); second++; }];
    oldRich(nil, @"detached", @"stale"); assert(second == 0);
    sdk.richCompletion(nil, @"next", @"next body"); assert(second == 1 && shared.pendingOperations.count == 0);
    [b.plugin detachFromEngineForRegistrar:b];
    sdk.deferAuthorization = NO; sdk.deferRegistration = NO; sdk.deferRichContent = NO;

    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    id previousDelegate = center.delegate;
    UNNotification *notification = [UNNotification new];
    notification.request = [UNNotificationRequest new]; notification.request.content = [UNNotificationContent new];
    notification.request.content.userInfo = @{@"foreign": @YES};
    UNNotificationResponse *response = [UNNotificationResponse new]; response.notification = notification;
    NSMutableArray *options = [NSMutableArray new]; __block NSUInteger replies = 0;
    NSUInteger presents = sdk.presentCalls, responses = sdk.responseCalls;
    center.delegate = shared;
    [shared userNotificationCenter:center willPresentNotification:notification withCompletionHandler:^(UNNotificationPresentationOptions value) { [options addObject:@(value)]; }];
    [shared userNotificationCenter:center didReceiveNotificationResponse:response withCompletionHandler:^{ replies++; }];
    assert(([options isEqual:@[@0]]) && replies == 1 && sdk.presentCalls == presents && sdk.responseCalls == responses);
    center.delegate = [NSObject new]; [options removeAllObjects]; replies = 0;
    [shared userNotificationCenter:center willPresentNotification:notification withCompletionHandler:^(UNNotificationPresentationOptions value) { [options addObject:@(value)]; }];
    [shared userNotificationCenter:center didReceiveNotificationResponse:response withCompletionHandler:^{ replies++; }];
    assert(options.count == 0 && replies == 0);
    [options addObject:@0]; replies++; // The peer owning this foreign payload.
    assert(options.count == 1 && replies == 1);
    notification.request.content.userInfo = @{@"responsys": @YES}; [options removeAllObjects]; replies = 0;
    [shared userNotificationCenter:center willPresentNotification:notification withCompletionHandler:^(UNNotificationPresentationOptions value) { [options addObject:@(value)]; }];
    [shared userNotificationCenter:center didReceiveNotificationResponse:response withCompletionHandler:^{ replies++; }];
    assert(([options isEqual:@[@7]]) && replies == 1 && sdk.presentCalls == presents + 1 && sdk.responseCalls == responses + 1);
    center.delegate = previousDelegate;
    puts("PASS: deferred auth/rich callbacks, APNs failure, detach/retry, stale replies, empty IDs, and foreign notification ownership");
}
'''


class IOSBridgeTest(unittest.TestCase):
    def test_sample_declares_flutter_scene(self):
        runner = ROOT / "example/ios/Runner"
        with (runner / "Info.plist").open("rb") as info:
            manifest = plistlib.load(info)["UIApplicationSceneManifest"]
        scene, = manifest["UISceneConfigurations"]["UIWindowSceneSessionRoleApplication"]
        self.assertEqual(scene["UISceneDelegateClassName"], "FlutterSceneDelegate")
        storyboard = scene["UISceneStoryboardFile"] + ".storyboard"
        self.assertTrue((runner / "Base.lproj" / storyboard).is_file())

    @unittest.skipUnless(platform.system() == "Darwin", "Requires macOS Foundation")
    def test_production_bridge_methods(self):
        converters = (ROOT / "ios/Classes/NSDictionary+PIOConvert.m").read_text()
        array_converters = (ROOT / "ios/Classes/NSArray+PIOConvert.m").read_text()
        plugin = (ROOT / "ios/Classes/PushIOManagerFlutterPlugin.m").read_text()
        converter_names = ["pioValuesWithNumericKeys", "colorComponentFrom", "colorFromHexString", "customCloseButton", "notificationCategory", "conversionEvent", "geoRegion", "beaconRegion"]
        plugin_names = ["beginOperation:owner:result:matchingArguments:", "finishOperation:name:response:", "requestNotificationAuthorizations:categories:result:", "registerForAllRemoteNotificationTypes:withResult:", "fetchRichContentForMessage:withResult:", "application:didFailToRegisterForRemoteNotificationsWithError:", "userNotificationCenter:willPresentNotification:withCompletionHandler:", "userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:", "sharedInstance", "registerWithRegistrar", "detachFromEngineForRegistrar", "broadcastMethod", "setup", "setUpDeeplinkHandler", "onDeepLinkReceived", "onMessageCenterUpdate", "setInterceptDeepLink", "handleOpenURL", "setInAppMessageBannerHeight", "registerApp", "fetchMessagesForMessageCenter", "trackConversionEvent", "didEnterGeoRegion", "didExitGeoRegion", "didEnterBeaconRegion", "didExitBeaconRegion", "setDeviceToken", "sendPluginResult", "flutterError", "registerUserId", "setBooleanPreference", "registerForAllRemoteNotificationTypesWithCategories", "registerForNotificationAuthorizations", "setInAppCustomCloseButton", "application:openURL:options:", "application:continueUserActivity:restorationHandler:", "scene:openURLContexts:", "scene:willConnectToSession:options:", "scene:continueUserActivity:", "application:didReceiveRemoteNotification:fetchCompletionHandler:", "application:didRegisterForRemoteNotificationsWithDeviceToken:"]
        plugin_names.extend(("registrationConfiguration", "startRegistration:", "setDelayRegistration", "trackEngagement:withResult:"))
        methods = [method(plugin, name) for name in plugin_names]
        methods.extend((method(plugin, "isBooleanArgument"), method(plugin, "handleInAppVideoSetting"),
                        method(plugin, "handleMessageReadStatus").replace("dispatch_after(", "captureStatusDeadline(")))
        declarations = "\n".join(body[:body.index("{")].strip() + ";" for body in methods)
        source = STUBS + "\n@implementation NSDictionary (PIOConvert)\n" + "\n".join(method(converters, name) for name in converter_names) + "\n@end\n"
        source += "\n@implementation NSArray (PIOConvert)\n" + "\n".join(
            method(array_converters, name) for name in ("dateToString", "messageDictionary", "notificationCategoryArray")) + "\n@end\n"
        operation = re.search(r"@interface PIOFlutterPendingOperation.*?@implementation PIOFlutterPendingOperation.*?@end", plugin, re.S).group()
        properties = re.search(r"@interface PushIOManagerFlutterPlugin \(\).*?@end", plugin, re.S).group()
        properties = "\n".join(re.findall(r"@property[^;]+;", properties))
        source += "@class PushIOManagerFlutterPlugin;\n" + operation + "\n@interface PushIOManagerFlutterPlugin : NSObject\n" + properties + "\n" + declarations + "\n@end\n@implementation PushIOManagerFlutterPlugin\n" + "\n".join(methods) + "\n@end\n" + "static void drainMainQueue(void);\n" + ASYNC_CHECKS + CHECKS.replace("        if (previousInterception)", "        checkAsyncOperations();\n        if (previousInterception)")
        with tempfile.TemporaryDirectory(prefix="ios_bridge_test_") as directory:
            source_path = pathlib.Path(directory) / "bridge.m"
            executable = pathlib.Path(directory) / "bridge"
            for sdk in ("legacy", "7.2.2"):
                with self.subTest(sdk=sdk):
                    includes = []
                    if sdk == "7.2.2":
                        header = pathlib.Path(directory) / "CXMobileSDK/CXMobileSDK.h"
                        header.parent.mkdir(exist_ok=True)
                        header.touch()
                        includes = ["-I", directory]
                    source_path.write_text(source)
                    subprocess.run(["xcrun", "clang", "-fobjc-arc", "-fblocks", "-Werror", *includes, "-framework", "Foundation", str(source_path), "-o", str(executable)], check=True)
                    subprocess.run([str(executable)], check=True)


if __name__ == "__main__":
    unittest.main()
