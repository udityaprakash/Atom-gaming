class MerchantAddress {
  final String verbalAddress;
  final double latitude;
  final double longitude;

  MerchantAddress({
    required this.verbalAddress,
    required this.latitude,
    required this.longitude,
  });

  factory MerchantAddress.fromJson(Map<String, dynamic> json) {
    return MerchantAddress(
      verbalAddress: json['verbalAddress']?.toString() ?? '',
      latitude: (json['latitude'] is num)
          ? (json['latitude'] as num).toDouble()
          : (double.tryParse(json['latitude']?.toString() ?? '') ?? 0.0),
      longitude: (json['longitude'] is num)
          ? (json['longitude'] as num).toDouble()
          : (double.tryParse(json['longitude']?.toString() ?? '') ?? 0.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'verbalAddress': verbalAddress,
    'latitude': latitude,
    'longitude': longitude,
  };
}

class AuthUser {
  final String id;
  final String ownerName;
  final String shopName;
  final String email;
  final String phoneNumber;
  final MerchantAddress address;
  final bool verified;
  final bool isActive;
  final String? createdAt;
  final String? updatedAt;

  AuthUser({
    required this.id,
    required this.ownerName,
    required this.shopName,
    required this.email,
    required this.phoneNumber,
    required this.address,
    this.verified = false,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final rawVerified = json['verified'] ?? json['isVerified'];
    final isVerified = rawVerified is bool
        ? rawVerified
        : (rawVerified?.toString().toLowerCase() == 'true');

    return AuthUser(
      id: json['id']?.toString() ?? '',
      ownerName: json['ownerName']?.toString() ?? '',
      shopName: json['shopName']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      phoneNumber: json['phoneNumber']?.toString() ?? '',
      address: json['address'] is Map<String, dynamic>
          ? MerchantAddress.fromJson(json['address'] as Map<String, dynamic>)
          : MerchantAddress(verbalAddress: '', latitude: 0.0, longitude: 0.0),
      verified: isVerified,
      isActive: json['isActive'] is bool
          ? json['isActive'] as bool
          : (json['isActive']?.toString().toLowerCase() != 'false'),
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerName': ownerName,
    'shopName': shopName,
    'email': email,
    'phoneNumber': phoneNumber,
    'address': address.toJson(),
    'verified': verified,
    'isActive': isActive,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

class OtpTimer {
  final int expiresInMinutes;
  final int expiresInSeconds;
  final DateTime? expiresAt;

  OtpTimer({
    required this.expiresInMinutes,
    required this.expiresInSeconds,
    this.expiresAt,
  });

  factory OtpTimer.fromJson(Map<String, dynamic> json) {
    final minutes = (json['expiresInMinutes'] is num)
        ? (json['expiresInMinutes'] as num).toInt()
        : (int.tryParse(json['expiresInMinutes']?.toString() ?? '') ?? 10);
    final seconds = (json['expiresInSeconds'] is num)
        ? (json['expiresInSeconds'] as num).toInt()
        : (int.tryParse(json['expiresInSeconds']?.toString() ?? '') ?? (minutes * 60));
    final rawExpiresAt = json['expiresAt']?.toString();
    final parsedExpiresAt = rawExpiresAt != null ? DateTime.tryParse(rawExpiresAt) : null;

    return OtpTimer(
      expiresInMinutes: minutes,
      expiresInSeconds: seconds,
      expiresAt: parsedExpiresAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'expiresInMinutes': expiresInMinutes,
    'expiresInSeconds': expiresInSeconds,
    'expiresAt': expiresAt?.toIso8601String(),
  };
}

class AuthSession {
  final String token;
  final String tokenType;
  final String expiresIn;

  AuthSession({
    required this.token,
    this.tokenType = 'Bearer',
    this.expiresIn = 'never',
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      token: json['token']?.toString() ?? '',
      tokenType: json['tokenType']?.toString() ?? 'Bearer',
      expiresIn: json['expiresIn']?.toString() ?? 'never',
    );
  }

  Map<String, dynamic> toJson() => {
    'token': token,
    'tokenType': tokenType,
    'expiresIn': expiresIn,
  };
}
