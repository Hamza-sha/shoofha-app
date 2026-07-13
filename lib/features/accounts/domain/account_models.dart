import 'package:flutter/foundation.dart';

/// Account types supported by Shoofha
enum AccountType {
  personal,
  business,
  creator,
  unknown;

  static AccountType fromString(String? value) {
    switch ((value ?? '').trim().toLowerCase()) {
      case 'personal':
        return AccountType.personal;
      case 'business':
        return AccountType.business;
      case 'creator':
        return AccountType.creator;
      default:
        return AccountType.unknown;
    }
  }

  String toSnakeCase() {
    switch (this) {
      case AccountType.personal:
        return 'personal';
      case AccountType.business:
        return 'business';
      case AccountType.creator:
        return 'creator';
      case AccountType.unknown:
        return 'personal';
    }
  }
}

/// Membership roles on an Account
enum MembershipRole {
  owner,
  admin,
  manager,
  staff,
  viewer,
  unknown;

  static MembershipRole fromString(String? value) {
    switch ((value ?? '').trim().toLowerCase()) {
      case 'owner':
        return MembershipRole.owner;
      case 'admin':
        return MembershipRole.admin;
      case 'manager':
        return MembershipRole.manager;
      case 'staff':
        return MembershipRole.staff;
      case 'viewer':
        return MembershipRole.viewer;
      default:
        return MembershipRole.unknown;
    }
  }
}

/// Account summary representation returned by GET /accounts
@immutable
class AccountSummary {
  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? bio;
  final AccountType accountType;
  final String status;
  final bool isVerified;
  final MembershipRole membershipRole;
  final List<String> effectivePermissions;
  final bool isActive;
  final int unreadMessagesCount;
  final int unreadNotificationsCount;

  const AccountSummary({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.bio,
    required this.accountType,
    required this.status,
    required this.isVerified,
    required this.membershipRole,
    required this.effectivePermissions,
    required this.isActive,
    required this.unreadMessagesCount,
    required this.unreadNotificationsCount,
  });

  bool get isPersonal => accountType == AccountType.personal;
  bool get isBusiness => accountType == AccountType.business;
  bool get isCreator => accountType == AccountType.creator;

  bool get isOwner => membershipRole == MembershipRole.owner;
  bool get isAdmin => membershipRole == MembershipRole.admin || isOwner;
  bool get isManager => membershipRole == MembershipRole.manager || isAdmin;
  bool get isStaff => membershipRole == MembershipRole.staff || isManager;
  bool get isViewer => membershipRole == MembershipRole.viewer;

  bool hasPermission(String permission) {
    return effectivePermissions.contains(permission);
  }

  factory AccountSummary.fromMap(Map<String, dynamic> map) {
    final rawPermissions = map['permissions'] as List<dynamic>?;
    final permissions = rawPermissions != null
        ? rawPermissions.map((e) => e.toString()).toList()
        : <String>[];

    final typeStr = (map['account_type'] ?? map['accountType'] ?? 'personal').toString();
    final roleStr = (map['membership_role'] ?? map['membershipRole'] ?? 'owner').toString();

    return AccountSummary(
      id: (map['id'] ?? map['account_id'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      displayName: (map['display_name'] ?? map['displayName'] ?? map['username'] ?? '').toString(),
      avatarUrl: map['avatar_url'] as String? ?? map['avatarUrl'] as String?,
      bio: map['bio'] as String?,
      accountType: AccountType.fromString(typeStr),
      status: (map['status'] ?? 'active').toString(),
      isVerified: map['is_verified'] == true || map['isVerified'] == true,
      membershipRole: MembershipRole.fromString(roleStr),
      effectivePermissions: permissions,
      isActive: map['is_active'] == true || map['isActive'] == true,
      unreadMessagesCount: (map['unread_messages_count'] ?? map['unreadMessagesCount'] ?? 0) as int,
      unreadNotificationsCount: (map['unread_notifications_count'] ?? map['unreadNotificationsCount'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'avatar_url': avatarUrl,
        'bio': bio,
        'account_type': accountType.toSnakeCase(),
        'status': status,
        'is_verified': isVerified,
        'membership_role': membershipRole.name,
        'permissions': effectivePermissions,
        'is_active': isActive,
        'unread_messages_count': unreadMessagesCount,
        'unread_notifications_count': unreadNotificationsCount,
      };

  AccountSummary copyWith({
    String? id,
    String? username,
    String? displayName,
    String? avatarUrl,
    String? bio,
    AccountType? accountType,
    String? status,
    bool? isVerified,
    MembershipRole? membershipRole,
    List<String>? effectivePermissions,
    bool? isActive,
    int? unreadMessagesCount,
    int? unreadNotificationsCount,
  }) {
    return AccountSummary(
      id: id ?? this.id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      accountType: accountType ?? this.accountType,
      status: status ?? this.status,
      isVerified: isVerified ?? this.isVerified,
      membershipRole: membershipRole ?? this.membershipRole,
      effectivePermissions: effectivePermissions ?? this.effectivePermissions,
      isActive: isActive ?? this.isActive,
      unreadMessagesCount: unreadMessagesCount ?? this.unreadMessagesCount,
      unreadNotificationsCount: unreadNotificationsCount ?? this.unreadNotificationsCount,
    );
  }
}

/// Validated Active Account Context returned by GET /accounts/active and PUT /accounts/active
@immutable
class ActiveAccountContext {
  final String accountId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final AccountType accountType;
  final String status;
  final bool isVerified;
  final MembershipRole membershipRole;
  final bool isOwner;
  final List<String> effectivePermissions;

  const ActiveAccountContext({
    required this.accountId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    required this.accountType,
    required this.status,
    required this.isVerified,
    required this.membershipRole,
    required this.isOwner,
    required this.effectivePermissions,
  });

  factory ActiveAccountContext.fromMap(Map<String, dynamic> map) {
    final rawPermissions = map['permissions'] as List<dynamic>?;
    final permissions = rawPermissions != null
        ? rawPermissions.map((e) => e.toString()).toList()
        : <String>[];

    final typeStr = (map['account_type'] ?? map['accountType'] ?? 'personal').toString();
    final roleStr = (map['membership_role'] ?? map['membershipRole'] ?? 'owner').toString();

    return ActiveAccountContext(
      accountId: (map['account_id'] ?? map['accountId'] ?? map['id'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      displayName: (map['display_name'] ?? map['displayName'] ?? map['username'] ?? '').toString(),
      avatarUrl: map['avatar_url'] as String? ?? map['avatarUrl'] as String?,
      accountType: AccountType.fromString(typeStr),
      status: (map['status'] ?? 'active').toString(),
      isVerified: map['is_verified'] == true || map['isVerified'] == true,
      membershipRole: MembershipRole.fromString(roleStr),
      isOwner: map['is_owner'] == true || map['isOwner'] == true || roleStr == 'owner',
      effectivePermissions: permissions,
    );
  }

  AccountSummary toAccountSummary({bool isActive = true, int unreadMsgs = 0, int unreadNotifs = 0}) {
    return AccountSummary(
      id: accountId,
      username: username,
      displayName: displayName,
      avatarUrl: avatarUrl,
      accountType: accountType,
      status: status,
      isVerified: isVerified,
      membershipRole: membershipRole,
      effectivePermissions: effectivePermissions,
      isActive: isActive,
      unreadMessagesCount: unreadMsgs,
      unreadNotificationsCount: unreadNotifs,
    );
  }
}
