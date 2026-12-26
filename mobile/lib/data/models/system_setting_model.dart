import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'system_setting_model.g.dart';

@JsonSerializable()
class SystemSettingModel extends Equatable {
  final int id;
  @JsonKey(name: 'enable_ocr')
  final bool enableOcr;
  @JsonKey(name: 'require_meter_photo')
  final bool requireMeterPhoto;
  @JsonKey(name: 'enable_auto_billing')
  final bool enableAutoBilling;
  @JsonKey(name: 'open_periods')
  final String? openPeriods;
  @JsonKey(name: 'updated_at')
  final DateTime? updatedAt;

  const SystemSettingModel({
    this.id = 1,
    this.enableOcr = false,
    this.requireMeterPhoto = true,
    this.enableAutoBilling = false,
    this.openPeriods,
    this.updatedAt,
  });

  factory SystemSettingModel.fromJson(Map<String, dynamic> json) =>
      _$SystemSettingModelFromJson(json);
  Map<String, dynamic> toJson() => _$SystemSettingModelToJson(this);

  SystemSettingModel copyWith({
    int? id,
    bool? enableOcr,
    bool? requireMeterPhoto,
    bool? enableAutoBilling,
    String? openPeriods,
    DateTime? updatedAt,
  }) {
    return SystemSettingModel(
      id: id ?? this.id,
      enableOcr: enableOcr ?? this.enableOcr,
      requireMeterPhoto: requireMeterPhoto ?? this.requireMeterPhoto,
      enableAutoBilling: enableAutoBilling ?? this.enableAutoBilling,
      openPeriods: openPeriods ?? this.openPeriods,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [id, enableOcr, requireMeterPhoto, enableAutoBilling, openPeriods, updatedAt];
}
