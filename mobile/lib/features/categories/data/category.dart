import '../../../shared/models/flow_type.dart';

class Category {
  const Category({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.isCommon,
    this.isActive = true,
  });

  final String id;

  /// Identifiant technique des catégories communes ("food", "salary"...) : sert à traduire le nom.
  final String? code;
  final String name;
  final FlowType type;
  final bool isCommon;
  final bool isActive;

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: json['id'] as String,
        code: json['code'] as String?,
        name: json['name'] as String,
        type: FlowType.fromApi(json['type'] as String),
        isCommon: json['is_common'] as bool,
        isActive: json['is_active'] as bool? ?? true,
      );
}
