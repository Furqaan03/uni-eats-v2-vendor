import 'dart:convert';

import 'package:unieats_vendor/data/models/addons_model.dart';
import 'package:unieats_vendor/data/models/variation_model.dart';

class CartModel {
  int? id;
  String? productId;
  String? customerId;
  int? quantity;
  int? itemPrice;
  int? totalAmount;
  String? productName;
  List<AddonsModel>? addOns;
  VariationModel? variation;
  String? vendorId;
  String? itemNote;

  CartModel({
    this.id,
    this.productId,
    this.customerId,
    this.quantity,
    this.itemPrice,
    this.totalAmount,
    this.productName,
    this.addOns,
    this.variation,
    this.vendorId,
    this.itemNote,
  });

  CartModel.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    productId = json['productId'];
    customerId = json['customerId'];
    quantity = json['quantity'];
    itemPrice = json['itemPrice'] != null
        ? int.tryParse(json['itemPrice'].toString())
        : null;
    totalAmount = json['totalAmount'];
    productName = json['productName'];
    itemNote = json['itemNote'] ?? '';

    addOns = _parseAddOns(json);
    variation = json['variation'] == "null" || json['variation'] == null
        ? null
        : "String" == json['variation'].runtimeType.toString()
            ? VariationModel.fromJson(jsonDecode(json['variation']))
            : VariationModel.fromJson(json['variation']);
    vendorId = json['vendorId'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['productId'] = productId;
    data['customerId'] = customerId;
    data['quantity'] = quantity;
    data['itemPrice'] = itemPrice;
    data['totalAmount'] = totalAmount;
    data['productName'] = productName;
    data['itemNote'] = itemNote;

    if (addOns != null) {
      data['addOns'] = addOns!.map((addon) => addon.toJson()).toList();
    }
    if (variation != null) {
      data['variation'] = variation!.toJson();
    }
    data['vendorId'] = vendorId;
    return data;
  }

  static List<AddonsModel>? _parseAddOns(Map<String, dynamic> json) {
    final dynamic raw = json['addOns'] ?? json['addons'] ?? json['addonList'];
    if (raw == null || raw == 'null') return null;

    List<dynamic> parsed;
    if (raw is String) {
      if (raw.trim().isEmpty) return null;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List) return null;
        parsed = List<dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    } else if (raw is List) {
      parsed = List<dynamic>.from(raw);
    } else {
      return null;
    }

    final addons = parsed
        .map(_parseAddonItem)
        .whereType<AddonsModel>()
        .toList();

    return addons.isEmpty ? null : addons;
  }

  static AddonsModel? _parseAddonItem(dynamic item) {
    if (item is AddonsModel) return item;
    if (item is String) {
      final name = item.trim();
      return name.isEmpty ? null : AddonsModel(name: name);
    }
    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      return AddonsModel.fromJson({
        'name': map['name'] ?? map['addonName'] ?? map['title'],
        'price': map['price']?.toString(),
        'inStock': map['inStock'],
      });
    }
    return null;
  }
}
