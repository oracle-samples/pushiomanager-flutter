// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

class ORAVideoMeta {
  final String? clipName;
  final String? clipType;
  final String? clipTitle;
  final String? clipDurationInSeconds;
  final String? clipDurationInMinutes;
  final String? clipCurrentDurationInSeconds;
  final String? clipCurrentDurationInMinutes;
  final String? clipPercentage;
  final String? clipExtension;
  final String? clipProvider;
  final String? clipSource;
  final String? clipVolume;
  final String? playerResolution;
  final String? clipResolution;
  final String? clipScreenMode;
  final String? clipDurationBasedOnBins;

  ORAVideoMeta(
    this.clipName,
    this.clipType, {
    this.clipTitle,
    this.clipDurationInSeconds,
    this.clipDurationInMinutes,
    this.clipCurrentDurationInSeconds,
    this.clipCurrentDurationInMinutes,
    this.clipPercentage,
    this.clipExtension,
    this.clipProvider,
    this.clipSource,
    this.clipVolume,
    this.playerResolution,
    this.clipResolution,
    this.clipScreenMode,
    this.clipDurationBasedOnBins,
  });

  static ORAVideoMeta fromJson(dynamic json) {
    return ORAVideoMeta(
      json['clipName'],
      json['clipType'],
      clipTitle: json['clipTitle'],
      clipDurationInSeconds: json['clipDurationInSeconds'],
      clipDurationInMinutes: json['clipDurationInMinutes'],
      clipCurrentDurationInSeconds: json['clipCurrentDurationInSeconds'],
      clipCurrentDurationInMinutes: json['clipCurrentDurationInMinutes'],
      clipPercentage: json['clipPercentage'],
      clipExtension: json['clipExtension'],
      clipProvider: json['clipProvider'],
      clipSource: json['clipSource'],
      clipVolume: json['clipVolume'],
      playerResolution: json['playerResolution'],
      clipResolution: json['clipResolution'],
      clipScreenMode: json['clipScreenMode'],
      clipDurationBasedOnBins: json['clipDurationBasedOnBins'],
    );
  }

  Map<String, dynamic> toJson() => {
    'clipName': clipName,
    'clipType': clipType,
    'clipTitle': clipTitle,
    'clipDurationInSeconds': clipDurationInSeconds,
    'clipDurationInMinutes': clipDurationInMinutes,
    'clipCurrentDurationInSeconds': clipCurrentDurationInSeconds,
    'clipCurrentDurationInMinutes': clipCurrentDurationInMinutes,
    'clipPercentage': clipPercentage,
    'clipExtension': clipExtension,
    'clipProvider': clipProvider,
    'clipSource': clipSource,
    'clipVolume': clipVolume,
    'playerResolution': playerResolution,
    'clipResolution': clipResolution,
    'clipScreenMode': clipScreenMode,
    'clipDurationBasedOnBins': clipDurationBasedOnBins,
  };
}
