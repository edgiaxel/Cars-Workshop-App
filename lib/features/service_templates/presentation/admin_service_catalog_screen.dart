import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

enum _CatalogFilter {
  all,
  templates,
  packages,
  active,
}

/// Admin management screen for workshop service templates and bundled packages.
class AdminServiceCatalogScreen extends ConsumerStatefulWidget {
  const AdminServiceCatalogScreen({
    super.key,
    this.repositoryOverride,
  });

  final IServiceTemplateRepository? repositoryOverride;

  @override
  ConsumerState<AdminServiceCatalogScreen> createState() =>
      _AdminServiceCatalogScreenState();
}

class _AdminServiceCatalogScreenState
    extends ConsumerState<AdminServiceCatalogScreen> {
  static const Color _lightMutedText = Color(0xFF535961);
  static const Color _lightWarningText = Color(0xFF9A6210);

  late final IServiceTemplateRepository _repository;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  _CatalogFilter _filter = _CatalogFilter.all;
  List<ServiceTemplateModel> _templates = [];
  final Set<String> _togglingIds = {};

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repositoryOverride ?? ref.read(serviceTemplateRepositoryProvider);
    _loadTemplates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final result = await _repository.fetchTemplates(activeOnly: false);
    if (!mounted) return;

    result.when(
      success: (items) {
        setState(() {
          _templates = items;
          _isLoading = false;
          _errorMessage = null;
        });
      },
      failure: (err) {
        if (silent && _templates.isNotEmpty) return;
        setState(() {
          _errorMessage = err.message;
          _isLoading = false;
        });
      },
    );
  }

  Future<void> _toggleTemplateActive(
    ServiceTemplateModel template,
    bool nextValue,
  ) async {
    if (_togglingIds.contains(template.id)) return;
    setState(() => _togglingIds.add(template.id));

    final result = await _repository.toggleActive(
      templateId: template.id,
      isActive: nextValue,
    );
    if (!mounted) return;

    setState(() => _togglingIds.remove(template.id));

    result.when(
      success: (updated) {
        setState(() {
          final idx = _templates.indexWhere((t) => t.id == updated.id);
          if (idx >= 0) {
            _templates[idx] = updated;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${updated.name} ${updated.isActive ? 'activated' : 'deactivated'}.',
            ),
            backgroundColor:
                updated.isActive ? AppColors.success : _lightWarningText,
          ),
        );
      },
      failure: (err) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update status: ${err.message}'),
            backgroundColor: AppColors.danger,
          ),
        );
      },
    );
  }

  Future<void> _openEditorSheet({ServiceTemplateModel? existing}) async {
    final saved = await showModalBottomSheet<ServiceTemplateModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => _ServiceTemplateEditorSheet(
        repository: _repository,
        existing: existing,
      ),
    );

    if (saved != null && mounted) {
      setState(() {
        final idx = _templates.indexWhere((t) => t.id == saved.id);
        if (idx >= 0) {
          _templates[idx] = saved;
        } else {
          _templates.add(saved);
        }
        _templates.sort((a, b) {
          final orderCmp = a.sortOrder.compareTo(b.sortOrder);
          return orderCmp != 0 ? orderCmp : a.name.compareTo(b.name);
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'Created "${saved.name}" (${saved.code}).'
                : 'Updated "${saved.name}".',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  List<ServiceTemplateModel> get _filteredTemplates {
    final q = _searchQuery.trim().toLowerCase();
    return _templates.where((t) {
      switch (_filter) {
        case _CatalogFilter.all:
          break;
        case _CatalogFilter.templates:
          if (t.isPackage) return false;
        case _CatalogFilter.packages:
          if (!t.isPackage) return false;
        case _CatalogFilter.active:
          if (!t.isActive) return false;
      }

      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q) ||
          t.code.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          (t.description?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _loadTemplates(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : _lightMutedText;

    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final activeCount = _templates.where((t) => t.isActive).length;
    final templateCount = _templates.where((t) => !t.isPackage).length;
    final packageCount = _templates.where((t) => t.isPackage).length;
    final filtered = _filteredTemplates;

    return ResponsiveRoleScaffold(
      roleTitle: 'Service Catalog',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 13,
      navItems: RoleNavigation.adminNavItems,
      mobileNavItems: RoleNavigation.adminMobileNavItems,
      showBackButton: true,
      onBack: () {
        if (GoRouter.maybeOf(context) != null) {
          context.go(RoutePaths.admin);
        }
      },
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        index,
        currentIndex: 13,
      ),
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      telemetryNotice: '$activeCount ACTIVE CATALOG ITEMS',
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('catalog-refresh-btn'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Service Catalog',
          onPressed: () => _loadTemplates(),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: () => _loadTemplates(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderBanner(isDark, textColor, mutedColor),
                  const SizedBox(height: 16),
                  _buildKpiStrip(
                    isDark: isDark,
                    textColor: textColor,
                    mutedColor: mutedColor,
                    totalCount: _templates.length,
                    activeCount: activeCount,
                    templateCount: templateCount,
                    packageCount: packageCount,
                  ),
                  const SizedBox(height: 16),
                  _buildToolbar(isDark, mutedColor),
                  const SizedBox(height: 12),
                  _buildFilterChips(isDark, textColor),
                  const SizedBox(height: 16),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(
                          key: Key('service_catalog_loading'),
                          color: AppColors.racingRed,
                        ),
                      ),
                    )
                  else if (_errorMessage != null)
                    _buildErrorCard(isDark, textColor, mutedColor)
                  else if (filtered.isEmpty)
                    _buildEmptyCard(isDark, textColor, mutedColor)
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) => _buildCatalogCard(
                        filtered[index],
                        isDark,
                        textColor,
                        mutedColor,
                      ),
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBanner(
    bool isDark,
    Color textColor,
    Color mutedColor,
  ) {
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
            onPressed: () => _openEditorSheet(),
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

  Widget _buildKpiStrip({
    required bool isDark,
    required Color textColor,
    required Color mutedColor,
    required int totalCount,
    required int activeCount,
    required int templateCount,
    required int packageCount,
  }) {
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
          isDark ? AppColors.warningDark : _lightWarningText,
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

  Widget _buildToolbar(bool isDark, Color mutedColor) {
    return TextFormField(
      key: const Key('catalog-search-input'),
      controller: _searchController,
      onChanged: (val) => setState(() => _searchQuery = val),
      decoration: InputDecoration(
        hintText: 'Search by name, code, category, or scope...',
        hintStyle: AppTypography.bodySmall(color: mutedColor),
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear, size: 18),
                tooltip: 'Clear Search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
      ),
    );
  }

  Widget _buildFilterChips(bool isDark, Color textColor) {
    Widget chip({
      required Key key,
      required String label,
      required _CatalogFilter value,
    }) {
      return FilterChip(
        key: key,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        label: Text(label),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(
          key: const Key('catalog-filter-all'),
          label: 'All',
          value: _CatalogFilter.all,
        ),
        chip(
          key: const Key('catalog-filter-templates'),
          label: 'Templates',
          value: _CatalogFilter.templates,
        ),
        chip(
          key: const Key('catalog-filter-packages'),
          label: 'Packages',
          value: _CatalogFilter.packages,
        ),
        chip(
          key: const Key('catalog-filter-active'),
          label: 'Active',
          value: _CatalogFilter.active,
        ),
      ],
    );
  }

  Widget _buildErrorCard(bool isDark, Color textColor, Color mutedColor) {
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
            _errorMessage ?? 'Unable to connect to workshop catalog.',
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
            onPressed: () => _loadTemplates(),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('RETRY'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard(bool isDark, Color textColor, Color mutedColor) {
    final hasActiveFilters =
        _filter != _CatalogFilter.all || _searchQuery.trim().isNotEmpty;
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
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                      _filter = _CatalogFilter.all;
                    });
                  },
                  child: const Text('RESET FILTERS'),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.racingRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () => _openEditorSheet(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('CREATE TEMPLATE'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogCard(
    ServiceTemplateModel template,
    bool isDark,
    Color textColor,
    Color mutedColor,
  ) {
    final isToggling = _togglingIds.contains(template.id);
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
                        onChanged: isToggling
                            ? null
                            : (val) => _toggleTemplateActive(template, val),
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
              _buildMetricPill(
                icon: Icons.schedule,
                label: '${template.estimatedDurationMinutes} min',
                isDark: isDark,
                textColor: textColor,
              ),
              _buildMetricPill(
                icon: Icons.payments_outlined,
                label:
                    'Base ${CurrencyFormatter.formatIdr(template.baseLaborPriceCents)}',
                isDark: isDark,
                textColor: textColor,
              ),
              if (template.defaultEstimateItems.isNotEmpty)
                _buildMetricPill(
                  icon: Icons.receipt_long_outlined,
                  label:
                      'Est ${CurrencyFormatter.formatIdr(template.estimatedPackageTotalCents)} (${template.defaultEstimateItems.length} lines)',
                  isDark: isDark,
                  textColor: textColor,
                ),
              _buildMetricPill(
                icon: Icons.checklist_rtl,
                label: '${template.checkCount} inspection checks',
                isDark: isDark,
                textColor: textColor,
              ),
              _buildMetricPill(
                icon: Icons.build_circle_outlined,
                label: '${template.defaultOperations.length} ops',
                isDark: isDark,
                textColor: textColor,
              ),
              _buildMetricPill(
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
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
              ),
              onPressed: () => _openEditorSheet(existing: template),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('EDIT TEMPLATE'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricPill({
    required IconData icon,
    required String label,
    required bool isDark,
    required Color textColor,
  }) {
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

class _DraftInspectionCheckRow {
  _DraftInspectionCheckRow({
    required String category,
    required String itemName,
    this.required = true,
  })  : categoryController = TextEditingController(text: category),
        itemNameController = TextEditingController(text: itemName);

  final TextEditingController categoryController;
  final TextEditingController itemNameController;
  bool required;

  void dispose() {
    categoryController.dispose();
    itemNameController.dispose();
  }
}

class _DraftEstimateLineRow {
  _DraftEstimateLineRow({
    this.itemType = 'labor',
    required String description,
    int quantity = 1,
    int unitPriceIdr = 0,
  })  : descriptionController = TextEditingController(text: description),
        quantityController = TextEditingController(text: quantity.toString()),
        priceController = TextEditingController(text: unitPriceIdr.toString());

  String itemType;
  final TextEditingController descriptionController;
  final TextEditingController quantityController;
  final TextEditingController priceController;

  void dispose() {
    descriptionController.dispose();
    quantityController.dispose();
    priceController.dispose();
  }
}

class _DraftOperationRow {
  _DraftOperationRow({
    required String title,
    String description = '',
    int durationMinutes = 45,
    List<String> checklists = const [],
  })  : titleController = TextEditingController(text: title),
        descriptionController = TextEditingController(text: description),
        durationController =
            TextEditingController(text: durationMinutes.toString()),
        checklistsController =
            TextEditingController(text: checklists.join('\n'));

  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController durationController;
  final TextEditingController checklistsController;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    durationController.dispose();
    checklistsController.dispose();
  }
}

class _DraftQcItemRow {
  _DraftQcItemRow({
    required String category,
    required String itemName,
  })  : categoryController = TextEditingController(text: category),
        itemNameController = TextEditingController(text: itemName);

  final TextEditingController categoryController;
  final TextEditingController itemNameController;

  void dispose() {
    categoryController.dispose();
    itemNameController.dispose();
  }
}

class _ServiceTemplateEditorSheet extends StatefulWidget {
  const _ServiceTemplateEditorSheet({
    required this.repository,
    this.existing,
  });

  final IServiceTemplateRepository repository;
  final ServiceTemplateModel? existing;

  @override
  State<_ServiceTemplateEditorSheet> createState() =>
      _ServiceTemplateEditorSheetState();
}

class _ServiceTemplateEditorSheetState
    extends State<_ServiceTemplateEditorSheet> {
  static const List<String> _commonCategories = [
    'oil',
    'brakes',
    'tires',
    'maintenance',
    'component',
    'cleanup',
    'tune_up',
    'engine',
    'general',
  ];

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _categoryController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  late final TextEditingController _basePriceController;
  late final TextEditingController _sortOrderController;

  late TemplateKind _templateKind;
  late bool _isActive;

  final List<_DraftInspectionCheckRow> _inspectionRows = [];
  final List<_DraftEstimateLineRow> _estimateRows = [];
  final List<_DraftOperationRow> _operationRows = [];
  final List<_DraftQcItemRow> _qcRows = [];

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _codeController = TextEditingController(text: e?.code ?? '');
    _categoryController =
        TextEditingController(text: e?.category ?? 'general');
    _descriptionController =
        TextEditingController(text: e?.description ?? '');
    _durationController = TextEditingController(
      text: (e?.estimatedDurationMinutes ?? 45).toString(),
    );
    _basePriceController = TextEditingController(
      text: e != null
          ? CurrencyFormatter.centsToIdr(e.baseLaborPriceCents).toString()
          : '150000',
    );
    _sortOrderController = TextEditingController(
      text: (e?.sortOrder ?? 100).toString(),
    );
    _templateKind = e?.templateKind ?? TemplateKind.template;
    _isActive = e?.isActive ?? true;

    if (e != null && e.inspectionItems.isNotEmpty) {
      for (final item in e.inspectionItems) {
        _inspectionRows.add(
          _DraftInspectionCheckRow(
            category: item.category,
            itemName: item.itemName,
            required: item.required,
          ),
        );
      }
    } else {
      _inspectionRows.add(
        _DraftInspectionCheckRow(
          category: 'General',
          itemName: '',
          required: true,
        ),
      );
    }

    if (e != null) {
      for (final line in e.defaultEstimateItems) {
        _estimateRows.add(
          _DraftEstimateLineRow(
            itemType: line.itemType,
            description: line.description,
            quantity: line.quantity,
            unitPriceIdr: CurrencyFormatter.centsToIdr(line.unitPriceCents),
          ),
        );
      }
      for (final op in e.defaultOperations) {
        _operationRows.add(
          _DraftOperationRow(
            title: op.title,
            description: op.description,
            durationMinutes: op.estimatedDurationMinutes,
            checklists: op.checklists,
          ),
        );
      }
      for (final qc in e.defaultQcItems) {
        _qcRows.add(
          _DraftQcItemRow(
            category: qc.category,
            itemName: qc.itemName,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    _basePriceController.dispose();
    _sortOrderController.dispose();
    for (final row in _inspectionRows) {
      row.dispose();
    }
    for (final row in _estimateRows) {
      row.dispose();
    }
    for (final row in _operationRows) {
      row.dispose();
    }
    for (final row in _qcRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _isSaving) return;

    final inspectionItems = _inspectionRows
        .map(
          (r) => InspectionCheckItem(
            category: r.categoryController.text.trim().isEmpty
                ? 'General'
                : r.categoryController.text.trim(),
            itemName: r.itemNameController.text.trim(),
            required: r.required,
          ),
        )
        .where((item) => item.itemName.isNotEmpty)
        .toList();

    if (inspectionItems.isEmpty) {
      setState(() {
        _errorMessage =
            'Define at least one non-empty inspection check item.';
      });
      return;
    }

    final estimateLines = _estimateRows
        .where((r) => r.descriptionController.text.trim().isNotEmpty)
        .map((r) {
          final qty = int.tryParse(r.quantityController.text.trim()) ?? 1;
          final unitIdr = int.tryParse(r.priceController.text.trim()) ?? 0;
          return TemplateEstimateLine(
            itemType: r.itemType,
            description: r.descriptionController.text.trim(),
            quantity: qty > 0 ? qty : 1,
            unitPriceCents: CurrencyFormatter.idrToCents(unitIdr < 0 ? 0 : unitIdr),
          );
        })
        .toList();

    final operations = _operationRows
        .where((r) => r.titleController.text.trim().isNotEmpty)
        .map((r) {
          final mins = int.tryParse(r.durationController.text.trim()) ?? 45;
          final steps = r.checklistsController.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          return TemplateOperationBlueprint(
            title: r.titleController.text.trim(),
            description: r.descriptionController.text.trim(),
            estimatedDurationMinutes: mins > 0 ? mins : 45,
            checklists: steps,
          );
        })
        .toList();

    final qcItems = _qcRows
        .where((r) => r.itemNameController.text.trim().isNotEmpty)
        .map(
          (r) => TemplateQcItem(
            category: r.categoryController.text.trim().isEmpty
                ? 'Safety'
                : r.categoryController.text.trim(),
            itemName: r.itemNameController.text.trim(),
          ),
        )
        .toList();

    final durationMins =
        int.tryParse(_durationController.text.trim()) ?? 60;
    final baseIdr = int.tryParse(_basePriceController.text.trim()) ?? 0;
    final sortOrder = int.tryParse(_sortOrderController.text.trim()) ?? 100;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final result = await widget.repository.upsertTemplate(
      id: widget.existing?.id,
      code: _codeController.text.trim().isNotEmpty
          ? _codeController.text.trim()
          : null,
      name: _nameController.text.trim(),
      templateKind: _templateKind,
      category: _categoryController.text.trim().isEmpty
          ? 'general'
          : _categoryController.text.trim(),
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      estimatedDurationMinutes: durationMins > 0 ? durationMins : 60,
      baseLaborPriceCents:
          CurrencyFormatter.idrToCents(baseIdr < 0 ? 0 : baseIdr),
      inspectionItems: inspectionItems,
      defaultEstimateItems: estimateLines,
      defaultOperations: operations,
      defaultQcItems: qcItems,
      isActive: _isActive,
      sortOrder: sortOrder,
    );

    if (!mounted) return;

    result.when(
      success: (saved) {
        Navigator.of(context).pop(saved);
      },
      failure: (err) {
        setState(() {
          _errorMessage = err.message;
          _isSaving = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final isEdit = widget.existing != null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: borderColor),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Form(
          key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isEdit
                          ? 'EDIT SERVICE TEMPLATE'
                          : 'CREATE SERVICE TEMPLATE',
                      style: AppTypography.headlineSmall(color: textColor),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed:
                        _isSaving ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_errorMessage != null) ...[
                Container(
                  key: const Key('template-editor-error'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: TemplateKind.values.map((kind) {
                  return ChoiceChip(
                    key: Key('template-kind-${kind.name}'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(kind.label),
                    selected: _templateKind == kind,
                    onSelected: (selected) {
                      if (selected) setState(() => _templateKind = kind);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('template-name-input'),
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Template / Package Name *',
                  hintText: 'e.g. Oil Change Service',
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Name is required'
                    : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('template-code-input'),
                      controller: _codeController,
                      decoration: const InputDecoration(
                        labelText: 'Code (Optional)',
                        hintText: 'TPL-OIL',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      key: const Key('template-category-input'),
                      controller: _categoryController,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        hintText: 'oil, brakes, tires',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _commonCategories.map((cat) {
                  return ActionChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(cat),
                    onPressed: () {
                      setState(() => _categoryController.text = cat);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('template-description-input'),
                controller: _descriptionController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('template-duration-input'),
                      controller: _durationController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Duration (min) *',
                      ),
                      validator: (val) {
                        final mins = int.tryParse(val?.trim() ?? '');
                        if (mins == null || mins <= 0) {
                          return 'Enter > 0';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      key: const Key('template-price-input'),
                      controller: _basePriceController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Base Price (Rp)',
                        prefixText: 'Rp ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 82,
                    child: TextFormField(
                      key: const Key('template-sort-input'),
                      controller: _sortOrderController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Order',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active in Catalog & Customer Booking'),
                value: _isActive,
                onChanged: (val) => setState(() => _isActive = val),
              ),
              const Divider(height: 24),

              // 1. Dynamic Inspection Check Items
              _buildSectionHeader(
                title: 'INSPECTION CHECK ITEMS (${_inspectionRows.length})',
                addKey: const Key('btn-add-inspection-check'),
                addLabel: 'Add Check',
                onAdd: () {
                  setState(() {
                    _inspectionRows.add(
                      _DraftInspectionCheckRow(
                        category: _inspectionRows.isNotEmpty
                            ? _inspectionRows.last.categoryController.text
                            : 'General',
                        itemName: '',
                        required: true,
                      ),
                    );
                  });
                },
                textColor: textColor,
              ),
              const SizedBox(height: 8),
              ..._inspectionRows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                key: Key('tpl-check-category-$idx'),
                                controller: row.categoryController,
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 3,
                              child: TextField(
                                key: Key('tpl-check-name-$idx'),
                                controller: row.itemNameController,
                                decoration: const InputDecoration(
                                  labelText: 'Check Item Name *',
                                  isDense: true,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('tpl-check-remove-$idx'),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.danger,
                              ),
                              tooltip: 'Remove Check',
                              onPressed: _inspectionRows.length <= 1
                                  ? null
                                  : () {
                                      setState(() {
                                        final removed =
                                            _inspectionRows.removeAt(idx);
                                        removed.dispose();
                                      });
                                    },
                            ),
                          ],
                        ),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Required Check'),
                          value: row.required,
                          onChanged: (val) =>
                              setState(() => row.required = val ?? true),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 14),

              // 2. Default Estimate Lines
              _buildSectionHeader(
                title: 'DEFAULT ESTIMATE LINES (${_estimateRows.length})',
                addKey: const Key('btn-add-estimate-line'),
                addLabel: 'Add Line',
                onAdd: () {
                  setState(() {
                    _estimateRows.add(
                      _DraftEstimateLineRow(
                        itemType: 'labor',
                        description: '',
                        quantity: 1,
                        unitPriceIdr: 0,
                      ),
                    );
                  });
                },
                textColor: textColor,
              ),
              const SizedBox(height: 8),
              ..._estimateRows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            DropdownButton<String>(
                              key: Key('tpl-est-type-$idx'),
                              value: row.itemType,
                              items: const [
                                DropdownMenuItem(
                                  value: 'labor',
                                  child: Text('LABOR'),
                                ),
                                DropdownMenuItem(
                                  value: 'part',
                                  child: Text('PART'),
                                ),
                                DropdownMenuItem(
                                  value: 'package',
                                  child: Text('PACKAGE'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => row.itemType = val);
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                key: Key('tpl-est-desc-$idx'),
                                controller: row.descriptionController,
                                decoration: const InputDecoration(
                                  labelText: 'Line Description',
                                  isDense: true,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('tpl-est-remove-$idx'),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.danger,
                              ),
                              tooltip: 'Remove Line',
                              onPressed: () {
                                setState(() {
                                  final removed = _estimateRows.removeAt(idx);
                                  removed.dispose();
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 84,
                              child: TextField(
                                key: Key('tpl-est-qty-$idx'),
                                controller: row.quantityController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Qty',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                key: Key('tpl-est-price-$idx'),
                                controller: row.priceController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Unit Price (Rp)',
                                  prefixText: 'Rp ',
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 14),

              // 3. Default Operations
              _buildSectionHeader(
                title: 'DEFAULT OPERATIONS (${_operationRows.length})',
                addKey: const Key('btn-add-default-operation'),
                addLabel: 'Add Operation',
                onAdd: () {
                  setState(() {
                    _operationRows.add(_DraftOperationRow(title: ''));
                  });
                },
                textColor: textColor,
              ),
              const SizedBox(height: 8),
              ..._operationRows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                key: Key('tpl-op-title-$idx'),
                                controller: row.titleController,
                                decoration: const InputDecoration(
                                  labelText: 'Operation Title',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 84,
                              child: TextField(
                                key: Key('tpl-op-duration-$idx'),
                                controller: row.durationController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Min',
                                  isDense: true,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('tpl-op-remove-$idx'),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.danger,
                              ),
                              tooltip: 'Remove Operation',
                              onPressed: () {
                                setState(() {
                                  final removed =
                                      _operationRows.removeAt(idx);
                                  removed.dispose();
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: Key('tpl-op-desc-$idx'),
                          controller: row.descriptionController,
                          decoration: const InputDecoration(
                            labelText: 'Operation Instructions',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: Key('tpl-op-checklists-$idx'),
                          controller: row.checklistsController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Checklist Steps (one per line)',
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 14),

              // 4. Default QC Checks
              _buildSectionHeader(
                title: 'DEFAULT QC CHECKS (${_qcRows.length})',
                addKey: const Key('btn-add-default-qc'),
                addLabel: 'Add QC Check',
                onAdd: () {
                  setState(() {
                    _qcRows.add(
                      _DraftQcItemRow(category: 'Safety', itemName: ''),
                    );
                  });
                },
                textColor: textColor,
              ),
              const SizedBox(height: 8),
              ..._qcRows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('tpl-qc-category-$idx'),
                          controller: row.categoryController,
                          decoration: const InputDecoration(
                            labelText: 'QC Category',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: Key('tpl-qc-name-$idx'),
                          controller: row.itemNameController,
                          decoration: const InputDecoration(
                            labelText: 'QC Check Name',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('tpl-qc-remove-$idx'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove QC Check',
                        onPressed: () {
                          setState(() {
                            final removed = _qcRows.removeAt(idx);
                            removed.dispose();
                          });
                        },
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 20),

              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('btn-save-template'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.racingRed,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    _isSaving
                        ? 'SAVING TEMPLATE...'
                        : (isEdit ? 'SAVE CHANGES' : 'CREATE TEMPLATE'),
                    style: AppTypography.labelLarge(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required Key addKey,
    required String addLabel,
    required VoidCallback onAdd,
    required Color textColor,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Text(
          title,
          style: AppTypography.labelMedium(
            color: textColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        OutlinedButton.icon(
          key: addKey,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
          ),
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 16),
          label: Text(addLabel),
        ),
      ],
    );
  }
}
