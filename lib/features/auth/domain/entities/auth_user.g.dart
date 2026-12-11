// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_user.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AuthUser _$AuthUserFromJson(Map<String, dynamic> json) => _AuthUser(
  id: json['id'] as String,
  fullName: json['fullName'] as String,
  email: json['email'] as String,
  emailVerified: json['emailVerified'] as bool,
  accountStatus: json['accountStatus'] as String,
  termsAcceptedAt: DateTime.parse(json['termsAcceptedAt'] as String),
  privacyAcceptedAt: DateTime.parse(json['privacyAcceptedAt'] as String),
  createdAt: DateTime.parse(json['createdAt'] as String),
  updatedAt: DateTime.parse(json['updatedAt'] as String),
  lastLoginAt: json['lastLoginAt'] == null
      ? null
      : DateTime.parse(json['lastLoginAt'] as String),
);

Map<String, dynamic> _$AuthUserToJson(_AuthUser instance) => <String, dynamic>{
  'id': instance.id,
  'fullName': instance.fullName,
  'email': instance.email,
  'emailVerified': instance.emailVerified,
  'accountStatus': instance.accountStatus,
  'termsAcceptedAt': instance.termsAcceptedAt.toIso8601String(),
  'privacyAcceptedAt': instance.privacyAcceptedAt.toIso8601String(),
  'createdAt': instance.createdAt.toIso8601String(),
  'updatedAt': instance.updatedAt.toIso8601String(),
  'lastLoginAt': instance.lastLoginAt?.toIso8601String(),
};
