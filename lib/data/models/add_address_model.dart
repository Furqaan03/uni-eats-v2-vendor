import 'package:unieats_vendor/data/models/location_lat_lng.dart';
import 'package:unieats_vendor/data/models/positions_model.dart';

class AddAddressModel {
  bool? isDefault;
  String? address;
  String? name;
  String? addressAs;
  String? id;
  String? locality;
  String? landmark;
  String? buildingNo;  // 👈
  String? officeNo;    // 👈
  String? note;        // 👈
  LocationLatLng? location;
  Positions? position;

  AddAddressModel({
    this.isDefault,
    this.address,
    this.addressAs,
    this.id,
    this.locality,
    this.location,
    this.position,
    this.name,
    this.landmark,
    this.buildingNo,   // 👈
    this.officeNo,     // 👈
    this.note,         // 👈
  });

  String getFullAddress() {
    final List<String> parts = [];
    if (address != null && address!.isNotEmpty) parts.add(address!);
    if (buildingNo != null && buildingNo!.isNotEmpty) parts.add('Building No. $buildingNo');
    if (officeNo != null && officeNo!.isNotEmpty) parts.add('Office No. $officeNo');
    if (locality != null && locality!.isNotEmpty) parts.add(locality!);
    if (landmark != null && landmark!.isNotEmpty) parts.add(landmark!);
    if (note != null && note!.isNotEmpty) parts.add('Note: $note');
    return parts.join(', ');
  }

  @override
  String toString() {
    return 'AddAddressModel{isDefault: $isDefault, address: $address, name: $name, '
        'addressAs: $addressAs, id: $id, locality: $locality, landmark: $landmark, '
        'buildingNo: $buildingNo, officeNo: $officeNo, note: $note, '
        'location: $location, position: $position}';
  }

  AddAddressModel.fromJson(Map<String, dynamic> json) {
    isDefault  = json['isDefault'];
    address    = json['address']   ?? "";
    name       = json['name']      ?? "";
    addressAs  = json['addressAs'];
    id         = json['id'];
    locality   = json['locality']  ?? "";
    landmark   = json['landmark']  ?? "";
    buildingNo = json['buildingNo'] ?? "";  // 👈
    officeNo   = json['officeNo']   ?? "";  // 👈
    note       = json['note']       ?? "";  // 👈
    location   = json['location'] != null
        ? LocationLatLng.fromJson(json['location'])
        : null;
    position   = json['position'] != null
        ? Positions.fromJson(json['position'])
        : Positions();
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {};
    data['isDefault']  = isDefault;
    data['address']    = address;
    data['name']       = name;
    data['addressAs']  = addressAs;
    data['id']         = id;
    data['locality']   = locality;
    data['landmark']   = landmark;
    data['buildingNo'] = buildingNo;  // 👈
    data['officeNo']   = officeNo;    // 👈
    data['note']       = note;        // 👈
    if (location != null) data['location'] = location!.toJson();
    if (position != null) data['position'] = position!.toJson();
    return data;
  }
}