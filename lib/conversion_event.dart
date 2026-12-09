// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

import 'package:pushiomanager_flutter/pushiomanager_flutter.dart';
import 'package:pushiomanager_flutter/utils.dart';

class ConversionEvent {
  String? orderId;
  double? orderTotal;
  int? orderQuantity;
  EngagementType conversionType;
  Map<String, String>? customProperties;

  ConversionEvent(this.orderId, this.orderTotal, this.orderQuantity,
      this.conversionType, this.customProperties);

  static ConversionEvent fromJson(dynamic json) {
    return ConversionEvent(
        json['orderId'],
        (json['orderTotal'] as num?)?.toDouble(),
        json['orderQuantity'] as int?,
        engagementTypeFromInt(json['conversionType'] as int),
        json['customProperties'] == null
            ? null
            : Map<String, String>.from(json['customProperties']));
  }

  Map<String, dynamic> toJson() => {
        'orderId': orderId,
        'orderTotal': orderTotal,
        'orderQuantity': orderQuantity,
        'conversionType': engagementTypeToInt(conversionType),
        'customProperties': customProperties
      };
}
