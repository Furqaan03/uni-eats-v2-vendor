import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/order.dart';
import '../../core/providers/vendor_provider.dart';
import '../../widgets/notification_sheet.dart';
import 'widgets/kpi_card.dart';
import 'widgets/order_tile.dart';
import 'widgets/status_banner.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _scrollController = ScrollController();
  int _tab = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Consumer<VendorProvider>(
      builder: (context, vendor, _) {
        final newCount = vendor.newOrders.length + vendor.awaitingDriverOrders.length;
        final preparingCount = vendor.preparingOrders.length;
        final readyCount =
            vendor.readyOrders.length + vendor.outForDeliveryOrders.length;

        return Scaffold(
          body: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: vendor.refresh,
            child: CustomScrollView(
              controller: _scrollController,
              slivers: [
                _buildAppBar(context, theme, isDark, vendor),
                SliverPadding(
                  padding: AppSpacing.screenInsets.copyWith(top: 16, bottom: 8),
                  sliver: SliverToBoxAdapter(child: StatusBanner(vendor: vendor)),
                ),
                SliverPadding(
                  padding: AppSpacing.screenInsets.copyWith(top: 12, bottom: 8),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: KpiCard(
                            icon: Icons.fiber_new_rounded,
                            label: 'New Orders',
                            value: '$newCount',
                            color: AppColors.statusNew,
                            selected: _tab == 0,
                            onTap: () => setState(() => _tab = 0),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiCard(
                            icon: Icons.outdoor_grill_rounded,
                            label: 'Preparing',
                            value: '$preparingCount',
                            color: AppColors.statusPreparing,
                            selected: _tab == 1,
                            onTap: () => setState(() => _tab = 1),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiCard(
                            icon: Icons.check_circle_rounded,
                            label: 'Ready',
                            value: '$readyCount',
                            color: AppColors.statusReady,
                            selected: _tab == 2,
                            onTap: () => setState(() => _tab = 2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ..._buildTabSlivers(_tab, vendor, theme),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Selected-tab content ────────────────────────────────────────────────────

  List<Widget> _buildTabSlivers(int tab, VendorProvider vendor, ThemeData theme) {
    final slivers = <Widget>[];
    bool empty;

    switch (tab) {
      case 0:
        if (vendor.newOrders.isNotEmpty) {
          slivers.addAll(_orderSection('New Orders', vendor.newOrders,
              AppColors.statusNew, vendor));
        }
        if (vendor.awaitingDriverOrders.isNotEmpty) {
          slivers.addAll(_orderSection('Awaiting Driver',
              vendor.awaitingDriverOrders, AppColors.statusNew, vendor));
        }
        empty = vendor.newOrders.isEmpty && vendor.awaitingDriverOrders.isEmpty;
        break;
      case 1:
        if (vendor.preparingOrders.isNotEmpty) {
          slivers.addAll(_orderSection('Preparing', vendor.preparingOrders,
              AppColors.statusPreparing, vendor));
        }
        empty = vendor.preparingOrders.isEmpty;
        break;
      default:
        if (vendor.readyOrders.isNotEmpty) {
          slivers.addAll(_orderSection('Ready for Pickup', vendor.readyOrders,
              AppColors.statusReady, vendor));
        }
        if (vendor.outForDeliveryOrders.isNotEmpty) {
          slivers.addAll(_orderSection('Out for Delivery',
              vendor.outForDeliveryOrders, AppColors.statusReady, vendor));
        }
        empty = vendor.readyOrders.isEmpty && vendor.outForDeliveryOrders.isEmpty;
    }

    if (empty) slivers.add(_emptySliver(theme, tab));
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 16)));
    return slivers;
  }

  List<Widget> _orderSection(
    String title,
    List<VendorOrder> orders,
    Color accent,
    VendorProvider vendor,
  ) {
    return [
      SliverPadding(
        padding: AppSpacing.screenInsets.copyWith(top: 16),
        sliver: SliverToBoxAdapter(
          child: _SectionHeader(
              title: title, count: orders.length, accentColor: accent),
        ),
      ),
      SliverPadding(
        padding: AppSpacing.screenInsets.copyWith(top: 8, bottom: 4),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (ctx, i) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrderTile(order: orders[i], vendor: vendor),
            ),
            childCount: orders.length,
          ),
        ),
      ),
    ];
  }

  Widget _emptySliver(ThemeData theme, int tab) {
    const messages = [
      ('No new orders', 'Incoming orders will appear here.'),
      ('Nothing being prepared', 'Accepted orders you start will show here.'),
      ('Nothing ready yet', 'Orders ready for pickup will show here.'),
    ];
    final (heading, sub) = messages[tab];
    return SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      sliver: SliverToBoxAdapter(
        child: Column(
          children: [
            Icon(Icons.check_circle_outline_rounded,
                size: 56, color: AppColors.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            Text(heading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(sub,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.outline)),
          ],
        ),
      ),
    );
  }

  // ── Compact app bar ─────────────────────────────────────────────────────────

  SliverAppBar _buildAppBar(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    VendorProvider vendor,
  ) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.primaryDark,
      foregroundColor: Colors.white,
      automaticallyImplyLeading: false,
      titleSpacing: AppSpacing.screenPadding,
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient:
              isDark ? AppColors.darkHeroGradient : AppColors.lightHeroGradient,
        ),
      ),
      title: Row(
        children: [
          const Icon(Icons.restaurant_menu_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(
            'Uni Eats',
            style: GoogleFonts.fredoka(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18),
          ),
          Container(
            margin: const EdgeInsets.only(left: 6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'vendor',
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: _NotificationBell(count: vendor.unreadCount),
        ),
      ],
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.accentColor,
  });

  final String title;
  final int count;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
                color: accentColor, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text(title, style: theme.textTheme.titleMedium),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: accentColor, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

// ── Notification bell ─────────────────────────────────────────────────────────

class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      backgroundColor: AppColors.error,
      offset: const Offset(-2, 2),
      child: IconButton(
        icon: const Icon(Icons.notifications_outlined, color: Colors.white),
        onPressed: () => showNotificationSheet(context),
      ),
    );
  }
}
