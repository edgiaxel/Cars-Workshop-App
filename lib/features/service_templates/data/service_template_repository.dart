import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/core/errors/app_exception.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../models/service_template_model.dart';

/// Contract for querying and managing dynamic workshop service templates and packages.
abstract class IServiceTemplateRepository {
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({bool activeOnly = true});
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id);
  Future<Result<ServiceTemplateModel>> upsertTemplate({
    String? id,
    String? code,
    required String name,
    TemplateKind templateKind = TemplateKind.template,
    String category = 'general',
    String? description,
    int estimatedDurationMinutes = 60,
    int baseLaborPriceCents = 0,
    required List<InspectionCheckItem> inspectionItems,
    List<TemplateEstimateLine> defaultEstimateItems = const [],
    List<TemplateOperationBlueprint> defaultOperations = const [],
    List<TemplateQcItem> defaultQcItems = const [],
    bool isActive = true,
    int sortOrder = 100,
  });
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  });
}

/// Live Supabase implementation of [IServiceTemplateRepository].
class ServiceTemplateRepository implements IServiceTemplateRepository {
  ServiceTemplateRepository([this._clientOverride]);

  final sb.SupabaseClient? _clientOverride;

  sb.SupabaseClient? get _client {
    if (_clientOverride != null) return _clientOverride;
    try {
      return sb.Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({bool activeOnly = true}) async {
    final client = _client;
    if (client == null) {
      return const Result.failure(NetworkException('Supabase client is not initialized.'));
    }

    try {
      var query = client.from('service_templates').select();
      if (activeOnly) {
        query = query.eq('is_active', true);
      }
      final res = await query
          .order('sort_order', ascending: true)
          .order('name', ascending: true);

      final list = (res as List<dynamic>)
          .whereType<Map>()
          .map((row) => ServiceTemplateModel.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      return Result.success(list);
    } on SocketException catch (e) {
      return Result.failure(
        NetworkException('Network error fetching service templates: ${e.message}', originalException: e),
      );
    } catch (e) {
      return Result.failure(
        DatabaseException('Failed to fetch service templates: $e', originalException: e),
      );
    }
  }

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async {
    final client = _client;
    if (client == null) {
      return const Result.failure(NetworkException('Supabase client is not initialized.'));
    }

    try {
      final res = await client
          .from('service_templates')
          .select()
          .eq('id', id)
          .maybeSingle();

      if (res == null) {
        return const Result.success(null);
      }
      return Result.success(ServiceTemplateModel.fromJson(Map<String, dynamic>.from(res)));
    } catch (e) {
      return Result.failure(
        DatabaseException('Failed to load service template $id: $e', originalException: e),
      );
    }
  }

  @override
  Future<Result<ServiceTemplateModel>> upsertTemplate({
    String? id,
    String? code,
    required String name,
    TemplateKind templateKind = TemplateKind.template,
    String category = 'general',
    String? description,
    int estimatedDurationMinutes = 60,
    int baseLaborPriceCents = 0,
    required List<InspectionCheckItem> inspectionItems,
    List<TemplateEstimateLine> defaultEstimateItems = const [],
    List<TemplateOperationBlueprint> defaultOperations = const [],
    List<TemplateQcItem> defaultQcItems = const [],
    bool isActive = true,
    int sortOrder = 100,
  }) async {
    final client = _client;
    if (client == null) {
      return const Result.failure(NetworkException('Supabase client is not initialized.'));
    }

    try {
      final res = await client.rpc(
        'upsert_service_template',
        params: {
          if (id != null && id.isNotEmpty) 'p_id': id,
          if (code != null && code.trim().isNotEmpty) 'p_code': code.trim(),
          'p_name': name.trim(),
          'p_template_kind': templateKind.toDbString(),
          'p_category': category.trim().isEmpty ? 'general' : category.trim(),
          'p_description': description?.trim(),
          'p_estimated_duration_minutes': estimatedDurationMinutes,
          'p_base_labor_price_cents': baseLaborPriceCents,
          'p_inspection_items': inspectionItems.map((e) => e.toJson()).toList(),
          'p_default_estimate_items': defaultEstimateItems.map((e) => e.toJson()).toList(),
          'p_default_operations': defaultOperations.map((e) => e.toJson()).toList(),
          'p_default_qc_items': defaultQcItems.map((e) => e.toJson()).toList(),
          'p_is_active': isActive,
          'p_sort_order': sortOrder,
        },
      );

      final map = res is Map<String, dynamic>
          ? res
          : (res is List && res.isNotEmpty ? Map<String, dynamic>.from(res.first as Map) : <String, dynamic>{});
      return Result.success(ServiceTemplateModel.fromJson(map));
    } on sb.PostgrestException catch (e) {
      return Result.failure(
        DatabaseException('Failed to save service template: ${e.message}', code: e.code, originalException: e),
      );
    } catch (e) {
      return Result.failure(
        DatabaseException('Failed to save service template: $e', originalException: e),
      );
    }
  }

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) async {
    final client = _client;
    if (client == null) {
      return const Result.failure(NetworkException('Supabase client is not initialized.'));
    }

    try {
      final res = await client.rpc(
        'toggle_service_template_active',
        params: {
          'p_template_id': templateId,
          'p_is_active': isActive,
        },
      );

      final map = res is Map<String, dynamic>
          ? res
          : (res is List && res.isNotEmpty ? Map<String, dynamic>.from(res.first as Map) : <String, dynamic>{});
      return Result.success(ServiceTemplateModel.fromJson(map));
    } on sb.PostgrestException catch (e) {
      return Result.failure(
        DatabaseException('Failed to update template status: ${e.message}', code: e.code, originalException: e),
      );
    } catch (e) {
      return Result.failure(
        DatabaseException('Failed to update template status: $e', originalException: e),
      );
    }
  }
}

/// Global Riverpod provider for [IServiceTemplateRepository].
final serviceTemplateRepositoryProvider = Provider<IServiceTemplateRepository>((ref) {
  return ServiceTemplateRepository();
});
