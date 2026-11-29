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
      verbalAddress: json['verbalAddress'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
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
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String? ?? '',
      ownerName: json['ownerName'] as String? ?? '',
      shopName: json['shopName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      address: json['address'] is Map<String, dynamic>
          ? MerchantAddress.fromJson(json['address'] as Map<String, dynamic>)
          : MerchantAddress(verbalAddress: '', latitude: 0.0, longitude: 0.0),
      isActive: json['isActive'] as bool? ?? true,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerName': ownerName,
    'shopName': shopName,
    'email': email,
    'phoneNumber': phoneNumber,
    'address': address.toJson(),
    'isActive': isActive,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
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
      token: json['token'] as String? ?? '',
      tokenType: json['tokenType'] as String? ?? 'Bearer',
      expiresIn: json['expiresIn'] as String? ?? 'never',
    );
  }

  Map<String, dynamic> toJson() => {
    'token': token,
    'tokenType': tokenType,
    'expiresIn': expiresIn,
  };
}
