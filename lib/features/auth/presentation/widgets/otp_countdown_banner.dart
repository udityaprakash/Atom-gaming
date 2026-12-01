import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/auth_user.dart';

/// Displays a live MM:SS countdown for OTP expiration based on [OtpTimer].
class OtpCountdownBanner extends StatefulWidget {
  final OtpTimer? otpTimer;

  const OtpCountdownBanner({super.key, required this.otpTimer});

  @override
  State<OtpCountdownBanner> createState() => _OtpCountdownBannerState();
}

class _OtpCountdownBannerState extends State<OtpCountdownBanner> {
  Timer? _countdownTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _initCountdown();
  }

  @override
  void didUpdateWidget(covariant OtpCountdownBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.otpTimer != widget.otpTimer) {
      _initCountdown();
    }
  }

  void _initCountdown() {
    _countdownTimer?.cancel();
    final timer = widget.otpTimer;
    if (timer == null) {
      _remainingSeconds = 0;
      return;
    }

    int initialSeconds = timer.expiresInSeconds;
    if (initialSeconds <= 0 && timer.expiresAt != null) {
      initialSeconds = timer.expiresAt!.difference(DateTime.now()).inSeconds;
    }
    _remainingSeconds = initialSeconds > 0 ? initialSeconds : 0;

    if (_remainingSeconds > 0) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        setState(() {
          if (_remainingSeconds > 0) {
            _remainingSeconds--;
          }
          if (_remainingSeconds <= 0) {
            t.cancel();
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.otpTimer == null) return const SizedBox.shrink();

    final isExpired = _remainingSeconds <= 0;
    final isUrgent = !isExpired && _remainingSeconds <= 60;
    final accentColor = isExpired
        ? AppColors.occupied
        : (isUrgent ? AppColors.endingSoon : AppColors.secondary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isExpired ? Icons.timer_off_outlined : Icons.timer_outlined,
            color: accentColor,
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            isExpired
                ? 'OTP expired — please tap Resend OTP'
                : 'OTP expires in ${_formatDuration(_remainingSeconds)}',
            style: GoogleFonts.orbitron(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: accentColor,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}
