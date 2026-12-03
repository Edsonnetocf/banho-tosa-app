import 'package:flutter_test/flutter_test.dart';

import '../tool/verificar_cobertura.dart';

String registro(String arquivo, List<int> visitas) =>
    'SF:$arquivo\n'
    '${[for (var i = 0; i < visitas.length; i++) 'DA:${i + 1},${visitas[i]}'].join('\n')}\n'
    'LF:${visitas.length}\nLH:${visitas.where((v) => v > 0).length}\nend_of_record\n';

void main() {
  final fontes = {'lib/a.dart': List.filled(10, 'codigo').join('\n')};
  test(
    '70% exatos passam; abaixo do mínimo reprova com numerador e denominador',
    () {
      final passou = analisarCobertura(
        registro('lib/a.dart', [1, 1, 1, 1, 1, 1, 1, 0, 0, 0]),
        fontes,
      );
      expect(passou.aprovado, isTrue);
      expect(passou.cobertas, 7);
      expect(passou.executaveis, 10);
      final falhou = analisarCobertura(
        registro('lib/a.dart', [1, 1, 1, 1, 1, 1, 0, 0, 0, 0]),
        fontes,
      );
      expect(falhou.aprovado, isFalse);
      expect(falhou.percentual, 60);
    },
  );
  test('arquivo executável com zero cobertura permanece no denominador', () {
    final resultado = analisarCobertura(
      registro('lib/a.dart', [1, 1]) + registro('lib/b.dart', [0, 0]),
      {...fontes, 'lib/b.dart': 'codigo\ncodigo'},
    );
    expect(resultado.cobertas, 2);
    expect(resultado.executaveis, 4);
    expect(resultado.arquivos.last['situacao'], 'sem_cobertura');
    expect(resultado.aprovado, isFalse);
  });
  test('inventário incompleto falha mesmo com 100% no arquivo reportado', () {
    final resultado = analisarCobertura(registro('lib/a.dart', [1]), {
      ...fontes,
      'lib/ausente.dart': 'codigo',
    });
    expect(resultado.percentual, 100);
    expect(resultado.aprovado, isFalse);
    expect(resultado.erros.single, contains('lib/ausente.dart'));
  });
  test('constantes não instrumentáveis são declaradas; alterações executáveis invalidam a exceção', () {
    final fontesComEnum = {...fontes, ...declaracoesSemLinhas};
    final resultado = analisarCobertura(
      registro('lib/a.dart', [1]),
      fontesComEnum,
    );
    expect(resultado.aprovado, isTrue);
    expect(resultado.arquivos.last['situacao'], 'sem_linhas_instrumentaveis');
    fontesComEnum['lib/data/especie_racas.dart'] =
        '${declaracoesSemLinhas.values.single}\nvoid executar() {}';
    expect(
      analisarCobertura(registro('lib/a.dart', [1]), fontesComEnum).aprovado,
      isFalse,
    );
  });
  test(
    'normaliza separadores Windows e une registros repetidos sem inflar linhas',
    () {
      final resultado = analisarCobertura(
        registro(r'lib\a.dart', [1, 0]) + registro('lib/a.dart', [0, 1]),
        fontes,
      );
      expect(resultado.cobertas, 2);
      expect(resultado.executaveis, 2);
      expect(resultado.aprovado, isTrue);
    },
  );
  test('LCOV vazio, truncado, inconsistente, fora da biblioteca ou com contagens inválidas falha', () {
    for (final lcov in [
      '',
      'DA:1,1',
      registro('lib/a.dart', [1]).replaceAll('LF:1', 'LF:10'),
      registro('lib/a.dart', [1]).replaceAll('LH:1', 'LH:0'),
      registro('lib/a.dart', [1]).replaceAll('end_of_record', ''),
      registro('lib/a.dart', [1]).replaceAll('DA:1,1', 'DA:1,-1'),
      registro('lib/a.dart', [1]).replaceAll('DA:1,1', 'DA:0,1'),
      registro('lib/a.dart', [1]).replaceAll('DA:1,1', 'DA:1,1\nDA:1,1'),
      registro('lib/externo.dart', [1]),
    ]) {
      expect(analisarCobertura(lcov, fontes).aprovado, isFalse, reason: lcov);
    }
  });
  test('linha além da fonte atual denuncia relatório incompatível', () {
    final resultado = analisarCobertura(registro('lib/a.dart', [1, 1]), {
      'lib/a.dart': 'uma linha',
    });
    expect(resultado.aprovado, isFalse);
    expect(resultado.erros.single, contains('incompatível'));
  });
  test('limiar configurável não depende de arredondamento do texto', () {
    final resultado = analisarCobertura(
      registro('lib/a.dart', [1, 1, 1, 1, 1, 1, 1, 0, 0, 0]),
      fontes,
      minimo: 70.00001,
    );
    expect(resultado.aprovado, isFalse);
    expect(resultado.toMap()['percentual'], 70);
    expect(
      analisarCobertura(
        registro('lib/a.dart', [1]),
        fontes,
        minimo: 69,
      ).aprovado,
      isFalse,
    );
  });
}
