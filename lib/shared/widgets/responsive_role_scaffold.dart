import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'pitmate_logo.dart';

/// Represents one navigation entry in the sidebar, mobile drawer, or bottom bar.
class RoleNavItem {
  const RoleNavItem({
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.path,
    this.badge,
    this.section,
  });

  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final String? path;
  final String? badge;
  final String? section;
}

/// Shared outer shell for all role screens (Admin, Mechanic, Customer).
///
/// Automatically switches layout based on screen width ([AppSpacing.mobileBreakpoint] = 900px):
/// - Desktop/Tablet (>= 900px): Left sidebar + top status bar + main [body].
/// - Mobile (< 900px): Top bar + slide-out drawer (all [navItems]) + bottom bar (max 4 items).
class ResponsiveRoleScaffold extends StatelessWidget {
  const ResponsiveRoleScaffold({
    super.key,
    required this.roleTitle,
    required this.body,
    required this.navItems,
    this.mobileNavItems,
    this.currentIndex = 0,
    this.onNavIndexChanged,
    this.userName = 'User',
    this.userSubtitle = 'Workshop Admin',
    this.actions,
    this.floatingActionButton,
    this.telemetryNotice,
    this.onBack,
    this.showBackButton,
    this.onLogout,
  });

  final String roleTitle;
  final Widget body;
  final List<RoleNavItem> navItems;
  final List<RoleNavItem>? mobileNavItems;
  final int currentIndex;
  final ValueChanged<int>? onNavIndexChanged;
  final String userName;
  final String userSubtitle;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final String? telemetryNotice;
  final VoidCallback? onBack;
  final bool? showBackButton;
  final VoidCallback? onLogout;

