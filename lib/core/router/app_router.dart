import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/features/auth/data/auth_repository.dart';
import 'package:property_manager/features/auth/presentation/login_screen.dart';
import 'package:property_manager/features/auth/presentation/signup_screen.dart';
import 'package:property_manager/features/home/presentation/home_shell.dart';
import 'package:property_manager/features/inspections/presentation/move_out_inspection_screen.dart';
import 'package:property_manager/features/maintenance/presentation/create_ticket_screen.dart';
import 'package:property_manager/features/maintenance/presentation/maintenance_board_screen.dart';
import 'package:property_manager/features/maintenance/presentation/ticket_detail_screen.dart';
import 'package:property_manager/features/notifications/presentation/notifications_screen.dart';
import 'package:property_manager/features/properties/presentation/add_property_wizard.dart';
import 'package:property_manager/features/properties/presentation/property_hub_screen.dart';
import 'package:property_manager/features/rent/presentation/rent_screen.dart';
import 'package:property_manager/features/rent/presentation/reminder_composer_screen.dart';
import 'package:property_manager/features/settings/presentation/property_settings_screen.dart';
import 'package:property_manager/features/tenant_portal/presentation/tenant_portal_screen.dart';
import 'package:property_manager/features/tenant_portal/presentation/tenant_raise_ticket_screen.dart';
import 'package:property_manager/features/tenants/presentation/register_tenant_screen.dart';
import 'package:property_manager/features/tenants/presentation/tenant_detail_screen.dart';
import 'package:property_manager/features/tenants/presentation/tenant_registry_screen.dart';
import 'package:property_manager/features/units/presentation/add_unit_screen.dart';
import 'package:property_manager/features/units/presentation/unit_detail_screen.dart';
import 'package:property_manager/features/units/presentation/units_screen.dart';
import 'package:property_manager/shared/models/enums.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) {
    authRefresh.value++;
  });
  // Profile often settles after the first auth event; bump refresh so redirect
  // re-runs and Sign-in navigates on the first tap (not the second).
  ref.listen(profileProvider, (_, _) {
    authRefresh.value++;
  });
  ref.onDispose(authRefresh.dispose);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final session = ref.read(supabaseClientProvider).auth.currentSession;
      final loggingIn = state.matchedLocation == '/login' ||
          state.matchedLocation == '/signup';
      final loc = state.matchedLocation;

      if (session == null && !loggingIn) return '/login';
      if (session == null) return null;

      final profileAsync = ref.read(profileProvider);
      if (profileAsync.isLoading) return null;
      final profile = profileAsync.asData?.value;
      final isTenant = profile?.role == AppRole.tenant;

      if (loggingIn) {
        return isTenant ? '/tenant-portal' : '/';
      }
      if (isTenant && !loc.startsWith('/tenant-portal')) {
        return '/tenant-portal';
      }
      if (!isTenant && loc.startsWith('/tenant-portal')) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeShell(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/tenant-portal',
        builder: (context, state) => const TenantPortalScreen(),
      ),
      GoRoute(
        path: '/tenant-portal/new-ticket',
        builder: (context, state) => const TenantRaiseTicketScreen(),
      ),
      GoRoute(
        path: '/properties/new',
        builder: (context, state) => const AddPropertyWizard(),
      ),
      GoRoute(
        path: '/properties/:propertyId',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return PropertyHubScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/units',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final type = state.uri.queryParameters['type'];
          return UnitsScreen(propertyId: id, typeName: type);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/units/new',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return AddUnitScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/units/:unitId/detail',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final unitId = state.pathParameters['unitId']!;
          return UnitDetailScreen(propertyId: id, unitId: unitId);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/tenants',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return TenantRegistryScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/tenants/register',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final unitId = state.uri.queryParameters['unitId'];
          return RegisterTenantScreen(
            propertyId: id,
            initialUnitId: unitId,
          );
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/tenants/:tenantId/detail',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final tenantId = state.pathParameters['tenantId']!;
          return TenantDetailScreen(propertyId: id, tenantId: tenantId);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/maintenance',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return MaintenanceBoardScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/maintenance/new',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return CreateTicketScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/maintenance/:ticketId/detail',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final ticketId = state.pathParameters['ticketId']!;
          return TicketDetailScreen(propertyId: id, ticketId: ticketId);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/rent',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return RentScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/settings',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return PropertySettingsScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/reminders/compose',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return ReminderComposerScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/units/:unitId/move-out',
        builder: (context, state) {
          final propertyId = state.pathParameters['propertyId']!;
          final unitId = state.pathParameters['unitId']!;
          return MoveOutInspectionScreen(
            propertyId: propertyId,
            unitId: unitId,
          );
        },
      ),
    ],
  );
});
