import 'dart:async';

export 'package:petshop_app/data/database_helper.dart';
export 'package:petshop_app/data/mock_data.dart';

/// Inventário de cobertura: carrega também as bibliotecas antigas não usadas
/// pelo app atual. Não chama o banco, não lê dados e não executa os exemplos.
/// Assim, linhas executáveis sem testes aparecem com zero no LCOV.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await testMain();
}
