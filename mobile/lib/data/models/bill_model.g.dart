// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bill_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BillModel _$BillModelFromJson(Map<String, dynamic> json) => BillModel(
  id: (json['id'] as num).toInt(),
  customerId: (json['customer_id'] as num).toInt(),
  meterReadingId: (json['meter_reading_id'] as num).toInt(),
  billPeriod: json['bill_period'] as String,
  amount: (json['amount'] as num).toDouble(),
  adminFee: (json['admin_fee'] as num).toDouble(),
  maintenanceFee: (json['maintenance_fee'] as num).toDouble(),
  totalAmount: (json['total_amount'] as num).toDouble(),
  status: json['status'] as String,
  createdAt: json['created_at'] == null
      ? null
      : DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$BillModelToJson(BillModel instance) => <String, dynamic>{
  'id': instance.id,
  'customer_id': instance.customerId,
  'meter_reading_id': instance.meterReadingId,
  'bill_period': instance.billPeriod,
  'amount': instance.amount,
  'admin_fee': instance.adminFee,
  'maintenance_fee': instance.maintenanceFee,
  'total_amount': instance.totalAmount,
  'status': instance.status,
  'created_at': instance.createdAt?.toIso8601String(),
};
