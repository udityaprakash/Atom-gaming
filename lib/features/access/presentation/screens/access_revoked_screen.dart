import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../widgets/sync_cooldown_button.dart';

/// Full-screen blocker shown when the verified access JWT reports `activity: false`.
/// Prevents access to Home or any tab; provides only a `RETRY` button with a 30s cooldown.
class AccessRevokedScreen extends ConsumerWidget {
  const AccessRevokedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.occupied.withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.occupied.withValues(alpha: 0.15),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.occupied.withValues(alpha: 0.15),
                            border: Border.all(
                              color: AppColors.occupied,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.block_rounded,
                            size: 46,
                            color: AppColors.occupied,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'ACCOUNT ACCESS REVOKED',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.orbitron(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          color: AppColors.occupied,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Your account access has been revoked or your validity period has ended. You cannot access your dashboard or tabs until access is restored from the server.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.rajdhani(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 26),
                      const SyncCooldownButton(
                        label: 'RETRY',
                        icon: Icons.refresh,
                        color: AppColors.primary,
                        height: 48,
                        fontSize: 13,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
