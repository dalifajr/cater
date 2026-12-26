// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'customer_category_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CustomerCategoryModel _$CustomerCategoryModelFromJson(
  Map<String, dynamic> json,
) => CustomerCategoryModel(
  id: (json['id'] as num).toInt(),
  name: json['name'] as String,
  ratePerM3: (json['rate_per_m3'] as num).toDouble(),
  maintenanceFee: (json['maintenance_fee'] as num).toDouble(),
  adminFee: (json['admin_fee'] as num).toDouble(),
  updatedAt: json['updated_at'] == null
      ? null
      : DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$CustomerCategoryModelToJson(
  CustomerCategoryModel instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'rate_per_m3': instance.ratePerM3,
  'maintenance_fee': instance.maintenanceFee,
  'admin_fee': instance.adminFee,
  'updated_at': instance.updatedAt?.toIso8601String(),
};
