import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kDebugMode;

import '../utils/configuracao_api.dart';

class ApiException extends StateError {
  final bool indisponivel;
  final String? codigo;
  ApiException(super.message, {this.indisponivel = false, this.codigo});
  @override
  String toString() => message.toString();
}

class RespostaApi {
  final Map<String, Object?> dados;
  final String? localizacao;
  const RespostaApi(this.dados, {this.localizacao});
}

class ApiClient {
  final http.Client _client;
  final String baseUrl;
  final Duration timeout;
  final DateTime Function() _agoraLocal;
  DateTime? _baseServidor;
  final _tempoServidor = Stopwatch();
  // Componentes do horário comercial; UTC é uma marca neutra, não o instante real.
  DateTime get agoraServidor =>
      _baseServidor?.add(_tempoServidor.elapsed) ?? _agoraLocal();

  void _sincronizarRelogio(String? texto) {
    if (texto == null ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}$')
            .hasMatch(texto)) {
      return;
    }
    final data = DateTime.tryParse('${texto}Z');
    if (data == null || data.toIso8601String() != '${texto}Z') return;
    _baseServidor = data;
    _tempoServidor
      ..reset()
      ..start();
  }

  ApiClient({
    http.Client? client,
    String? baseUrl,
    this.timeout = const Duration(seconds: 10),
    DateTime Function()? agora,
  }) : _agoraLocal = agora ?? DateTime.now,
       _client = client ?? http.Client(),
       baseUrl =
           (baseUrl ??
                   const String.fromEnvironment(
                     'API_BASE_URL',
                     defaultValue: 'http://10.0.2.2:3000/api',
                   ))
               .replaceFirst(RegExp(r'/+$'), '');

  Future<Map<String, Object?>> requisitar(
    String metodo,
    String caminho, [
    Map<String, Object?>? corpo,
  ]) async => (await requisitarDetalhado(metodo, caminho, corpo)).dados;

  Future<RespostaApi> requisitarDetalhado(
    String metodo,
    String caminho, [
    Map<String, Object?>? corpo,
  ]) async {
    final erroEndereco = validarEnderecoApi(baseUrl, depuracao: kDebugMode);
    if (erroEndereco != null) {
      throw ApiException(erroEndereco, codigo: 'CONFIGURACAO_API');
    }
    try {
      final request = http.Request(metodo, Uri.parse('$baseUrl$caminho'));
      // Uma resposta redirecionada não pode trocar o transporte ou o destino.
      request.followRedirects = false;
      request.headers['Accept'] = 'application/json';
      if (corpo != null) {
        request.headers['Content-Type'] = 'application/json; charset=utf-8';
        request.body = jsonEncode(corpo);
      }
      final resposta = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
      if (resposta.statusCode >= 300 && resposta.statusCode < 400) {
        throw ApiException(
          'A API redirecionou a conexão. Configure seu endereço final seguro.',
          codigo: 'REDIRECIONAMENTO_API',
        );
      }
      _sincronizarRelogio(resposta.headers['x-servidor-agora']);
      final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
      if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
        throw ApiException(
          dados is Map && dados['mensagem'] is String
              ? dados['mensagem'] as String
              : 'O servidor não concluiu a operação.',
          indisponivel: resposta.statusCode >= 500,
          codigo: dados is Map && dados['codigo'] is String
              ? dados['codigo'] as String
              : null,
        );
      }
      if (dados is! Map<String, dynamic>) {
        throw const FormatException('Objeto JSON esperado');
      }
      return RespostaApi(
        Map<String, Object?>.from(dados),
        localizacao: resposta.headers['location'],
      );
    } on TimeoutException {
      throw ApiException(
        'O servidor demorou para responder. Atualize a lista '
        'para conferir o resultado antes de repetir uma gravação.',
        indisponivel: true,
      );
    } on http.ClientException {
      throw ApiException(
        'Sem conexão com o servidor. Confira a API e tente atualizar.',
        indisponivel: true,
      );
    } on FormatException {
      throw ApiException(
        'O servidor enviou uma resposta inválida.',
        indisponivel: true,
      );
    }
  }

  void close() => _client.close();
}
