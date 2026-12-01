import 'dart:convert';

enum SocialProvider {
  google,
  telegram;

  static SocialProvider? fromJson(Object? value) => switch (value) {
    'google' => google,
    'telegram' => telegram,
    _ => null,
  };
}

/// The JWT pair returned by every auth endpoint (`register`, `login`,
/// `refresh`). The backend responds with exactly these two fields.
class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  factory AuthTokens.fromJson(Map<String, dynamic> json) => AuthTokens(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
  );
}

/// Identity for a cloud session or the independent device-only ledger.
/// Cloud profiles come from `/auth/me`; local profiles never require tokens.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    this.fullName,
    this.phone,
    this.createdAt,
    this.isLocal = false,
    this.socialProvider,
  });

  final String id;
  final bool isLocal;
  final String email;
  final String? fullName;
  final String? phone;
  final SocialProvider? socialProvider;

  /// When the account was created (from `/auth/me`). Null when the user was
  /// only rebuilt from a token payload, which doesn't carry it.
  final DateTime? createdAt;

  /// What to call the user in the UI: their full name, or the local part of
  /// their email when no name was given at registration.
  String get displayName {
    final full = fullName?.trim();
    if (full != null && full.isNotEmpty) return full;
    return email.contains('@') ? email.split('@').first : email;
  }

  /// First word of [displayName] — for greetings.
  String get firstName => displayName.split(' ').first;

  AuthUser copyWith({String? fullName, String? phone}) => AuthUser(
    id: id,
    email: email,
    fullName: fullName ?? this.fullName,
    phone: phone ?? this.phone,
    createdAt: createdAt,
    isLocal: isLocal,
    socialProvider: socialProvider,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'isLocal': isLocal,
    'email': email,
    if (socialProvider != null) 'socialProvider': socialProvider!.name,
    if (fullName != null) 'fullName': fullName,
    if (phone != null) 'phone': phone,
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
  };

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: json['id'] as String,
    isLocal: json['isLocal'] as bool? ?? false,
    email: json['email'] as String? ?? '',
    socialProvider: SocialProvider.fromJson(json['socialProvider']),
    fullName: json['fullName'] as String?,
    phone: json['phone'] as String?,
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'] as String)
        : null,
  );

  /// Rebuilds a user from an access-token payload (`{ sub, email, ... }`).
  /// Returns null if the token is malformed or missing the expected claims.
  static AuthUser? fromAccessToken(String token) {
    final payload = decodeJwtPayload(token);
    final sub = payload?['sub'];
    final email = payload?['email'];
    final provider = SocialProvider.fromJson(payload?['socialProvider']);
    if (sub is String &&
        (email is String || (email == null && provider != null))) {
      return AuthUser(
        id: sub,
        email: email as String? ?? '',
        socialProvider: provider,
      );
    }
    return null;
  }
}

/// Decodes a JWT's payload segment (no signature verification — that is the
/// server's job; here we only read claims we already trust because they came
/// from our own secure store). Returns null on any structural problem.
Map<String, dynamic>? decodeJwtPayload(String token) {
  try {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final normalized = base64Url.normalize(parts[1]);
    final decoded = utf8.decode(base64Url.decode(normalized));
    final map = jsonDecode(decoded);
    return map is Map<String, dynamic> ? map : null;
  } catch (_) {
    return null;
  }
}

/// Whether a JWT is already past (or within [leeway] of) its `exp` claim.
/// A token with no `exp` is treated as non-expiring.
bool isJwtExpired(
  String token, {
  Duration leeway = const Duration(seconds: 15),
}) {
  final exp = decodeJwtPayload(token)?['exp'];
  if (exp is! int) return false;
  final expiry = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
  return DateTime.now().add(leeway).isAfter(expiry);
}
