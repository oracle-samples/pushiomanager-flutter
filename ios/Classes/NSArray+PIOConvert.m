/**
* Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
*
* Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
*/


#import "NSArray+PIOConvert.h"
#import "NSDictionary+PIOConvert.h"
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
#import <CXMobileSDK/CXMobileSDK.h>
#else
#import <CX_Mobile_SDK/CX_Mobile_SDK.h>
#endif

@implementation NSArray (PIOConvert)
- (NSArray *)messageDictionary {
  NSMutableArray *messages = [NSMutableArray array];
  for (PIOMCMessage *message in self) {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[@"messageID"] = message.messageID;
    dictionary[@"subject"] = message.subject;
    dictionary[@"message"] = message.message;
    dictionary[@"iconURL"] = message.iconURL;
    dictionary[@"messageCenterName"] = message.messageCenterName;
    dictionary[@"deeplinkURL"] = message.deeplinkURL;
    dictionary[@"richMessageHTML"] = message.richMessageHTML;
    dictionary[@"richMessageURL"] = message.richMessageURL;
    dictionary[@"sentTimestamp"] = [self dateToString:message.sentTimestamp];
    dictionary[@"expiryTimestamp"] = [self dateToString:message.expiryTimestamp];
    dictionary[@"customKeyValuePairs"] = message.customKeyValuePairs;
#if __has_include(<CXMobileSDK/CXMobileSDK.h>)
    dictionary[@"readStatus"] = message.readStatus;
    dictionary[@"readStatusTimestamp"] = [self dateToString:message.readStatusTimestamp];
#endif
    [messages addObject:dictionary];
  }
        
  return messages;
}

- (NSArray *)notificationCategoryArray {
  NSMutableArray *categories = [NSMutableArray array];
  for (NSDictionary *category in self) {
      if (![category isKindOfClass:[NSDictionary class]]) {
          return nil;
      }
      PIONotificationCategory *categoryDetails = [category notificationCategory];
      if (categoryDetails == nil) {
          return nil;
      }
      [categories addObject:categoryDetails];
  }
  return categories;
}

- (NSString *)dateToString:(NSDate *)date {
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    NSLocale *enUSPOSIXLocale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    [dateFormatter setLocale:enUSPOSIXLocale];
    [dateFormatter setDateFormat:@"yyyy-MM-dd'T'HH:mm:ssZZZZZ"];
    [dateFormatter setCalendar:[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]];

    return [dateFormatter stringFromDate:date];
}

- (NSArray *) preferencesDictionary {
  NSMutableArray *preferences = [NSMutableArray array];
  for (PIOPreference *preference in self) {
    NSDictionary *dictionary = [NSDictionary dictionaryFromPreference:preference];
      if(dictionary != nil) {
          [preferences addObject:dictionary];
      }
  }
        
  return preferences;
}

- (NSString *)JSON {
    NSError *err;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:self options:0 error:&err];
    
    if(err != nil || jsonData == nil) {
        return nil;
    }
    
    return [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
}

@end
