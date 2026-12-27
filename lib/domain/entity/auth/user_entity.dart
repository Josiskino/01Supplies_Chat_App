import 'user_role.dart';

/// Un compte utilisateur, tel que l'application le manipule.
class UserEntity {
  const UserEntity({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
    this.phones = const [],
    this.avatarUrl,
    this.isVerified = false,
    this.roles = const [],
  });

  final String id;
  final String email;
  final String firstName;
  final String lastName;

  /// Nul quand le serveur annonce un rôle que cette version ne connaît pas.
  ///
  /// Traité comme un refus d'accès plutôt que comme une valeur par défaut :
  /// cf. [UserRole.fromWire].
  final UserRole? role;

  final List<String> phones;
  final String? avatarUrl;
  final bool isVerified;

  /// Every known role of the account, primary first. An account can be both a
  /// client and a vendor; [role] keeps only the primary one.
  final List<UserRole> roles;

  /// Role shown to the team when this person writes to it.
  ///
  /// A client who becomes a driver keeps `client` as first role: the backend
  /// appends `delivery` when the driver account is activated. The team must
  /// see a driver. Display only: access rights stay on [role].
  UserRole? get contactRole {
    final isTeam = roles.any(
      (r) =>
          r == UserRole.admin ||
          r == UserRole.support ||
          r == UserRole.superAdmin,
    );
    return role == UserRole.client &&
            roles.contains(UserRole.delivery) &&
            !isTeam
        ? UserRole.delivery
        : role;
  }

  /// Nom d'affichage, avec repli sur l'adresse e-mail.
  ///
  /// Un compte de service peut n'avoir ni prénom ni nom ; afficher une chaîne
  /// vide dans le fil de discussion serait pire qu'une adresse.
  String get displayName {
    final full = fullName;
    return full.isEmpty ? email : full;
  }

  /// First and last name; empty for a service account that has none.
  String get fullName => '$firstName $lastName'.trim();

  /// Initiales pour l'avatar de repli.
  String get initials {
    final parts = [
      firstName,
      lastName,
    ].where((p) => p.trim().isNotEmpty).toList();
    if (parts.isEmpty) return email.isEmpty ? '?' : email[0].toUpperCase();
    return parts.map((p) => p.trim()[0].toUpperCase()).take(2).join();
  }

  /// Ce compte a-t-il le droit d'utiliser la messagerie interne ?
  bool get canAccessWorkspace => role?.canAccessWorkspace ?? false;

  UserEntity copyWith({
    String? id,
    String? email,
    String? firstName,
    String? lastName,
    UserRole? role,
    List<String>? phones,
    String? avatarUrl,
    bool? isVerified,
    List<UserRole>? roles,
  }) {
    return UserEntity(
      id: id ?? this.id,
      email: email ?? this.email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      role: role ?? this.role,
      phones: phones ?? this.phones,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isVerified: isVerified ?? this.isVerified,
      roles: roles ?? this.roles,
    );
  }
}

/// Un jeton et sa date d'expiration.
class AuthTokenEntity {
  const AuthTokenEntity({required this.token, required this.expiresAt});

  final String token;
  final DateTime? expiresAt;
}

/// Session ouverte : l'utilisateur et ses deux jetons.
class AuthSessionEntity {
  const AuthSessionEntity({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
  });

  final UserEntity user;
  final AuthTokenEntity accessToken;
  final AuthTokenEntity refreshToken;
}
