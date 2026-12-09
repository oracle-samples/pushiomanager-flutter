## 7.2.3

- Added Message Center read-status updates, unread counts, and in-app video autoplay and auto-dismiss controls on Android and iOS.
- Use Flutter 3.38.1 for the plugin and sample app. On iOS, use native SDK 7.2.2 or later and iOS 15 or later.
- Added APIs for UBI settings, user references, CX Core and CX Analytics event collection, and SDK logging.
- Added six Android engagement types, including `VIEW_IN_AR` and `COMPLETE_THE_LOOK`.
- Fixed an issue where switching Android users could show the previous user's Message Center inbox.
- Existing Android APIs continue to work with native SDK 7.0.0. Optional APIs return `unsupported_operation` when the installed SDK lacks them.
- On iOS, matching concurrent `registerApp()` calls share one native SDK result. Requests with a different API key, account token, or `useLocation` value run in order and receive their own SDK results.
- Fixed iOS video events with missing metadata and preserved the filename-derived title when no title is supplied.
- Removed a local QA file reference from the iOS sample so it builds without a Responsys configuration file. Add your own configuration to test registration and push.
- Updated the Android sample setup for native SDK 7.2.2 and Firebase Messaging 25.1.3.
- Coordinate native rich-content requests and notification authorization across engines, complete APNs failures, and preserve other notification providers' callbacks.
- Prevent Android Message Center listener retention, report rejected banner heights, and repair the manifest integration snippet.
- Handle sample user-ID errors, correct region result text, and remove the unused Android app-name helper.
- Silence Android logging at `NONE`, return false for non-Responsys pushes, and report rejected notification categories and iOS banner heights.
- Keep iOS callbacks scoped to attached engines, preserve other plugins' scene links, and remove the redundant AppDelegate URL override instructions.
- Fix sample cart events, badge input validation, inbox errors, and callbacks after disposal; remove unused native handlers and annotation dependencies.
- Preserve Android channel handlers during shrinking and prevent duplicate IAM callbacks and overlapping engine registrations.
- Return errors for rejected Boolean preferences and unavailable Android location support, and use locale-independent timestamps.
- Validate iOS notification actions and close buttons, preserve unrelated link routing, support clearing the user ID, and remove sensitive bridge logs.
- Repair the example Firebase setup, widget smoke test, and integration snippets; remove unused sample dependencies and signing material.

## 7.0.0
- This version merges the functionality of Responsys, CX Core and CX Analytics SDKs.
IMPORTANT: Please check the Upgrade documentation on how to integrate this new version


## 6.56.7
- Location Support is removed in iOS


## 6.56.6
- Fixed issues related to incorrected success status of 'setNumberPreference' , 'setStringPreference' and 'registerUserId'

## 6.56.5
- Removed unavailable iOS API.

## 6.56.3
- Fixed issues related to push-permission prompt in Android 13 and later.
- Fixed issue with few APIs not returning Result object from native to dart.
- Additional error scenarios added to Result callbacks.

## 6.56.1
- Updated for compatibility with [Responsys Mobile SDK 6.56.1](https://www.oracle.com/downloads/applications/cx/responsys-mobile-sdk.html)

## 6.54.0
- Initial release
