/**
* Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
*
* Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
*/


#import "NSDictionary+PIOConvert.h"
#include <math.h>

@interface NSDictionary(PIOConvert)
- (nullable UIColor *)colorFromHexString:(NSString *)hexString;
- (CGFloat) colorComponentFrom: (NSString *) string start: (NSUInteger) start length: (NSUInteger) length;
- (NSDictionary *)pioValuesWithNumericKeys:(NSArray<NSString *> *)numericKeys;

@end

@implementation NSDictionary(PIOConvert)

- (NSDictionary *)oraValues {
    NSMutableDictionary *values = [self mutableCopy];
    for (id key in self) {
        if (self[key] == [NSNull null]) {
            [values removeObjectForKey:key];
        }
    }
    return values;
}

- (ORAEventMeta *)oraEventMeta {
    NSDictionary *values = [self oraValues];
    return [ORAEventMeta eventMetaForPath:values[@"eventPath"]
        description:values[@"eventDescription"] type:values[@"eventType"]
        customParams:values[@"customParams"]];
}

- (ORAProduct *)oraProduct {
    NSDictionary *values = [self oraValues];
    return [ORAProduct eventProductWithType:values[@"type"] identifier:values[@"id"]
        sku:values[@"sku"] name:values[@"name"] category:values[@"category"]
        brand:values[@"brand"] subtotal:[values[@"subTotal"] doubleValue]
        units:[values[@"units"] unsignedIntegerValue]];
}

- (ORAProductMeta *)oraProductMeta {
    NSDictionary *values = [self oraValues];
    return [ORAProductMeta eventProductForType:values[@"type"]
        subtotal:values[@"productSubTotal"] units:values[@"productUnit"]
        productId:values[@"productId"] productSku:values[@"productSku"]
        productName:values[@"productName"] productCategory:values[@"productCategory"]
        productBrand:values[@"productBrand"]];
}

- (ORAVideoMeta *)oraVideoMeta {
    NSDictionary *values = [self oraValues];
    ORAVideoMeta *meta = [ORAVideoMeta new];
    if (values[@"clipName"] ) {
        meta.clipName = values[@"clipName"];
    } else {
        meta.clipName = @"";
    }
    if (values[@"clipType"] ) {
        meta.clipType = values[@"clipType"];
    } else {
        meta.clipType = @"";
    }
    meta.clipTitle = values[@"clipTitle"];
    if (values[@"clipDurationInSeconds"] ) {
        meta.clipDurationInSeconds = values[@"clipDurationInSeconds"];
    } else {
        meta.clipDurationInSeconds = @"";
    }
    if (values[@"clipDurationInMinutes"] ) {
        meta.clipDurationInMinutes = values[@"clipDurationInMinutes"];
    } else {
        meta.clipDurationInMinutes = @"";
    }
    if (values[@"clipCurrentDurationInSeconds"] ) {
        meta.clipCurrentDurationInSeconds = values[@"clipCurrentDurationInSeconds"];
    } else {
        meta.clipCurrentDurationInSeconds = @"";
    }
    if (values[@"clipCurrentDurationInMinutes"] ) {
        meta.clipCurrentDurationInMinutes = values[@"clipCurrentDurationInMinutes"];
    } else {
        meta.clipCurrentDurationInMinutes = @"";
    }
    if (values[@"clipPercentage"] ) {
        meta.clipPercentage = values[@"clipPercentage"];
    } else {
        meta.clipPercentage = @"";
    }
    if (values[@"clipExtension"] ) {
        meta.clipExtension = values[@"clipExtension"];
    } else {
        meta.clipExtension = @"";
    }
    if (values[@"clipProvider"] ) {
        meta.clipProvider = values[@"clipProvider"];
    } else {
        meta.clipProvider = @"";
    }
    if (values[@"clipSource"] ) {
        meta.clipSource = values[@"clipSource"];
    } else {
        meta.clipSource = @"";
    }
    if (values[@"clipVolume"] ) {
        meta.clipVolume = values[@"clipVolume"];
    } else {
        meta.clipVolume = @"";
    }
    if (values[@"playerResolution"] ) {
        meta.playerResolution = values[@"playerResolution"];
    } else {
        meta.playerResolution = @"";
    }
    if (values[@"clipResolution"] ) {
        meta.clipResolution = values[@"clipResolution"];
    } else {
        meta.clipResolution = @"";
    }
    if (values[@"clipScreenMode"] ) {
        meta.clipScreenMode = values[@"clipScreenMode"];
    } else {
        meta.clipScreenMode = @"";
    }
    if (values[@"clipDurationBasedOnBins"] ) {
        meta.clipDurationBasedOnBins = values[@"clipDurationBasedOnBins"];
    } else {
        meta.clipDurationBasedOnBins = @"";
    }
    return meta;
}



