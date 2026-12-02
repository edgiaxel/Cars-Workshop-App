import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/features/admin/presentation/admin_customers_screen.dart';

void main() {
  const sampleCustomers = [
    AdminCustomerEntry(
      id: 'cust-reg-1',
      fullName: 'Axel Zeed',
      phoneNumber: '+62 812-0000-0001',
      email: 'lexazeed@gmail.com',
      customerType: CustomerType.registered,
      accountTier: 'individual',
      vehicles: ['B 2044 RFS'],
      totalVisits: 2,
      lastVisitDate: '2026-11-20',
    ),
    AdminCustomerEntry(
      id: 'cust-guest-1',
      fullName: 'Bambang Soediro (Walk-in)',
      phoneNumber: '+62 812-0000-0002',
      email: 'Walk-in Guest',
      customerType: CustomerType.guest,
      accountTier: 'guest',
      vehicles: ['B 9912 SPO'],
      totalVisits: 1,
      lastVisitDate: '2026-11-21',
    ),
  ];

  Widget buildAdminCustomersScreen() {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminCustomersScreen(
          initialCustomers: sampleCustomers,
          onAddCustomerOverride: (payload) async {
            final plate = (payload['license_plate'] as String? ?? '').trim();
            final isGuest = payload['customer_type'] == 'guest';
            return AdminCustomerEntry(
              id: 'cust-added-1',
              fullName: payload['full_name'] as String,
              phoneNumber: payload['phone_number'] as String,
              email: isGuest
                  ? 'Walk-in Guest'
                  : (payload['email'] as String? ?? '-'),
              customerType:
                  isGuest ? CustomerType.guest : CustomerType.registered,
              accountTier: payload['customer_type'] as String? ?? 'individual',
              vehicles: plate.isNotEmpty ? [plate] : const [],
              totalVisits: 0,
              lastVisitDate: 'No visits yet',
            );
          },
        ),
      ),
    );
  }

  group('AdminCustomersScreen', () {
    testWidgets('displays customer registry with registered and guest badges', (tester) async {
      await tester.pumpWidget(buildAdminCustomersScreen());
      await tester.pumpAndSettle();

      expect(find.text('TOTAL IN REGISTRY'), findsOneWidget);
      expect(find.text('REGISTERED CLIENTS'), findsOneWidget);
      expect(find.text('WALK-IN GUESTS'), findsOneWidget);

      expect(find.text('Axel Zeed'), findsOneWidget);
      expect(find.text('REGISTERED CUSTOMER'), findsWidgets);
      expect(find.text('Bambang Soediro (Walk-in)'), findsOneWidget);
      expect(find.text('GUEST CUSTOMER'), findsWidgets);
    });

    testWidgets('filters customers via search input', (tester) async {
      await tester.pumpWidget(buildAdminCustomersScreen());
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('admin-customer-search-input'));
      await tester.enterText(searchField, 'Bambang');
      await tester.pumpAndSettle();

      expect(find.text('Bambang Soediro (Walk-in)'), findsOneWidget);
      expect(find.text('Axel Zeed'), findsNothing);
    });

    testWidgets('registers walk-in guest via intake modal', (tester) async {
      await tester.pumpWidget(buildAdminCustomersScreen());
      await tester.pumpAndSettle();

      final newBtn = find.byKey(const Key('new-customer-button'));
      await tester.tap(newBtn);
      await tester.pumpAndSettle();

      expect(find.text('WALK-IN GUEST INTAKE'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('guest-name-input')), 'Dewi Lestari');
      await tester.enterText(find.byKey(const Key('guest-phone-input')), '+62 819-0011-2233');
      await tester.enterText(find.byKey(const Key('guest-plate-input')), 'b 4321 kls');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('submit-guest-intake-button')));
      await tester.pumpAndSettle();

      expect(find.text('Dewi Lestari'), findsOneWidget);
      expect(find.text('B 4321 KLS'), findsOneWidget);
      expect(find.text('+62 819-0011-2233'), findsOneWidget);
    });

    testWidgets('edits customer profile and adds normalized vehicle cleanly', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      Map<String, dynamic>? editedPayload;
      Map<String, dynamic>? addedVehiclePayload;
      final customers = <AdminCustomerEntry>[
        const AdminCustomerEntry(
          id: 'cust-edit-1',
          fullName: 'Budi Santoso',
          phoneNumber: '+62 812-0000-1111',
          email: 'budi@example.com',
          customerType: CustomerType.registered,
          accountTier: 'individual',
          vehicles: ['B 1111 AA • Honda Civic'],
          totalVisits: 2,
          lastVisitDate: '2026-12-01',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: AdminCustomersScreen(
              initialCustomers: customers,
              onEditCustomerOverride: (customerId, payload) async {
                editedPayload = payload;
                final updated = AdminCustomerEntry(
                  id: customerId,
                  fullName: payload['full_name'] as String,
                  phoneNumber: payload['phone_number'] as String? ?? '',
                  email: payload['email'] as String? ?? '',
                  customerType: CustomerType.registered,
                  accountTier: payload['customer_type'] as String? ?? 'individual',
                  companyName: payload['company_name'] as String?,
                  vehicles: customers[0].vehicles,
                  totalVisits: customers[0].totalVisits,
                  lastVisitDate: customers[0].lastVisitDate,
                );
                customers[0] = updated;
                return updated;
              },
              onAddVehicleOverride: (customerId, payload) async {
                addedVehiclePayload = payload;
                customers[0] = AdminCustomerEntry(
                  id: customers[0].id,
                  fullName: customers[0].fullName,
                  phoneNumber: customers[0].phoneNumber,
                  email: customers[0].email,
                  customerType: customers[0].customerType,
                  accountTier: customers[0].accountTier,
                  companyName: customers[0].companyName,
                  vehicles: [
                    ...customers[0].vehicles,
                    '${payload['license_plate']} • ${payload['make']} ${payload['model']}',
                  ],
                  totalVisits: customers[0].totalVisits,
                  lastVisitDate: customers[0].lastVisitDate,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_edit_customer_cust-edit-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit-customer-type-company')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit-customer-company-input')),
        'PT PitMate Jaya',
      );
      await tester.enterText(
        find.byKey(const Key('edit-customer-name-input')),
        'Budi Fleet Lead',
      );
      await tester.tap(find.byKey(const Key('submit-edit-customer-button')));
      await tester.pumpAndSettle();

      expect(editedPayload?['customer_type'], 'company');
      expect(editedPayload?['company_name'], 'PT PitMate Jaya');
      expect(find.text('Budi Fleet Lead'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_add_vehicle_cust-edit-1')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('add-vehicle-plate-input')),
        ' b 7788 rtx ',
      );
      await tester.enterText(
        find.byKey(const Key('add-vehicle-make-input')),
        'Toyota',
      );
      await tester.enterText(
        find.byKey(const Key('add-vehicle-model-input')),
        'GR86',
      );
      await tester.enterText(
        find.byKey(const Key('add-vehicle-year-input')),
        '2024',
      );
      await tester.tap(find.byKey(const Key('submit-add-vehicle-button')));
      await tester.pumpAndSettle();

      expect(addedVehiclePayload?['license_plate'], 'B 7788 RTX');
      expect(addedVehiclePayload?['year'], 2024);
    });

    testWidgets('renders customer cards cleanly without overflow on 375px mobile', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(375, 812);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: AdminCustomersScreen(
              initialCustomers: [
                AdminCustomerEntry(
                  id: 'cust-mob-1',
                  fullName: 'Very Long Fleet Coordinator Name Test',
                  phoneNumber: '+62 812-3456-7890',
                  email: 'fleet@workshop.local',
                  customerType: CustomerType.registered,
                  accountTier: 'company',
                  companyName: 'PT Motorsport Indonesia',
                  vehicles: ['B 9999 EVO • Mitsubishi Lancer Evolution IX'],
                  totalVisits: 5,
                  lastVisitDate: '2026-12-01',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('btn_edit_customer_cust-mob-1')), findsOneWidget);
      expect(find.byKey(const Key('btn_add_vehicle_cust-mob-1')), findsOneWidget);
    });
  });
}
