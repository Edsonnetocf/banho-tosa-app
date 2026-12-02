import 'theme/app_theme.dart';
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
        title: nomeAplicativo,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: criarTema(),
        home: const SplashScreen(),
      ),
    );
  }
}
