import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/mechanic_template_pill.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top KPI summary grid on Mechanic Home (2 columns on mobile, 4 on desktop).
class MechanicKpiRow extends StatelessWidget {
  const MechanicKpiRow({
    super.key,
    required this.inspectionsCount,
    required this.openTasksCount,
    required this.inProgressCount,
    required this.completedCount,
  });

  final int inspectionsCount;
  final int openTasksCount;
  final int inProgressCount;
  final int completedCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);

    final cards = [
      ('PENDING INSPECTIONS', '$inspectionsCount', AppColors.warning),
      ('ASSIGNED TASKS', '$openTasksCount', AppColors.info),
      ('IN PROGRESS', '$inProgressCount', AppColors.accentRed),
      ('COMPLETED TASKS', '$completedCount', AppColors.success),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 640 ? 4 : 2;
        final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) {
            return SizedBox(
              width: width,
              child: PitCard(
                accentBorderLeft: c.$3,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.$1,
                      style: AppTypography.labelSmall(color: mutedColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.$2,
                      style: AppTypography.telemetryLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

/// Highlight banner shown when at least one inspection is awaiting claim or completion.
class PendingInspectionBanner extends StatelessWidget {
  const PendingInspectionBanner({super.key, required this.activeInspections});

  final List<Map<String, dynamic>> activeInspections;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);

    final first = activeInspections.first;
    final firstId = first['id'] as String? ?? '';
    final firstOrderId = first['service_order_id'] as String? ?? '';
    final count = activeInspections.length;

    return PitCard(
      key: const Key('banner_pending_inspections'),
      accentBorderLeft: AppColors.warning,
      color: AppColors.warning.withValues(alpha: 0.12),
      borderColor: AppColors.warning.withValues(alpha: 0.4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.fact_check_outlined, color: AppColors.warning, size: 22),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count PENDING VEHICLE ${count == 1 ? "INSPECTION" : "INSPECTIONS"}',
                      style: AppTypography.labelMedium(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Tap to open inspection diagnostics right away.',
                      style: AppTypography.bodySmall(color: mutedColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            key: const Key('btn_quick_go_inspection'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
            ),
            onPressed: () {
              if (firstId.isNotEmpty && firstOrderId.isNotEmpty) {
                context.go(
                  '${RoutePaths.mechanicInspection}?orderId=$firstOrderId&inspectionId=$firstId',
                );
              } else {
                context.go(RoutePaths.mechanicInspection);
              }
            },
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('OPEN INSPECTION'),
          ),
        ],
      ),
    );
  }
}

/// Card representing one vehicle inspection (either active/unassigned or completed).
class MechanicInspectionCard extends StatelessWidget {
  const MechanicInspectionCard({
    super.key,
    required this.row,
    this.templateName,
    this.isCompleted = false,
  });

  final Map<String, dynamic> row;
  final String? templateName;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);

    final inspId = row['id'] as String? ?? '';
    final serviceOrderId = row['service_order_id'] as String? ?? '';
    final isUnassigned = row['mechanic_id'] == null;
    final statusRaw = (row['status'] as String? ?? 'assigned').toLowerCase();
    final so = row['service_orders'] as Map<String, dynamic>?;
    final vehicle = so?['vehicles'] as Map<String, dynamic>?;
    final customer = so?['customers'] as Map<String, dynamic>?;
    final inspNote = (row['summary'] as String? ?? '').trim();

    final schemaList = row['checklist_schema'] is List ? (row['checklist_schema'] as List) : null;
    final templatePillLabel = templateName != null && templateName!.isNotEmpty
        ? (schemaList != null && schemaList.isNotEmpty
            ? '$templateName (${schemaList.length} checks)'
            : templateName)
        : null;

    final titleText = so == null
        ? (isCompleted ? 'Completed Vehicle Inspection' : 'Pending Vehicle Inspection (Unassigned)')
        : '${so['order_number'] ?? 'Service Order'} • ${vehicle?['make'] ?? ''} ${vehicle?['model'] ?? ''}'
            .trim();

    final subtitleParts = <String>[
      if (vehicle?['license_plate'] != null) 'Plate: ${vehicle!['license_plate']}',
      if (customer?['full_name'] != null) 'Owner: ${customer!['full_name']}',
      if (so?['assigned_bay'] != null) 'Bay: ${so!['assigned_bay']}',
      if (so?['customer_complaint'] != null) 'Complaint: ${so!['customer_complaint']}',
      if (inspNote.isNotEmpty) 'Note: $inspNote',
      if (so == null && !isCompleted)
        'Tap Claim & Inspect to open full vehicle telemetry & diagnostic sheet.',
    ];

    final StatusBadgeType statusType;
    final String statusLabel;
    if (isCompleted) {
      statusType = StatusBadgeType.success;
      statusLabel = statusRaw == 'reviewed' ? 'REVIEWED' : 'COMPLETED';
    } else if (isUnassigned) {
      statusType = StatusBadgeType.warning;
      statusLabel = 'AWAITING CLAIM';
    } else {
      statusType = StatusBadgeType.inProgress;
      statusLabel = statusRaw == 'in_progress' ? 'IN PROGRESS' : 'ASSIGNED';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PitCard(
        accentBorderLeft:
            isCompleted ? AppColors.success : (isUnassigned ? AppColors.warning : AppColors.info),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(titleText, style: AppTypography.headlineSmall(color: textColor)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusBadge(
                      label: isUnassigned ? 'UNASSIGNED (CLAIM)' : 'ASSIGNED TO YOU',
                      type: isUnassigned ? StatusBadgeType.warning : StatusBadgeType.info,
                    ),
                    StatusBadge(label: statusLabel, type: statusType),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(subtitleParts.join(' • '), style: AppTypography.bodySmall(color: mutedColor)),
            if (templatePillLabel != null) ...[
              const SizedBox(height: 8),
              MechanicTemplatePill(
                key: Key('badge_inspection_template_$inspId'),
                label: templatePillLabel,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              key: Key('btn_inspect_$inspId'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isCompleted
                    ? (isDark ? AppColors.surfaceElevatedDark : AppColors.graphitePrimary)
                    : AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
              ),
              icon: Icon(
                isCompleted
                    ? Icons.visibility_outlined
                    : (isUnassigned ? Icons.assignment_ind : Icons.play_arrow),
                size: 18,
              ),
              label: Text(
                isCompleted
                    ? 'VIEW INSPECTION'
                    : (isUnassigned ? 'CLAIM & INSPECT' : 'CONTINUE INSPECTION'),
              ),
              onPressed: () {
                context.go(
                  '${RoutePaths.mechanicInspection}?orderId=$serviceOrderId&inspectionId=$inspId',
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Card representing one assigned repair operation with priority, checklist progress, and workspace CTA.
class MechanicTaskCard extends StatelessWidget {
  const MechanicTaskCard({
    super.key,
    required this.task,
    required this.currentMechanicId,
    this.templateName,
  });

  final ServiceOrderTaskModel task;
  final String currentMechanicId;
  final String? templateName;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);

    var statusColor = AppColors.info;
    if (task.isCompleted) statusColor = AppColors.success;
    if (task.isInProgress) statusColor = AppColors.accentRed;
    if (task.isPaused) statusColor = AppColors.warning;

    var priorityColor = AppColors.info;
    if (task.priority == TaskPriority.urgent) {
      priorityColor = AppColors.danger;
    } else if (task.priority == TaskPriority.high) {
      priorityColor = AppColors.warning;
    } else if (task.priority == TaskPriority.low) {
      priorityColor = mutedColor;
    }

    final doneChecks = task.checklists.where((c) => c.isCompleted).length;
    final totalChecks = task.checklists.length;
    final isHelperTask = currentMechanicId.isNotEmpty &&
        task.assignedMechanicId != null &&
        task.assignedMechanicId != currentMechanicId;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PitCard(
        accentBorderLeft: statusColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(task.title, style: AppTypography.headlineSmall(color: textColor)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusBadge(
                      label: 'PRIORITY: ${task.priority.name.toUpperCase()}',
                      color: priorityColor,
                    ),
                    StatusBadge(label: task.status.label.toUpperCase(), color: statusColor),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (task.orderNumber != null) task.orderNumber!,
                if (task.vehiclePlate != null) task.vehiclePlate!,
                if (task.vehicleModel != null) task.vehicleModel!,
                'Est: ${task.estimatedDurationMinutes}m',
                '$doneChecks / $totalChecks checks done',
                if (isHelperTask)
                  'Team Support${task.assignedMechanicName != null ? " (Lead: ${task.assignedMechanicName})" : ""}',
              ].join(' • '),
              style: AppTypography.bodySmall(color: mutedColor),
            ),
            if (task.description != null && task.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(task.description!, style: AppTypography.bodySmall(color: textColor)),
            ],
            if (templateName != null && templateName!.isNotEmpty) ...[
              const SizedBox(height: 8),
              MechanicTemplatePill(
                key: Key('badge_task_template_${task.id}'),
                label: templateName!,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              key: Key('btn_open_task_${task.id}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: task.isCompleted
                    ? (isDark ? AppColors.surfaceElevatedDark : AppColors.graphitePrimary)
                    : AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
              ),
              icon: Icon(
                task.status == TaskStatus.assigned || task.status == TaskStatus.pending
                    ? Icons.play_arrow
                    : Icons.build_outlined,
                size: 18,
              ),
              label: Text(task.isCompleted ? 'VIEW WORKSPACE' : 'OPEN WORKSPACE'),
              onPressed: () => context.go('${RoutePaths.mechanicOperation}?taskId=${task.id}'),
            ),
          ],
        ),
      ),
    );
  }
}