- (PIONotificationCategory *)notificationCategory {
    NSString *identifier = self[@"orcl_category"];
    if (![identifier isKindOfClass:[NSString class]] || identifier.length == 0) {
        return nil;
    }
    NSArray *oracleButtons = self[@"orcl_btns"];
    if (oracleButtons == (id)[NSNull null]) {
        oracleButtons = nil;
    }
    if (oracleButtons != nil && ![oracleButtons isKindOfClass:[NSArray class]]) {
        return nil;
    }
    NSMutableArray *actions = [NSMutableArray new];
    for (NSDictionary *action in oracleButtons) {
        if (![action isKindOfClass:[NSDictionary class]]) {
            return nil;
        }
        NSString *actionID = action[@"id"];
        NSString *title = action[@"label"];
        NSString *buttonAction = action[@"action"];
        if (![actionID isKindOfClass:[NSString class]] || actionID.length == 0 ||
            ![title isKindOfClass:[NSString class]] || title.length == 0 ||
            ![buttonAction isKindOfClass:[NSString class]] || buttonAction.length == 0) {
            return nil;
        }
        PIONotificationAction *newAction = [[PIONotificationAction alloc] initWithIdentifier:actionID title:title isDestructive:[buttonAction isEqualToString:@"DE"] isForeground:[buttonAction isEqualToString:@"FG"] isAuthenticationRequired:[buttonAction isEqualToString:@"AR"]];
        [actions addObject:newAction];
    }
    return [[PIONotificationCategory alloc] initWithIdentifier:identifier actions:actions];
}

- (UIButton *)customCloseButton {
    NSDictionary *values = [self pioValuesWithNumericKeys:@[@"width", @"height"]];
    if (values == nil) {
        return nil;
    }
    for (NSString *key in @[@"title", @"backgroundColor", @"titleColor", @"imageName"]) {
        if (values[key] != nil && ![values[key] isKindOfClass:[NSString class]]) {
            return nil;
        }
    }
    NSString *title = values[@"title"];
    NSString *imageName = values[@"imageName"];
    if (title.length == 0 && imageName.length == 0) {
        return nil;
    }
    CGFloat width = values[@"width"] ? [values[@"width"] doubleValue] : 44;
    CGFloat height = values[@"height"] ? [values[@"height"] doubleValue] : 44;
    if (!isfinite(width) || width <= 0 || !isfinite(height) || height <= 0) {
        return nil;
    }
    UIColor *backgroundColor = [self colorFromHexString:values[@"backgroundColor"]];
    UIColor *titleColor = [self colorFromHexString:values[@"titleColor"]];
    if ((values[@"backgroundColor"] != nil && backgroundColor == nil) ||
        (values[@"titleColor"] != nil && titleColor == nil)) {
        return nil;
    }
    UIImage *image = imageName.length > 0 ? [UIImage imageNamed:imageName] : nil;
    if (imageName.length > 0 && image == nil) {
        return nil;
    }
    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [closeButton setFrame:CGRectMake(0, 0, width, height)];
    if (image != nil) {
        [closeButton setImage:image forState:UIControlStateNormal];
        [closeButton setContentMode:UIViewContentModeScaleAspectFit];
    }
    if (backgroundColor != nil) {
        [closeButton setBackgroundColor:backgroundColor];
    }
    if (title.length > 0) {
        [closeButton setTitle:title forState:UIControlStateNormal];
        if (titleColor != nil) {
            [closeButton setTitleColor:titleColor forState:UIControlStateNormal];
        }
        [closeButton.titleLabel setAdjustsFontSizeToFitWidth:YES];
    }
    return closeButton;
}

