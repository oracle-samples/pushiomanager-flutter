// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

class ORAEventMeta {
  final String? eventPath;
  final String? eventDescription;
  final String? eventType;
  final Map<String, String>? customParams;

  ORAEventMeta(
    this.eventPath,
    this.eventDescription, {
    this.eventType,
    this.customParams,
  });

  static ORAEventMeta fromJson(dynamic json) {
    return ORAEventMeta(
      json['eventPath'],
      json['eventDescription'],
      eventType: json['eventType'],
      customParams: json['customParams'] == null
          ? null
          : Map<String, String>.from(json['customParams']),
    );
  }

  Map<String, dynamic> toJson() => {
    'eventPath': eventPath,
    'eventDescription': eventDescription,
    'eventType': eventType,
    'customParams': customParams,
  };
}
