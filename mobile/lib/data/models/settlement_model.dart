import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'settlement_model.g.dart';

@JsonSerializable()
class SettlementModel extends Equatable {
  final int id;
  @JsonKey(name: 'mitra_id')
  final int mitraId;
  @JsonKey(name: 'admin_id')
  final int? adminId;
  @JsonKey(name: 'amount_paid')
  final double amountPaid;
  @JsonKey(name: 'settlement_date')
  final DateTime settlementDate;
  final String status; // pending / approved
  @JsonKey(name: 'receipt_number')
  final String? receiptNumber;

  const SettlementModel({
    required this.id,
    required this.mitraId,
    this.adminId,
    required this.amountPaid,
    required this.settlementDate,
    this.status = 'pending',
    this.receiptNumber,
  });

  factory SettlementModel.fromJson(Map<String, dynamic> json) =>
      _$SettlementModelFromJson(json);
  Map<String, dynamic> toJson() => _$SettlementModelToJson(this);

  bool get isApproved => status == 'approved';
  bool get isPending => status == 'pending';

  @override
  List<Object?> get props => [id, mitraId, amountPaid, status];
}
