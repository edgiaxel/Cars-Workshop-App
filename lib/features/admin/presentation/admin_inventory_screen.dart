import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_inventory_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_inventory_dialogs.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inventory/data/models/part_model.dart';
import 'package:pitmate/features/inventory/data/repositories/inventory_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Inventory & Stock Management Screen.
///
/// Data flow: `_loadParts` queries `InventoryRepository.fetchParts` with search
/// and category filters, displaying `AdminInventoryMetricsBar`, responsive
/// mobile/desktop part views from `admin_inventory_cards.dart`, and ledger
/// action dialogs from `admin_inventory_dialogs.dart`.
class AdminInventoryScreen extends ConsumerStatefulWidget {
  const AdminInventoryScreen({
    super.key,
    this.repository,
    this.initialParts,
  });

  final InventoryRepository? repository;
  final List<PartModel>? initialParts;

  @override
  ConsumerState<AdminInventoryScreen> createState() =>
      _AdminInventoryScreenState();
}

class _AdminInventoryScreenState extends ConsumerState<AdminInventoryScreen> {
  late final InventoryRepository _repo;
  bool _isLoading = true;
  String? _errorMessage;
  List<PartModel> _parts = [];
  String _selectedCategory = 'all';
  String _searchQuery = '';
  int _loadRequestSeq = 0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? InventoryRepository();
    if (widget.initialParts != null) {
      _parts = List.from(widget.initialParts!);
      _isLoading = false;
    } else {
      _loadParts();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasSupabase {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadParts() async {
    if (widget.repository == null && !_hasSupabase) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final reqId = ++_loadRequestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final parts = await _repo.fetchParts(
        categorySearch: _selectedCategory,
        query: _searchQuery,
      );
      if (mounted && reqId == _loadRequestSeq) {
        setState(() {
          _parts = parts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && reqId == _loadRequestSeq) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalParts = _parts.length;
    final lowStockCount = _parts.where((p) => p.isLowStock).length;
    final outOfStockCount = _parts.where((p) => p.isOutOfStock).length;
    final totalValuation = _parts.fold<int>(
      0,
      (sum, p) => sum + p.totalValuationCents,
    );
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Inventory & Stock Management',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 5,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice:
          'INVENTORY VALUATION: ${CurrencyFormatter.formatIdr(totalValuation)}',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh Inventory',
          onPressed: _loadParts,
        ),
      ],
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 720;

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 18.0,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      PitCard(
                        accentBorderLeft: AppColors.danger,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: AppColors.danger,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: AppTypography.bodySmall(
                                  color: AppColors.danger,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadParts,
                              child: const Text('RETRY'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    AdminInventoryMetricsBar(
                      totalParts: totalParts,
                      lowStockCount: lowStockCount,
                      outOfStockCount: outOfStockCount,
                      totalValuationCents: totalValuation,
                      isNarrow: isNarrow,
                    ),
                    const SizedBox(height: 18),
                    AdminInventoryFilterBar(
                      searchController: _searchController,
                      selectedCategory: _selectedCategory,
                      isNarrow: isNarrow,
                      onSearchChanged: (val) {
                        setState(() => _searchQuery = val);
                        _loadParts();
                      },
                      onCategoryChanged: (val) {
                        setState(() => _selectedCategory = val);
                        _loadParts();
                      },
                      onNewPart: () => showCreateOrEditPartDialog(
                        context: context,
                        repository: _repo,
                        onSaved: _loadParts,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40.0),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_parts.isEmpty)
                      PitCard(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36.0),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 48,
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No parts match the selected filter.',
                                  style: AppTypography.headlineSmall(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (isNarrow)
                      AdminInventoryMobileList(
                        parts: _parts,
                        onReceiveStock: (p) => showReceiveStockDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                          onReceived: _loadParts,
                        ),
                        onAdjustStock: (p) => showAdjustStockDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                          onAdjusted: _loadParts,
                        ),
                        onViewHistory: (p) => showPartHistoryDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                        ),
                        onEditPart: (p) => showCreateOrEditPartDialog(
                          context: context,
                          repository: _repo,
                          onSaved: _loadParts,
                          existing: p,
                        ),
                      )
                    else
                      AdminInventoryDesktopTable(
                        parts: _parts,
                        onReceiveStock: (p) => showReceiveStockDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                          onReceived: _loadParts,
                        ),
                        onAdjustStock: (p) => showAdjustStockDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                          onAdjusted: _loadParts,
                        ),
                        onViewHistory: (p) => showPartHistoryDialog(
                          context: context,
                          part: p,
                          repository: _repo,
                        ),
                        onEditPart: (p) => showCreateOrEditPartDialog(
                          context: context,
                          repository: _repo,
                          onSaved: _loadParts,
                          existing: p,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
