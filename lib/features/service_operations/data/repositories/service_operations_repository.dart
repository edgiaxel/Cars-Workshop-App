import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/service_order_task_model.dart';

class ServiceOperationsRepository {
  ServiceOperationsRepository({this.client});

  final SupabaseClient? client;
  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  Future<List<ServiceOrderTaskModel>> fetchTasksForOrder(String serviceOrderId) async {
    final response = await _supabase
        .from('service_order_tasks')
        .select('*, task_checklists(*), assigned_mechanic:profiles!assigned_mechanic_id(full_name)')
        .eq('service_order_id', serviceOrderId)
        .order('sequence_order', ascending: true);

    return (response as List)
        .map((row) => ServiceOrderTaskModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  static const String _mechanicTaskSelect =
      '*, task_checklists(*), service_orders(order_number, vehicles(license_plate, model)), assigned_mechanic:profiles!assigned_mechanic_id(full_name)';

  Future<ServiceOrderTaskModel?> fetchTaskById(String taskId) async {
    final response = await _supabase
        .from('service_order_tasks')
        .select(_mechanicTaskSelect)
        .eq('id', taskId)
        .maybeSingle();

    if (response == null) return null;
    return ServiceOrderTaskModel.fromJson(response);
  }

  Future<List<ServiceOrderTaskModel>> fetchTasksForMechanic(String mechanicId) async {
    final directResponse = await _supabase
        .from('service_order_tasks')
        .select(_mechanicTaskSelect)
        .eq('assigned_mechanic_id', mechanicId)
        .order('sequence_order', ascending: true);

    final assignmentsResponse = await _supabase
        .from('mechanic_assignments')
        .select('service_order_id')
        .eq('mechanic_id', mechanicId);

    final assignedOrderIds = (assignmentsResponse as List)
        .map((r) => (r as Map<String, dynamic>)['service_order_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    final seenIds = <String>{};
    final tasks = <ServiceOrderTaskModel>[];

    for (final row in (directResponse as List)) {
      final task = ServiceOrderTaskModel.fromJson(row as Map<String, dynamic>);
      if (seenIds.add(task.id)) {
        tasks.add(task);
      }
    }

    if (assignedOrderIds.isNotEmpty) {
      final teamResponse = await _supabase
          .from('service_order_tasks')
          .select(_mechanicTaskSelect)
          .inFilter('service_order_id', assignedOrderIds)
          .order('sequence_order', ascending: true);

      for (final row in (teamResponse as List)) {
        final task = ServiceOrderTaskModel.fromJson(row as Map<String, dynamic>);
        if (seenIds.add(task.id)) {
          tasks.add(task);
        }
      }
    }

    return tasks;
  }

  Future<void> dispatchOperations({
    required String serviceOrderId,
    required List<Map<String, dynamic>> tasks,
    String? leadMechanicId,
    int? bayNumber,
    List<String> helperMechanicIds = const [],
  }) async {
    await _supabase.rpc(
      'dispatch_order_operations',
      params: {
        'p_service_order_id': serviceOrderId,
        'p_tasks': tasks,
        'p_lead_mechanic_id': leadMechanicId,
        'p_bay_number': bayNumber,
        'p_helper_mechanic_ids': helperMechanicIds,
      },
    );
  }

  Future<ServiceOrderTaskModel> _reloadOrFallback(String taskId, dynamic rpcResponse) async {
    try {
      final hydrated = await fetchTaskById(taskId);
      if (hydrated != null) return hydrated;
    } catch (_) {}
    return ServiceOrderTaskModel.fromJson(rpcResponse as Map<String, dynamic>);
  }

  Future<ServiceOrderTaskModel> startTask({
    required String taskId,
    String? mechanicId,
  }) async {
    final response = await _supabase.rpc(
      'start_task_operation',
      params: {
        'p_task_id': taskId,
        'p_mechanic_id': mechanicId,
      },
    );

    return _reloadOrFallback(taskId, response);
  }

  Future<ServiceOrderTaskModel> pauseTask({
    required String taskId,
    required String reason,
  }) async {
    final response = await _supabase.rpc(
      'pause_task_operation',
      params: {
        'p_task_id': taskId,
        'p_reason': reason,
      },
    );

    return _reloadOrFallback(taskId, response);
  }

  Future<ServiceOrderTaskModel> resumeTask(String taskId) async {
    final response = await _supabase.rpc(
      'resume_task_operation',
      params: {
        'p_task_id': taskId,
      },
    );

    return _reloadOrFallback(taskId, response);
  }

  Future<ServiceOrderTaskModel> completeTask(String taskId) async {
    final response = await _supabase.rpc(
      'complete_task_operation',
      params: {
        'p_task_id': taskId,
      },
    );

    return _reloadOrFallback(taskId, response);
  }

  Future<void> toggleChecklist({
    required String checklistId,
    required bool isCompleted,
    String? mechanicId,
  }) async {
    await _supabase
        .from('task_checklists')
        .update({
          'is_completed': isCompleted,
          'completed_at': isCompleted ? DateTime.now().toIso8601String() : null,
          'completed_by': isCompleted ? mechanicId : null,
        })
        .eq('id', checklistId);
  }

  Future<void> requestAssistance({
    required String taskId,
    required String reason,
    String? helperId,
  }) async {
    await _supabase.rpc(
      'request_task_assistance',
      params: {
        'p_task_id': taskId,
        'p_reason': reason,
        'p_helper_id': helperId,
      },
    );
  }

  Future<void> reportFinding({
    required String serviceOrderId,
    String? taskId,
    required String title,
    required String description,
    String severity = 'medium',
  }) async {
    await _supabase.rpc(
      'report_additional_finding',
      params: {
        'p_service_order_id': serviceOrderId,
        'p_task_id': taskId,
        'p_title': title,
        'p_description': description,
        'p_severity': severity,
      },
    );
  }

  Future<List<AdditionalFindingModel>> fetchAdditionalFindings({
    required String serviceOrderId,
    String? taskId,
  }) async {
    var query = _supabase
        .from('service_order_additional_findings')
        .select()
        .eq('service_order_id', serviceOrderId);

    if (taskId != null && taskId.isNotEmpty) {
      query = query.eq('task_id', taskId);
    }

    final response = await query.order('created_at', ascending: false);
    return (response as List)
        .map((row) => AdditionalFindingModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Fetches assistance requests with requester, helper, task, and order metadata.
  Future<List<TaskAssistanceRequestModel>> fetchAssistanceRequests({
    String? serviceOrderId,
    String? taskId,
    String? status,
  }) async {
    var query = _supabase.from('task_assistance_requests').select(
      '*, '
      'requester:profiles!requested_by(full_name), '
      'helper:profiles!helper_mechanic_id(full_name), '
      'task:service_order_tasks!task_id(id, title, service_order_id, '
      'service_orders(id, order_number, status, assigned_bay, vehicles(license_plate)))',
    );

    if (taskId != null && taskId.isNotEmpty) {
      query = query.eq('task_id', taskId);
    }
    if (status != null && status.isNotEmpty && status != 'all') {
      query = query.eq('status', status);
    }

    final response = await query.order('created_at', ascending: false);
    final items = (response as List)
        .map((row) => TaskAssistanceRequestModel.fromJson(row as Map<String, dynamic>))
        .toList();

    if (serviceOrderId != null && serviceOrderId.isNotEmpty) {
      return items.where((item) => item.serviceOrderId == serviceOrderId).toList();
    }
    return items;
  }

  /// Admin resolves or assigns a helper to a task assistance request via RPC.
  Future<TaskAssistanceRequestModel> resolveAssistanceRequest({
    required String requestId,
    String status = 'resolved',
    String? helperId,
  }) async {
    final response = await _supabase.rpc(
      'resolve_task_assistance',
      params: {
        'p_request_id': requestId,
        'p_status': status,
        'p_helper_id': helperId,
      },
    );
    return TaskAssistanceRequestModel.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Admin Floor Monitor query for active additional findings across service orders.
  Future<List<AdditionalFindingModel>> fetchAllActiveAdditionalFindings({
    String? serviceOrderId,
    bool includeResolved = false,
  }) async {
    var query = _supabase.from('service_order_additional_findings').select(
      '*, '
      'reporter:profiles!reported_by(full_name), '
      'task:service_order_tasks!task_id(title), '
      'order:service_orders!service_order_id(id, order_number, status, assigned_bay, vehicles(license_plate))',
    );

    if (serviceOrderId != null && serviceOrderId.isNotEmpty) {
      query = query.eq('service_order_id', serviceOrderId);
    }
    if (!includeResolved) {
      query = query.inFilter('status', ['reported', 'reviewed']);
    }

    final response = await query.order('created_at', ascending: false);
    return (response as List)
        .map((row) => AdditionalFindingModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Admin updates an additional finding status (reported/reviewed/estimated/resolved/dismissed).
  Future<AdditionalFindingModel> updateAdditionalFindingStatus({
    required String findingId,
    required String status,
  }) async {
    final response = await _supabase.rpc(
      'update_additional_finding_status',
      params: {
        'p_finding_id': findingId,
        'p_status': status,
      },
    );
    return AdditionalFindingModel.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }
}
