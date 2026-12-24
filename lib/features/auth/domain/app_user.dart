import 'package:flutter/foundation.dart';

/// Authentication provider used by the signed-in user (determines re-auth flow).
enum AuthProviderKind { password, google, demo }

@immutable
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.isDemo = false,
    this.providerKind = AuthProviderKind.password,
  });

  final String uid;
  final String email;
  final String displayName;
  final bool isDemo;
  final AuthProviderKind providerKind;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppUser &&
            other.uid == uid &&
            other.email == email &&
            other.displayName == displayName &&
            other.isDemo == isDemo &&
            other.providerKind == providerKind;
  }

  @override
  int get hashCode =>
      Object.hash(uid, email, displayName, isDemo, providerKind);
}