+ (NSDictionary *)dictionaryFromPreference:(PIOPreference *)preference {

    if(preference != nil && preference.key != nil) {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[@"key"] = preference.key;
    dictionary[@"value"] = preference.value;
    dictionary[@"label"] = preference.label;
      switch (preference.type) {
          case PIOPreferenceTypeString:
              dictionary[@"type"] = @"STRING";
              break;
          case PIOPreferenceTypeBoolean:
              dictionary[@"type"] = @"BOOLEAN";
              break;
          case PIOPreferenceTypeNumeric:
              dictionary[@"type"] = @"NUMBER";
              break;
      }
    return dictionary;
    } else {
        return nil;
    } 
}

- (PIOConversionEvent *)conversionEvent {
    NSDictionary *values = [self pioValuesWithNumericKeys:@[@"orderTotal", @"orderQuantity", @"conversionType"]];
    NSString *orderId = values[@"orderId"];
    if (![orderId isKindOfClass:[NSString class]] || orderId.length == 0 ||
        values[@"orderTotal"] == nil || values[@"conversionType"] == nil) {
        return nil;
    }
    double orderTotal = [values[@"orderTotal"] doubleValue];
    NSInteger orderQuantity = [values[@"orderQuantity"] integerValue];
    int conversionType = [values[@"conversionType"] intValue];
    NSDictionary *customProperties = values[@"customProperties"] ?: @{};
    if (![customProperties isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    PIOConversionEvent *event = [[PIOConversionEvent alloc] initWithOrderId:orderId orderTotal:orderTotal orderQuantity:orderQuantity conversionType:conversionType customProperties:customProperties];
    return event;
}


- (NSString *)JSON {
    NSError *err;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:self options:0 error:&err];
    
    if(err != nil) {
        return nil;
    }
    
    return [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
}

// Helper Functions

- (NSDictionary *)pioValuesWithNumericKeys:(NSArray<NSString *> *)numericKeys {
    NSMutableDictionary *values = [self mutableCopy];
    [values removeObjectsForKeys:[self allKeysForObject:[NSNull null]]];
    for (NSString *key in numericKeys) {
        if (values[key] != nil && ![values[key] isKindOfClass:[NSNumber class]]) {
            return nil;
        }
    }
    return values;
}

- (UIColor *) colorFromHexString:(NSString *) hexString {
    if (![hexString isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *colorString = [hexString hasPrefix:@"#"] ? [hexString substringFromIndex:1] : hexString;
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if ([colorString rangeOfCharacterFromSet:nonHex].location != NSNotFound) {
        return nil;
    }
       CGFloat alpha, red, blue, green;
       switch ([colorString length]) {
           case 3: // #RGB
               alpha = 1.0f;
               red   = [self colorComponentFrom: colorString start: 0 length: 1];
               green = [self colorComponentFrom: colorString start: 1 length: 1];
               blue  = [self colorComponentFrom: colorString start: 2 length: 1];
               break;
           case 4: // #ARGB
               alpha = [self colorComponentFrom: colorString start: 0 length: 1];
               red   = [self colorComponentFrom: colorString start: 1 length: 1];
               green = [self colorComponentFrom: colorString start: 2 length: 1];
               blue  = [self colorComponentFrom: colorString start: 3 length: 1];
               break;
           case 6: // #RRGGBB
               alpha = 1.0f;
               red   = [self colorComponentFrom: colorString start: 0 length: 2];
               green = [self colorComponentFrom: colorString start: 2 length: 2];
               blue  = [self colorComponentFrom: colorString start: 4 length: 2];
               break;
           case 8: // #AARRGGBB
               alpha = [self colorComponentFrom: colorString start: 0 length: 2];
               red   = [self colorComponentFrom: colorString start: 2 length: 2];
               green = [self colorComponentFrom: colorString start: 4 length: 2];
               blue  = [self colorComponentFrom: colorString start: 6 length: 2];
               break;
           default:
               return nil;
               
       }
    return [UIColor colorWithRed: red green: green blue: blue alpha: alpha];
}

- (CGFloat) colorComponentFrom: (NSString *) string start: (NSUInteger) start length: (NSUInteger) length {
    NSString *substring = [string substringWithRange: NSMakeRange(start, length)];
    NSString *fullHex = length == 2 ? substring : [NSString stringWithFormat: @"%@%@", substring, substring];
    unsigned hexComponent = 0;
    [[NSScanner scannerWithString: fullHex] scanHexInt: &hexComponent];
    return hexComponent / 255.0;
}

- (PIOGeoRegion *)geoRegion {
    NSDictionary *values = [self pioValuesWithNumericKeys:@[@"deviceSpeed", @"deviceBearing", @"dwellTime"]];
    if (values == nil || (values[@"extra"] != nil && ![values[@"extra"] isKindOfClass:[NSDictionary class]])) {
        return nil;
    }
    NSString *geofenceId =  values[@"geofenceId" ];
    NSString *geofenceName =  values[@"geofenceName" ];
    double speed = [values[@"deviceSpeed"] doubleValue];
    double bearing = [values[@"deviceBearing"] doubleValue];
    NSString *zoneId =  values[@"zoneId"];
    NSString *zoneName =  values[@"zoneName"];
    NSString *source =  values[@"source"];
    NSInteger dwellTime =  [values[@"dwellTime"] integerValue];
    NSDictionary *extra = values[@"extra"];

    PIOGeoRegion *geoRegion = [[PIOGeoRegion alloc] initWithGeofenceId:geofenceId geofenceName:geofenceName speed:speed bearing:bearing source:source zoneId:zoneId zoneName:zoneName dwellTime:dwellTime extra:extra];

    return geoRegion;
}

- (PIOBeaconRegion *)beaconRegion {
    NSDictionary *values = [self pioValuesWithNumericKeys:@[@"iBeaconMajor", @"iBeaconMinor", @"dwellTime"]];
    if (values == nil || (values[@"extra"] != nil && ![values[@"extra"] isKindOfClass:[NSDictionary class]])) {
        return nil;
    }
    NSString *iBeaconUUID =  values[@"iBeaconUUID"];
    NSInteger iBeaconMajor =  [values[@"iBeaconMajor"] integerValue];
    NSInteger iBeaconMinor =  [values[@"iBeaconMinor"] integerValue];
    NSString *beaconId =  values[@"beaconId"];
    NSString *beaconName =  values[@"beaconName"];
    NSString *beaconTag =  values[@"beaconTag"];
    NSString *proximity =  values[@"beaconProximity"];
    NSString *zoneId =  values[@"zoneId"];
    NSString *zoneName =  values[@"zoneName"];
    NSString *source =  values[@"source" ];
    NSInteger dwellTime =  [values[@"dwellTime" ] integerValue];
    NSDictionary *extra = values[@"extra"];
    NSString *eddyStoneId1 =  values[@"eddyStoneId1"];
    NSString *eddyStoneId2 =  values[@"eddyStoneId2"];
    PIOBeaconRegion *beaconRegion = [[PIOBeaconRegion alloc] initWithiBeaconUUID:iBeaconUUID iBeaconMajor:iBeaconMajor iBeaconMinor:iBeaconMinor beaconId:beaconId beaconName:beaconName beaconTag:beaconTag proximity:proximity source:source zoneId:zoneId zoneName:zoneName dwellTime:dwellTime extra:extra];
    beaconRegion.eddyStoneId1 = eddyStoneId1;
    beaconRegion.eddyStoneId2 = eddyStoneId2;

    return beaconRegion;
}

@end
