// Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
// Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.

class ORAProduct {
  final String type;
  final String? id;
  final String? sku;
  final String? name;
  final String? category;
  final String? brand;
  final int units;
  final double subTotal;

  ORAProduct(
    this.type,
    this.id,
    this.sku,
    this.units,
    this.subTotal, {
    this.name,
    this.category,
    this.brand,
  });

  static ORAProduct fromJson(dynamic json) {
    final subTotal = json['subTotal'];
    if (subTotal is! num) {
      throw ArgumentError.value(subTotal, 'subTotal', 'Must be numeric');
    }
    final doubleSubTotal = subTotal.toDouble();
    if (subTotal is int &&
        BigInt.from(doubleSubTotal) != BigInt.from(subTotal)) {
      throw ArgumentError.value(
        subTotal,
        'subTotal',
        'Cannot be represented exactly as an Android double',
      );
    }
    return ORAProduct(
      json['type'],
      json['id'],
      json['sku'],
      json['units'],
      doubleSubTotal,
      name: json['name'],
      category: json['category'],
      brand: json['brand'],
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'id': id,
    'sku': sku,
    'name': name,
    'category': category,
    'brand': brand,
    'units': units,
    'subTotal': subTotal,
  };
}
