import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../data/app_config.dart';
import '../data/collection_name.dart';
import '../data/enums/delivery_type.dart';
import '../data/firestore_service.dart';
import '../data/models/coupon_model.dart';
import '../data/models/order_model.dart' as prod;
import '../data/models/product_model.dart';
import '../data/models/wallet_transaction_model.dart';
import '../data/models/withdraw_model.dart';
import '../data/order_status.dart' as prod_status;
import '../data/models/order.dart';
import '../data/models/voucher.dart';

/// Firebase is always on now that the app speaks the production backend —
/// kept as a const so the provider's guarded branches stay valid.
const kUseFirebase = true;

/// Adapter between v2's UI models and the PRODUCTION Firestore schema
/// (`orders`/`vendors`/`product`/`coupon`/`owner`/`driver`/
/// `withdrawal_history` — see lib/data/). All reads translate prod docs into
/// v2 models; all writes reproduce the original vendor app's exact write
/// shapes (status constants, side fields like `acceptedAt` /
/// `foodIsReadyToPickup`, wallet settlement on completion).
class FirestoreOrderService {
  FirestoreOrderService._();
  static final FirestoreOrderService instance = FirestoreOrderService._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  // Prod in-flight delivery statuses that occupy a driver slot.
  static const _inFlightDeliveryStatuses = {
    prod_status.OrderStatus.driverAccepted,
    prod_status.OrderStatus.driverPickup,
  };

  /// Live delivery-capacity signal (v2 feature, prod collections): online
  /// drivers × 3 slots minus in-flight deliveries.
  Stream<bool> streamDeliveryCapacity() {
    late StreamController<bool> controller;
    int onlineDrivers = 0;
    int inFlight = 0;
    StreamSubscription? driversSub;
    StreamSubscription? ordersSub;
    const maxOrdersPerDriver = 3;

    controller = StreamController<bool>.broadcast(
      onListen: () {
        driversSub = _db
            .collection(CollectionName.driver)
            .where('isOnline', isEqualTo: true)
            .snapshots()
            .listen((snap) {
          onlineDrivers = snap.docs.length;
          controller.add((onlineDrivers * maxOrdersPerDriver) - inFlight > 0);
        }, onError: (Object e) => controller.addError(e));

        ordersSub = _db
            .collection(CollectionName.orders)
            .where('deliveryType',
                isEqualTo: DeliveryType.homeDelivery.value)
            .snapshots()
            .listen((snap) {
          inFlight = snap.docs
              .where((d) => _inFlightDeliveryStatuses
                  .contains(d.data()['orderStatus'] as String?))
              .length;
          controller.add((onlineDrivers * maxOrdersPerDriver) - inFlight > 0);
        }, onError: (Object e) => controller.addError(e));
      },
      onCancel: () async {
        await driversSub?.cancel();
        await ordersSub?.cancel();
      },
    );
    return controller.stream;
  }

  // ── Orders ────────────────────────────────────────────────────────────────

