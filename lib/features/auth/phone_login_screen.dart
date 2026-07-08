import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/vendor_provider.dart';
import '../../core/utils/page_transitions.dart';
import '../navigation/main_nav_shell.dart';
import '../onboarding/cold_apply_screen.dart';

/// Phone (SMS OTP) sign-in for existing vendors — the original prod app's
/// primary login method. Two steps: enter a Qatar number, then the 6-digit
/// code. New numbers with no vendor account are routed to Apply for access.
class VendorPhoneLoginScreen extends StatefulWidget {
  const VendorPhoneLoginScreen({super.key});

  @override
  State<VendorPhoneLoginScreen> createState() => _VendorPhoneLoginScreenState();
}

class _VendorPhoneLoginScreenState extends State<VendorPhoneLoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  String? _error;
  String _phoneE164 = '';

  // OTP resend throttle — SMS costs money and unthrottled resend enables
  // SMS-bombing. Block resend for a cooldown after each send.
  Timer? _cooldownTimer;
  int _cooldown = 0;

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = 45);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _cooldown = _cooldown - 1);
      if (_cooldown <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  String get _normalizedPhone {
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    return '+974$digits';
  }

  Future<void> _sendCode() async {
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) {
      setState(() => _error = 'Enter a valid 8-digit Qatar number.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _phoneE164 = _normalizedPhone;
    });

    final auth = context.read<VendorAuthProvider>();
    final error = await auth.sendPhoneOtp(
      _phoneE164,
      onAutoVerified: (result) {
        if (!mounted) return;
        _handleResult(result);
      },
    );

    if (!mounted) return;
    setState(() {
      _loading = false;
      if (error != null) {
        _error = error;
      } else {
        _codeSent = true;
      }
    });
    if (error == null) _startCooldown();
  }

  Future<void> _verifyCode() async {
    if (_otpCtrl.text.trim().length < 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<VendorAuthProvider>();
    final result = await auth.verifyPhoneOtp(_otpCtrl.text);
    if (!mounted) return;
    setState(() => _loading = false);
    _handleResult(result);
  }

  void _handleResult(VendorPhoneSignInResult result) {
    if (result.error != null) {
      setState(() => _error = result.error);
      return;
    }
    if (result.needsApplication) {
      Navigator.of(context)
          .pushReplacement(fadeSlidePage(const ColdApplyScreen()));
      return;
    }
    final auth = context.read<VendorAuthProvider>();
    final session = auth.session;
    if (session == null) return;
    context.read<VendorProvider>().setRestaurant(
          id: session.restaurantId,
          name: session.restaurantName,
          location: session.restaurantLocation,
        );
    Navigator.of(context).pushReplacement(fadeSlidePage(const MainNavShell()));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final surface = isDark ? AppColors.darkSurface : AppColors.white;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        foregroundColor: textPrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(
                _codeSent ? 'Enter the code' : 'Sign in with phone',
                style: Theme.of(context)
                    .textTheme
                    .displaySmall
                    ?.copyWith(color: textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                _codeSent
                    ? 'We sent a 6-digit code to $_phoneE164'
                    : 'We\'ll text you a verification code.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: textSecondary),
              ),
              const SizedBox(height: 32),

              if (!_codeSent) ...[
                Text('Phone number',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: textPrimary)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: border),
                      ),
                      child: Text('🇶🇦 +974',
                          style: TextStyle(
                              color: textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border),
                        ),
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          autofocus: true,
                          maxLength: 8,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          style: TextStyle(color: textPrimary, fontSize: 15),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '5512 3344',
                            hintStyle: TextStyle(
                                color: textPrimary.withValues(alpha: 0.4)),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Text('Verification code',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: textPrimary)),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(
                        color: textPrimary,
                        fontSize: 22,
                        letterSpacing: 8,
                        fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: '••••••',
                      border: InputBorder.none,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: (_loading || _cooldown > 0) ? null : _sendCode,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                      _cooldown > 0 ? 'Resend code in ${_cooldown}s' : 'Resend code',
                      style: TextStyle(
                          color: _cooldown > 0
                              ? AppColors.primary.withValues(alpha: 0.5)
                              : AppColors.primary,
                          fontWeight: FontWeight.w600)),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.error)),
              ],

              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _loading
                      ? null
                      : (_codeSent ? _verifyCode : _sendCode),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_codeSent ? 'Verify & sign in' : 'Send code',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
