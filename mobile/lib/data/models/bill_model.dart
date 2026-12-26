import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'bill_model.g.dart';

@JsonSerializable()
class BillModel extends Equatable {
  final int id;
  @JsonKey(name: 'customer_id')
  final int customerId;
  @JsonKey(name: 'meter_reading_id')
  final int meterReadingId;
  @JsonKey(name: 'bill_period')
  final String billPeriod; // Format: MM-YYYY
  final double amount;
  @JsonKey(name: 'admin_fee')
  final double adminFee;
  @JsonKey(name: 'maintenance_fee')
  final double maintenanceFee;
  @JsonKey(name: 'total_amount')
  final double totalAmount;
  final String status; // draft / unpaid / paid / canceled
  @JsonKey(name: 'created_at')
  final DateTime? createdAt;

  const BillModel({
    required this.id,
    required this.customerId,
    required this.meterReadingId,
    required this.billPeriod,
    required this.amount,
    required this.adminFee,
    required this.maintenanceFee,
    required this.totalAmount,
    required this.status,
    this.createdAt,
  });

  factory BillModel.fromJson(Map<String, dynamic> json) =>
      _$BillModelFromJson(json);
  Map<String, dynamic> toJson() => _$BillModelToJson(this);

  bool get isPaid => status == 'paid';
  bool get isUnpaid => status == 'unpaid';
  bool get isDraft => status == 'draft';
  bool get isCanceled => status == 'canceled';

  @override
  List<Object?> get props =>
      [id, customerId, meterReadingId, billPeriod, totalAmount, status];
}
