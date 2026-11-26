String limparEspacos(String texto) =>
    texto.replaceAll(RegExp(r'\s+'), ' ').trim();
final _letras = RegExp(r'\p{L}', unicode: true);
final _nomeClientePermitido = RegExp(
  r"^[\p{L}\p{M} '\u2019\u02BC\u2010-\u2015-]+$",
  unicode: true,
);
final _controle = RegExp(r'[\x00-\x1f\x7f]');

String? _limite(String texto) =>
    texto.length > 120 ? 'Utilize no máximo 120 caracteres.' : null;
String? validarNomeCliente(String? valor) {
  final texto = limparEspacos(valor ?? '');
  if (texto.isEmpty) return 'Informe o nome do cliente';
  if (_limite(texto) != null) return _limite(texto);
  if (_letras.allMatches(texto).length < 2) {
    return 'Informe pelo menos duas letras.';
  }
  if (!_nomeClientePermitido.hasMatch(texto)) {
    return 'Use letras, espaços, hífen ou apóstrofo.';
  }
  return null;
}

String? validarNomePet(String? valor) {
  final texto = limparEspacos(valor ?? '');
  if (texto.isEmpty) return 'Informe o nome do pet';
  if (_limite(texto) != null) return _limite(texto);
  if (!_letras.hasMatch(texto) || _controle.hasMatch(texto)) {
    return 'O nome do pet deve conter pelo menos uma letra.';
  }
  return null;
}

String? validarRaca(String? valor) {
  final texto = limparEspacos(valor ?? '');
  if (_limite(texto) != null) return _limite(texto);
  if (texto.isNotEmpty &&
      (!_letras.hasMatch(texto) || _controle.hasMatch(texto))) {
    return 'A raça deve conter pelo menos uma letra.';
  }
  return null;
}

String? validarTelefone(String? valor) {
  final texto = limparEspacos(valor ?? '');
  if (texto.isEmpty) return null;
  final digitos = texto.replaceAll(RegExp(r'\D'), '');
  if (texto.length > 25 ||
      !RegExp(r'^[\d\s()+-]+$').hasMatch(texto) ||
      !RegExp(r'^\d{10,11}$').hasMatch(digitos)) {
    return 'Informe DDD e número com 10 ou 11 dígitos.';
  }
  if (RegExp(r'^(\d)\1+$').hasMatch(digitos)) {
    return 'Informe um número de telefone válido.';
  }
  return null;
}

String formatarTelefone(String texto) {
  final d = texto.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return '';
  if (d.length <= 2) return '($d';
  final resto = d.substring(2), corte = d.length > 10 ? 5 : 4;
  final antes = resto.substring(0, resto.length < corte ? resto.length : corte);
  return '(${d.substring(0, 2)}) $antes${resto.length > corte ? '-${resto.substring(corte)}' : ''}';
}

// Compara os componentes do horário comercial, sem usar o fuso do aparelho.
bool horarioNoPassado(DateTime escolhido, DateTime agora) {
  DateTime componentes(DateTime d) => DateTime.utc(
    d.year,
    d.month,
    d.day,
    d.hour,
    d.minute,
    d.second,
    d.millisecond,
    d.microsecond,
  );
  return componentes(escolhido).isBefore(componentes(agora));
}
