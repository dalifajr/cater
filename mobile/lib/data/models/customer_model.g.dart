// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'customer_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CustomerModel _$CustomerModelFromJson(Map<String, dynamic> json) =>
    CustomerModel(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num?)?.toInt(),
      customerNumber: json['customer_number'] as String,
      name: json['name'] as String,
      address: json['address'] as String,
      areaId: (json['area_id'] as num).toInt(),
      categoryId: (json['category_id'] as num).toInt(),
      status: json['status'] as String,
      phoneNumber: json['phone_number'] as String?,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$CustomerModelToJson(CustomerModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'user_id': instance.userId,
      'customer_number': instance.customerNumber,
      'name': instance.name,
      'address': instance.address,
      'area_id': instance.areaId,
      'category_id': instance.categoryId,
      'status': instance.status,
      'phone_number': instance.phoneNumber,
      'created_at': instance.createdAt?.toIso8601String(),
    };
