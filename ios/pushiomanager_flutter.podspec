# Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
# Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint pushiomanager_flutter.podspec` to validate before publishing.

core_framework = File.directory?(File.join(__dir__, 'CXMobileSDK.xcframework')) ? 'CXMobileSDK' : 'CX_Mobile_SDK'

Pod::Spec.new do |s|
  s.name             = 'pushiomanager_flutter'
  s.version          = '7.2.3'
  s.summary          = 'Flutter Plugin for Responsys Mobile SDK'
  s.description      = 'Flutter Plugin for Responsys Mobile SDK'
  s.homepage         = 'https://github.com/oracle-samples/pushiomanager-flutter'
  s.license          = { :file => '../LICENSE.txt' }
  s.author           = { 'Oracle Corp.' => 'neerhaj.joshi@oracle.com' }
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.platform = :ios, core_framework == 'CXMobileSDK' ? '15.0' : '13.0'
  s.preserve_paths = "#{core_framework}.xcframework"
  s.xcconfig = { 'OTHER_LDFLAGS' => "-framework #{core_framework} -ObjC" }
  s.vendored_frameworks = "#{core_framework}.xcframework", 'OracleCXLocationSDK.xcframework'
  s.preserve_paths 	  = "#{core_framework}.xcframework/**/*","OracleCXLocationSDK.xcframework/**/*"
  s.libraries               = 'sqlite3'
  s.frameworks              = 'UserNotifications', 'Foundation', 'UIKit'
  s.ios.frameworks          = 'WebKit'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => (core_framework == 'CXMobileSDK' ? 'i386' : 'i386 arm64'),'OTHER_LDFLAGS' => '-ObjC' }
end
