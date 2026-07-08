/// Production Firestore collection names — ported verbatim from the original
/// app's `constant/collection_name.dart`, const-ified (the original used
/// mutable `static String`, letting any code reassign a collection name at
/// runtime).
class CollectionName {
  static const String vendors = "vendors";
  static const String owner = "owner";
  static const String driver = "driver";
  static const String customers = "customers";
  static const String category = "category";
  static const String cuisine = "cuisine";
  static const String subCategory = "sub_category";
  static const String documents = "documents";
  static const String languages = "languages";
  static const String countryTax = "country_tax";
  static const String product = "product";
  static const String verifyVendor = "verify_vendor";
  static const String currencies = "currencies";
  static const String coupon = "coupon";
  static const String orders = "orders";
  static const String settings = "settings";
  static const String walletTransaction = "wallet_transaction";
  static const String transactionLog = "transaction_log";
  static const String chat = "chat";
  static const String bankDetails = "bank_details";
  static const String withdrawalHistory = "withdrawal_history";
  static const String notification = "notification";
  static const String review = "review_customer";
  static const String jobRequest = "job_request";
  static const String customersService = "customers_service";
  static const String banner = "banner";
  static const String onboardingScreen = "onboarding_screen";
  static const String universities = "universities";
}
