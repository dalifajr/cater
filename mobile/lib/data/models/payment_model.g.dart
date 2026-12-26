// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payment_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PaymentModel _$PaymentModelFromJson(Map<String, dynamic> json) => PaymentModel(
  id: (json['id'] as num).toInt(),
  billId: (json['bill_id'] as num).toInt(),
  paymentDate: DateTime.parse(json['payment_date'] as String),
  paymentMethod: json['payment_method'] as String? ?? 'cash',
  amountPaid: (json['amount_paid'] as num).toDouble(),
  receivedBy: (json['received_by'] as num).toInt(),
  receiptNumber: json['receipt_number'] as String,
);

Map<String, dynamic> _$PaymentModelToJson(PaymentModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'bill_id': instance.billId,
      'payment_date': instance.paymentDate.toIso8601String(),
      'payment_method': instance.paymentMethod,
      'amount_paid': instance.amountPaid,
      'received_by': instance.receivedBy,
      'receipt_number': instance.receiptNumber,
    };
