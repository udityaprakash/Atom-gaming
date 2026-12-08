import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../../../shared/widgets/neon_button.dart';
import '../../providers/access_provider.dart';

/// Reusable Sync/Retry button that enforces the shared 30-second cooldown
/// stored in [AccessState.nextSyncAllowedAt].
class SyncCooldownButton extends ConsumerStatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final double height;
  final double fontSize;
  final VoidCallback? onSuccess;

  const SyncCooldownButton({
    super.key,
    this.label = 'SYNC ACCESS',
    this.icon = Icons.sync,
    this.color = AppColors.primary,
    this.height = 42,
    this.fontSize = 12,
    this.onSuccess,
  });

  @override
  ConsumerState<SyncCooldownButton> createState() => _SyncCooldownButtonState();
}

class _SyncCooldownButtonState extends ConsumerState<SyncCooldownButton> {
  Timer? _tickTimer;

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  void _ensureTicker(int remaining) {
    if (remaining > 0 && (_tickTimer == null || !_tickTimer!.isActive)) {
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        final left = ref.read(accessNotifierProvider).cooldownSecondsRemaining;
        if (left <= 0) {
          t.cancel();
        }
        setState(() {});
      });
    } else if (remaining <= 0 && _tickTimer != null) {
      _tickTimer?.cancel();
      _tickTimer = null;
    }
  }

  Future<void> _handlePressed() async {
    final res = await ref.read(accessNotifierProvider.notifier).syncNow();
    if (!mounted) return;
    if (res.success) {
      AppToast.showSuccess(context, res.message);
      widget.onSuccess?.call();
    } else {
      AppToast.showError(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accessState = ref.watch(accessNotifierProvider);
    final remaining = accessState.cooldownSecondsRemaining;
    _ensureTicker(remaining);

    final isDisabled = accessState.isSyncing || remaining > 0;
    final buttonLabel = accessState.isSyncing
        ? 'SYNCING...'
        : (remaining > 0 ? '${widget.label} (${remaining}s)' : widget.label);

    return NeonButton(
      label: buttonLabel,
      icon: accessState.isSyncing ? null : widget.icon,
      color: isDisabled ? AppColors.textMuted : widget.color,
      height: widget.height,
      fontSize: widget.fontSize,
      onPressed: isDisabled ? null : _handlePressed,
    );
  }
}
