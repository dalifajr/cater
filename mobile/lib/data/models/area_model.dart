import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'area_model.g.dart';

@JsonSerializable()
class AreaModel extends Equatable {
  final int id;
  final String name;
  final String? description;

  const AreaModel({
    required this.id,
    required this.name,
    this.description,
  });

  factory AreaModel.fromJson(Map<String, dynamic> json) =>
      _$AreaModelFromJson(json);
  Map<String, dynamic> toJson() => _$AreaModelToJson(this);

  @override
  List<Object?> get props => [id, name];
}
