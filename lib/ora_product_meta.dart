// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

class ORAProductMeta {
  final String type;
  final List<String>? productSubTotal;
  final List<String>? productUnit;
  final List<String>? productId;
  final List<String>? productSku;
  final List<String>? productName;
  final List<String>? productCategory;
  final List<String>? productBrand;

  ORAProductMeta(
    this.type, {
    this.productSubTotal,
    this.productUnit,
    this.productId,
    this.productSku,
    this.productName,
    this.productCategory,
    this.productBrand,
  });

  static ORAProductMeta fromJson(dynamic json) {
    return ORAProductMeta(
      json['type'],
      productSubTotal: json['productSubTotal'] == null
          ? null
          : List<String>.from(json['productSubTotal']),
      productUnit: json['productUnit'] == null
          ? null
          : List<String>.from(json['productUnit']),
      productId: json['productId'] == null
          ? null
          : List<String>.from(json['productId']),
      productSku: json['productSku'] == null
          ? null
          : List<String>.from(json['productSku']),
      productName: json['productName'] == null
          ? null
          : List<String>.from(json['productName']),
      productCategory: json['productCategory'] == null
          ? null
          : List<String>.from(json['productCategory']),
      productBrand: json['productBrand'] == null
          ? null
          : List<String>.from(json['productBrand']),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'productSubTotal': productSubTotal,
    'productUnit': productUnit,
    'productId': productId,
    'productSku': productSku,
    'productName': productName,
    'productCategory': productCategory,
    'productBrand': productBrand,
  };
}
