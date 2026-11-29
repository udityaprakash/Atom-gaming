import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/neon_button.dart';

class PrivacyPolicySheet extends StatelessWidget {
  const PrivacyPolicySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: AppColors.cardBorder, width: 1.5),
      ),
      builder: (_) => const PrivacyPolicySheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.privacy_tip_outlined, color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PRIVACY POLICY & DATA DISCLOSURE',
                          style: GoogleFonts.orbitron(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'Last updated: November 2026',
                          style: GoogleFonts.rajdhani(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.cardBorder, height: 1),
              const SizedBox(height: 12),

              // Policy Content
              Expanded(
                child: ListView(
                  controller: scrollController,
                  children: [
                    _buildSection(
                      title: '1. Information We Collect',
                      body:
                          '• Merchant Account Information: Owner name, shop/gaming center name, email address, phone number, and password hash.\n'
                          '• Location Information: Precise and approximate GPS coordinates (latitude, longitude) during merchant registration to locate and verify your gaming arena on maps.\n'
                          '• Operational Data: Room details, active sessions, cash collection, and customer records stored securely on your local device database.',
                    ),
                    _buildSection(
                      title: '2. How Location Data Is Used',
                      body:
                          'Location data is accessed only when requested during shop registration to accurately pinpoint your gaming center. '
                          'Coordinates are transmitted over secure HTTPS (TLS 1.3) to our backend API (atom-gaming-backend.vercel.app). '
                          'Atom does not track your location in the background or monitor your movements.',
                    ),
                    _buildSection(
                      title: '3. Data Security & Storage',
                      body:
                          'All authentication tokens and passwords are encrypted. Operational gaming data (sessions, rooms, customers, billing logs) '
                          'resides offline in your device\'s local encrypted SQLite database, giving you complete data sovereignty.',
                    ),
                    _buildSection(
                      title: '4. Account & Data Deletion',
                      body:
                          'In compliance with Google Play Store policies, merchants have full rights to request permanent deletion of their account '
                          'and all associated cloud data. You can initiate this at any time in the app under Merchant Profile > Delete Account, '
                          'or by contacting our support team at privacy@atomgaming.app.',
                    ),
                    _buildSection(
                      title: '5. Contact Us',
                      body:
                          'If you have questions about this Privacy Policy or your data, contact the developer at privacy@atomgaming.app.',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              NeonButton(
                label: 'CLOSE',
                icon: Icons.check,
                color: AppColors.primary,
                height: 42,
                fontSize: 12,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSection({required String title, required String body}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.orbitron(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: GoogleFonts.rajdhani(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
