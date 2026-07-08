// ignore_for_file: depend_on_referenced_packages

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:unieats_vendor/data/models/add_address_model.dart';
import 'package:unieats_vendor/data/enums/user_role.dart';

class UserModel {
  String? firstName;
  String? lastName;
  String? slug;
  String? id;
  String? email;
  String? loginType;
  String? userType;
  String? profilePic;
  String? dateOfBirth;
  String? fcmToken;
  String? countryCode;
  String? phoneNumber;
  String? walletAmount;
  String? gender;
  bool? isActive;
  Timestamp? createdAt;

  List<AddAddressModel>? addAddresses;

  /// ─────────────────────────────────────────────
  /// ROLE
  /// ─────────────────────────────────────────────

  UserRole? role;

  /// ─────────────────────────────────────────────
  /// ROLE-BASED FIELDS
  /// ─────────────────────────────────────────────

  /// STAFF ONLY
  String? title;

  /// STAFF / STUDENT / VISITOR
  String? buildingOffice;

  /// STUDENT ONLY
  String? suid;

  UserModel({
    this.firstName,
    this.lastName,
    this.slug,
    this.id,
    this.isActive,
    this.dateOfBirth,
    this.email,
    this.loginType,
    this.userType,
    this.profilePic,
    this.fcmToken,
    this.countryCode,
    this.phoneNumber,
    this.walletAmount,
    this.createdAt,
    this.addAddresses,
    this.role,
    this.title,
    this.buildingOffice,
    this.suid,
  });

  @override
  String toString() {
    return 'UserModel{'
        'firstName: $firstName, '
        'lastName: $lastName, '
        'slug: $slug, '
        'id: $id, '
        'email: $email, '
        'loginType: $loginType, '
        'userType: $userType, '
        'profilePic: $profilePic, '
        'dateOfBirth: $dateOfBirth, '
        'fcmToken: $fcmToken, '
        'countryCode: $countryCode, '
        'phoneNumber: $phoneNumber, '
        'walletAmount: $walletAmount, '
        'gender: $gender, '
        'isActive: $isActive, '
        'createdAt: $createdAt, '
        'role: $role, '
        'title: $title, '
        'buildingOffice: $buildingOffice, '
        'suid: $suid, '
        'addAddresses: $addAddresses'
        '}';
  }

  String fullNameString() {
    return '$firstName $lastName';
  }

  UserModel.fromJson(Map<String, dynamic> json) {
    firstName = json['firstName'];
    lastName = json['lastName'];
    slug = json['slug'];
    id = json['id'];
    email = json['email'];
    loginType = json['loginType'];
    userType = json['userType'];
    profilePic = json['profilePic'];
    fcmToken = json['fcmToken'];
    countryCode = json['countryCode'];
    phoneNumber = json['phoneNumber'];
    walletAmount = json['walletAmount'] ?? "0";
    createdAt = json['createdAt'];
    gender = json['gender'];
    dateOfBirth = json['dateOfBirth'] ?? '';
    isActive = json['isActive'];

    /// ROLE
    role = json['role'] != null
        ? UserRoleExtension.fromString(json['role'])
        : UserRole.unknown;

    /// EXTRA ROLE FIELDS
    title = json['title'];
    buildingOffice = json['buildingOffice'];
    suid = json['suid'];

    if (json['customerAddresses'] != null) {
      if (json['customerAddresses'] is List) {
        addAddresses = List<AddAddressModel>.from(
          json['customerAddresses']
              .map((x) => AddAddressModel.fromJson(x)),
        );
      } else {
        addAddresses = [];
      }
    } else {
      addAddresses = [];
    }
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};

    data['firstName'] = firstName;
    data['lastName'] = lastName;
    data['slug'] = slug;
    data['id'] = id;
    data['email'] = email;
    data['loginType'] = loginType;
    data['userType'] = userType;
    data['profilePic'] = profilePic;
    data['fcmToken'] = fcmToken;
    data['countryCode'] = countryCode;
    data['phoneNumber'] = phoneNumber;
    data['walletAmount'] = walletAmount;
    data['createdAt'] = createdAt;
    data['gender'] = gender;
    data['dateOfBirth'] = dateOfBirth;
    data['isActive'] = isActive;

    /// ROLE
    data['role'] = role?.value;

    /// EXTRA ROLE FIELDS
    data['title'] = title;
    data['buildingOffice'] = buildingOffice;
    data['suid'] = suid;

    if (addAddresses != null) {
      data['customerAddresses'] =
          addAddresses!.map((address) => address.toJson()).toList();
    }

    return data;
  }
}