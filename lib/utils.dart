// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

import 'package:flutter/foundation.dart';

import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';

int engagementTypeToInt(EngagementType type) {
  switch (type) {
    case EngagementType.LAUNCH:
      return 1;
    case EngagementType.ACTIVE_SESSION:
      return 2;
    case EngagementType.INAPP_PURCHASE:
      return 3;
    case EngagementType.PREMIUM_CONTENT:
      return 4;
    case EngagementType.SOCIAL:
      return 5;
    case EngagementType.OTHER:
      return 6;
    case EngagementType.PURCHASE:
      return 7;
    case EngagementType.LIKE:
      return 8;
    case EngagementType.SAVE:
      return 9;
    case EngagementType.REVIEW:
      return 10;
    case EngagementType.VIEW_IN_AR:
      return 11;
    case EngagementType.MORE_LIKE_THIS:
      return 12;
    case EngagementType.COMPLETE_THE_LOOK:
      return 13;
  }
}

EngagementType engagementTypeFromInt(int type) {
  return EngagementType.values.singleWhere(
    (element) => engagementTypeToInt(element) == type,
  );
}

String? preferenceTypeToString(PreferenceType type) {
  switch (type) {
    case PreferenceType.STRING:
      return "STRING";
    case PreferenceType.NUMBER:
      return "NUMBER";
    case PreferenceType.BOOLEAN:
      return "BOOLEAN";
  }
}

PreferenceType preferenceTypeFromString(String? type) {
  return PreferenceType.values.singleWhere(
    (element) => preferenceTypeToString(element) == type,
  );
}

int loglevelToInt(LogLevel logLevel) {
  if (defaultTargetPlatform == TargetPlatform.android) {
    switch (logLevel) {
      case LogLevel.NONE:
        return 7;
      case LogLevel.ERROR:
        return 6;
      case LogLevel.WARN:
        return 5;
      case LogLevel.INFO:
        return 4;
      case LogLevel.DEBUG:
        return 3;
      case LogLevel.VERBOSE:
        return 2;
    }
  } else if (defaultTargetPlatform == TargetPlatform.iOS) {
    switch (logLevel) {
      case LogLevel.NONE:
        return 0;
      case LogLevel.ERROR:
        return 1;
      case LogLevel.WARN:
        return 2;
      case LogLevel.INFO:
        return 3;
      case LogLevel.DEBUG:
        return 4;
      case LogLevel.VERBOSE:
        return 5;
    }
  } else {
    return -1;
  }
}
