import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/features/service_templates/presentation/widgets/service_catalog_cards.dart';
import 'package:pitmate/features/service_templates/presentation/widgets/service_template_editor_sheet.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Admin management screen for workshop service templates and bundled packages.
///
/// Data flow: `_loadTemplates` fetches all templates via `IServiceTemplateRepository`,
/// filters locally by category chip and search query, and renders cards from
/// `service_catalog_cards.dart` plus the `ServiceTemplateEditorSheet` modal.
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
  ServiceCatalogFilter _filter = ServiceCatalogFilter.all;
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
          if (idx >= 0) _templates[idx] = updated;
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
      builder: (_) => ServiceTemplateEditorSheet(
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
        case ServiceCatalogFilter.all:
          break;
        case ServiceCatalogFilter.templates:
          if (t.isPackage) return false;
        case ServiceCatalogFilter.packages:
          if (!t.isPackage) return false;
        case ServiceCatalogFilter.active:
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
                  ServiceCatalogHeaderBanner(
                    onCreateTemplate: () => _openEditorSheet(),
                  ),
                  const SizedBox(height: 16),
                  ServiceCatalogKpiStrip(
                    totalCount: _templates.length,
                    activeCount: activeCount,
                    templateCount: templateCount,
                    packageCount: packageCount,
                  ),
                  const SizedBox(height: 16),
                  _buildSearchBar(mutedColor),
                  const SizedBox(height: 12),
                  _buildFilterChips(),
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
                    ServiceCatalogErrorCard(
                      errorMessage: _errorMessage,
                      onRetry: () => _loadTemplates(),
                    )
                  else if (filtered.isEmpty)
                    ServiceCatalogEmptyCard(
                      hasActiveFilters: _filter != ServiceCatalogFilter.all ||
                          _searchQuery.trim().isNotEmpty,
                      onResetFilters: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                          _filter = ServiceCatalogFilter.all;
                        });
                      },
                      onCreateTemplate: () => _openEditorSheet(),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final tpl = filtered[index];
                        return ServiceCatalogItemCard(
                          template: tpl,
                          isToggling: _togglingIds.contains(tpl.id),
                          onToggleActive: (val) =>
                              _toggleTemplateActive(tpl, val),
                          onEdit: () => _openEditorSheet(existing: tpl),
                        );
                      },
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

  Widget _buildSearchBar(Color mutedColor) {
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

  Widget _buildFilterChips() {
    Widget chip({
      required Key key,
      required String label,
      required ServiceCatalogFilter value,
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
          value: ServiceCatalogFilter.all,
        ),
        chip(
          key: const Key('catalog-filter-templates'),
          label: 'Templates',
          value: ServiceCatalogFilter.templates,
        ),
        chip(
          key: const Key('catalog-filter-packages'),
          label: 'Packages',
          value: ServiceCatalogFilter.packages,
        ),
        chip(
          key: const Key('catalog-filter-active'),
          label: 'Active',
          value: ServiceCatalogFilter.active,
        ),
      ],
    );
  }
}
