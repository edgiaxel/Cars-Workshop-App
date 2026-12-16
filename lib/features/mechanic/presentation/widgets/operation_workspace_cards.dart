import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/mechanic_template_pill.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

String _formatOperationTimestamp(DateTime? dt) {
  if (dt == null) return '-';
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

/// Dropdown card for switching between multiple assigned operations.
class OperationTaskSwitcherCard extends StatelessWidget {
  const OperationTaskSwitcherCard({
    super.key,
    required this.allTasks,
    required this.currentTaskId,
    required this.onSelectTask,
  });

  final List<ServiceOrderTaskModel> allTasks;
  final String currentTaskId;
  final ValueChanged<String> onSelectTask;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 400;
          final labelRow = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.swap_horiz, size: 18),
              const SizedBox(width: 8),
              Text('SWITCH OPERATION', style: AppTypography.labelSmall(color: textColor)),
            ],
          );
          final dropdown = DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: const Key('dropdown_task_switcher'),
              value: currentTaskId,
              isExpanded: true,
              items: allTasks.map((t) {
                final orderPart = t.orderNumber != null ? '${t.orderNumber} - ' : '';
                return DropdownMenuItem<String>(
                  value: t.id,
                  child: Text(
                    '$orderPart${t.title} [${t.status.label.toUpperCase()}]',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (nextId) {
                if (nextId != null) onSelectTask(nextId);
              },
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [labelRow, const SizedBox(height: 4), dropdown],
            );
          }
          return Row(children: [labelRow, const SizedBox(width: 12), Expanded(child: dropdown)]);
        },
      ),
    );
  }
}

/// Top card displaying operation title, status, template badge, order number, and vehicle info.
class OperationTaskHeaderCard extends StatelessWidget {
  const OperationTaskHeaderCard({
    super.key,
    required this.task,
    this.templateName,
  });

  final ServiceOrderTaskModel task;
  final String? templateName;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    var statusColor = AppColors.accentRed;
    if (task.isCompleted) statusColor = AppColors.success;
    if (task.isPaused) statusColor = AppColors.warning;

    return PitCard(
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
              Text(
                'ACTIVE WORKSPACE • ${task.status.label.toUpperCase()}',
                style: AppTypography.labelSmall(color: statusColor),
              ),
              StatusBadge(label: task.status.label.toUpperCase(), color: statusColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(task.title, style: AppTypography.headlineMedium(color: textColor)),
          if (templateName != null && templateName!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            MechanicTemplatePill(
              key: const Key('badge_operation_template'),
              label: templateName!.trim(),
            ),
          ],
          const SizedBox(height: 4),
          if (task.description != null && task.description!.trim().isNotEmpty)
            Text(task.description!, style: AppTypography.bodySmall(color: secondaryColor)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              if (task.orderNumber != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.assignment_outlined, size: 16, color: AppColors.info),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        task.orderNumber!,
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.timer_outlined, size: 16, color: AppColors.accentRed),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Est: ${task.estimatedDurationMinutes} MIN',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_car, size: 16, color: AppColors.textMutedDark),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      [
                        task.vehiclePlate ?? 'No Plate',
                        if (task.vehicleModel != null) task.vehicleModel!,
                      ].join(' '),
                      style: AppTypography.telemetrySmall(color: textColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (task.pauseReason != null && task.isPaused) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                borderRadius: AppSpacing.roundedSmall,
              ),
              child: Text(
                'PAUSE REASON: ${task.pauseReason}',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Banner shown once the operation is marked completed, with timestamps and queue link.
class OperationCompletionBanner extends StatelessWidget {
  const OperationCompletionBanner({super.key, required this.task});

  final ServiceOrderTaskModel task;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final bannerColor = isDark ? AppColors.successDark : AppColors.success;

    return PitCard(
      key: const Key('banner_task_completed'),
      accentBorderLeft: bannerColor,
      color: bannerColor.withValues(alpha: 0.12),
      borderColor: bannerColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified, color: bannerColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Operation Completed! All tasks completed are automatically submitted for Quality Control once remaining order tasks finish.',
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Started: ${_formatOperationTimestamp(task.startedAt)}',
                          style: AppTypography.telemetrySmall(color: mutedColor),
                        ),
                        Text(
                          'Completed: ${_formatOperationTimestamp(task.completedAt)}',
                          style: AppTypography.telemetrySmall(color: mutedColor),
                        ),
                        if (task.actualDurationMinutes > 0)
                          Text(
                            'Duration: ${task.actualDurationMinutes} min',
                            style: AppTypography.telemetrySmall(
                              color: bannerColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_back_to_queue'),
            style: ElevatedButton.styleFrom(
              backgroundColor: bannerColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.mechanic),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('BACK TO MY QUEUE'),
          ),
        ],
      ),
    );
  }
}

