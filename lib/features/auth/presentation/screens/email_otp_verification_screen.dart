import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../../../shared/widgets/neon_button.dart';
import '../../models/auth_user.dart';
import '../../providers/auth_provider.dart';
import '../widgets/otp_countdown_banner.dart';

/// Shared Email OTP Verification Screen used after Signup or Unverified Login.
class EmailOtpVerificationScreen extends ConsumerStatefulWidget {
  final String? initialEmail;
  final OtpTimer? initialOtpTimer;

  const EmailOtpVerificationScreen({
    super.key,
    this.initialEmail,
    this.initialOtpTimer,
  });

  @override
  ConsumerState<EmailOtpVerificationScreen> createState() =>
      _EmailOtpVerificationScreenState();
}

class _EmailOtpVerificationScreenState
    extends ConsumerState<EmailOtpVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _otpController = TextEditingController();

  OtpTimer? _otpTimer;
  bool _isResending = false;
  Timer? _errorTimer;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
    _otpTimer = widget.initialOtpTimer;
    _emailController.addListener(_onFieldChanged);
    _otpController.addListener(_onFieldChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authNotifierProvider.notifier).clearError();
    });
  }

  void _onFieldChanged() {
    if (ref.read(authNotifierProvider).errorMessage != null) {
      _errorTimer?.cancel();
      ref.read(authNotifierProvider.notifier).clearError();
    }
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _emailController.removeListener(_onFieldChanged);
    _otpController.removeListener(_onFieldChanged);
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleVerifyOtp() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final otp = _otpController.text.trim();

    final result = await ref.read(authNotifierProvider.notifier).verifyOtp(
          email: email,
          otp: otp,
        );

    if (!mounted) return;

    if (result.success) {
      AppToast.showSuccess(context, result.message);
      context.go('/');
    } else {
      AppToast.showError(context, result.message);
      _errorTimer?.cancel();
      _errorTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) {
          ref.read(authNotifierProvider.notifier).clearError();
        }
      });
    }
  }

  Future<void> _handleResendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      AppToast.showError(context, 'Please enter a valid email to resend OTP');
      return;
    }

    setState(() => _isResending = true);
    final result = await ref.read(authNotifierProvider.notifier).resendOtp(email);
    if (!mounted) return;

    setState(() {
      _isResending = false;
      if (result.success && result.otpTimer != null) {
        _otpTimer = result.otpTimer;
      }
    });

    if (result.success) {
      AppToast.showSuccess(context, result.message);
    } else {
      AppToast.showError(context, result.message);
    }
  }

  void _returnToLogin() {
    ref.read(authNotifierProvider.notifier).clearError();
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final hasLockedEmail = (widget.initialEmail ?? '').trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'VERIFY ACCOUNT',
          style: GoogleFonts.orbitron(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: _returnToLogin,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Icon
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.available.withValues(alpha: 0.15),
                          border: Border.all(color: AppColors.available, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.available.withValues(alpha: 0.35),
                              blurRadius: 20,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.mark_email_unread_outlined,
                          size: 44,
                          color: AppColors.available,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    Text(
                      'EMAIL OTP VERIFICATION',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.orbitron(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Enter the 6-digit verification code sent to your registered email address to verify your merchant account.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.rajdhani(
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Live OTP Expiration Timer Banner
                    if (_otpTimer != null) ...[
                      OtpCountdownBanner(otpTimer: _otpTimer),
                      const SizedBox(height: 18),
                    ],

                    // Error Banner
                    if (authState.errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.occupied.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.occupied.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: AppColors.occupied, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                authState.errorMessage!,
                                style: GoogleFonts.rajdhani(
                                  color: AppColors.occupied,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Email Field
                    _buildLabel('MERCHANT EMAIL ADDRESS'),
                    TextFormField(
                      controller: _emailController,
                      readOnly: hasLockedEmail,
                      keyboardType: TextInputType.emailAddress,
                      style: GoogleFonts.rajdhani(
                        color: hasLockedEmail ? AppColors.textSecondary : AppColors.textPrimary,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: 'merchant@gaminglounge.com',
                        hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.email_outlined, color: AppColors.primary, size: 18),
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Email is required';
                        if (!v.contains('@') || !v.contains('.')) return 'Invalid email';
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    // OTP Input & Resend Link
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildLabel('6-DIGIT VERIFICATION CODE'),
                        TextButton(
                          onPressed: _isResending ? null : _handleResendOtp,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            _isResending ? 'Sending...' : 'Resend OTP',
                            style: GoogleFonts.rajdhani(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextFormField(
                      controller: _otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.orbitron(
                        color: AppColors.available,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 10,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '000000',
                        hintStyle: GoogleFonts.orbitron(
                          color: AppColors.textMuted.withValues(alpha: 0.5),
                          letterSpacing: 10,
                        ),
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.available, width: 1.5),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().length != 6) {
                          return 'Please enter the 6-digit OTP';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 26),

                    // Verify & Continue Button
                    NeonButton(
                      label: authState.isLoading ? 'VERIFYING...' : 'VERIFY & SIGN IN',
                      icon: authState.isLoading ? null : Icons.verified_user_outlined,
                      color: AppColors.available,
                      height: 48,
                      fontSize: 13,
                      onPressed: authState.isLoading ? null : _handleVerifyOtp,
                    ),
                    const SizedBox(height: 18),

                    // Return to Login Screen
                    Center(
                      child: TextButton.icon(
                        icon: const Icon(Icons.arrow_back, size: 16, color: AppColors.textSecondary),
                        label: Text(
                          'Return to Login',
                          style: GoogleFonts.rajdhani(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        onPressed: _returnToLogin,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: GoogleFonts.orbitron(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: AppColors.textSecondary,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
