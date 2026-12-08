import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/access_entitlements.dart';
import '../../providers/access_provider.dart';
import 'sync_cooldown_button.dart';

/// Synchronous 0ms screen-level gate for paid features.
class FeatureGate extends ConsumerWidget {
  final FeatureKey feature;
  final Widget child;
  final String? appBarTitle;

  const FeatureGate({
    super.key,
    required this.feature,
    required this.child,
    this.appBarTitle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(featureEnabledProvider(feature));
    if (enabled) return child;

    final lockedBody = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.secondary.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.secondary.withValues(alpha: 0.15),
                    border: Border.all(color: AppColors.secondary, width: 1.5),
                  ),
                  child: const Icon(
                    Icons.lock_outline,
                    size: 36,
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${feature.displayName.toUpperCase()} LOCKED',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.orbitron(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  feature.description,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.rajdhani(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This feature is not enabled for your account. Once upgraded on the backend, tap Sync Access below.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.rajdhani(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 20),
                const SyncCooldownButton(
                  label: 'SYNC ACCESS',
                  icon: Icons.sync,
                  color: AppColors.primary,
                  height: 44,
                  fontSize: 12,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (appBarTitle == null) return lockedBody;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          appBarTitle!,
          style: GoogleFonts.orbitron(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
      ),
      body: lockedBody,
    );
  }
}

/// Helper dialog for action-level feature gates and numeric quota limits.
class LockedFeatureDialog {
  LockedFeatureDialog._();

  static Future<void> showFeature(BuildContext context, FeatureKey feature) {
    return _show(
      context,
      title: '${feature.displayName} Locked',
      message:
          '${feature.description}\n\nEnable this feature on your account and sync access to unlock it.',
    );
  }

  static Future<void> showQuotaLimit(
    BuildContext context, {
    required String resourceName,
    required int currentCount,
    required int maxAllowed,
  }) {
    return _show(
      context,
      title: '$resourceName Limit Reached',
      message:
          'Your current plan allows up to $maxAllowed $resourceName (currently $currentCount).\n\nUpgrade your plan on the backend and tap Sync Access to unlock more.',
    );
  }

  static Future<void> _show(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: AppColors.secondary.withValues(alpha: 0.6),
            width: 1.5,
          ),
        ),
        title: Row(
          children: [
            const Icon(Icons.lock_outline,
                color: AppColors.secondary, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title.toUpperCase(),
                style: GoogleFonts.orbitron(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: GoogleFonts.rajdhani(
            fontSize: 14,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'CLOSE',
              style: GoogleFonts.rajdhani(
                color: AppColors.textMuted,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          SyncCooldownButton(
            label: 'SYNC ACCESS',
            icon: Icons.sync,
            color: AppColors.primary,
            height: 36,
            fontSize: 11,
            onSuccess: () {
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }
}
