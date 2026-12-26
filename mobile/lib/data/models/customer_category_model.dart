import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'customer_category_model.g.dart';

@JsonSerializable()
class CustomerCategoryModel extends Equatable {
  final int id;
  final String name;
  @JsonKey(name: 'rate_per_m3')
  final double ratePerM3;
  @JsonKey(name: 'maintenance_fee')
  final double maintenanceFee;
  @JsonKey(name: 'admin_fee')
  final double adminFee;
  @JsonKey(name: 'updated_at')
  final DateTime? updatedAt;

  const CustomerCategoryModel({
    required this.id,
    required this.name,
    required this.ratePerM3,
    required this.maintenanceFee,
    required this.adminFee,
    this.updatedAt,
  });

  factory CustomerCategoryModel.fromJson(Map<String, dynamic> json) =>
      _$CustomerCategoryModelFromJson(json);
  Map<String, dynamic> toJson() => _$CustomerCategoryModelToJson(this);

  /// Menghitung total tagihan berdasarkan pemakaian
  double calculateBill(double usageM3) {
    return (usageM3 * ratePerM3) + maintenanceFee + adminFee;
  }

  @override
  List<Object?> get props => [id, name, ratePerM3, maintenanceFee, adminFee];
}
