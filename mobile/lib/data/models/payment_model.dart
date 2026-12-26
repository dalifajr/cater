import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'payment_model.g.dart';

@JsonSerializable()
class PaymentModel extends Equatable {
  final int id;
  @JsonKey(name: 'bill_id')
  final int billId;
  @JsonKey(name: 'payment_date')
  final DateTime paymentDate;
  @JsonKey(name: 'payment_method')
  final String paymentMethod; // cash
  @JsonKey(name: 'amount_paid')
  final double amountPaid;
  @JsonKey(name: 'received_by')
  final int receivedBy; // user_id penerima pembayaran
  @JsonKey(name: 'receipt_number')
  final String receiptNumber;

  const PaymentModel({
    required this.id,
    required this.billId,
    required this.paymentDate,
    this.paymentMethod = 'cash',
    required this.amountPaid,
    required this.receivedBy,
    required this.receiptNumber,
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) =>
      _$PaymentModelFromJson(json);
  Map<String, dynamic> toJson() => _$PaymentModelToJson(this);

  /// Generate nomor struk unik
  /// Format: TT-[YYYYMMDD]-[SEQUENCE(6)]
  static String generateReceiptNumber(int sequence) {
    final now = DateTime.now();
    final dateStr =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return 'TT-$dateStr-${sequence.toString().padLeft(6, '0')}';
  }

  @override
  List<Object?> get props => [id, billId, paymentDate, receiptNumber];
}
