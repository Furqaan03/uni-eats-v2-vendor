import 'models/admin_commission.dart';
import 'models/currency_model.dart';
import 'models/owner_model.dart';
import 'models/tax_model.dart';
import 'models/vendor_model.dart';

/// Runtime globals the ported data layer needs — the subset of the original
/// app's `Constant` actually referenced by `firestore_service.dart`, kept
/// under the same class name so ported code reads identically.
///
/// Deliberately NOT ported from the original `constant.dart`:
/// - `googleMapKey` (hardcoded API key in source — security flaw, flagged in
///   the audit; map keys belong in platform config with API restrictions)
/// - `notificationServerKey` (FCM server keys must never ship in an app)
/// - payment-gateway settings (card+wallet only per scope decision)
class Constant {
  Constant._();

  static OwnerModel? ownerModel;
  static VendorModel? vendorModel;
  static CurrencyModel? currencyModel;
  static AdminCommission? adminCommission;

  // Wallet-transaction `type` discriminators (prod schema values).
  static const String owner = 'owner';
  static const String driver = 'driver';
  static const String user = 'user';
  static const String restaurant = 'restaurant';

  // settings/constant document values, loaded by FireStoreUtils.getSettings().
  static String appName = '';
  static String radius = '50';
  static String minimumAmountToDeposit = '100';
  static String minimumAmountToWithdrawal = '100';
  static String termsAndConditions = '';
  static String privacyPolicy = '';
  static String aboutApp = '';
  static bool extraChargeGst = false;
  static bool isDocumentVerificationEnable = true;
  static bool isSelfDelivery = false;

  /// Ported verbatim from the original `Constant.calculateAdminCommission`.
  static double calculateAdminCommission(
      {String? amount, AdminCommission? adminCommission}) {
    double commission = 0.0;
    if (adminCommission != null && adminCommission.active == true) {
      final value = double.tryParse(adminCommission.value.toString()) ?? 0.0;
      if (adminCommission.isFix == true) {
        commission = value;
      } else {
        commission = ((double.tryParse(amount ?? '0') ?? 0.0) * value) / 100;
      }
    }
    return commission;
  }

  /// Ported verbatim from the original `Constant.calculateTax`.
  static double calculateTax({String? amount, TaxModel? taxModel}) {
    double taxAmount = 0.0;
    if (taxModel != null && taxModel.active == true) {
      final value = double.tryParse(taxModel.value.toString()) ?? 0.0;
      if (taxModel.isFix == true) {
        taxAmount = value;
      } else {
        taxAmount = ((double.tryParse(amount ?? '0') ?? 0.0) * value) / 100;
      }
    }
    return taxAmount;
  }

  /// Short display form of an order id (original `Constant.shortOrderId`).
  static String shortOrderId(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return trimmed;
    final match =
        RegExp(r'^([DP]).*?(\d{4})', caseSensitive: false).firstMatch(trimmed);
    if (match != null) {
      return '${match.group(1)!.toUpperCase()}${match.group(2)!}';
    }
    return trimmed.length >= 5 ? trimmed.substring(0, 5) : trimmed;
  }
}
