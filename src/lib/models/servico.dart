import '../utils/validacoes_cadastro.dart';

class Servico {
  final int id;
  final String nome;
  final int duracaoMinutos;
  final int? precoCentavos;
  final bool ativo;
  const Servico({
    required this.id,
    required this.nome,
    required this.duracaoMinutos,
    this.precoCentavos,
    this.ativo = true,
  });

  factory Servico.fromMap(Map<String, Object?> map) => Servico(
    id: map['id'] as int,
    nome: map['nome'] as String,
    duracaoMinutos: map['duracao_minutos'] as int,
    precoCentavos: map['preco_centavos'] as int?,
    ativo: map['ativo'] as bool? ?? true,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'nome': nome,
    'duracao_minutos': duracaoMinutos,
    'preco_centavos': precoCentavos,
    'ativo': ativo,
  };

  // Somente para ler caches anteriores ao catálogo; dados atuais vêm de /estado.
  static List<Servico> doCacheAntigo(Map<String, Object?>? config) {
    final duracoes = config?['duracoes'] as Map? ?? const {};
    return [
      for (final (i, nome, padrao) in [
        (1, 'Banho', 60),
        (2, 'Tosa', 60),
        (3, 'Banho e Tosa', 120),
      ])
        Servico(
          id: i,
          nome: nome,
          duracaoMinutos: duracoes[nome] as int? ?? padrao,
        ),
    ];
  }
}

String? validarNomeServico(String? valor) {
  final nome = limparEspacos(valor ?? '');
  if (nome.isEmpty) return 'Informe o nome do serviço.';
  if (nome.length > 120) return 'Utilize no máximo 120 caracteres.';
  if (RegExp(r'[\x00-\x1f\x7f]').hasMatch(nome)) {
    return 'Informe um nome válido.';
  }
  return null;
}

String? validarDuracaoServico(String? valor, int janela) {
  final duracao = int.tryParse((valor ?? '').trim());
  if (duracao == null || duracao < 5 || duracao > 480) {
    return 'Informe de 5 a 480 minutos.';
  }
  if (duracao > janela) {
    return 'A duração precisa caber no período de funcionamento.';
  }
  return null;
}
