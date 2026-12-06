import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../../../shared/widgets/neon_button.dart';
import '../../models/access_entitlements.dart';
import '../../providers/access_provider.dart';

/// Dialog for viewing current access limits/features, syncing from cloud,
/// or pasting a manual RS256 fallback access token when backend is offline.
class AccessTokenDialog extends ConsumerStatefulWidget {
  const AccessTokenDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const AccessTokenDialog(),
    );
  }

  @override
  ConsumerState<AccessTokenDialog> createState() => _AccessTokenDialogState();
}

class _AccessTokenDialogState extends ConsumerState<AccessTokenDialog> {
  final _tokenController = TextEditingController();
  bool _isApplyingManual = false;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _handleCloudSync() async {
    final res = await ref.read(accessNotifierProvider.notifier).syncNow();
    if (!mounted) return;
    if (res.success) {
      AppToast.showSuccess(context, res.message);
    } else {
      AppToast.showError(context, res.message);
    }
  }

  Future<void> _handleApplyManualToken() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      AppToast.showError(context, 'Please paste an access token first.');
      return;
    }

    setState(() => _isApplyingManual = true);
    final res =
        await ref.read(accessNotifierProvider.notifier).applyManualToken(token);
    if (!mounted) return;
    setState(() => _isApplyingManual = false);

    if (res.success) {
      _tokenController.clear();
      AppToast.showSuccess(context, res.message);
    } else {
      AppToast.showError(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accessState = ref.watch(accessNotifierProvider);
    final ent = accessState.entitlements;
    final expiryStr = ent.expiresAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(ent.expiresAt!.toLocal())
        : 'Not active (Free defaults)';

    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.cardBorder, width: 1.5),
      ),
      title: Row(
        children: [
          Icon(
            ent.isVerified ? Icons.verified_user : Icons.lock_outline,
            color: ent.isVerified ? AppColors.available : AppColors.secondary,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'ACCESS & LICENSE',
              style: GoogleFonts.orbitron(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Current Status Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: ent.isVerified
                        ? AppColors.available.withValues(alpha: 0.45)
                        : AppColors.cardBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ent.isVerified
                              ? (ent.isManualFallback
                                  ? 'OFFLINE TOKEN ACTIVE'
                                  : 'CLOUD ACCESS VERIFIED')
                              : 'FREE DEFAULT TIER',
                          style: GoogleFonts.orbitron(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: ent.isVerified
                                ? AppColors.available
                                : AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${ent.enabledFeatureCount}/${FeatureKey.values.length} Features',
                          style: GoogleFonts.rajdhani(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Limits: ${ent.limits.maxRooms} Rooms • ${ent.limits.maxCustomers} Customers • ${ent.limits.maxGames} Games',
                      style: GoogleFonts.rajdhani(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Valid Until: $expiryStr',
                      style: GoogleFonts.rajdhani(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Cloud Sync Button
              NeonButton(
                label: accessState.isSyncing && !_isApplyingManual
                    ? 'SYNCING...'
                    : 'SYNC ACCESS FROM CLOUD',
                icon: Icons.sync,
                color: AppColors.primary,
                height: 42,
                fontSize: 12,
                onPressed: accessState.isSyncing ? null : _handleCloudSync,
              ),
              const SizedBox(height: 18),

              // Manual Fallback Input
              Text(
                'MANUAL FALLBACK ACCESS TOKEN',
                style: GoogleFonts.orbitron(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'If the backend is unreachable, paste the RS256-signed token shared by support to unlock your plan offline.',
                style: GoogleFonts.rajdhani(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenController,
                maxLines: 4,
                style: GoogleFonts.rajdhani(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                ),
                decoration: InputDecoration(
                  hintText: 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9...',
                  hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.background,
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
                    borderSide:
                        const BorderSide(color: AppColors.secondary, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              NeonButton(
                label: _isApplyingManual
                    ? 'VERIFYING SIGNATURE...'
                    : 'VERIFY & APPLY TOKEN',
                icon: Icons.vpn_key_outlined,
                color: AppColors.secondary,
                height: 42,
                fontSize: 12,
                onPressed:
                    accessState.isSyncing ? null : _handleApplyManualToken,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'CLOSE',
            style: GoogleFonts.rajdhani(
              color: AppColors.textMuted,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
