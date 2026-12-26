import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'customer_model.g.dart';

@JsonSerializable()
class CustomerModel extends Equatable {
  final int id;
  @JsonKey(name: 'user_id')
  final int? userId;
  @JsonKey(name: 'customer_number')
  final String customerNumber;
  final String name;
  final String address;
  @JsonKey(name: 'area_id')
  final int areaId;
  @JsonKey(name: 'category_id')
  final int categoryId;
  final String status;
  @JsonKey(name: 'phone_number')
  final String? phoneNumber;
  @JsonKey(name: 'created_at')
  final DateTime? createdAt;

  const CustomerModel({
    required this.id,
    this.userId,
    required this.customerNumber,
    required this.name,
    required this.address,
    required this.areaId,
    required this.categoryId,
    required this.status,
    this.phoneNumber,
    this.createdAt,
  });

  factory CustomerModel.fromJson(Map<String, dynamic> json) =>
      _$CustomerModelFromJson(json);
  Map<String, dynamic> toJson() => _$CustomerModelToJson(this);

  /// Generate nomor pelanggan otomatis (murni angka)
  /// Format: [KODE_AREA(2)] + [GOLONGAN(1)] + [TAHUN(2)] + [URUTAN(4)]
  static String generateCustomerNumber({
    required int areaId,
    required int categoryId,
    required int year,
    required int sequenceNumber,
  }) {
    final areaCode = areaId.toString().padLeft(2, '0');
    final categoryCode = categoryId.toString();
    final yearCode = (year % 100).toString().padLeft(2, '0');
    final sequence = sequenceNumber.toString().padLeft(4, '0');
    return '$areaCode$categoryCode$yearCode$sequence';
  }

  @override
  List<Object?> get props => [id, customerNumber, name, areaId, categoryId];
}
