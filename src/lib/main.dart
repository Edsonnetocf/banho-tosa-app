import 'data/app_repository.dart';
import 'data/app_scope.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  runApp(const BanhoTosaApp());
}

class BanhoTosaApp extends StatelessWidget {
  const BanhoTosaApp({super.key, this.repository});

  final AppRepository? repository;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repository: repository ?? AppRepository.instancia,
      child: MaterialApp(
        title: 'Banho & Tosa App',
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primaryColor: const Color(0xFF0B6374),
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B6374)),
          useMaterial3: true,
          textTheme: const TextTheme(
            bodyMedium: TextStyle(fontSize: 16),
            titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
            filled: true,
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}
