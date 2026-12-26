import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'mitra_balance_model.g.dart';

@JsonSerializable()
class MitraBalanceModel extends Equatable {
  @JsonKey(name: 'user_id')
  final int userId;
  final double balance;
  @JsonKey(name: 'is_limit_active')
  final bool isLimitActive;
  @JsonKey(name: 'max_debt_limit')
  final double maxDebtLimit;
  @JsonKey(name: 'last_updated')
  final DateTime? lastUpdated;

  const MitraBalanceModel({
    required this.userId,
    required this.balance,
    this.isLimitActive = false,
    this.maxDebtLimit = 0,
    this.lastUpdated,
  });

  factory MitraBalanceModel.fromJson(Map<String, dynamic> json) =>
      _$MitraBalanceModelFromJson(json);
  Map<String, dynamic> toJson() => _$MitraBalanceModelToJson(this);

  /// Cek apakah mitra bisa memproses transaksi pembayaran
  /// Mengembalikan true jika transaksi diizinkan
  bool canProcessPayment(double paymentAmount) {
    if (!isLimitActive) return true;

    // Saldo saat ini dikurangi pembayaran yang akan diterima
    // Saldo minus = hutang, jadi semakin minus semakin besar hutang
    final projectedBalance = balance - paymentAmount;
    // Jika saldo proyeksi masih di atas (lebih besar dari) batas minus,
    // transaksi diizinkan
    return projectedBalance.abs() <= maxDebtLimit;
  }

  /// Hitung sisa kapasitas transaksi sebelum mencapai limit
  double get remainingCapacity {
    if (!isLimitActive) return double.infinity;
    return maxDebtLimit - balance.abs();
  }

  @override
  List<Object?> get props => [userId, balance, isLimitActive, maxDebtLimit];
}
