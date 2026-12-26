import 'package:json_annotation/json_annotation.dart';
import 'package:equatable/equatable.dart';

part 'role_model.g.dart';

@JsonSerializable()
class RoleModel extends Equatable {
  final int id;
  @JsonKey(name: 'role_name')
  final String roleName;

  const RoleModel({
    required this.id,
    required this.roleName,
  });

  factory RoleModel.fromJson(Map<String, dynamic> json) =>
      _$RoleModelFromJson(json);
  Map<String, dynamic> toJson() => _$RoleModelToJson(this);

  @override
  List<Object?> get props => [id, roleName];
}

@JsonSerializable()
class UserRoleModel extends Equatable {
  @JsonKey(name: 'user_id')
  final int userId;
  @JsonKey(name: 'role_id')
  final int roleId;

  const UserRoleModel({
    required this.userId,
    required this.roleId,
  });

  factory UserRoleModel.fromJson(Map<String, dynamic> json) =>
      _$UserRoleModelFromJson(json);
  Map<String, dynamic> toJson() => _$UserRoleModelToJson(this);

  @override
  List<Object?> get props => [userId, roleId];
}
