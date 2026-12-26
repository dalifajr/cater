// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settlement_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SettlementModel _$SettlementModelFromJson(Map<String, dynamic> json) =>
    SettlementModel(
      id: (json['id'] as num).toInt(),
      mitraId: (json['mitra_id'] as num).toInt(),
      adminId: (json['admin_id'] as num?)?.toInt(),
      amountPaid: (json['amount_paid'] as num).toDouble(),
      settlementDate: DateTime.parse(json['settlement_date'] as String),
      status: json['status'] as String? ?? 'pending',
      receiptNumber: json['receipt_number'] as String?,
    );

Map<String, dynamic> _$SettlementModelToJson(SettlementModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'mitra_id': instance.mitraId,
      'admin_id': instance.adminId,
      'amount_paid': instance.amountPaid,
      'settlement_date': instance.settlementDate.toIso8601String(),
      'status': instance.status,
      'receipt_number': instance.receiptNumber,
    };
