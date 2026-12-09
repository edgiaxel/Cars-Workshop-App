import 'package:flutter/material.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Admin management screen for workshop service templates and bundled packages.
///
/// Full implementation lives in WT-2 (`feature/m10-admin-templates-workflow`).
class AdminServiceCatalogScreen extends StatelessWidget {
  const AdminServiceCatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveRoleScaffold(
      roleTitle: 'Service Catalog',
      currentIndex: 13,
      navItems: RoleNavigation.adminNavItems,
      mobileNavItems: RoleNavigation.adminMobileNavItems,
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Loading service catalog...'),
        ),
      ),
    );
  }
}
