import '../utils/validacoes_cadastro.dart';

class Profissional {
  final int id;
  final String nome;
  final bool ativo;
  const Profissional({required this.id, required this.nome, this.ativo = true});
  factory Profissional.fromMap(Map<String, Object?> dados) => Profissional(
    id: dados['id'] as int,
    nome: dados['nome'] as String,
    ativo: dados['ativo'] as bool,
  );
  Map<String, Object?> toMap() => {'id': id, 'nome': nome, 'ativo': ativo};
}

String? validarNomeProfissional(String? valor) {
  final nome = limparEspacos(valor ?? '');
  if (nome.isEmpty) return 'Informe o nome do profissional.';
  if (nome.length > 120) return 'Utilize no máximo 120 caracteres.';
  if (RegExp(r'[\x00-\x1f\x7f]').hasMatch(nome)) {
    return 'Informe um nome válido.';
  }
  return null;
}
