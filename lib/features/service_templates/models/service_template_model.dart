import 'package:flutter/foundation.dart';

/// Distinguishes focused single-scope service templates from bundled multi-step packages.
enum TemplateKind {
  template,
  package;

  static TemplateKind fromString(String? value) {
    switch ((value ?? '').toLowerCase().trim()) {
      case 'package':
        return TemplateKind.package;
      case 'template':
      default:
        return TemplateKind.template;
    }
  }

  String toDbString() => name;

  String get label => this == TemplateKind.package ? 'Package' : 'Template';
}

/// One scoped diagnostic check item inside a service template or custom inspection checklist.
@immutable
class InspectionCheckItem {
  const InspectionCheckItem({
    required this.category,
    required this.itemName,
    this.required = true,
  });

  final String category;
  final String itemName;
  final bool required;

  factory InspectionCheckItem.fromJson(Map<String, dynamic> json) {
    return InspectionCheckItem(
      category: (json['category'] as String? ?? 'General').trim(),
      itemName: ((json['item_name'] ?? json['itemName']) as String? ?? '').trim(),
      required: json['required'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'category': category,
      'item_name': itemName,
      'required': required,
    };
  }

  InspectionCheckItem copyWith({
    String? category,
    String? itemName,
    bool? required,
  }) {
    return InspectionCheckItem(
      category: category ?? this.category,
      itemName: itemName ?? this.itemName,
      required: required ?? this.required,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InspectionCheckItem &&
          runtimeType == other.runtimeType &&
          category.toLowerCase() == other.category.toLowerCase() &&
          itemName.toLowerCase() == other.itemName.toLowerCase() &&
          required == other.required;

  @override
  int get hashCode => Object.hash(
        category.toLowerCase(),
        itemName.toLowerCase(),
        required,
      );
}

/// Pre-configured estimate seed line attached to a service template or package.
@immutable
class TemplateEstimateLine {
  const TemplateEstimateLine({
    this.itemType = 'labor',
    required this.description,
    this.quantity = 1,
    required this.unitPriceCents,
  });

  final String itemType;
  final String description;
  final int quantity;
  final int unitPriceCents;

  int get subtotalCents => quantity * unitPriceCents;

  factory TemplateEstimateLine.fromJson(Map<String, dynamic> json) {
    return TemplateEstimateLine(
      itemType: (json['item_type'] ?? json['itemType']) as String? ?? 'labor',
      description: (json['description'] as String? ?? '').trim(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      unitPriceCents: ((json['unit_price_cents'] ?? json['unitPriceCents']) as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'item_type': itemType,
      'description': description,
      'quantity': quantity,
      'unit_price_cents': unitPriceCents,
    };
  }

  TemplateEstimateLine copyWith({
    String? itemType,
    String? description,
    int? quantity,
    int? unitPriceCents,
  }) {
    return TemplateEstimateLine(
      itemType: itemType ?? this.itemType,
      description: description ?? this.description,
      quantity: quantity ?? this.quantity,
      unitPriceCents: unitPriceCents ?? this.unitPriceCents,
    );
  }
}

/// Pre-configured mechanic operation blueprint dispatched for a template or package.
@immutable
class TemplateOperationBlueprint {
  const TemplateOperationBlueprint({
    required this.title,
    this.description = '',
    this.estimatedDurationMinutes = 45,
    this.checklists = const [],
  });

  final String title;
  final String description;
  final int estimatedDurationMinutes;
  final List<String> checklists;

  factory TemplateOperationBlueprint.fromJson(Map<String, dynamic> json) {
    final rawChecklists = json['checklists'] as List<dynamic>? ?? const [];
    return TemplateOperationBlueprint(
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      estimatedDurationMinutes:
          ((json['estimated_duration_minutes'] ?? json['estimatedDurationMinutes']) as num?)?.toInt() ?? 45,
      checklists: rawChecklists.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'description': description,
      'estimated_duration_minutes': estimatedDurationMinutes,
      'checklists': checklists,
    };
  }

  TemplateOperationBlueprint copyWith({
    String? title,
    String? description,
    int? estimatedDurationMinutes,
    List<String>? checklists,
  }) {
    return TemplateOperationBlueprint(
      title: title ?? this.title,
      description: description ?? this.description,
      estimatedDurationMinutes: estimatedDurationMinutes ?? this.estimatedDurationMinutes,
      checklists: checklists ?? this.checklists,
    );
  }
}

/// Pre-configured Quality Control verification check scoped to a service template or package.
@immutable
class TemplateQcItem {
  const TemplateQcItem({
    required this.category,
    required this.itemName,
  });

  final String category;
  final String itemName;

  factory TemplateQcItem.fromJson(Map<String, dynamic> json) {
    return TemplateQcItem(
      category: (json['category'] as String? ?? 'Safety').trim(),
      itemName: ((json['item_name'] ?? json['itemName']) as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'category': category,
      'item_name': itemName,
    };
  }

  TemplateQcItem copyWith({
    String? category,
    String? itemName,
  }) {
    return TemplateQcItem(
      category: category ?? this.category,
      itemName: itemName ?? this.itemName,
    );
  }
}

/// Canonical model for dynamic workshop service templates and bundled packages.
@immutable
class ServiceTemplateModel {
  const ServiceTemplateModel({
    required this.id,
    required this.code,
    required this.name,
    this.templateKind = TemplateKind.template,
    this.category = 'general',
    this.description,
    this.estimatedDurationMinutes = 60,
    this.baseLaborPriceCents = 0,
    this.inspectionItems = const [],
    this.defaultEstimateItems = const [],
    this.defaultOperations = const [],
    this.defaultQcItems = const [],
    this.isActive = true,
    this.isSystem = false,
    this.sortOrder = 100,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String code;
  final String name;
  final TemplateKind templateKind;
  final String category;
  final String? description;
  final int estimatedDurationMinutes;
  final int baseLaborPriceCents;
  final List<InspectionCheckItem> inspectionItems;
  final List<TemplateEstimateLine> defaultEstimateItems;
  final List<TemplateOperationBlueprint> defaultOperations;
  final List<TemplateQcItem> defaultQcItems;
  final bool isActive;
  final bool isSystem;
  final int sortOrder;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPackage => templateKind == TemplateKind.package;
  bool get isFullInspection => code == 'TPL-FULL-INSPECT';
  int get checkCount => inspectionItems.length;
  int get qcCount => defaultQcItems.length;

  int get estimatedPackageTotalCents {
    if (defaultEstimateItems.isEmpty) return baseLaborPriceCents;
    return defaultEstimateItems.fold<int>(0, (sum, line) => sum + line.subtotalCents);
  }

  String get formattedBasePrice => formatIdrCents(baseLaborPriceCents);
  String get formattedBundleEstimate => formatIdrCents(estimatedPackageTotalCents);

  /// Formats integer IDR cents into `Rp 150.000` without floating-point rounding drift.
  static String formatIdrCents(int cents) {
    final rupiah = (cents <= 0 ? 0 : cents ~/ 100).toString();
    final formatted = rupiah.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
    return 'Rp $formatted';
  }

  /// Merges inspection check items across multiple selected templates/packages without duplicates.
  static List<InspectionCheckItem> mergeChecklistItems(List<ServiceTemplateModel> templates) {
    final seen = <String>{};
    final merged = <InspectionCheckItem>[];
    for (final template in templates) {
      for (final item in template.inspectionItems) {
        final key = '${item.category.toLowerCase()}::${item.itemName.toLowerCase()}';
        if (seen.add(key)) {
          merged.add(item);
        }
      }
    }
    return merged;
  }

  /// Groups scoped inspection items by category while preserving insertion order.
  Map<String, List<InspectionCheckItem>> get groupedInspectionItems {
    final grouped = <String, List<InspectionCheckItem>>{};
    for (final item in inspectionItems) {
      final cat = item.category.isEmpty ? 'General' : item.category;
      grouped.putIfAbsent(cat, () => []).add(item);
    }
    return grouped;
  }

  factory ServiceTemplateModel.fromJson(Map<String, dynamic> json) {
    final rawInspection = json['inspection_items'] as List<dynamic>? ?? const [];
    final rawEstimate = json['default_estimate_items'] as List<dynamic>? ?? const [];
    final rawOperations = json['default_operations'] as List<dynamic>? ?? const [];
    final rawQc = json['default_qc_items'] as List<dynamic>? ?? const [];

    return ServiceTemplateModel(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      templateKind: TemplateKind.fromString(json['template_kind'] as String?),
      category: json['category'] as String? ?? 'general',
      description: json['description'] as String?,
      estimatedDurationMinutes: (json['estimated_duration_minutes'] as num?)?.toInt() ?? 60,
      baseLaborPriceCents: (json['base_labor_price_cents'] as num?)?.toInt() ?? 0,
      inspectionItems: rawInspection
          .whereType<Map>()
          .map((e) => InspectionCheckItem.fromJson(Map<String, dynamic>.from(e)))
          .where((item) => item.itemName.isNotEmpty)
          .toList(),
      defaultEstimateItems: rawEstimate
          .whereType<Map>()
          .map((e) => TemplateEstimateLine.fromJson(Map<String, dynamic>.from(e)))
          .where((line) => line.description.isNotEmpty)
          .toList(),
      defaultOperations: rawOperations
          .whereType<Map>()
          .map((e) => TemplateOperationBlueprint.fromJson(Map<String, dynamic>.from(e)))
          .where((op) => op.title.isNotEmpty)
          .toList(),
      defaultQcItems: rawQc
          .whereType<Map>()
          .map((e) => TemplateQcItem.fromJson(Map<String, dynamic>.from(e)))
          .where((qc) => qc.itemName.isNotEmpty)
          .toList(),
      isActive: json['is_active'] as bool? ?? true,
      isSystem: json['is_system'] as bool? ?? false,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 100,
      createdBy: json['created_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'name': name,
      'template_kind': templateKind.toDbString(),
      'category': category,
      'description': description,
      'estimated_duration_minutes': estimatedDurationMinutes,
      'base_labor_price_cents': baseLaborPriceCents,
      'inspection_items': inspectionItems.map((e) => e.toJson()).toList(),
      'default_estimate_items': defaultEstimateItems.map((e) => e.toJson()).toList(),
      'default_operations': defaultOperations.map((e) => e.toJson()).toList(),
      'default_qc_items': defaultQcItems.map((e) => e.toJson()).toList(),
      'is_active': isActive,
      'is_system': isSystem,
      'sort_order': sortOrder,
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  ServiceTemplateModel copyWith({
    String? id,
    String? code,
    String? name,
    TemplateKind? templateKind,
    String? category,
    String? description,
    int? estimatedDurationMinutes,
    int? baseLaborPriceCents,
    List<InspectionCheckItem>? inspectionItems,
    List<TemplateEstimateLine>? defaultEstimateItems,
    List<TemplateOperationBlueprint>? defaultOperations,
    List<TemplateQcItem>? defaultQcItems,
    bool? isActive,
    bool? isSystem,
    int? sortOrder,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ServiceTemplateModel(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      templateKind: templateKind ?? this.templateKind,
      category: category ?? this.category,
      description: description ?? this.description,
      estimatedDurationMinutes: estimatedDurationMinutes ?? this.estimatedDurationMinutes,
      baseLaborPriceCents: baseLaborPriceCents ?? this.baseLaborPriceCents,
      inspectionItems: inspectionItems ?? this.inspectionItems,
      defaultEstimateItems: defaultEstimateItems ?? this.defaultEstimateItems,
      defaultOperations: defaultOperations ?? this.defaultOperations,
      defaultQcItems: defaultQcItems ?? this.defaultQcItems,
      isActive: isActive ?? this.isActive,
      isSystem: isSystem ?? this.isSystem,
      sortOrder: sortOrder ?? this.sortOrder,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServiceTemplateModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          code == other.code &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(id, code, updatedAt);
}
