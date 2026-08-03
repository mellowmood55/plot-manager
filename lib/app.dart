import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/router/app_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/theme/theme_mode_provider.dart';

class PropertyManagerApp extends ConsumerWidget {
  const PropertyManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'Property Manager',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: themeMode,
      builder: (context, child) {
        AppColors.bind(AppPalette.of(context));
        return child ?? const SizedBox.shrink();
      },
      routerConfig: router,
    );
  }
}
