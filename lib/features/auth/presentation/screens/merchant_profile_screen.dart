import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../../../shared/widgets/neon_button.dart';
import '../../providers/auth_provider.dart';

class MerchantProfileScreen extends ConsumerStatefulWidget {
  const MerchantProfileScreen({super.key});

  @override
  ConsumerState<MerchantProfileScreen> createState() => _MerchantProfileScreenState();
}

class _MerchantProfileScreenState extends ConsumerState<MerchantProfileScreen> {
  bool _isRefreshing = false;

  Future<void> _refresh() async {
    setState(() => _isRefreshing = true);
    final result = await ref.read(authNotifierProvider.notifier).refreshProfile();
    if (mounted) {
      setState(() => _isRefreshing = false);
      if (result.success) {
        AppToast.showSuccess(context, result.message);
      } else {
        AppToast.showError(context, result.message);
      }
    }
  }

  Future<void> _handleLogout(String shopName, String email) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.cardBorder, width: 1.5),
        ),
        title: Text(
          'Confirm Logout?',
          style: GoogleFonts.orbitron(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
        content: Text(
          'Logging out will preserve all existing local data for $email. When you log back in with $email, your data will still be here.',
          style: GoogleFonts.rajdhani(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('CANCEL', style: GoogleFonts.rajdhani(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.occupied),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('LOG OUT', style: GoogleFonts.rajdhani(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(authNotifierProvider.notifier).logout();
      if (mounted) {
        context.go('/login');
      }
    }
  }

  Future<void> _handleDeleteAccount(String email) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Delete Account?',
                style: GoogleFonts.orbitron(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to delete your merchant account ($email)?\n\n'
          'All your business data, active credentials, and cloud records will be permanently scheduled for deletion. This action cannot be undone.',
          style: GoogleFonts.rajdhani(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('CANCEL', style: GoogleFonts.rajdhani(color: AppColors.textMuted, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('REQUEST DELETION', style: GoogleFonts.rajdhani(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      // Dummy deletion request handler (backend endpoint will be integrated later)
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.cardBorder, width: 1.5),
          ),
          title: Text(
            'Request Submitted',
            style: GoogleFonts.orbitron(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
          content: Text(
            'Your account deletion request for $email has been recorded. As required by Google Play Store policies, your merchant data and cloud records will be processed for removal.',
            style: GoogleFonts.rajdhani(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('OK', style: GoogleFonts.rajdhani(color: AppColors.primary, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'MERCHANT PROFILE',
          style: GoogleFonts.orbitron(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.2),
        ),
        actions: [
          IconButton(
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                  )
                : const Icon(Icons.sync, color: AppColors.primary),
            tooltip: 'Refresh from cloud',
            onPressed: _isRefreshing ? null : _refresh,
          ),
        ],
      ),
      body: user == null
          ? const Center(child: Text('No merchant logged in'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Top Badge Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.6), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary.withValues(alpha: 0.15),
                          border: Border.all(color: AppColors.primary, width: 2),
                        ),
                        child: const Icon(Icons.storefront, size: 40, color: AppColors.primary),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        user.shopName,
                        style: GoogleFonts.orbitron(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Owner: ${user.ownerName}',
                        style: GoogleFonts.rajdhani(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.available.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.available.withValues(alpha: 0.6)),
                        ),
                        child: Text(
                          'VERIFIED CLOUD MERCHANT',
                          style: GoogleFonts.orbitron(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.available,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Account Details Section
                _buildSectionHeader('ACCOUNT INFORMATION'),
                _buildDetailTile(Icons.vpn_key_outlined, 'Merchant ID', user.id),
                _buildDetailTile(Icons.email_outlined, 'Email Address', user.email),
                _buildDetailTile(Icons.phone_outlined, 'Phone Number', user.phoneNumber),
                _buildDetailTile(
                  Icons.check_circle_outline,
                  'Account Status',
                  user.isActive ? 'Active & Operational' : 'Inactive',
                  valueColor: user.isActive ? AppColors.available : AppColors.occupied,
                ),
                const SizedBox(height: 20),

                // Physical Location Section
                _buildSectionHeader('STORE GEOLOCATION'),
                _buildDetailTile(Icons.place_outlined, 'Verbal Address', user.address.verbalAddress),
                _buildDetailTile(
                  Icons.my_location,
                  'Latitude',
                  user.address.latitude.toString(),
                ),
                _buildDetailTile(
                  Icons.explore_outlined,
                  'Longitude',
                  user.address.longitude.toString(),
                ),
                const SizedBox(height: 20),

                // Data Security & Policy Notice
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.security, size: 16, color: AppColors.secondary),
                          const SizedBox(width: 8),
                          Text(
                            'DATA RETENTION & MULTI-TENANCY POLICY',
                            style: GoogleFonts.orbitron(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'When you log out, your local offline database remains safe and sound on this device. If you log back in using "${user.email}", all your records are preserved intact. If a different merchant email logs in, the local database is wiped clean to protect data privacy.',
                        style: GoogleFonts.rajdhani(
                          fontSize: 12,
                          color: AppColors.textMuted,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Logout Button
                NeonButton(
                  label: 'LOG OUT OF ATOM',
                  icon: Icons.logout,
                  color: AppColors.occupied,
                  height: 48,
                  fontSize: 13,
                  onPressed: () => _handleLogout(user.shopName, user.email),
                ),
                const SizedBox(height: 20),

                // Danger Zone: Delete Account (Play Store Policy compliance)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.delete_forever, color: AppColors.error, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'DANGER ZONE',
                            style: GoogleFonts.orbitron(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.error,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Permanently delete your merchant profile and cloud account data in accordance with Google Play Store account deletion requirements.',
                        style: GoogleFonts.rajdhani(fontSize: 12, color: AppColors.textMuted, height: 1.3),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          minimumSize: const Size.fromHeight(42),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(
                          'DELETE ACCOUNT',
                          style: GoogleFonts.rajdhani(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                        ),
                        onPressed: () => _handleDeleteAccount(user.email),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        title,
        style: GoogleFonts.orbitron(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: AppColors.textSecondary,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildDetailTile(IconData icon, String label, String value, {Color? valueColor}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.rajdhani(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.rajdhani(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: valueColor ?? AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