  /// Real-time stream of this vendor's orders (prod schema), newest first.
  /// Sorted client-side to avoid a composite index.
  Stream<List<VendorOrder>> streamVendorOrders(String vendorId) {
    return _db
        .collection(CollectionName.orders)
        .where('vendorId', isEqualTo: vendorId)
        .snapshots()
        .map((snap) {
      final orders = <VendorOrder>[];
      for (final d in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(d.data());
          data['id'] ??= d.id;
          orders.add(_vendorOrderFromProd(prod.OrderModel.fromJson(data)));
        } catch (e) {
          developer.log('Skipping unparsable order doc', error: e);
        }
      }
      orders.sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return orders;
    });
  }

  static OrderType _orderTypeOf(prod.OrderModel o) {
    final pickup = o.deliveryType == DeliveryType.takeaway.value;
    final scheduled = o.scheduledTime != null;
    if (pickup) return scheduled ? OrderType.scheduledPickup : OrderType.pickup;
    return scheduled ? OrderType.scheduledDelivery : OrderType.delivery;
  }

  static VendorOrder _vendorOrderFromProd(prod.OrderModel o) {
    final orderType = _orderTypeOf(o);
    final pickup =
        orderType == OrderType.pickup || orderType == OrderType.scheduledPickup;

    final status = switch (o.orderStatus) {
      prod_status.OrderStatus.orderPending => OrderStatus.newOrder,
      prod_status.OrderStatus.orderAccepted ||
      prod_status.OrderStatus.driverAccepted ||
      prod_status.OrderStatus.driverRejected =>
        OrderStatus.preparing,
      prod_status.OrderStatus.orderOnReady => OrderStatus.ready,
      prod_status.OrderStatus.driverPickup =>
        pickup ? OrderStatus.delivered : OrderStatus.onTheWay,
      prod_status.OrderStatus.orderComplete => OrderStatus.delivered,
      prod_status.OrderStatus.orderCancel ||
      prod_status.OrderStatus.orderRejected =>
        OrderStatus.cancelled,
      _ => OrderStatus.newOrder,
    };

    final items = (o.items ?? [])
        .map((c) => OrderItem(
              name: c.productName ?? '',
              qty: c.quantity ?? 1,
              price: (c.itemPrice ?? 0).toDouble(),
            ))
        .toList();

    return VendorOrder(
      id: o.id ?? '',
      orderNumber: '#${Constant.shortOrderId(o.id ?? '')}',
      customerName: o.customerAddress?.name?.isNotEmpty == true
          ? o.customerAddress!.name!
          : 'Customer',
      customerPhone: '',
      items: items,
      status: status,
      placedAt: o.createdAt?.toDate() ?? DateTime.now(),
      estimatedMinutes: int.tryParse(o.preparationTime ?? '') ?? 15,
      orderType: orderType,
      scheduledFor: o.scheduledTime?.toDate(),
      deliveryAddress: o.customerAddress?.getFullAddress(),
      discount: double.tryParse(o.discount ?? '0') ?? 0,
      deliveryFee: double.tryParse(o.deliveryCharge ?? '0') ?? 0,
      paymentMethod: (o.paymentType?.toLowerCase().contains('wallet') ?? false)
          ? PaymentMethod.wallet
          : PaymentMethod.card,
      specialInstructions: o.cookingInstruction,
      cancelReason: o.cancelledReason,
      cancelledBy: o.orderStatus == prod_status.OrderStatus.orderRejected
          ? 'vendor'
          : o.cancelledBy,
      voucherCode: (o.coupon?.isVendorOffer == true &&
              (o.coupon?.code?.isNotEmpty ?? false))
          ? o.coupon!.code
          : null,
      acceptedAt: o.acceptedAt?.toDate(),
      customerId: o.customerId,
    );
  }

  Future<prod.OrderModel?> _getOrder(String orderId) =>
      FireStoreUtils.getOrderById(orderId);

  /// Push a status update for an order — translates v2's status strings into
  /// the prod status constants + side fields the original vendor app wrote.
  Future<void> updateOrderStatus(String orderId, String status,
      {String? cancelReason}) async {
    final ref = _db.collection(CollectionName.orders).doc(orderId);
    switch (status) {
      // Vendor accepted — prod has no awaiting-driver state; the kitchen
      // starts at acceptance and drivers pick up ready orders.
      case 'awaitingDriver':
      case 'preparing':
        await ref.update({
          'orderStatus': prod_status.OrderStatus.orderAccepted,
          'acceptedAt': Timestamp.now(),
          'foodIsReadyToPickup': false,
        });
      case 'ready':
        await ref.update({
          'orderStatus': prod_status.OrderStatus.orderOnReady,
          'foodIsReadyToPickup': true,
        });
      case 'pickedUp':
      case 'delivered':
        await ref.update({
          'orderStatus': prod_status.OrderStatus.orderComplete,
          'paymentStatus': true,
        });
        await _settleOrderToWallet(orderId);
      case 'cancelled':
        await ref.update({
          'orderStatus': prod_status.OrderStatus.orderRejected,
          'cancelledBy': 'vendor',
          if (cancelReason != null) 'cancelledReason': cancelReason,
        });
      default:
        developer.log('updateOrderStatus: unmapped status "$status" ignored');
    }
  }

  Future<void> updatePreparationTime(String orderId, int minutes) =>
      FireStoreUtils.updatePreparationTime(orderId: orderId, minutes: minutes);

  /// Ported from the original `addPaymentInWalletForRestaurant`: on order
  /// completion, debit the admin commission from the owner wallet and credit
  /// the order amount (non-cash payments), each with a wallet_transaction log.
  Future<void> _settleOrderToWallet(String orderId) async {
    try {
      final order = await _getOrder(orderId);
      final owner = Constant.ownerModel;
      if (order == null || owner?.id == null) return;

      final subTotal = double.tryParse(order.subTotal ?? '0') ?? 0;
      final discount = double.tryParse(order.discount ?? '0') ?? 0;
      final tax = (order.taxList != null && order.taxList!.isNotEmpty)
          ? Constant.calculateTax(
              amount: subTotal.toString(), taxModel: order.taxList![0])
          : 0.0;

      double finalOwnerAmount;
      double commissionBase;
      if (order.coupon != null && order.coupon!.isVendorOffer == true) {
        finalOwnerAmount = subTotal + tax - discount;
        commissionBase = subTotal - discount;
      } else {
        finalOwnerAmount = subTotal + tax;
        commissionBase = subTotal;
      }

      final commissionAmount = Constant.calculateAdminCommission(
        amount: commissionBase.toStringAsFixed(2),
        adminCommission: order.adminCommission,
      ).toStringAsFixed(2);

      final debitLogged =
          await FireStoreUtils.setWalletTransaction(WalletTransactionModel(
        id: const Uuid().v4(),
        amount: commissionAmount,
        createdDate: Timestamp.now(),
        paymentType: order.paymentType,
        transactionId: order.transactionPaymentId,
        userId: owner!.id!,
        isCredit: false,
        type: Constant.owner,
        note: 'Admin Commission',
      ));
      if (debitLogged == true) {
        await FireStoreUtils.updateOwnerWalletDebited(
            amount: commissionAmount, ownerID: owner.id!);
      }

      if (order.paymentType != 'Cash on Delivery') {
        final creditLogged =
            await FireStoreUtils.setWalletTransaction(WalletTransactionModel(
          id: const Uuid().v4(),
          amount: finalOwnerAmount.toStringAsFixed(2),
          createdDate: Timestamp.now(),
          paymentType: order.paymentType,
          transactionId: order.transactionPaymentId,
          userId: owner.id!,
          isCredit: true,
          type: Constant.owner,
          note: 'Order Amount',
        ));
        if (creditLogged == true) {
          await FireStoreUtils.updateOwnerWallet(
              amount: finalOwnerAmount.toStringAsFixed(2), ownerID: owner.id!);
        }
      }
    } catch (e, stack) {
      developer.log('Order wallet settlement failed',
          error: e, stackTrace: stack);
    }
  }

  // ── Menu (prod `product` collection) ─────────────────────────────────────

  static Map<String, dynamic> _menuMapFromProduct(ProductModel p, int index) =>
      {
        'id': p.id ?? '',
        'name': p.productName ?? '',
        'description': p.description ?? '',
        'price': double.tryParse(p.price ?? '0') ?? 0,
        'category': (p.categoryModel?.categoryName?.isNotEmpty ?? false)
            ? p.categoryModel!.categoryName
            : 'Menu',
        'isAvailable': (p.inStock ?? true) && (p.status ?? true),
        'prepMinutes': 10,
        'imagePath':
            (p.productImage?.isNotEmpty ?? false) ? p.productImage : null,
        'discountPercent': (p.discount != null &&
                p.discount!.isNotEmpty &&
                p.discountType != 'Fix Price')
            ? double.tryParse(p.discount!)
            : null,
        'tags': [if (p.itemTag != null && p.itemTag!.isNotEmpty) p.itemTag!],
        'sortIndex': index,
      };

  Future<List<Map<String, dynamic>>> fetchMenuItems(String restaurantId) async {
    final products = await FireStoreUtils.getProductList(restaurantId) ?? [];
    return [
      for (var i = 0; i < products.length; i++)
        _menuMapFromProduct(products[i], i)
    ];
  }

  /// Create/update a prod `product` doc from a v2 MenuItem map.
  /// Read-modify-write so fields v2's UI doesn't model (variations, addons,
  /// category ids, review counters) are never dropped from existing docs.
  Future<void> upsertMenuItem(
      String restaurantId, Map<String, dynamic> data) async {
    final id = data['id'] as String;
    final ref = _db.collection(CollectionName.product).doc(id);
    final existing = await ref.get();
    final isAvailable = data['isAvailable'] as bool? ?? true;
    final tags = (data['tags'] as List?)?.cast<String>() ?? const [];
    final discount = (data['discountPercent'] as num?)?.toDouble();

    final update = <String, dynamic>{
      'id': id,
      'vendorId': restaurantId,
      'productName': data['name'] ?? '',
      'description': data['description'] ?? '',
      'price': (data['price'] as num?)?.toString() ?? '0',
      'inStock': isAvailable,
      'itemTag': tags.isNotEmpty ? tags.first : '',
      'discount': discount != null ? discount.toString() : '',
      'discountType': discount != null ? 'Percentage' : '',
      if (data['imagePath'] != null) 'productImage': data['imagePath'],
      // v2-only display fields, additive on the prod doc:
      'prepMinutes': data['prepMinutes'] ?? 10,
      'calories': data['calories'],
      'sortIndex': data['sortIndex'] ?? 0,
      'categoryModel': {'categoryName': data['category'] ?? 'Menu'},
    };
    if (!existing.exists) {
      update['status'] = true;
      update['createAt'] = Timestamp.now();
      update['addonsList'] = [];
      update['variationList'] = [];
      update['reviewSum'] = '0.0';
      update['reviewCount'] = '0.0';
    }
    await ref.set(update, SetOptions(merge: true));
  }

  Future<void> deleteMenuItemDoc(String restaurantId, String itemId) =>
      _db.collection(CollectionName.product).doc(itemId).delete();

  /// Availability toggle → prod `inStock` on the product doc itself (v2's
  /// separate `menuAvailability` doc is gone; prod's customer app reads
  /// `inStock`).
  Future<void> updateItemAvailability(
      String restaurantId, String itemId, bool isAvailable) async {
    await _db
        .collection(CollectionName.product)
        .doc(itemId)
        .update({'inStock': isAvailable});
  }

  // ── Restaurant profile (prod `vendors` doc) ───────────────────────────────

  /// Vendor doc translated into the map keys v2's provider expects.
  Future<Map<String, dynamic>?> fetchRestaurantInfo(String restaurantId) async {
    final vendor = await FireStoreUtils.getRestaurant(restaurantId);
    if (vendor == null) return null;
    final raw = await _db
        .collection(CollectionName.vendors)
        .doc(restaurantId)
        .get()
        .then((s) => s.data() ?? const <String, dynamic>{});
    return {
      'name': vendor.vendorName,
      'location': vendor.address?.getFullAddress(),
      'isOpen': vendor.isOnline,
      'isBusy': vendor.isBusy,
      'category': vendor.cuisineName,
      // v2-only additive fields stored alongside the prod schema:
      'description': raw['description'],
      'deliveryTimeMin': raw['deliveryTimeMin'],
      'minOrder': raw['minOrder'],
      'offersDelivery': raw['offersDelivery'],
      'offersPickup': raw['offersPickup'],
      'openingHours': raw['openingHours'],
      'adminSuspended': vendor.active == false,
      // Prod restaurant-level rating aggregate — real customer ratings, no
      // extra collection query needed (and no rules change: this doc is
      // already read for every other profile field above).
      'reviewSum': double.tryParse(vendor.reviewSum ?? '0') ?? 0.0,
      'reviewCount': double.tryParse(vendor.reviewCount ?? '0') ?? 0.0,
    };
  }

  /// Persist profile edits with prod field names; v2-only fields are written
  /// additively. `name` is NOT written here — renames go through the admin
  /// approval queue (see [submitNameChangeRequest]).
  Future<void> updateRestaurantInfo(
    String restaurantId, {
    String? name,
    String? location,
    bool? isOpen,
    bool? isBusy,
    String? category,
    String? description,
    int? deliveryTimeMin,
    double? minOrder,
    bool? offersDelivery,
    bool? offersPickup,
    Map<String, dynamic>? openingHours,
  }) async {
    await _db.collection(CollectionName.vendors).doc(restaurantId).set({
      if (location != null) 'address': {'address': location},
      if (isOpen != null) 'isOnline': isOpen,
      if (isBusy != null) 'isBusy': isBusy,
      if (category != null) 'cuisineName': category,
      if (description != null) 'description': description,
      if (deliveryTimeMin != null) 'deliveryTimeMin': deliveryTimeMin,
      if (minOrder != null) 'minOrder': minOrder,
      if (offersDelivery != null) 'offersDelivery': offersDelivery,
      if (offersPickup != null) 'offersPickup': offersPickup,
      if (openingHours != null) 'openingHours': openingHours,
    }, SetOptions(merge: true));
    // Keep the owner doc's open flag in sync the way the original app did.
    if (isOpen != null && Constant.ownerModel != null) {
      await _db
          .collection(CollectionName.owner)
          .doc(Constant.ownerModel!.id)
          .set({'isOpen': isOpen}, SetOptions(merge: true));
    }
  }

  // ── FCM tokens ────────────────────────────────────────────────────────────

  /// Multi-device token registry on the vendor doc (v2 additive field) plus
  /// the prod `owner.fcmToken` single token the original backend flows read.
  Future<void> saveRestaurantFcmToken(String restaurantId, String token) async {
    if (restaurantId.isEmpty || token.isEmpty) return;
    await _db.collection(CollectionName.vendors).doc(restaurantId).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
    final uid = FireStoreUtils.getCurrentUid();
    if (uid != null) {
      await _db
          .collection(CollectionName.owner)
          .doc(uid)
          .set({'fcmToken': token}, SetOptions(merge: true));
    }
  }

  Future<void> replaceRestaurantFcmToken(String restaurantId,
      {String? oldToken, required String newToken}) async {
    if (restaurantId.isEmpty || newToken.isEmpty) return;
    final doc = _db.collection(CollectionName.vendors).doc(restaurantId);
    if (oldToken != null && oldToken.isNotEmpty && oldToken != newToken) {
      await doc.set({
        'fcmTokens': FieldValue.arrayRemove([oldToken])
      }, SetOptions(merge: true));
    }
    await saveRestaurantFcmToken(restaurantId, newToken);
  }

  /// The customer's FCM token(s) for an order — prod orders don't embed
  /// tokens; read the customer profile like the original vendor app did.
  Future<List<String>> fetchCustomerFcmTokensForOrder(String orderId) async {
    final order = await _getOrder(orderId);
    if (order?.customerId == null) return const [];
    final user =
        await FireStoreUtils.getCustomerUserProfile(order!.customerId!);
    final token = user?.fcmToken;
    return (token != null && token.isNotEmpty) ? [token] : const [];
  }

  /// FCM tokens of genuinely available drivers — prod availability rules
  /// (active + online + free + has a token) via the ported service.
  Future<List<String>> fetchAvailableDriverTokens() async {
    final drivers = await FireStoreUtils.getAvailableDrivers();
    final tokens = <String>{};
    for (final d in drivers) {
      final t = d.fcmToken;
      if (t != null && t.isNotEmpty) tokens.add(t);
    }
    return tokens.toList();
  }

  // ── Name-change approval queue (v2 additive collection) ──────────────────

  CollectionReference<Map<String, dynamic>> get _nameChangeRequestsCol =>
      _db.collection('nameChangeRequests');

  Future<String> submitNameChangeRequest({
    required String restaurantId,
    required String requestedName,
    required String requestedBy,
  }) async {
    final doc = _nameChangeRequestsCol.doc();
    await doc.set({
      'restaurantId': restaurantId,
      'requestedName': requestedName,
      'requestedBy': requestedBy,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Stream<List<Map<String, dynamic>>> streamNameChangeRequests(
      String restaurantId) {
    return _nameChangeRequestsCol
        .where('restaurantId', isEqualTo: restaurantId)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {...d.data(), 'id': d.id}).toList()
          ..sort((a, b) {
            final at = a['createdAt'] as Timestamp?;
            final bt = b['createdAt'] as Timestamp?;
            if (at == null || bt == null) return 0;
            return bt.compareTo(at);
          }));
  }

  // ── Vouchers → prod `coupon` collection ───────────────────────────────────

  static Voucher _voucherFromCoupon(CouponModel c) => Voucher(
        id: c.code ?? c.id ?? '',
        code: c.code ?? '',
        type: c.isFix == true ? VoucherType.flat : VoucherType.percentage,
        value: double.tryParse(c.amount ?? '0') ?? 0,
        minOrderAmount: double.tryParse(c.minAmount ?? '0') ?? 0,
        isActive: c.active ?? false,
        restaurantId: c.vendorId,
      );

  Stream<List<Voucher>> streamVouchers(String restaurantId) {
    return _db
        .collection(CollectionName.coupon)
        .where('isVendorOffer', isEqualTo: true)
        .where('vendorId', isEqualTo: restaurantId)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => _voucherFromCoupon(CouponModel.fromJson(d.data())))
            .toList());
  }

  /// Create or overwrite a coupon. Doc ID is the uppercased code so lookups
  /// by code stay O(1) for checkout.
  Future<void> upsertVoucher(Voucher voucher) async {
    final code = voucher.code.trim().toUpperCase();
    final coupon = CouponModel(
      id: code,
      code: code,
      title: voucher.displayValue,
      amount: voucher.value.toString(),
      minAmount: voucher.minOrderAmount.toString(),
      isFix: voucher.type == VoucherType.flat,
      active: voucher.isActive,
      isVendorOffer: true,
      isPrivate: false,
      vendorId: voucher.restaurantId,
      expireAt: Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 365))),
    );
    await _db
        .collection(CollectionName.coupon)
        .doc(code)
        .set(coupon.toJson(), SetOptions(merge: true));
  }

  Future<void> deleteVoucherDoc(String code) => _db
      .collection(CollectionName.coupon)
      .doc(code.trim().toUpperCase())
      .delete();

  // ── Payouts (prod wallet + `withdrawal_history`) ──────────────────────────

  /// Available payout = the prod owner wallet balance (credited per completed
  /// order by [_settleOrderToWallet] / the driver-completion flow).
  Future<double> fetchAvailablePayout(String restaurantId, String uid) async {
    final owner = await FireStoreUtils.getOwnerProfile(uid);
    return double.tryParse(owner?.walletAmount ?? '0') ?? 0;
  }

  Future<bool> hasPendingPayoutRequest(String uid) async {
    final snap = await _db
        .collection(CollectionName.withdrawalHistory)
        .where('ownerId', isEqualTo: uid)
        .where('paymentStatus', isEqualTo: 'Pending')
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  /// Opens a withdrawal request the way the original app did: debit the
  /// wallet up front (transactional — rejects overdraw), then write the
  /// `withdrawal_history` doc the admin reviews.
  Future<void> requestPayout({
    required String uid,
    required String restaurantId,
    required String name,
    required double amount,
  }) async {
    final debited = await FireStoreUtils.updateOwnerWalletDebited(
        amount: amount.toStringAsFixed(2), ownerID: uid);
    if (debited != true) {
      throw StateError('Insufficient wallet balance for this payout.');
    }
    final withdraw = WithdrawModel();
    withdraw.id = const Uuid().v4();
    withdraw.ownerId = uid;
    withdraw.paymentStatus = 'Pending';
    withdraw.type = 'restaurant';
    withdraw.amount = amount.toStringAsFixed(2);
    withdraw.note = name;
    withdraw.createdDate = Timestamp.now();
    final ok = await FireStoreUtils.setWithdrawRequest(withdraw);
    if (ok != true) {
      // Roll the debit back rather than silently eating the vendor's money.
      await FireStoreUtils.updateOwnerWallet(
          amount: amount.toStringAsFixed(2), ownerID: uid);
      throw StateError('Could not submit the payout request.');
    }
  }
}
