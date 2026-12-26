import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'meter_reading_model.g.dart';

@JsonSerializable()
class MeterReadingModel extends Equatable {
  final int id;
  @JsonKey(name: 'customer_id')
  final int customerId;
  @JsonKey(name: 'cater_id')
  final int caterId;
  @JsonKey(name: 'reading_date')
  final DateTime readingDate;
  @JsonKey(name: 'previous_value')
  final double previousValue;
  @JsonKey(name: 'current_value')
  final double currentValue;
  @JsonKey(name: 'usage_m3')
  final double usageM3;
  @JsonKey(name: 'photo_url')
  final String? photoUrl;
  @JsonKey(name: 'reading_status')
  final String readingStatus;
  @JsonKey(name: 'is_synced')
  final bool isSynced;
  @JsonKey(name: 'offline_created_at')
  final DateTime? offlineCreatedAt;

  const MeterReadingModel({
    required this.id,
    required this.customerId,
    required this.caterId,
    required this.readingDate,
    required this.previousValue,
    required this.currentValue,
    required this.usageM3,
    this.photoUrl,
    this.readingStatus = 'active',
    this.isSynced = false,
    this.offlineCreatedAt,
  });

  factory MeterReadingModel.fromJson(Map<String, dynamic> json) =>
      _$MeterReadingModelFromJson(json);
  Map<String, dynamic> toJson() => _$MeterReadingModelToJson(this);

  /// Menghitung pemakaian (m³)
  static double calculateUsage(double previousValue, double currentValue) {
    if (currentValue < previousValue) {
      return 0; // Guard: nilai saat ini tidak boleh lebih kecil
    }
    return currentValue - previousValue;
  }

  @override
  List<Object?> get props => [id, customerId, caterId, readingDate, currentValue];
}
