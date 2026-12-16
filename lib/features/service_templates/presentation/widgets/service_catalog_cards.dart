import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Filter modes for the Admin Service Catalog list.
enum ServiceCatalogFilter {
  all,
  templates,
  packages,
  active,
}

const Color _catalogLightMutedText = Color(0xFF535961);
const Color _catalogLightWarningText = Color(0xFF9A6210);

/// Header banner describing the service catalog with a "New Template" action button.
class ServiceCatalogHeaderBanner extends StatelessWidget {
  const ServiceCatalogHeaderBanner({super.key, required this.onCreateTemplate});

  final VoidCallback onCreateTemplate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : _catalogLightMutedText;

    return PitCard(
      accentBorderLeft: AppColors.racingRed,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final titleBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DYNAMIC SERVICE TEMPLATES & PACKAGES',
                style: AppTypography.headlineSmall(color: textColor),
              ),
              const SizedBox(height: 4),
              Text(
                'Configure diagnostic checklists, estimate seed lines, operation blueprints, and QC checks.',
                style: AppTypography.bodySmall(color: mutedColor),
              ),
            ],
          );

          final createBtn = ElevatedButton.icon(
            key: const Key('create-template-btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.racingRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onPressed: onCreateTemplate,
            icon: const Icon(Icons.add, size: 18),
            label: Text(
              'NEW TEMPLATE / PACKAGE',
              style: AppTypography.labelMedium(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                titleBlock,
                const SizedBox(height: 12),
                createBtn,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: titleBlock),
              const SizedBox(width: 16),
              createBtn,
            ],
          );
        },
      ),
    );
  }
}

/// Four-metric KPI strip summarizing catalog totals, active items, templates, and packages.
class ServiceCatalogKpiStrip extends StatelessWidget {
  const ServiceCatalogKpiStrip({
    super.key,
    required this.totalCount,
    required this.activeCount,
    required this.templateCount,
    required this.packageCount,
  });

  final int totalCount;
  final int activeCount;
  final int templateCount;
  final int packageCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : _catalogLightMutedText;

    Widget card(String label, int value, Color valueColor, Color accent) {
      return PitCard(
        padding: const EdgeInsets.all(12),
        accentBorderLeft: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.labelSmall(
                color: mutedColor,
                fontWeight: FontWeight.w700,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              '$value',
              style: AppTypography.headlineLarge(color: valueColor),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final totalCard = card(
          'TOTAL CATALOG',
          totalCount,
          textColor,
          AppColors.graphitePrimary,
        );
        final activeCard = card(
          'ACTIVE',
          activeCount,
          AppColors.success,
          AppColors.success,
        );
        final tplCard = card(
          'TEMPLATES',
          templateCount,
          AppColors.info,
          AppColors.info,
        );
        final pkgCard = card(
          'PACKAGES',
          packageCount,
          isDark ? AppColors.warningDark : _catalogLightWarningText,
          AppColors.warning,
        );

        if (isNarrow) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: totalCard),
                  const SizedBox(width: 10),
                  Expanded(child: activeCard),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: tplCard),
                  const SizedBox(width: 10),
                  Expanded(child: pkgCard),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: totalCard),
            const SizedBox(width: 12),
            Expanded(child: activeCard),
            const SizedBox(width: 12),
            Expanded(child: tplCard),
            const SizedBox(width: 12),
            Expanded(child: pkgCard),
          ],
        );
      },
    );
  }
}

/// Error card shown when loading the service catalog fails.
class ServiceCatalogErrorCard extends StatelessWidget {
  const ServiceCatalogErrorCard({
    super.key,
    required this.errorMessage,
    required this.onRetry,
  });

  final String? errorMessage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : _catalogLightMutedText;

    return PitCard(
      key: const Key('service_catalog_error_card'),
      accentBorderLeft: AppColors.danger,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Failed to load service catalog',
                  style: AppTypography.headlineSmall(color: textColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            errorMessage ?? 'Unable to connect to workshop catalog.',
            style: AppTypography.bodySmall(color: mutedColor),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            key: const Key('catalog-retry-btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.racingRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 44),
            ),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('RETRY'),
          ),
        ],
      ),
    );
  }
}

/// Empty-state card prompting filter reset or new template creation.
class ServiceCatalogEmptyCard extends StatelessWidget {
  const ServiceCatalogEmptyCard({
    super.key,
    required this.hasActiveFilters,
    required this.onResetFilters,
    required this.onCreateTemplate,
  });

