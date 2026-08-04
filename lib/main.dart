import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/app.dart';
import 'package:property_manager/core/neon/neon_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNeon();
  runApp(const ProviderScope(child: PropertyManagerApp()));
}
