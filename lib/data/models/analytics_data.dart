enum AnalyticsPeriod { daily, weekly, monthly }

extension AnalyticsPeriodLabel on AnalyticsPeriod {
  String get label => switch (this) {
        AnalyticsPeriod.daily => 'Daily',
        AnalyticsPeriod.weekly => 'Weekly',
        AnalyticsPeriod.monthly => 'Monthly',
      };

  /// Human label for the summary window this period covers, e.g. "Today".
  String get windowLabel => switch (this) {
        AnalyticsPeriod.daily => 'Today',
        AnalyticsPeriod.weekly => 'This Week',
        AnalyticsPeriod.monthly => 'This Month',
      };
}

class DailyRevenue {
  const DailyRevenue({required this.label, required this.amount, required this.orders});
  final String label;
  final double amount;
  final int orders;
}

class TopItemStat {
  const TopItemStat({required this.name, required this.qty, required this.revenue});
  final String name;
  final int qty;
  final double revenue;
}

/// Breaks down orders into those that had a discount applied vs. full price.
class DiscountStats {
  const DiscountStats({
    required this.discountedOrders,
    required this.discountedRevenue,
    required this.totalDiscountGiven,
    required this.fullPriceOrders,
    required this.fullPriceRevenue,
  });

  final int discountedOrders;
  final double discountedRevenue; // revenue actually collected on discounted orders
  final double totalDiscountGiven; // sum of discount amounts given away
  final int fullPriceOrders;
  final double fullPriceRevenue;

  int get totalOrders => discountedOrders + fullPriceOrders;
  double get totalRevenue => discountedRevenue + fullPriceRevenue;
  double get discountedShare => totalOrders == 0 ? 0 : discountedOrders / totalOrders;
}

/// Breaks down every order in the window by how it ended — delivered,
/// cancelled by the customer, or rejected by this restaurant before
/// acceptance. Backs the order-outcome pie chart.
class OutcomeStats {
  const OutcomeStats({
    required this.completed,
    required this.cancelledByCustomer,
    required this.rejectedByVendor,
  });

  final int completed;
  final int cancelledByCustomer;
  final int rejectedByVendor;

  int get total => completed + cancelledByCustomer + rejectedByVendor;
}

/// Breaks down orders by pickup vs. delivery.
class OrderTypeStats {
  const OrderTypeStats({
    required this.pickupOrders,
    required this.pickupRevenue,
    required this.deliveryOrders,
    required this.deliveryRevenue,
  });

  final int pickupOrders;
  final double pickupRevenue;
  final int deliveryOrders;
  final double deliveryRevenue;

  int get totalOrders => pickupOrders + deliveryOrders;
}

/// Gross revenue vs. the platform commission taken out of it, and what the
/// vendor actually takes home. Commission is the vendor's real live rate
/// (`Constant.adminCommission`), applied per order the same way order
/// settlement computes it — percentage-of-subtotal or a flat fee.
class NetRevenueStats {
  const NetRevenueStats({
    required this.grossRevenue,
    required this.commissionAmount,
    required this.commissionLabel,
  });

  final double grossRevenue;
  final double commissionAmount;
  // e.g. "10% commission" or "QAR 2.00 fixed per order" — how the rate is
  // actually structured, for display next to the number.
  final String commissionLabel;

  double get netRevenue => grossRevenue - commissionAmount;
}

/// When orders come in and how fast the kitchen responds — the "how do I run
/// my kitchen" view. Peak hour/day are 24h int and Mon–Sun int so the UI
/// picks its own labels/locale formatting.
class OperationsStats {
  const OperationsStats({
    required this.ordersByHour,
    required this.ordersByWeekday,
    required this.peakHour,
    required this.peakWeekday,
    required this.avgAcceptMinutes,
    required this.acceptedCount,
    required this.rejectedCount,
  });

  // Index 0-23, order count placed in that hour (window-local, device tz).
  final List<int> ordersByHour;
  // Index 0-6 (Mon=0 .. Sun=6), order count placed on that weekday.
  final List<int> ordersByWeekday;
  final int? peakHour;
  final int? peakWeekday;
  // Null when no order in the window has both placedAt and acceptedAt.
  final double? avgAcceptMinutes;
  final int acceptedCount;
  final int rejectedCount;

  int get decidedCount => acceptedCount + rejectedCount;
  double get acceptRate => decidedCount == 0 ? 0 : acceptedCount / decidedCount * 100;
}

/// A menu item that got zero orders in the window, or the slowest-moving
/// items among those that did sell — matched to the live menu by name (order
/// line items don't carry a stable item id), so a since-renamed item can
/// appear as "never ordered" even if an old version of it sold before.
class MenuGap {
  const MenuGap({required this.name, required this.category});
  final String name;
  final String category;
}

/// One vendor-created voucher code's real performance: how many orders in
/// the window used it, how much revenue those orders brought in, and how
/// much discount it gave away. Codes with zero redemptions in the window
/// still appear (ordersUsed: 0) so a dead code is visible, not just absent.
class VoucherPerformanceStat {
  const VoucherPerformanceStat({
    required this.code,
    required this.displayValue,
    required this.isActive,
    required this.ordersUsed,
    required this.revenueGenerated,
    required this.discountGiven,
  });

  final String code;
  final String displayValue;
  final bool isActive;
  final int ordersUsed;
  final double revenueGenerated;
  final double discountGiven;
}

class TopCustomerStat {
  const TopCustomerStat({required this.name, required this.orders, required this.spent});
  final String name;
  final int orders;
  final double spent;
}

/// Who's ordering — new vs. returning is decided against the vendor's FULL
/// order history (not just this window): a customer counts as "returning"
/// only if they have a delivered order that predates the window start.
class CustomerStats {
  const CustomerStats({
    required this.uniqueCustomers,
    required this.newCustomers,
    required this.returningCustomers,
    required this.avgItemsPerOrder,
    required this.topCustomers,
  });

  final int uniqueCustomers;
  final int newCustomers;
  final int returningCustomers;
  final double avgItemsPerOrder;
  final List<TopCustomerStat> topCustomers;

  double get repeatRate => uniqueCustomers == 0 ? 0 : returningCustomers / uniqueCustomers * 100;
}

class AnalyticsSummary {
  const AnalyticsSummary({
    required this.period,
    required this.totalRevenue,
    required this.totalOrders,
    required this.avgOrderValue,
    required this.avgRating,
    required this.ratingCount,
    required this.topItem,
    required this.weeklyRevenue,
    required this.revenueChange,
    required this.ordersChange,
    required this.topItems,
    required this.discountStats,
    required this.orderTypeStats,
    required this.cancelledOrders,
    required this.cancellationRate,
    required this.outcomeStats,
    required this.netRevenueStats,
    required this.operationsStats,
    required this.menuGaps,
    required this.voucherStats,
    required this.customerStats,
  });

  final AnalyticsPeriod period;
  final double totalRevenue;
  final int totalOrders;
  final double avgOrderValue;
  final double avgRating;
  final int ratingCount;
  final String topItem;
  final List<DailyRevenue> weeklyRevenue;
  final double revenueChange;
  final double ordersChange;
  final List<TopItemStat> topItems;
  final DiscountStats discountStats;
  final OrderTypeStats orderTypeStats;
  final int cancelledOrders;
  final double cancellationRate;
  final OutcomeStats outcomeStats;
  final NetRevenueStats netRevenueStats;
  final OperationsStats operationsStats;
  final List<MenuGap> menuGaps;
  final List<VoucherPerformanceStat> voucherStats;
  final CustomerStats customerStats;
}
