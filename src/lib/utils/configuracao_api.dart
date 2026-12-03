/// A exceção HTTP é exclusiva de depuração e de endereços locais explícitos.
/// Nomes de domínio da rede local não são resolvidos para decidir a permissão.
String? validarEnderecoApi(String endereco, {required bool depuracao}) {
  final uri = Uri.tryParse(endereco);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.hasQuery ||
      uri.hasFragment ||
      endereco.trim() != endereco) {
    return 'Configure um endereço válido para a API, sem consulta ou fragmento.';
  }
  if (uri.userInfo.isNotEmpty ||
      RegExp(r'^[^:]+://[^/?#]*@').hasMatch(endereco)) {
    return 'Não inclua credenciais no endereço da API.';
  }
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && depuracao && _destinoLocal(uri.host)) return null;
  return 'Use HTTPS para a API. HTTP é permitido somente em depuração para endereços locais.';
}

bool _destinoLocal(String host) {
  if (host == 'localhost' || host == '::1' || host == '[::1]') return true;
  final partes = host.split('.');
  if (partes.length != 4) return false;
  final octetos = <int>[];
  for (final parte in partes) {
    if (!RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(parte)) return false;
    final valor = int.parse(parte);
    if (valor > 255) return false;
    octetos.add(valor);
  }
  return octetos[0] == 127 ||
      octetos[0] == 10 ||
      (octetos[0] == 172 && octetos[1] >= 16 && octetos[1] <= 31) ||
      (octetos[0] == 192 && octetos[1] == 168);
}
