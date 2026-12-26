// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'system_setting_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SystemSettingModel _$SystemSettingModelFromJson(Map<String, dynamic> json) =>
    SystemSettingModel(
      id: (json['id'] as num?)?.toInt() ?? 1,
      enableOcr: json['enable_ocr'] as bool? ?? false,
      requireMeterPhoto: json['require_meter_photo'] as bool? ?? true,
      enableAutoBilling: json['enable_auto_billing'] as bool? ?? false,
      openPeriods: json['open_periods'] as String?,
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.parse(json['updated_at'] as String),
    );

Map<String, dynamic> _$SystemSettingModelToJson(SystemSettingModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'enable_ocr': instance.enableOcr,
      'require_meter_photo': instance.requireMeterPhoto,
      'enable_auto_billing': instance.enableAutoBilling,
      'open_periods': instance.openPeriods,
      'updated_at': instance.updatedAt?.toIso8601String(),
    };
