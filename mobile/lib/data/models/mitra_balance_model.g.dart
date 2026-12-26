// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mitra_balance_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MitraBalanceModel _$MitraBalanceModelFromJson(Map<String, dynamic> json) =>
    MitraBalanceModel(
      userId: (json['user_id'] as num).toInt(),
      balance: (json['balance'] as num).toDouble(),
      isLimitActive: json['is_limit_active'] as bool? ?? false,
      maxDebtLimit: (json['max_debt_limit'] as num?)?.toDouble() ?? 0,
      lastUpdated: json['last_updated'] == null
          ? null
          : DateTime.parse(json['last_updated'] as String),
    );

Map<String, dynamic> _$MitraBalanceModelToJson(MitraBalanceModel instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'balance': instance.balance,
      'is_limit_active': instance.isLimitActive,
      'max_debt_limit': instance.maxDebtLimit,
      'last_updated': instance.lastUpdated?.toIso8601String(),
    };
