import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/features/auth/presentation/login_screen.dart';
import 'package:property_manager/features/auth/presentation/signup_screen.dart';
import 'package:property_manager/features/home/presentation/home_shell.dart';
import 'package:property_manager/features/inspections/presentation/move_out_inspection_screen.dart';
import 'package:property_manager/features/maintenance/presentation/maintenance_board_screen.dart';
import 'package:property_manager/features/properties/presentation/add_property_wizard.dart';
import 'package:property_manager/features/properties/presentation/property_detail_screen.dart';
import 'package:property_manager/features/rent/presentation/rent_screen.dart';
import 'package:property_manager/features/tenants/presentation/assign_tenant_screen.dart';
import 'package:property_manager/features/tenants/presentation/tenant_registry_screen.dart';
import 'package:property_manager/features/units/presentation/add_unit_screen.dart';
import 'package:property_manager/features/units/presentation/units_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authRefresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) {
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
      if (session == null && !loggingIn) return '/login';
      if (session != null && loggingIn) return '/';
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
        path: '/properties/new',
        builder: (context, state) => const AddPropertyWizard(),
      ),
      GoRoute(
        path: '/properties/:propertyId',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return PropertyDetailScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/units',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return UnitsScreen(propertyId: id);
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
        path: '/properties/:propertyId/tenants',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return TenantRegistryScreen(propertyId: id);
        },
      ),
      GoRoute(
        path: '/properties/:propertyId/assign',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          final unitId = state.uri.queryParameters['unitId'];
          return AssignTenantScreen(propertyId: id, initialUnitId: unitId);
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
        path: '/properties/:propertyId/rent',
        builder: (context, state) {
          final id = state.pathParameters['propertyId']!;
          return RentScreen(propertyId: id);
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