  bool get _shouldShowBack =>
      showBackButton == true || (showBackButton == null && onBack != null);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= AppSpacing.mobileBreakpoint;
        return isDesktop ? _buildDesktopLayout(context) : _buildMobileLayout(context);
      },
    );
  }

  /// Desktop/tablet layout: 250px persistent sidebar on the left, top bar + body on the right.
  Widget _buildDesktopLayout(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return Scaffold(
      floatingActionButton: floatingActionButton,
      body: Row(
        children: [
          // Persistent Left Sidebar
          Container(
            width: 250,
            decoration: BoxDecoration(
              color: surfaceColor,
              border: Border(right: BorderSide(color: borderColor, width: 1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RoleBrandHeader(roleTitle: roleTitle),
                const Divider(height: 1, thickness: 1),
                const SizedBox(height: 12),
                Expanded(
                  child: _RoleNavList(
                    navItems: navItems,
                    currentIndex: currentIndex,
                    onNavIndexChanged: onNavIndexChanged,
                    isDark: isDark,
                    textColor: textColor,
                    tileVerticalPadding: 11,
                    listPadding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
                const Divider(height: 1, thickness: 1),
                _RoleUserFooter(
                  userName: userName,
                  userSubtitle: userSubtitle,
                  isDark: isDark,
                  textColor: textColor,
                  onLogout: onLogout,
                  interactiveProfile: true,
                ),
              ],
            ),
          ),

          // Right Side: Top Telemetry Bar + Active Screen Body
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    border: Border(bottom: BorderSide(color: borderColor, width: 1)),
                  ),
                  child: Row(
                    children: [
                      if (_shouldShowBack) ...[
                        IconButton(
                          key: const Key('scaffold_back_button'),
                          icon: const Icon(Icons.arrow_back, size: 20),
                          tooltip: 'Back',
                          onPressed: onBack,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          roleTitle,
                          style: AppTypography.headlineMedium(color: textColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (telemetryNotice != null) ...[
                        const SizedBox(width: 16),
                        _TelemetryPill(
                          notice: telemetryNotice!,
                          isDark: isDark,
                          borderColor: borderColor,
                        ),
                      ],
                      const Spacer(),
                      ...?actions,
                    ],
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Picks at most 4 items for the mobile bottom navigation bar.
  /// Full navigation remains accessible inside the slide-out drawer.
  List<RoleNavItem> _getEffectiveMobileNavItems() {
    if (mobileNavItems != null && mobileNavItems!.isNotEmpty) {
      return mobileNavItems!;
    }
    if (navItems.length <= 4) return navItems;

    // Pick key items for Admin (when full 14-item list is passed without mobileNavItems).
    final floorItem = navItems.where((it) => it.path == RoutePaths.adminWorkshopFloor).firstOrNull;
    if (floorItem != null) {
      final overview = navItems.where((it) => it.path == RoutePaths.admin).firstOrNull;
      final bookings = navItems.where((it) => it.path == RoutePaths.adminBookings).firstOrNull;
      final invoices = navItems.where((it) => it.path == RoutePaths.adminInvoices).firstOrNull;
      final candidates = [overview, floorItem, bookings, invoices].whereType<RoleNavItem>().toList();
      if (candidates.length == 4) return candidates;
    }

    // Pick key items for Customer.
    final garageItem = navItems.where((it) => it.path == RoutePaths.customerGarage).firstOrNull;
    if (garageItem != null) {
      final book = navItems.where((it) => it.path == RoutePaths.bookService).firstOrNull;
      final tracking = navItems.where((it) => it.path == RoutePaths.customerTracking).firstOrNull;
      final invoices = navItems.where((it) => it.path == RoutePaths.customerInvoices).firstOrNull;
      final candidates = [garageItem, book, tracking, invoices].whereType<RoleNavItem>().toList();
      if (candidates.length == 4) return candidates;
    }

    return navItems.take(4).toList();
  }

  /// Mobile layout: compact top app bar, drawer with all items, and <= 4 bottom tabs.
  Widget _buildMobileLayout(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final effectiveItems = _getEffectiveMobileNavItems();
    final currentItem =
        (currentIndex >= 0 && currentIndex < navItems.length) ? navItems[currentIndex] : null;
    final activeMobileIndex =
        currentItem != null ? effectiveItems.indexWhere((it) => it.path == currentItem.path) : -1;

    return Scaffold(
      floatingActionButton: floatingActionButton,
      drawer: navItems.isEmpty
          ? null
          : Drawer(
              backgroundColor: surfaceColor,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RoleBrandHeader(roleTitle: roleTitle),
                    const Divider(height: 1, thickness: 1),
                    Expanded(
                      child: _RoleNavList(
                        navItems: navItems,
                        currentIndex: currentIndex,
                        onNavIndexChanged: onNavIndexChanged,
                        isDark: isDark,
                        textColor: textColor,
                        tileVerticalPadding: 12,
                        listPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        closeDrawerOnTap: true,
                      ),
                    ),
                    const Divider(height: 1, thickness: 1),
                    _RoleUserFooter(
                      userName: userName,
                      userSubtitle: userSubtitle,
                      isDark: isDark,
                      textColor: textColor,
                      onLogout: onLogout,
                      interactiveProfile: false,
                    ),
                  ],
                ),
              ),
            ),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56.0),
        child: Container(
          decoration: BoxDecoration(
            color: surfaceColor,
            border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                children: [
                  if (_shouldShowBack) ...[
                    IconButton(
                      key: const Key('mobile_scaffold_back_button'),
                      icon: const Icon(Icons.arrow_back, size: 20),
                      tooltip: 'Back',
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 4),
                  ] else ...[
                    if (navItems.isNotEmpty) ...[
                      Builder(
                        builder: (bContext) => IconButton(
                          key: const Key('mobile_scaffold_menu_button'),
                          icon: const Icon(Icons.menu, size: 20),
                          tooltip: 'Navigation Menu',
                          onPressed: () => Scaffold.of(bContext).openDrawer(),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    const PitMateLogo(compact: true),
                    const SizedBox(width: 10),
                    Container(height: 16, width: 1, color: borderColor),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      roleTitle.toUpperCase(),
                      style: AppTypography.headlineSmall(color: textColor).copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...?actions,
                  if (onLogout != null)
                    IconButton(
                      key: const Key('mobile_scaffold_logout_button'),
                      icon: const Icon(Icons.logout, size: 20),
                      tooltip: 'Sign Out',
                      onPressed: onLogout,
                    ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'View Profile',
                    child: InkWell(
                      key: const Key('mobile_scaffold_avatar_button'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => context.go(RoutePaths.profile),
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.racingRed,
                        child: Text(
                          userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: body,
      bottomNavigationBar: effectiveItems.isEmpty
          ? null
          : Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
              ),
              child: BottomNavigationBar(
                currentIndex: activeMobileIndex >= 0 ? activeMobileIndex : 0,
                onTap: (index) {
                  if (index >= 0 && index < effectiveItems.length) {
                    final item = effectiveItems[index];
                    if (onNavIndexChanged != null) {
                      final originalIndex = navItems.indexOf(item);
                      onNavIndexChanged!(originalIndex >= 0 ? originalIndex : index);
                    } else if (item.path != null) {
                      context.go(item.path!);
                    }
                  }
                },
                type: BottomNavigationBarType.fixed,
                backgroundColor: surfaceColor,
                selectedItemColor: activeMobileIndex >= 0
                    ? AppColors.racingRed
                    : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                unselectedItemColor:
                    isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 10.5),
                elevation: 8,
                items: effectiveItems.map((item) {
                  return BottomNavigationBarItem(
                    icon: item.badge != null
                        ? Badge(
                            label: Text(item.badge!),
                            backgroundColor: AppColors.accentRed,
                            child: Icon(item.icon),
                          )
                        : Icon(item.icon),
                    activeIcon: Icon(item.selectedIcon ?? item.icon),
                    label: item.label,
                  );
                }).toList(),
              ),
            ),
    );
  }
}

/// Top brand header shared by the desktop sidebar and mobile slide-out drawer.
class _RoleBrandHeader extends StatelessWidget {
  const _RoleBrandHeader({required this.roleTitle});

  final String roleTitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PitMateLogo(),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.accentRed.withValues(alpha: 0.12),
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: AppColors.accentRed.withValues(alpha: 0.3)),
            ),
            child: Text(
              roleTitle.toUpperCase(),
              style: AppTypography.telemetrySmall(
                color: AppColors.accentRed,
                fontWeight: FontWeight.w700,
              ).copyWith(fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scrollable navigation list shared by the desktop sidebar and mobile drawer.
class _RoleNavList extends StatelessWidget {
  const _RoleNavList({
    required this.navItems,
    required this.currentIndex,
    required this.onNavIndexChanged,
    required this.isDark,
    required this.textColor,
    required this.tileVerticalPadding,
    required this.listPadding,
    this.closeDrawerOnTap = false,
  });

  final List<RoleNavItem> navItems;
  final int currentIndex;
  final ValueChanged<int>? onNavIndexChanged;
  final bool isDark;
  final Color textColor;
  final double tileVerticalPadding;
  final EdgeInsetsGeometry listPadding;
  final bool closeDrawerOnTap;

  @override
  Widget build(BuildContext context) {
    final secondaryText = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ListView.builder(
      itemCount: navItems.length,
      padding: listPadding,
      itemBuilder: (context, index) {
        final item = navItems[index];
        final isSelected = index == currentIndex;
        final showSection =
            item.section != null && (index == 0 || navItems[index - 1].section != item.section);

        final navTile = Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: isSelected
                ? (isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight)
                : Colors.transparent,
            borderRadius: AppSpacing.roundedMedium,
            child: InkWell(
              borderRadius: AppSpacing.roundedMedium,
              onTap: () {
                if (closeDrawerOnTap) {
                  Navigator.of(context).pop();
                }
                if (onNavIndexChanged != null) {
                  onNavIndexChanged!(index);
                } else if (item.path != null && index != currentIndex) {
                  context.go(item.path!);
                }
              },
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: tileVerticalPadding),
                decoration: BoxDecoration(
                  borderRadius: AppSpacing.roundedMedium,
                  border: isSelected
                      ? const Border(
                          left: BorderSide(color: AppColors.accentRed, width: 3),
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected ? (item.selectedIcon ?? item.icon) : item.icon,
                      size: 20,
                      color: isSelected ? AppColors.accentRed : secondaryText,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.label,
                        style: AppTypography.labelLarge(
                          color: isSelected ? textColor : secondaryText,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (item.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: const BoxDecoration(
                          color: AppColors.accentRed,
                          borderRadius: AppSpacing.roundedFull,
                        ),
                        child: Text(
                          item.badge!,
                          style: AppTypography.telemetrySmall(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ).copyWith(fontSize: 10),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        if (!showSection) return navTile;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(12, index == 0 ? 4 : 14, 12, 6),
              child: Text(
                item.section!,
                style: AppTypography.telemetrySmall(
                  color: isDark ? const Color(0xFF9AA2AC) : const Color(0xFF535961),
                  fontWeight: FontWeight.w700,
                ).copyWith(fontSize: 10, letterSpacing: 1.0),
              ),
            ),
            navTile,
          ],
        );
      },
    );
  }
}

/// Bottom user identity & sign-out footer shared by the desktop sidebar and mobile drawer.
class _RoleUserFooter extends StatelessWidget {
  const _RoleUserFooter({
    required this.userName,
    required this.userSubtitle,
    required this.isDark,
    required this.textColor,
    required this.onLogout,
    required this.interactiveProfile,
  });

  final String userName;
  final String userSubtitle;
  final bool isDark;
  final Color textColor;
  final VoidCallback? onLogout;
  final bool interactiveProfile;

  @override
  Widget build(BuildContext context) {
    final userIdentity = Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.accentRed,
          child: Text(
            userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                userName,
                style: AppTypography.labelLarge(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                userSubtitle,
                style: AppTypography.bodySmall(
                  color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: interactiveProfile
                ? Tooltip(
                    message: 'View Profile',
                    child: InkWell(
                      key: const Key('desktop_scaffold_avatar_button'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => context.go(RoutePaths.profile),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: userIdentity,
                      ),
                    ),
                  )
                : userIdentity,
          ),
          if (onLogout != null)
            IconButton(
              key: interactiveProfile ? const Key('scaffold_logout_button') : null,
              icon: const Icon(Icons.logout, size: 18),
              tooltip: 'Sign Out',
              onPressed: onLogout,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
        ],
      ),
    );
  }
}

/// Live status indicator pill shown in the desktop top bar when [telemetryNotice] is set.
class _TelemetryPill extends StatelessWidget {
  const _TelemetryPill({
    required this.notice,
    required this.isDark,
    required this.borderColor,
  });

  final String notice;
  final bool isDark;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            notice,
            style: AppTypography.telemetrySmall(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}
