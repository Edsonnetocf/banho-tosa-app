import 'dart:convert';
import 'dart:io';

// Esta declaração não gera linhas instrumentáveis no LCOV do SDK utilizado.
// A comparação integral impede aceitar silenciosamente novos métodos neste arquivo.
const declaracoesSemLinhas = {
  'lib/data/especie_racas.dart': '''
enum EspecieRacas {
  cachorro('Q39367', 'cachorros'),
  gato('Q43577', 'gatos');
  final String idWikidata;
  final String descricao;
  const EspecieRacas(this.idWikidata, this.descricao);
}
''',
};

String _normalizar(String texto) => texto.replaceAll(RegExp(r'\s+'), '');

class ResultadoCobertura {
  final int cobertas;
  final int executaveis;
  final double minimo;
  final List<Map<String, Object?>> arquivos;
  final List<String> erros;
  double get percentual => executaveis == 0 ? 0 : cobertas * 100 / executaveis;
  bool get aprovado => erros.isEmpty && executaveis > 0 && percentual >= minimo;
  ResultadoCobertura(
    this.cobertas,
    this.executaveis,
    this.minimo,
    this.arquivos,
    this.erros,
  );

  Map<String, Object?> toMap() => {
    'metrica': 'linhas da biblioteca Flutter; arquivos declarativos inventariados separadamente',
    'linhas_cobertas': cobertas,
    'linhas_executaveis': executaveis,
    'percentual': percentual,
    'minimo': minimo,
    'aprovado': aprovado,
    'arquivos': arquivos,
    'erros': erros,
  };
}

ResultadoCobertura analisarCobertura(
  String lcov,
  Map<String, String> fontes, {
  double minimo = 70,
  Map<String, String> semLinhas = declaracoesSemLinhas,
}) {
  final erros = <String>[];
  if (!minimo.isFinite || minimo < 70 || minimo > 100) {
    erros.add('O mínimo da etapa deve estar entre 70 e 100.');
  }
  final visitas = <String, Map<int, int>>{};
  String? atual;
  int? lf;
  int? lh;
  final registro = <int, int>{};
  void encerrar() {
    if (atual == null) return;
    if (lf != registro.length ||
        lh != registro.values.where((v) => v > 0).length) {
      erros.add('LF/LH inconsistentes ou ausentes em $atual.');
    }
    final destino = visitas.putIfAbsent(atual!, () => {});
    for (final linha in registro.entries) {
      destino[linha.key] = (destino[linha.key] ?? 0) + linha.value;
    }
    atual = null;
    lf = null;
    lh = null;
    registro.clear();
  }

  for (final linha in const LineSplitter().convert(lcov)) {
    if (linha.startsWith('SF:')) {
      if (atual != null) erros.add('Registro LCOV sem término.');
      encerrar();
      final caminho = linha.substring(3).replaceAll('\\', '/');
      // O LCOV padrão do Flutter usa caminhos relativos à raiz do pacote.
      atual = caminho;
      if (!fontes.containsKey(caminho)) {
        erros.add('Fonte fora do inventário: $caminho.');
      }
    } else if (linha.startsWith('DA:')) {
      final partes = linha.substring(3).split(',');
      final numero = int.tryParse(partes.first);
      final quantidade = partes.length >= 2 ? int.tryParse(partes[1]) : null;
      if (atual == null ||
          numero == null ||
          numero < 1 ||
          quantidade == null ||
          quantidade < 0) {
        erros.add('Linha DA inválida no LCOV.');
      } else {
        if (registro.containsKey(numero)) {
          erros.add('Linha DA duplicada em $atual:$numero.');
        }
        registro[numero] = quantidade;
      }
    } else if (linha.startsWith('LF:')) {
      lf = int.tryParse(linha.substring(3));
    } else if (linha.startsWith('LH:')) {
      lh = int.tryParse(linha.substring(3));
    } else if (linha == 'end_of_record') {
      encerrar();
    }
  }
  if (atual != null) {
    erros.add('Registro LCOV sem término.');
    encerrar();
  }
  var cobertas = 0;
  var executaveis = 0;
  final arquivos = <Map<String, Object?>>[];
  for (final nome in fontes.keys.toList()..sort()) {
    final linhas = visitas[nome];
    if (linhas == null || linhas.isEmpty) {
      final declaracao = semLinhas[nome];
      if (declaracao != null &&
          _normalizar(fontes[nome]!) == _normalizar(declaracao)) {
        arquivos.add({
          'arquivo': nome,
          'situacao': 'sem_linhas_instrumentaveis',
          'motivo': 'Somente enum, campos finais e construtor const; conteúdo conferido.',
          'cobertas': 0,
          'executaveis': 0,
        });
      } else {
        erros.add(
          'Fonte ausente ou sem linhas no LCOV: $nome. Refaça a coleta incluindo este módulo.',
        );
        arquivos.add({'arquivo': nome, 'situacao': 'inventario_incompleto'});
      }
    } else {
      final quantidade = linhas.values.where((v) => v > 0).length;
      final tamanhoFonte = const LineSplitter().convert(fontes[nome]!).length;
      if (linhas.keys.any((n) => n > tamanhoFonte)) {
        erros.add('LCOV incompatível com a fonte atual: $nome.');
      }
      cobertas += quantidade;
      executaveis += linhas.length;
      arquivos.add({
        'arquivo': nome,
        'situacao': quantidade == 0 ? 'sem_cobertura' : 'instrumentado',
        'cobertas': quantidade,
        'executaveis': linhas.length,
        'linhas_nao_cobertas': [
          for (final l in linhas.entries)
            if (l.value == 0) l.key,
        ]..sort(),
      });
    }
  }
  return ResultadoCobertura(cobertas, executaveis, minimo, arquivos, erros);
}

