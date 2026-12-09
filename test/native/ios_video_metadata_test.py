#!/usr/bin/env python3
"""Exercise the production converter with real CXMobileSDK video builders.

Requires a booted iOS simulator and Xcode. Run from any directory:
  python3 test/native/ios_video_metadata_test.py --framework /path/to/CXMobileSDK.framework
The framework must be the matching simulator slice of CXMobileSDK.xcframework.
Calls event builders directly; no events are submitted to a collector.
"""
import argparse
import pathlib
import platform
import plistlib
import subprocess
import tempfile

from ios_bridge_test import method


ROOT = pathlib.Path(__file__).resolve().parents[2]
CHECKS = r'''
#import <Foundation/Foundation.h>
#import <CXMobileSDK/CXMobileSDK.h>
@interface NSDictionary (VideoTest)
- (NSDictionary *)oraValues;
- (ORAVideoMeta *)oraVideoMeta;
@end
__CONVERTER__

static NSDictionary *build(NSString *kind, NSDictionary *payload) {
    Class builder = NSClassFromString(@"ORAEventBuilder");
    SEL selector = NSSelectorFromString([NSString stringWithFormat:
        @"eventForVideo%@:eventDescription:videoMeta:customParams:", kind]);
    NSMethodSignature *signature = [builder methodSignatureForSelector:selector];
    NSCAssert(signature != nil, @"SDK video builder missing: %@", kind);
    NSInvocation *call = [NSInvocation invocationWithMethodSignature:signature];
    call.target = builder;
    call.selector = selector;
    NSString *path = @"/qa/video", *description = @"Video regression";
    ORAVideoMeta *video = [payload oraVideoMeta];
    NSDictionary *parameters = @{};
    [call setArgument:&path atIndex:2];
    [call setArgument:&description atIndex:3];
    [call setArgument:&video atIndex:4];
    [call setArgument:&parameters atIndex:5];
    [call invoke];
    __unsafe_unretained NSDictionary *event;
    [call getReturnValue:&event];
    return event;
}

int main(void) {
    @autoreleasepool {
        NSArray *kinds = @[@"Load", @"LoadMeta", @"Play", @"Resume", @"Pause",
            @"Quartile", @"VolumeChange", @"Seek", @"Beacon", @"Completion", @"Error"];
        for (NSString *kind in kinds) {
            // Sparse payload: all other video fields use the bridge defaults.
            NSMutableDictionary *payload = [@{@"clipName": @"demo.mp4"} mutableCopy];
            NSCAssert([[build(kind, payload) objectForKey:@"wt.clip_n"] isEqual:@"demo"],
                @"%@: omitted title must derive demo from demo.mp4", kind);
            payload[@"clipTitle"] = NSNull.null;
            NSCAssert([[build(kind, payload) objectForKey:@"wt.clip_n"] isEqual:@"demo"],
                @"%@: null title must derive demo from demo.mp4", kind);
            payload[@"clipTitle"] = @"Explicit title";
            // The SDK error-event builder always uses the filename.
            NSString *expected = [kind isEqual:@"Error"] ? @"demo" : @"Explicit title";
            NSCAssert([[build(kind, payload) objectForKey:@"wt.clip_n"] isEqual:expected],
                @"%@: explicit-title behavior changed", kind);
            NSCAssert(build(kind, @{}) != nil, @"%@: empty metadata failed", kind);
            printf("PASS %s: omitted/null/explicit title and empty metadata\n", kind.UTF8String);
        }
    }
    return 0;
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--framework", type=pathlib.Path, default=ROOT / "ios" /
                        "CXMobileSDK.xcframework/ios-arm64_x86_64-simulator/CXMobileSDK.framework")
    parser.add_argument("--device", default="booted", help="Booted simulator UDID")
    args = parser.parse_args()
    framework = args.framework.resolve()
    if not (framework / "CXMobileSDK").is_file():
        parser.error("Supply --framework pointing to a CXMobileSDK simulator framework")
    converter = (ROOT / "ios/Classes/NSDictionary+PIOConvert.m").read_text()
    implementation = "@implementation NSDictionary (VideoTest)\n" + "\n".join(
        method(converter, name) for name in ("oraValues", "oraVideoMeta")) + "\n@end"
    sdk = subprocess.check_output(
        ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
    architecture = "arm64" if platform.machine() == "arm64" else "x86_64"
    with tempfile.TemporaryDirectory(prefix="ios_video_metadata_") as directory:
        source = pathlib.Path(directory) / "video.m"
        executable = pathlib.Path(directory) / "video"
        info = pathlib.Path(directory) / "Info.plist"
        info.write_bytes(plistlib.dumps({"CFBundleIdentifier": "com.oracle.flutter.video-regression",
                                        "CFBundleName": "VideoRegression"}))
        source.write_text(CHECKS.replace("__CONVERTER__", implementation))
        subprocess.run(["xcrun", "clang", "-fobjc-arc", "-fblocks", "-Werror",
                        "-target", f"{architecture}-apple-ios15.0-simulator",
                        "-isysroot", sdk, "-iframework", str(framework.parent),
                        "-framework", "Foundation", "-framework", "CXMobileSDK",
                        "-Wl,-sectcreate,__TEXT,__info_plist," + str(info),
                        "-Wl,-rpath," + str(framework.parent), str(source),
                        "-o", str(executable)], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", str(executable)], check=True)
        subprocess.run(["xcrun", "simctl", "spawn", args.device, str(executable)], check=True)


if __name__ == "__main__":
    main()
