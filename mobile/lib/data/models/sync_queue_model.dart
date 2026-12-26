import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'sync_queue_model.g.dart';

@JsonSerializable()
class SyncQueueModel extends Equatable {
  final int id;
  @JsonKey(name: 'table_name')
  final String tableName;
  @JsonKey(name: 'record_id')
  final String recordId;
  final String action; // INSERT / UPDATE
  final String payload; // JSON string
  @JsonKey(name: 'created_at')
  final DateTime createdAt;
  final String status; // pending / failed / synced

  const SyncQueueModel({
    required this.id,
    required this.tableName,
    required this.recordId,
    required this.action,
    required this.payload,
    required this.createdAt,
    this.status = 'pending',
  });

  factory SyncQueueModel.fromJson(Map<String, dynamic> json) =>
      _$SyncQueueModelFromJson(json);
  Map<String, dynamic> toJson() => _$SyncQueueModelToJson(this);

  bool get isPending => status == 'pending';
  bool get isFailed => status == 'failed';
  bool get isSynced => status == 'synced';

  @override
  List<Object?> get props => [id, tableName, recordId, action, status];
}
