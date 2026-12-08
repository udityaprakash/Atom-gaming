enum FeatureKey {
  analytics(
    'analytics',
    'Revenue Analytics',
    'Charts, equipment revenue share, business insights & room utilization.',
  ),
  dailyCashClosing(
    'dailyCashClosing',
    'Daily Cash Closing',
    'End-of-day physical cash drawer reconciliation.',
  ),
  reservations(
    'reservations',
    'Advance Reservations',
    'Slot booking with automated overlap conflict checking.',
  ),
  gamesCatalog(
    'gamesCatalog',
    'Games Catalog',
    'Custom game library & game-specific hourly pricing.',
  ),
  customersDirectory(
    'customersDirectory',
    'Customer Directory',
    'Customer profiles, visit stats & session history.',
  ),
  roomTransfer(
    'roomTransfer',
    'Room Transfer',
    'Transfer active sessions between consoles with rate snapshots.',
  ),
  sessionDiscount(
    'sessionDiscount',
    'Session Discounts',
    'Apply custom discounts when closing a session.',
  ),
  unpaidLedger(
    'unpaidLedger',
    'Unpaid Dues Ledger',
    'Mark sessions unpaid and collect pending debt later.',
  ),
  receiptImageShare(
    'receiptImageShare',
    'Share Image Receipts',
    'Export and share digital PNG receipts.',
  ),
  businessProfile(
    'businessProfile',
    'Business Profile',
    'Customize store name, phone, and address on receipts.',
  ),
  dataExport(
    'dataExport',
    'JSON & CSV Export',
    'Export full database snapshots and CSV reports.',
  ),
  localBackupRestore(
    'localBackupRestore',
    'Backup & Restore',
    'Create and restore local SQLite database backups.',
  ),
  securityPin(
    'securityPin',
    'Security PIN Lock',
    'Protect destructive actions and restores with a PIN.',
  );

  final String keyName;
  final String displayName;
  final String description;

  const FeatureKey(this.keyName, this.displayName, this.description);
}

class AccessLimits {
  final int maxRooms;
  final int maxCustomers;
  final int maxGames;

  const AccessLimits({
    this.maxRooms = 4,
    this.maxCustomers = 20,
    this.maxGames = 5,
  });

  factory AccessLimits.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AccessLimits();
    int parseInt(dynamic value, int fallback) {
      if (value is num && value.toInt() >= 0) return value.toInt();
      final parsed = int.tryParse(value?.toString() ?? '');
      return (parsed != null && parsed >= 0) ? parsed : fallback;
    }

    return AccessLimits(
      maxRooms: parseInt(json['maxRooms'], 4),
      maxCustomers: parseInt(json['maxCustomers'], 20),
      maxGames: parseInt(json['maxGames'], 5),
    );
  }
}

class AccessEntitlements {
  final bool activity;
  final AccessLimits limits;
  final Map<String, bool> features;
  final String? subjectUserId;
  final String? subjectEmail;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final bool isVerified;
  final bool isManualFallback;

  const AccessEntitlements({
    this.activity = true,
    this.limits = const AccessLimits(),
    this.features = const {},
    this.subjectUserId,
    this.subjectEmail,
    this.issuedAt,
    this.expiresAt,
    this.isVerified = false,
    this.isManualFallback = false,
  });

  factory AccessEntitlements.defaults() => const AccessEntitlements();

  /// True when a verified backend/fallback token explicitly revoked account activity.
  bool get isRevoked => isVerified && !activity;

  /// Deny-by-default: returns true ONLY when active AND explicitly enabled in verified claims.
  bool isEnabled(FeatureKey key) =>
      activity && features[key.keyName] == true;

  int get enabledFeatureCount =>
      FeatureKey.values.where((k) => isEnabled(k)).length;
}
