import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/providers/vendor_provider.dart';

class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.vendor});
  final VendorProvider vendor;

  @override
  Widget build(BuildContext context) {
    if (!vendor.isStatusLoaded) {
      return const _StatusBannerSkeleton();
    }

    final isOpen = vendor.isOpen;
    final isBusy = vendor.isBusy;
    final bg = isOpen ? AppColors.primary : const Color(0xFF3A3A3A);
    final borderColor = isOpen
        ? AppColors.primaryLight.withValues(alpha: 0.4)
        : Colors.white.withValues(alpha: 0.1);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: isOpen
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                )
              ]
            : [],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Open / Close cell ─────────────────────────────────────────────
            Expanded(
              child: _StatusCell(
                dot: _PulsingDot(active: isOpen),
                title: vendor.isAdminSuspended
                    ? 'Suspended'
                    : (isOpen ? 'Open' : 'Closed'),
                caption: 'Accepting orders',
                toggle: _IosToggle(
                  value: isOpen,
                  onChanged: vendor.isAdminSuspended
                      ? null
                      : (_) => _confirmOpen(context, vendor),
                ),
              ),
            ),

            // ── Vertical divider ──────────────────────────────────────────────
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: Colors.white.withValues(alpha: 0.15),
            ),

            // ── Busy / Not Busy cell ──────────────────────────────────────────
            Expanded(
              child: _StatusCell(
                dot: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: isBusy
                        ? AppColors.error
                        : Colors.white.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                ),
                title: isBusy ? 'Busy Mode' : 'Not Busy',
                caption: 'Longer wait times',
                toggle: Opacity(
                  opacity: isOpen ? 1.0 : 0.4,
                  child: _IosToggle(
                    value: isBusy,
                    onChanged:
                        isOpen ? (_) => _confirmBusy(context, vendor) : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmOpen(BuildContext context, VendorProvider vendor) async {
    final isOpen = vendor.isOpen;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(isOpen ? 'Close Restaurant?' : 'Open Restaurant?'),
        content: Text(
          isOpen
              ? 'You will stop receiving new orders. Existing orders are not affected.'
              : 'You will start receiving new orders immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isOpen ? AppColors.error : AppColors.primary,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isOpen ? 'Yes, Close' : 'Yes, Open'),
          ),
        ],
      ),
    );
    if (ok == true) vendor.toggleOpen();
  }

  Future<void> _confirmBusy(BuildContext context, VendorProvider vendor) async {
    final isBusy = vendor.isBusy;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(isBusy ? 'Resume Normal Mode?' : 'Switch to Busy Mode?'),
        content: Text(
          isBusy
              ? 'New orders will come in at normal pace.'
              : 'Orders will still be accepted but customers will see longer wait times.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isBusy ? 'Resume' : 'Go Busy'),
          ),
        ],
      ),
    );
    if (ok == true) vendor.toggleBusy();
  }
}

// ── One status cell: dot + label row, caption, toggle stacked below ──────────

class _StatusCell extends StatelessWidget {
  const _StatusCell({
    required this.dot,
    required this.title,
    required this.caption,
    required this.toggle,
  });

  final Widget dot;
  final String title;
  final String caption;
  final Widget toggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            dot,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 8),
        toggle,
      ],
    );
  }
}

// ── Loading skeleton shown until the persisted open/busy status loads ───────

class _StatusBannerSkeleton extends StatelessWidget {
  const _StatusBannerSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar({double width = double.infinity, double height = 14}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    Widget cell() => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                        color: Colors.grey, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: bar(height: 12)),
                ],
              ),
              const SizedBox(height: 6),
              bar(width: 90, height: 9),
              const SizedBox(height: 8),
              bar(width: 62, height: 26),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          cell(),
          Container(
            width: 1,
            height: 26,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: Colors.white.withValues(alpha: 0.15),
          ),
          cell(),
        ],
      ),
    );
  }
}

// ── Custom iOS-style toggle with ON/OFF label ────────────────────────────────

class _IosToggle extends StatefulWidget {
  const _IosToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<_IosToggle> createState() => _IosToggleState();
}

class _IosToggleState extends State<_IosToggle>
    with SingleTickerProviderStateMixin {
  // Track width is wider to fit label text
  static const _trackW = 62.0;
  static const _trackH = 26.0;
  static const _thumbD = 20.0;
  static const _pad = 3.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: widget.value ? 1.0 : 0.0,
  );

  late final Animation<double> _slide =
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut);

  // Green when ON, red when OFF
  late final Animation<Color?> _track = ColorTween(
    begin: const Color(0xFFB71C1C), // dark red
    end: const Color(0xFF1B5E20),   // dark green
  ).animate(_slide);

  @override
  void didUpdateWidget(_IosToggle old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) {
      widget.value ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onChanged != null
          ? () => widget.onChanged!(!widget.value)
          : null,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          // Thumb travels from left (_pad) to right (_trackW - _pad - _thumbD)
          const travel = _trackW - _pad * 2 - _thumbD;
          final thumbLeft = _pad + _slide.value * travel;

          // Label sits on the opposite side of the thumb
          final isOn = _slide.value > 0.5;

          return Container(
            width: _trackW,
            height: _trackH,
            decoration: BoxDecoration(
              color: _track.value,
              borderRadius: BorderRadius.circular(_trackH / 2),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.25),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Label — appears on the side opposite to the thumb
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 180),
                  left: isOn ? _pad + 4 : null,
                  right: isOn ? null : _pad + 4,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: (_slide.value - 0.5).abs() > 0.2 ? 1.0 : 0.0,
                    child: Text(
                      isOn ? 'ON' : 'OFF',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                // Thumb
                Positioned(
                  left: thumbLeft,
                  child: Container(
                    width: _thumbD,
                    height: _thumbD,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Pulsing status dot ───────────────────────────────────────────────────────

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.active});
  final bool active;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
            color: Colors.grey, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.5 + 0.5 * _controller.value),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.4 * _controller.value),
              blurRadius: 6,
            ),
          ],
        ),
      ),
    );
  }
}