  final bool hasActiveFilters;
  final VoidCallback onResetFilters;
  final VoidCallback onCreateTemplate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : _catalogLightMutedText;

    return PitCard(
      key: const Key('service_catalog_empty_card'),
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_outlined, size: 42, color: mutedColor),
          const SizedBox(height: 12),
          Text(
            hasActiveFilters
                ? 'No service templates match the current filter.'
                : 'No service templates or packages configured yet.',
            style: AppTypography.bodyMedium(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (hasActiveFilters)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: onResetFilters,
                  child: const Text('RESET FILTERS'),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.racingRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: onCreateTemplate,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('CREATE TEMPLATE'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Card representing a single service template or package with live active toggle.
class ServiceCatalogItemCard extends StatelessWidget {
  const ServiceCatalogItemCard({
    super.key,
    required this.template,
    required this.isToggling,
    required this.onToggleActive,
    required this.onEdit,
  });

  final ServiceTemplateModel template;
  final bool isToggling;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : _catalogLightMutedText;

    final accentColor = !template.isActive
        ? mutedColor
        : (template.isPackage ? AppColors.warning : AppColors.info);

    return PitCard(
      key: Key('catalog-card-${template.id}'),
      accentBorderLeft: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceElevatedDark
                          : AppColors.surfaceElevatedLight,
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color:
                            isDark ? AppColors.borderDark : AppColors.borderLight,
                      ),
                    ),
                    child: Text(
                      template.code,
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  StatusBadge(
                    label: template.templateKind.label.toUpperCase(),
                    type: template.isPackage
                        ? StatusBadgeType.warning
                        : StatusBadgeType.info,
                  ),
                  StatusBadge(
                    label: template.isActive ? 'ACTIVE' : 'INACTIVE',
                    type: template.isActive
                        ? StatusBadgeType.success
                        : StatusBadgeType.neutral,
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    template.isActive ? 'Active' : 'Disabled',
                    style: AppTypography.labelSmall(color: mutedColor),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    height: 44,
                    child: Center(
                      child: Switch(
                        key: Key('toggle-template-active-${template.id}'),
                        value: template.isActive,
                        onChanged: isToggling ? null : onToggleActive,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            template.name,
            style: AppTypography.headlineSmall(color: textColor),
          ),
          const SizedBox(height: 4),
          Text(
            'Category: ${template.category.toUpperCase()}',
            style: AppTypography.telemetrySmall(color: mutedColor),
          ),
          if (template.description != null &&
              template.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              template.description!,
              style: AppTypography.bodySmall(color: mutedColor),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CatalogMetricPill(
                icon: Icons.schedule,
                label: '${template.estimatedDurationMinutes} min',
                isDark: isDark,
                textColor: textColor,
              ),
              _CatalogMetricPill(
                icon: Icons.payments_outlined,
                label:
                    'Base ${CurrencyFormatter.formatIdr(template.baseLaborPriceCents)}',
                isDark: isDark,
                textColor: textColor,
              ),
              if (template.defaultEstimateItems.isNotEmpty)
                _CatalogMetricPill(
                  icon: Icons.receipt_long_outlined,
                  label:
                      'Est ${CurrencyFormatter.formatIdr(template.estimatedPackageTotalCents)} (${template.defaultEstimateItems.length} lines)',
                  isDark: isDark,
                  textColor: textColor,
                ),
              _CatalogMetricPill(
                icon: Icons.checklist_rtl,
                label: '${template.checkCount} inspection checks',
                isDark: isDark,
                textColor: textColor,
              ),
              _CatalogMetricPill(
                icon: Icons.build_circle_outlined,
                label: '${template.defaultOperations.length} ops',
                isDark: isDark,
                textColor: textColor,
              ),
              _CatalogMetricPill(
                icon: Icons.fact_check_outlined,
                label: '${template.qcCount} QC checks',
                isDark: isDark,
                textColor: textColor,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: Key('edit-template-btn-${template.id}'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('EDIT TEMPLATE'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogMetricPill extends StatelessWidget {
  const _CatalogMetricPill({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.textColor,
  });

  final IconData icon;
  final String label;
  final bool isDark;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surfaceElevatedDark
            : AppColors.surfaceElevatedLight,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.info),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.telemetrySmall(
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
