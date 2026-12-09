// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

class ORAEventMedia {
  final String? mediaName;
  final String? mediaType;
  final String? mediaEventType;

  ORAEventMedia(this.mediaName, this.mediaType, this.mediaEventType);

  static ORAEventMedia fromJson(dynamic json) {
    return ORAEventMedia(
      json['mediaName'],
      json['mediaType'],
      json['mediaEventType'],
    );
  }

  Map<String, dynamic> toJson() => {
    'mediaName': mediaName,
    'mediaType': mediaType,
    'mediaEventType': mediaEventType,
  };
}
