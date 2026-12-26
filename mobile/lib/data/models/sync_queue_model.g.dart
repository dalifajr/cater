// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_queue_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SyncQueueModel _$SyncQueueModelFromJson(Map<String, dynamic> json) =>
    SyncQueueModel(
      id: (json['id'] as num).toInt(),
      tableName: json['table_name'] as String,
      recordId: json['record_id'] as String,
      action: json['action'] as String,
      payload: json['payload'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      status: json['status'] as String? ?? 'pending',
    );

Map<String, dynamic> _$SyncQueueModelToJson(SyncQueueModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'table_name': instance.tableName,
      'record_id': instance.recordId,
      'action': instance.action,
      'payload': instance.payload,
      'created_at': instance.createdAt.toIso8601String(),
      'status': instance.status,
    };