/// Interactive checklist items section (locks checkboxes until START OPERATION is pressed).
class OperationChecklistSection extends StatelessWidget {
  const OperationChecklistSection({
    super.key,
    required this.task,
    required this.onToggleItem,
  });

  final ServiceOrderTaskModel task;
  final void Function(String checklistId, bool isCompleted) onToggleItem;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedText = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;
    final checklists = task.checklists;

    if (checklists.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            'No checklist items required for this operation.',
            style: TextStyle(color: mutedText),
          ),
        ),
      );
    }

    final needsStart = task.status == TaskStatus.assigned || task.status == TaskStatus.pending;
    final isLocked = task.isCompleted || needsStart;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (needsStart) ...[
          PitCard(
            key: const Key('banner_checklist_start_reminder'),
            accentBorderLeft: AppColors.warning,
            color: AppColors.warning.withValues(alpha: 0.12),
            borderColor: AppColors.warning.withValues(alpha: 0.35),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: AppColors.warning, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Checklist preview: Click START OPERATION first before ticking items.',
                    style: AppTypography.bodySmall(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        ...checklists.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PitCard(
              child: Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  key: Key('chk_item_${item.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    item.itemDescription,
                    style: AppTypography.labelMedium(
                      color: item.isCompleted ? mutedText : textColor,
                    ),
                  ),
                  value: item.isCompleted,
                  activeColor: AppColors.accentRed,
                  onChanged: isLocked
                      ? null
                      : (val) {
                          if (val != null) onToggleItem(item.id, val);
                        },
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Floor part requests and recorded part consumption/returns section.
class OperationPartsSection extends StatelessWidget {
  const OperationPartsSection({
    super.key,
    required this.isCompleted,
    required this.partRequests,
    required this.consumptions,
    required this.onRequestPart,
    required this.onRecordUsage,
  });

  final bool isCompleted;
  final List<PartRequestModel> partRequests;
  final List<ServiceTaskPartConsumptionModel> consumptions;
  final VoidCallback onRequestPart;
  final VoidCallback onRecordUsage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final mutedText = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              'PARTS & MATERIALS',
              style: AppTypography.labelLarge(color: textColor).copyWith(fontWeight: FontWeight.w700),
            ),
            if (!isCompleted)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_request_part'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    icon: const Icon(Icons.add_shopping_cart, size: 14),
                    label: const Text('REQUEST PART', style: TextStyle(fontSize: 12)),
                    onPressed: onRequestPart,
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_open_part_consumption_dialog'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    icon: const Icon(Icons.check_box_outlined, size: 14),
                    label: const Text('RECORD USAGE', style: TextStyle(fontSize: 12)),
                    onPressed: onRecordUsage,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (partRequests.isEmpty && consumptions.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No parts requested or consumed for this operation.',
                style: TextStyle(color: mutedText),
              ),
            ),
          ),
        if (partRequests.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'FLOOR REQUESTS',
              style: AppTypography.bodySmall(color: secondaryColor)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ...partRequests.map((req) {
            var statusColor = AppColors.warning;
            if (req.isFulfilled) statusColor = AppColors.success;
            if (req.isRejected) statusColor = AppColors.accentRed;

            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: PitCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.partName ?? req.partSku ?? 'Part ${req.partId}',
                            style: AppTypography.labelMedium(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: ${req.partSku ?? "-"} • Qty: ${req.quantityRequested} ${req.partUnit ?? "pcs"} (Fulfilled: ${req.quantityFulfilled})',
                            style: AppTypography.bodySmall(color: secondaryColor),
                          ),
                          if (req.notes != null && req.notes!.isNotEmpty)
                            Text(
                              'Note: ${req.notes}',
                              style: TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: mutedText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      label: req.status.replaceAll('_', ' ').toUpperCase(),
                      color: statusColor,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
        if (consumptions.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'RECORDED CONSUMPTION',
              style: AppTypography.bodySmall(color: secondaryColor)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ...consumptions.map((c) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: PitCard(
                accentBorderLeft: AppColors.info,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.partName ?? c.partSku ?? 'Part ${c.partId}',
                            style: AppTypography.labelMedium(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Consumed: ${c.quantityConsumed} ${c.partUnit ?? "pcs"} • Returned: ${c.quantityReturned} ${c.partUnit ?? "pcs"}',
                            style: AppTypography.bodySmall(color: secondaryColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.formatIdr(c.totalCostCents),
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}

/// Card listing active or resolved assistance requests for this operation.
class OperationAssistanceCard extends StatelessWidget {
  const OperationAssistanceCard({super.key, required this.requests});

  final List<TaskAssistanceRequestModel> requests;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TASK ASSISTANCE STATUS (${requests.length})',
          style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        PitCard(
          key: const Key('card_task_assistance_status'),
          accentBorderLeft: AppColors.info,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < requests.length; i++) ...[
                if (i > 0) const Divider(height: 18),
                _buildAssistanceEntry(requests[i], textColor, mutedColor),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAssistanceEntry(
    TaskAssistanceRequestModel req,
    Color textColor,
    Color mutedColor,
  ) {
    final badgeType = req.isResolved
        ? StatusBadgeType.success
        : (req.isAccepted ? StatusBadgeType.info : StatusBadgeType.warning);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              req.reason,
              style: AppTypography.labelMedium(color: textColor, fontWeight: FontWeight.w700),
            ),
            StatusBadge(label: req.status.toUpperCase(), type: badgeType),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            if (req.helperName != null && req.helperName!.trim().isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline, size: 14, color: AppColors.info),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Helper: ${req.helperName}',
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            Text(
              'Requested: ${_formatOperationTimestamp(req.createdAt)}',
              style: AppTypography.telemetrySmall(color: mutedColor),
            ),
          ],
        ),
      ],
    );
  }
}

/// Card listing additional findings reported during repair execution.
class OperationFindingsCard extends StatelessWidget {
  const OperationFindingsCard({super.key, required this.findings});

  final List<AdditionalFindingModel> findings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ADDITIONAL FINDINGS (${findings.length})',
          style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ...findings.map((finding) {
          final sevColor = finding.severity == 'urgent'
              ? AppColors.danger
              : (finding.severity == 'medium' ? AppColors.warning : AppColors.info);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PitCard(
              accentBorderLeft: sevColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        finding.title,
                        style: AppTypography.labelMedium(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          StatusBadge(label: finding.severity.toUpperCase(), color: sevColor),
                          StatusBadge(
                            label: finding.status.toUpperCase(),
                            type: StatusBadgeType.info,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (finding.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(finding.description, style: AppTypography.bodySmall(color: secondaryColor)),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Primary Start / Pause / Resume / Complete + Assistance / Finding control bar.
class OperationExecutionControls extends StatelessWidget {
  const OperationExecutionControls({
    super.key,
    required this.task,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onComplete,
    required this.onRequestAssistance,
    required this.onReportFinding,
  });

  final ServiceOrderTaskModel task;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onComplete;
  final VoidCallback onRequestAssistance;
  final VoidCallback onReportFinding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (task.status == TaskStatus.pending || task.status == TaskStatus.assigned)
          ElevatedButton.icon(
            key: const Key('btn_start_operation'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text('START OPERATION', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: onStart,
          )
        else if (task.isInProgress)
          LayoutBuilder(
            builder: (context, constraints) {
              final pauseBtn = ElevatedButton.icon(
                key: const Key('btn_pause_operation'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                ),
                icon: const Icon(Icons.pause),
                label: const Text('PAUSE', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: onPause,
              );
              final completeBtn = ElevatedButton.icon(
                key: const Key('btn_complete_work'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                ),
                icon: const Icon(Icons.check_circle),
                label: const Text('COMPLETE WORK', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: onComplete,
              );

              if (constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [pauseBtn, const SizedBox(height: 10), completeBtn],
                );
              }
              return Row(
                children: [
                  Expanded(child: pauseBtn),
                  const SizedBox(width: 12),
                  Expanded(child: completeBtn),
                ],
              );
            },
          )
        else if (task.isPaused)
          ElevatedButton.icon(
            key: const Key('btn_resume_operation'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text('RESUME', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: onResume,
          ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 450;
            final assistBtn = OutlinedButton.icon(
              key: const Key('btn_request_assistance'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              icon: const Icon(Icons.handyman_outlined, size: 16),
              label: const Text('REQUEST ASSISTANCE'),
              onPressed: onRequestAssistance,
            );
            final findingBtn = OutlinedButton.icon(
              key: const Key('btn_report_finding'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              icon: const Icon(Icons.search, size: 16),
              label: const Text('REPORT ADDITIONAL FINDING'),
              onPressed: onReportFinding,
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [assistBtn, const SizedBox(height: 10), findingBtn],
              );
            }
            return Row(
              children: [
                Expanded(child: assistBtn),
                const SizedBox(width: 12),
                Expanded(child: findingBtn),
              ],
            );
          },
        ),
      ],
    );
  }
}
