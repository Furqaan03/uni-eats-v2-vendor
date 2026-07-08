/// Production order status constants — ported from the original app's
/// `constant/order_status.dart` (UI color/title helpers stripped; v2 has its
/// own theming).
class OrderStatus {
  static const String orderPending = "order_pending";
  static const String orderAccepted = "order_accepted";
  static const String orderRejected = "order_rejected";
  static const String orderComplete = "order_complete";
  static const String orderCancel = "order_cancel";
  static const String orderOnReady = "order_on_ready";
  static const String driverAccepted = "driver_accepted";
  static const String driverRejected = "driver_rejected";
  static const String driverPickup = "driver_picked";
}
