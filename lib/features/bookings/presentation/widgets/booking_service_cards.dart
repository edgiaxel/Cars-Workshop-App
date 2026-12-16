import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/bookings/presentation/screens/book_service_screen.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Warning card shown when the chosen vehicle already has an open service order.
class ActiveOrderBlockBanner extends StatelessWidget {
  const ActiveOrderBlockBanner({super.key, required this.activeOrder});

  final ActiveVehicleOrderInfo activeOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final warningColor = isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final formattedStatus = activeOrder.status.replaceAll('_', ' ').toUpperCase();

    return PitCard(
      key: const Key('banner_active_order_block'),
      accentBorderLeft: warningColor,
      color: warningColor.withValues(alpha: 0.12),
      borderColor: warningColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.car_repair_outlined, color: warningColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACTIVE SERVICE ORDER IN PROGRESS',
                      style: AppTypography.labelLarge(
                        color: warningColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'This vehicle already has an active service order (${activeOrder.orderNumber} - $formattedStatus). Please track the current service instead of creating a duplicate booking.',
                      style: AppTypography.bodySmall(color: textColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_track_active_service'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.racingRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.customerTracking),
            icon: const Icon(Icons.timeline, size: 18),
            label: const Text('TRACK ACTIVE SERVICE'),
          ),
        ],
      ),
    );
  }
}

/// Step 3 card on Book Service screen: lets customer pick a Quick Template,
/// bundled Service Package, or enter a Custom Problem title.
class ServiceTypeSelectionCard extends StatelessWidget {
  const ServiceTypeSelectionCard({
    super.key,
    required this.selectedTab,
    required this.quickTemplates,
    required this.servicePackages,
    required this.selectedTemplate,
    required this.isLoadingTemplates,
    required this.templatesError,
    required this.customTitleController,
    required this.onTabSelected,
    required this.onTemplateSelected,
    required this.onRetryTemplates,
    required this.onSwitchToCustom,
  });

  final int selectedTab;
  final List<ServiceTemplateModel> quickTemplates;
  final List<ServiceTemplateModel> servicePackages;
  final ServiceTemplateModel? selectedTemplate;
  final bool isLoadingTemplates;
  final String? templatesError;
  final TextEditingController customTitleController;
  final ValueChanged<int> onTabSelected;
  final ValueChanged<ServiceTemplateModel> onTemplateSelected;
  final VoidCallback onRetryTemplates;
  final VoidCallback onSwitchToCustom;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedText = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final warningText = isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final selectedAccent = isDark ? AppColors.accentRed : AppColors.racingRed;

    final tabs = [
      (0, 'Quick Templates', const Key('tab_booking_quick_templates')),
      (1, 'Service Packages', const Key('tab_booking_service_packages')),
      (2, 'Custom Problem', const Key('tab_booking_custom_problem')),
    ];

    final activeList = selectedTab == 0
        ? quickTemplates
        : (selectedTab == 1 ? servicePackages : const <ServiceTemplateModel>[]);

    return PitCard(
      accentBorderLeft: AppColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '3. SERVICE TYPE',
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose a focused service template, bundled package, or describe a custom problem.',
            style: AppTypography.bodySmall(color: mutedText),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: tabs.map((tab) {
              final isActive = selectedTab == tab.$1;
              return InkWell(
                key: tab.$3,
                borderRadius: AppSpacing.roundedSmall,
                onTap: () => onTabSelected(tab.$1),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.racingRed
                        : (isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: isActive ? AppColors.racingRed : borderColor),
                  ),
                  child: Text(
                    tab.$2,
                    style: AppTypography.labelMedium(
                      color: isActive ? Colors.white : textColor,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          if (isLoadingTemplates)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(color: AppColors.racingRed)),
            )
          else if (selectedTab == 2) ...[
            if (templatesError != null)
              _buildOfflineCustomNotice(warningText),
            TextFormField(
              key: const Key('input_custom_service_title'),
              controller: customTitleController,
              decoration: const InputDecoration(
                labelText: 'Custom Service Title',
                hintText: 'e.g. Suspension rattle over bumps or electrical check',
                prefixIcon: Icon(Icons.build_circle_outlined),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Our advisor will review your vehicle notes and scope the inspection upon arrival.',
              style: AppTypography.bodySmall(color: mutedText),
            ),
          ] else if (templatesError != null) ...[
            _buildTemplateErrorBox(isDark),
          ] else if (activeList.isEmpty) ...[
            _buildEmptyTemplateBox(isDark, borderColor, mutedText),
          ] else ...[
            ...activeList.map((tpl) => _buildTemplateTile(
                  tpl,
                  isDark: isDark,
                  textColor: textColor,
                  mutedText: mutedText,
                  borderColor: borderColor,
                  selectedAccent: selectedAccent,
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildOfflineCustomNotice(Color warningText) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Text(
            'Catalog offline. You can submit a custom problem request below.',
            style: AppTypography.bodySmall(color: warningText, fontWeight: FontWeight.w600),
          ),
          TextButton.icon(
            key: const Key('btn_retry_load_templates'),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: onRetryTemplates,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateErrorBox(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unable to load workshop templates right now.',
            style: AppTypography.bodySmall(
              color: isDark ? AppColors.dangerDark : AppColors.racingRed,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('btn_retry_load_templates'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: onRetryTemplates,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: onSwitchToCustom,
                child: const Text('Use Custom Problem'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTemplateBox(bool isDark, Color borderColor, Color mutedText) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            selectedTab == 0
                ? 'No quick templates are active right now.'
                : 'No bundled packages are active right now.',
            style: AppTypography.bodySmall(color: mutedText),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: onSwitchToCustom,
            child: const Text('Describe Custom Problem'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateTile(
    ServiceTemplateModel tpl, {
    required bool isDark,
    required Color textColor,
    required Color mutedText,
    required Color borderColor,
    required Color selectedAccent,
  }) {
    final isSelected = selectedTemplate?.id == tpl.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: Key('service-template-card-${tpl.id}'),
        borderRadius: AppSpacing.roundedMedium,
        onTap: () => onTemplateSelected(tpl),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected
                ? selectedAccent.withValues(alpha: 0.08)
                : (isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceLight),
            borderRadius: AppSpacing.roundedMedium,
            border: Border.all(
              color: isSelected ? selectedAccent : borderColor,
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          tpl.name,
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        StatusBadge(
                          label: tpl.templateKind.label,
                          type: tpl.isPackage ? StatusBadgeType.warning : StatusBadgeType.info,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: isSelected ? selectedAccent : mutedText,
                    size: 22,
                  ),
                ],
              ),
              if (tpl.description != null && tpl.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  tpl.description!.trim(),
                  style: AppTypography.bodySmall(color: mutedText),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _MetaChip(
                    icon: Icons.schedule,
                    label: '${tpl.estimatedDurationMinutes} min',
                    textColor: mutedText,
                    borderColor: borderColor,
                  ),
                  _MetaChip(
                    icon: Icons.fact_check_outlined,
                    label: '${tpl.checkCount} ${tpl.checkCount == 1 ? "check" : "checks"}',
                    textColor: mutedText,
                    borderColor: borderColor,
                  ),
                  Text(
                    tpl.formattedBundleEstimate,
                    style: AppTypography.telemetryMedium(
                      color: selectedAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.textColor,
    required this.borderColor,
  });

  final IconData icon;
  final String label;
  final Color textColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTypography.telemetrySmall(color: textColor, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
