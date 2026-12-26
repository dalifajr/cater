// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'meter_reading_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MeterReadingModel _$MeterReadingModelFromJson(Map<String, dynamic> json) =>
    MeterReadingModel(
      id: (json['id'] as num).toInt(),
      customerId: (json['customer_id'] as num).toInt(),
      caterId: (json['cater_id'] as num).toInt(),
      readingDate: DateTime.parse(json['reading_date'] as String),
      previousValue: (json['previous_value'] as num).toDouble(),
      currentValue: (json['current_value'] as num).toDouble(),
      usageM3: (json['usage_m3'] as num).toDouble(),
      photoUrl: json['photo_url'] as String?,
      readingStatus: json['reading_status'] as String? ?? 'active',
      isSynced: json['is_synced'] as bool? ?? false,
      offlineCreatedAt: json['offline_created_at'] == null
          ? null
          : DateTime.parse(json['offline_created_at'] as String),
    );

Map<String, dynamic> _$MeterReadingModelToJson(MeterReadingModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'customer_id': instance.customerId,
      'cater_id': instance.caterId,
      'reading_date': instance.readingDate.toIso8601String(),
      'previous_value': instance.previousValue,
      'current_value': instance.currentValue,
      'usage_m3': instance.usageM3,
      'photo_url': instance.photoUrl,
      'reading_status': instance.readingStatus,
      'is_synced': instance.isSynced,
      'offline_created_at': instance.offlineCreatedAt?.toIso8601String(),
    };