void main(List<String> argumentos) {
  try {
    var caminho = 'coverage/lcov.info';
    String? json;
    var minimo = 70.0;
    for (final argumento in argumentos) {
      if (argumento.startsWith('--minimo=')) {
        minimo = double.parse(argumento.substring(9));
      } else if (argumento.startsWith('--json=')) {
        json = argumento.substring(7);
      } else if (!argumento.startsWith('--')) {
        caminho = argumento;
      } else {
        throw FormatException('Opção desconhecida: $argumento');
      }
    }
    if (!minimo.isFinite || minimo < 70 || minimo > 100) {
      throw const FormatException(
        'O mínimo da etapa deve estar entre 70 e 100.',
      );
    }
    final biblioteca = Directory('lib');
    final fontes = <String, String>{
      for (final f in biblioteca.listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart'))
          f.path.replaceAll('\\', '/'): f.readAsStringSync(),
    };
    if (fontes.isEmpty) {
      throw const FormatException(
        'Execute esta ferramenta dentro de src, onde existe lib.',
      );
    }
    final resultado = analisarCobertura(
      File(caminho).readAsStringSync(),
      fontes,
      minimo: minimo,
    );
    stdout.writeln(
      'Cobertura de linhas: ${resultado.cobertas}/${resultado.executaveis} = '
      '${resultado.percentual.toStringAsFixed(2)}%; mínimo $minimo%.',
    );
    for (final arquivo in resultado.arquivos) {
      stdout.writeln(
        '${arquivo['arquivo']}: ${arquivo['situacao']} '
        '${arquivo['cobertas'] ?? "?"}/${arquivo['executaveis'] ?? "?"}',
      );
    }
    for (final erro in resultado.erros) {
      stderr.writeln(erro);
    }
    if (json != null) {
      final destino = File(json)..parent.createSync(recursive: true);
      destino.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(resultado.toMap())}\n',
      );
    }
    stdout.writeln(
      resultado.aprovado ? 'APROVADO: inventário completo e mínimo atingido.' : 'REPROVADO: inventário incompleto, relatório inválido ou cobertura abaixo do mínimo.',
    );
    exitCode = resultado.aprovado ? 0 : 1;
  } on FileSystemException {
    stderr.writeln(
      'Arquivo/diretório indisponível. Execute em src e gere primeiro o LCOV.',
    );
    exitCode = 1;
  } on FormatException catch (erro) {
    stderr.writeln(erro.message);
    exitCode = 1;
  }
}
