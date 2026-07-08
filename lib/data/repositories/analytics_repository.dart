import '../app_config.dart';
import '../models/analytics_data.dart';
import '../models/menu_item.dart';
import '../models/order.dart';
import '../models/voucher.dart';

class AnalyticsRepository {
  /// Computes real analytics from the vendor's actual order history, scoped
  /// to [period] — or, if both [customStart] and [customEnd] are given, to
  /// that explicit "By Date" range instead (period is then only used for
  /// the chart series granularity and comparison-window math doesn't apply,
  /// since an arbitrary historical range has no natural "previous window").
  /// [avgRating]/[ratingCount] come from the vendor's own restaurant doc —
  /// there's no per-order rating trail this repo can safely query itself
  /// (see analytics-plan notes on the `ratings` collection's rule shape).
  /// [vouchers] and [menuItems] are the vendor's live catalog — needed to
  /// join order-level voucher codes and menu items against something, since
  /// orders alone don't carry a code's type/value or a full item list.
  AnalyticsSummary getSummary(
    List<VendorOrder> orders, {
    AnalyticsPeriod period = AnalyticsPeriod.weekly,
    double avgRating = 0,
    int ratingCount = 0,
    List<Voucher> vouchers = const [],
    List<MenuItem> menuItems = const [],
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final now = DateTime.now();
    final isCustomRange = customStart != null && customEnd != null;
    final delivered = orders.where((o) => o.status == OrderStatus.delivered).toList();
    final cancelled = orders.where((o) => o.status == OrderStatus.cancelled).toList();

    final (periodStart, prevWindowStart) = _windowBounds(period, now);
    final windowStart = isCustomRange ? customStart : periodStart;
    // Custom end is inclusive of the whole selected day.
    final windowEnd = isCustomRange ? customEnd.add(const Duration(days: 1)) : now;

    bool inWindow(VendorOrder o) =>
        o.placedAt.isAfter(windowStart) && o.placedAt.isBefore(windowEnd);

    final windowOrders = delivered.where(inWindow).toList();
    final prevWindowOrders = isCustomRange
        ? const <VendorOrder>[]
        : delivered
            .where((o) => o.placedAt.isAfter(prevWindowStart) && o.placedAt.isBefore(windowStart))
            .toList();
    final windowCancelled = cancelled.where(inWindow).toList();
    final windowAllOrders = orders.where(inWindow).toList();

    final totalRevenue = windowOrders.fold(0.0, (sum, o) => sum + o.total);
    final totalOrders = windowOrders.length;
    final avgOrderValue = totalOrders == 0 ? 0.0 : totalRevenue / totalOrders;

    final prevRevenue = prevWindowOrders.fold(0.0, (sum, o) => sum + o.total);
    final revenueChange = prevRevenue == 0
        ? (totalRevenue > 0 ? 100.0 : 0.0)
        : ((totalRevenue - prevRevenue) / prevRevenue) * 100;
    final ordersChange = prevWindowOrders.isEmpty
        ? (windowOrders.isNotEmpty ? 100.0 : 0.0)
        : ((totalOrders - prevWindowOrders.length) / prevWindowOrders.length) * 100;

    // Best-selling items within the window, by quantity sold.
    final itemStats = <String, (int qty, double revenue)>{};
    for (final o in windowOrders) {
      for (final item in o.items) {
        final existing = itemStats[item.name] ?? (0, 0.0);
        itemStats[item.name] = (existing.$1 + item.qty, existing.$2 + item.subtotal);
      }
    }
    final topItems = itemStats.entries
        .map((e) => TopItemStat(name: e.key, qty: e.value.$1, revenue: e.value.$2))
        .toList()
      ..sort((a, b) => b.qty.compareTo(a.qty));
    final topItem = topItems.isEmpty ? '—' : topItems.first.name;

    // Discount vs full-price split within the window.
    final discountedOrders = windowOrders.where((o) => o.discount > 0).toList();
    final fullPriceOrders = windowOrders.where((o) => o.discount <= 0).toList();
    final discountStats = DiscountStats(
      discountedOrders: discountedOrders.length,
      discountedRevenue: discountedOrders.fold(0.0, (sum, o) => sum + o.total),
      totalDiscountGiven: discountedOrders.fold(0.0, (sum, o) => sum + o.discount),
      fullPriceOrders: fullPriceOrders.length,
      fullPriceRevenue: fullPriceOrders.fold(0.0, (sum, o) => sum + o.total),
    );

    // Pickup vs delivery split within the window.
    final pickup = windowOrders.where((o) => !o.isDelivery).toList();
    final delivery = windowOrders.where((o) => o.isDelivery).toList();
    final orderTypeStats = OrderTypeStats(
      pickupOrders: pickup.length,
      pickupRevenue: pickup.fold(0.0, (sum, o) => sum + o.total),
      deliveryOrders: delivery.length,
      deliveryRevenue: delivery.fold(0.0, (sum, o) => sum + o.total),
    );

    final cancellationRate =
        windowAllOrders.isEmpty ? 0.0 : windowCancelled.length / windowAllOrders.length * 100;

    // 'Rejected' = this restaurant declined before ever accepting it.
    // 'Cancelled' = the customer cancelled it themselves. Both share
    // VendorOrder.status == cancelled — cancelledBy is what tells them
    // apart (see firestore.rules / order history Rejected/Cancelled split).
    final outcomeStats = OutcomeStats(
      completed: windowOrders.length,
      cancelledByCustomer: windowCancelled.where((o) => !o.wasRejectedByVendor).length,
      rejectedByVendor: windowCancelled.where((o) => o.wasRejectedByVendor).length,
    );

    final netRevenueStats = _buildNetRevenueStats(windowOrders, totalRevenue);
    final operationsStats = _buildOperationsStats(windowAllOrders, windowCancelled);
    final menuGaps = _buildMenuGaps(windowOrders, menuItems);
    final voucherStats = _buildVoucherStats(windowOrders, vouchers);
    final customerStats = _buildCustomerStats(windowOrders, delivered, windowStart);

    return AnalyticsSummary(
      period: period,
      totalRevenue: totalRevenue,
      totalOrders: totalOrders,
      avgOrderValue: avgOrderValue,
      avgRating: avgRating,
      ratingCount: ratingCount,
      topItem: topItem,
      revenueChange: revenueChange,
      ordersChange: ordersChange,
      weeklyRevenue: isCustomRange
          ? _buildCustomSeries(customStart, customEnd, delivered)
          : _buildSeries(period, delivered, now),
      topItems: topItems.take(5).toList(),
      discountStats: discountStats,
      orderTypeStats: orderTypeStats,
      cancelledOrders: windowCancelled.length,
      cancellationRate: cancellationRate,
      outcomeStats: outcomeStats,
      netRevenueStats: netRevenueStats,
      operationsStats: operationsStats,
      menuGaps: menuGaps,
      voucherStats: voucherStats,
      customerStats: customerStats,
    );
  }

  // ── Net revenue (gross → commission → take-home) ───────────────────────────

  /// Applies the vendor's real live commission rate to each delivered order
  /// in the window, the same way order settlement does (commission base is
  /// subtotal minus any vendor-funded discount). Client-side estimate —
  /// matches the rate at CALCULATION time, not necessarily the rate that was
  /// active when each individual historical order actually settled if the
  /// platform has changed it since.
  NetRevenueStats _buildNetRevenueStats(List<VendorOrder> windowOrders, double grossRevenue) {
    final commission = Constant.adminCommission;
    final totalCommission = windowOrders.fold<double>(0.0, (sum, o) {
      final base = (o.subtotal - o.discount).clamp(0, double.infinity);
      return sum + Constant.calculateAdminCommission(
        amount: base.toStringAsFixed(2),
        adminCommission: commission,
      );
    });

    String label;
    if (commission == null || commission.active != true) {
      label = 'No commission configured';
    } else if (commission.isFix == true) {
      label = 'QAR ${commission.value ?? '0'} fixed per order';
    } else {
      label = '${commission.value ?? '0'}% commission';
    }

    return NetRevenueStats(
      grossRevenue: grossRevenue,
      commissionAmount: totalCommission,
      commissionLabel: label,
    );
  }

  // ── Operations: peak hours/day + accept speed + accept/reject rate ────────

  OperationsStats _buildOperationsStats(
    List<VendorOrder> windowAllOrders,
    List<VendorOrder> windowCancelled,
  ) {
    final byHour = List<int>.filled(24, 0);
    final byWeekday = List<int>.filled(7, 0); // 0=Mon .. 6=Sun
    for (final o in windowAllOrders) {
      byHour[o.placedAt.hour]++;
      byWeekday[o.placedAt.weekday - 1]++;
    }
    int? argMax(List<int> xs) {
      var best = -1, bestI = -1;
      for (var i = 0; i < xs.length; i++) {
        if (xs[i] > best) { best = xs[i]; bestI = i; }
      }
      return best <= 0 ? null : bestI;
    }

    final acceptDurations = <double>[];
    for (final o in windowAllOrders) {
      final acceptedAt = o.acceptedAt;
      if (acceptedAt == null) continue;
      final minutes = acceptedAt.difference(o.placedAt).inSeconds / 60.0;
      if (minutes >= 0) acceptDurations.add(minutes);
    }
    final avgAccept = acceptDurations.isEmpty
        ? null
        : acceptDurations.reduce((a, b) => a + b) / acceptDurations.length;

    // "Accepted" = ever moved past new/placed (has an acceptedAt OR is past
    // acceptance in the outcome pie i.e. completed). "Rejected" = cancelled
    // by the vendor before ever accepting.
    final acceptedCount = windowAllOrders.where((o) =>
        o.acceptedAt != null || o.status == OrderStatus.delivered).length;
    final rejectedCount = windowCancelled.where((o) => o.wasRejectedByVendor).length;

    return OperationsStats(
      ordersByHour: byHour,
      ordersByWeekday: byWeekday,
      peakHour: argMax(byHour),
      peakWeekday: argMax(byWeekday),
      avgAcceptMinutes: avgAccept,
      acceptedCount: acceptedCount,
      rejectedCount: rejectedCount,
    );
  }

  // ── Menu gaps: items with zero orders in the window ────────────────────────

  /// Matched by name against order line items — orders don't carry a stable
  /// item id, so a since-renamed item can misleadingly show as "never
  /// ordered" even if an earlier version of it sold. Only currently-available
  /// items are considered (a vendor-hidden item isn't a "gap" to fix).
  List<MenuGap> _buildMenuGaps(List<VendorOrder> windowOrders, List<MenuItem> menuItems) {
    final orderedNames = <String>{};
    for (final o in windowOrders) {
      for (final item in o.items) {
        orderedNames.add(item.name.trim().toLowerCase());
      }
    }
    return menuItems
        .where((m) => m.isAvailable && !orderedNames.contains(m.name.trim().toLowerCase()))
        .map((m) => MenuGap(name: m.name, category: m.category))
        .toList();
  }

  // ── Voucher performance ─────────────────────────────────────────────────────

  List<VoucherPerformanceStat> _buildVoucherStats(
    List<VendorOrder> windowOrders,
    List<Voucher> vouchers,
  ) {
    if (vouchers.isEmpty) return const [];
    final byCode = <String, List<VendorOrder>>{};
    for (final o in windowOrders) {
      final code = o.voucherCode;
      if (code == null || code.isEmpty) continue;
      byCode.putIfAbsent(code.toUpperCase(), () => []).add(o);
    }
    return vouchers.map((v) {
      final code = v.code.toUpperCase();
      final used = byCode[code] ?? const <VendorOrder>[];
      return VoucherPerformanceStat(
        code: v.code,
        displayValue: v.displayValue,
        isActive: v.isActive,
        ordersUsed: used.length,
        revenueGenerated: used.fold(0.0, (sum, o) => sum + o.total),
        discountGiven: used.fold(0.0, (sum, o) => sum + o.discount),
      );
    }).toList()
      ..sort((a, b) => b.ordersUsed.compareTo(a.ordersUsed));
  }

  // ── Customer insights ───────────────────────────────────────────────────────

  /// New vs. returning is decided against [allDelivered] (the vendor's FULL
  /// order history, not just the window) — a customer only counts as
  /// "returning" if they have a delivered order strictly before [windowStart].
  CustomerStats _buildCustomerStats(
    List<VendorOrder> windowOrders,
    List<VendorOrder> allDelivered,
    DateTime windowStart,
  ) {
    if (windowOrders.isEmpty) {
      return const CustomerStats(
        uniqueCustomers: 0,
        newCustomers: 0,
        returningCustomers: 0,
        avgItemsPerOrder: 0,
        topCustomers: [],
      );
    }

    final firstOrderAt = <String, DateTime>{};
    for (final o in allDelivered) {
      final id = o.customerId;
      if (id == null || id.isEmpty) continue;
      final existing = firstOrderAt[id];
      if (existing == null || o.placedAt.isBefore(existing)) {
        firstOrderAt[id] = o.placedAt;
      }
    }

    // Orders with no resolvable customerId (shouldn't normally happen) are
    // excluded from the per-customer breakdown but still count in
    // avgItemsPerOrder below, since that's a per-order metric, not per-customer.
    final byCustomer = <String, List<VendorOrder>>{};
    for (final o in windowOrders) {
      final id = o.customerId;
      if (id == null || id.isEmpty) continue;
      byCustomer.putIfAbsent(id, () => []).add(o);
    }

    var newCustomers = 0;
    var returningCustomers = 0;
    for (final id in byCustomer.keys) {
      final first = firstOrderAt[id];
      if (first != null && first.isBefore(windowStart)) {
        returningCustomers++;
      } else {
        newCustomers++;
      }
    }

    final topCustomers = byCustomer.entries.map((e) {
      final orders = e.value;
      return TopCustomerStat(
        name: orders.first.customerName,
        orders: orders.length,
        spent: orders.fold(0.0, (sum, o) => sum + o.total),
      );
    }).toList()
      ..sort((a, b) => b.spent.compareTo(a.spent));

    final totalItems = windowOrders.fold<int>(0, (sum, o) => sum + o.itemCount);

    return CustomerStats(
      uniqueCustomers: byCustomer.length,
      newCustomers: newCustomers,
      returningCustomers: returningCustomers,
      avgItemsPerOrder: windowOrders.isEmpty ? 0 : totalItems / windowOrders.length,
      topCustomers: topCustomers.take(5).toList(),
    );
  }

  /// One bar per day for a "By Date" range of up to 31 days; beyond that,
  /// one bar per 7-day bucket so a multi-month range doesn't render
  /// hundreds of slivers.
  List<DailyRevenue> _buildCustomSeries(
    DateTime start, DateTime end, List<VendorOrder> delivered,
  ) {
    final totalDays = end.difference(start).inDays + 1;
    if (totalDays <= 31) {
      return List.generate(totalDays, (i) {
        final day = start.add(Duration(days: i));
        final dayOrders = delivered.where((o) =>
            o.placedAt.year == day.year && o.placedAt.month == day.month && o.placedAt.day == day.day);
        return DailyRevenue(
          label: '${day.day}/${day.month}',
          amount: dayOrders.fold(0.0, (sum, o) => sum + o.total),
          orders: dayOrders.length,
        );
      });
    }
    final buckets = (totalDays / 7).ceil();
    return List.generate(buckets, (i) {
      final bucketStart = start.add(Duration(days: 7 * i));
      final bucketEnd = bucketStart.add(const Duration(days: 7));
      final bucketOrders =
          delivered.where((o) => o.placedAt.isAfter(bucketStart) && o.placedAt.isBefore(bucketEnd));
      return DailyRevenue(
        label: '${bucketStart.day}/${bucketStart.month}',
        amount: bucketOrders.fold(0.0, (sum, o) => sum + o.total),
        orders: bucketOrders.length,
      );
    });
  }

  /// Returns (currentWindowStart, previousWindowStart) for the comparison
  /// used by the % change indicators.
  (DateTime, DateTime) _windowBounds(AnalyticsPeriod period, DateTime now) {
    switch (period) {
      case AnalyticsPeriod.daily:
        final today = DateTime(now.year, now.month, now.day);
        return (today, today.subtract(const Duration(days: 1)));
      case AnalyticsPeriod.weekly:
        return (now.subtract(const Duration(days: 7)), now.subtract(const Duration(days: 14)));
      case AnalyticsPeriod.monthly:
        return (now.subtract(const Duration(days: 30)), now.subtract(const Duration(days: 60)));
    }
  }

  /// Builds the chart series at the granularity matching [period]:
  /// daily -> last 14 days, weekly -> last 8 weeks, monthly -> last 6 months.
  List<DailyRevenue> _buildSeries(AnalyticsPeriod period, List<VendorOrder> delivered, DateTime now) {
    switch (period) {
      case AnalyticsPeriod.daily:
        const dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return List.generate(14, (i) {
          final day = now.subtract(Duration(days: 13 - i));
          final dayOrders = delivered.where((o) =>
              o.placedAt.year == day.year && o.placedAt.month == day.month && o.placedAt.day == day.day);
          return DailyRevenue(
            label: dayLabels[day.weekday - 1],
            amount: dayOrders.fold(0.0, (sum, o) => sum + o.total),
            orders: dayOrders.length,
          );
        });
      case AnalyticsPeriod.weekly:
        return List.generate(8, (i) {
          final weekEnd = now.subtract(Duration(days: 7 * (7 - i)));
          final weekStart = weekEnd.subtract(const Duration(days: 7));
          final weekOrders =
              delivered.where((o) => o.placedAt.isAfter(weekStart) && o.placedAt.isBefore(weekEnd));
          return DailyRevenue(
            label: 'W${i + 1}',
            amount: weekOrders.fold(0.0, (sum, o) => sum + o.total),
            orders: weekOrders.length,
          );
        });
      case AnalyticsPeriod.monthly:
        const monthLabels = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];
        return List.generate(6, (i) {
          final monthsAgo = 5 - i;
          final month = DateTime(now.year, now.month - monthsAgo);
          final monthOrders = delivered.where(
              (o) => o.placedAt.year == month.year && o.placedAt.month == month.month);
          return DailyRevenue(
            label: monthLabels[month.month - 1],
            amount: monthOrders.fold(0.0, (sum, o) => sum + o.total),
            orders: monthOrders.length,
          );
        });
    }
  }
}
