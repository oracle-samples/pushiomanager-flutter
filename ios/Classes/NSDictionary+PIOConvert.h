/**
* Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
*
* Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
*/


#import <Foundation/Foundation.h>
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
#import <CXMobileSDK/CXMobileSDK.h>
#else
#import <CX_Mobile_SDK/CX_Mobile_SDK.h>
#endif
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface NSDictionary(PIOConvert)
- (nullable PIONotificationCategory *)notificationCategory;
- (nullable PIOConversionEvent *)conversionEvent;
- (nullable UIButton *)customCloseButton;
+ (NSDictionary *)dictionaryFromPreference:(PIOPreference *)preference;
- (NSString *)JSON;
- (NSDictionary *)oraValues;
- (ORAEventMeta *)oraEventMeta;
- (ORAProduct *)oraProduct;
- (ORAProductMeta *)oraProductMeta;
- (ORAVideoMeta *)oraVideoMeta;
- (nullable PIOGeoRegion *)geoRegion;
- (nullable PIOBeaconRegion *)beaconRegion;
@end

NS_ASSUME_NONNULL_END
