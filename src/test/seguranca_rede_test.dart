import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/racas_api.dart';
import 'package:petshop_app/utils/configuracao_api.dart';

import 'agenda_screen_test.dart' show CenarioAgenda;

void main() {
  test('HTTPS externo é aceito em depuração e fora dela', () {
    for (final depuracao in [false, true]) {
      expect(
        validarEnderecoApi(
          'https://api.exemplo.invalid/api',
          depuracao: depuracao,
        ),
        isNull,
      );
    }
  });
  test('HTTP local exige depuração: emulador, loopback e IPv4 privado do aparelho físico', () {
    for (final host in [
      '10.0.2.2',
      'localhost',
      '127.0.0.1',
      '[::1]',
      '192.168.1.10',
      '10.1.2.3',
      '172.16.0.1',
      '172.31.255.254',
    ]) {
      final endereco = 'http://$host:3000/api';
      expect(
        validarEnderecoApi(endereco, depuracao: true),
        isNull,
        reason: host,
      );
      expect(
        validarEnderecoApi(endereco, depuracao: false),
        isNotNull,
        reason: host,
      );
    }
  });
  test(
    'não aceita HTTP público, nomes parecidos com locais ou formatos ambíguos',
    () {
      for (final host in [
        'exemplo.com',
        '8.8.8.8',
        '172.15.0.1',
        '172.32.0.1',
        '192.169.1.1',
        'localhost.exemplo.com',
        '10.0.2.2.exemplo.com',
        '0.0.0.0',
        '127.1',
        '2130706433',
        '0177.0.0.1',
        '192.168.1.256',
        'maquina.local',
      ]) {
        expect(
          validarEnderecoApi('http://$host/api', depuracao: true),
          isNotNull,
          reason: host,
        );
      }
    },
  );
  test('recusa credenciais e configurações inadequadas sem repetir o segredo no erro', () {
    for (final endereco in [
      'https://usuario:segredo-canario@api.exemplo/api',
      'http://usuario@10.0.2.2/api',
      'https://@exemplo.com/api',
      'https://u%40x:segredo-canario@api.exemplo/api',
      'https://exemplo/api?token=segredo-canario',
      'https://exemplo/api#segredo-canario',
      '/api',
      'ftp://10.0.2.2/api',
      'https://',
      ' https://exemplo.com/api',
      'http://[',
      'https://exemplo.com:99999/api',
    ]) {
      final erro = validarEnderecoApi(endereco, depuracao: true);
      expect(erro, isNotNull, reason: endereco);
      expect(erro, isNot(contains('segredo-canario')));
    }
  });
  test('configuração bloqueada não chega ao cliente HTTP', () async {
    var chamadas = 0;
    final api = ApiClient(
      baseUrl: 'http://publico.invalid/api',
      client: MockClient((_) async {
        chamadas++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      api.requisitar('GET', '/estado'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.codigo,
          'código',
          'CONFIGURACAO_API',
        ),
      ),
    );
    expect(chamadas, 0);
    api.close();
  });
  test(
    'API recusa redirecionamento sem seguir para outro destino ou transporte',
    () async {
      var chamadas = 0;
      final api = ApiClient(
        baseUrl: 'https://api.exemplo.invalid/api',
        client: MockClient((r) async {
          chamadas++;
          expect(r.followRedirects, isFalse);
          return http.Response(
            '',
            302,
            headers: {'location': 'http://publico.invalid/estado'},
          );
        }),
      );
      await expectLater(
        api.requisitar('GET', '/estado'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.codigo,
            'código',
            'REDIRECIONAMENTO_API',
          ),
        ),
      );
      expect(chamadas, 1);
      api.close();
    },
  );
  test(
    'Wikidata mantém HTTPS e não segue redirecionamento para HTTP',
    () async {
      var chamadas = 0;
      final api = RacasApi(
        client: MockClient((r) async {
          chamadas++;
          expect(r.url.scheme, 'https');
          expect(r.followRedirects, isFalse);
          return http.Response(
            '',
            302,
            headers: {'location': 'http://publico.invalid/sparql'},
          );
        }),
      );
      await expectLater(api.consultar(), throwsA(isA<RacasException>()));
      expect(chamadas, 1);
      api.fechar();
    },
  );
  test('falha TLS continua falha e não provoca tentativa por HTTP', () async {
    final destinos = <Uri>[];
    final api = ApiClient(
      baseUrl: 'https://api.exemplo.invalid/api',
      client: MockClient((r) async {
        destinos.add(r.url);
        throw http.ClientException('Falha TLS simulada');
      }),
    );
    await expectLater(
      api.requisitar('GET', '/estado'),
      throwsA(isA<ApiException>()),
    );
    expect(destinos.map((u) => u.scheme), ['https']);
    api.close();
  });
  test(
    'logs reais do repositório não incluem cadastros, telefone ou observações',
    () async {
      final mensagens = <String>[];
      final anterior = debugPrint;
      debugPrint = (mensagem, {wrapWidth}) {
        if (mensagem != null) mensagens.add(mensagem);
      };
      final c = CenarioAgenda();
      try {
        c.clientes.first['nome'] = 'Nome Canario Privado';
        c.clientes.first['telefone'] = '62988887777';
        await c.repo.iniciar();
        await c.repo.salvarAgendamento(
          petId: 1,
          profissionalId: 1,
          servico: 'Banho',
          dataHora: DateTime(2030, 5, 20, 12),
          observacoes: 'Observacao Canario Privada',
        );
        expect(
          jsonDecode(c.gravacoes.single.body)['observacoes'],
          'Observacao Canario Privada',
        );
        final log = mensagens.join('\n');
        expect(log, contains('operação confirmada'));
        for (final canario in [
          'Nome Canario Privado',
          '62988887777',
          'Observacao Canario Privada',
        ]) {
          expect(log, isNot(contains(canario)));
        }
      } finally {
        await c.repo.fechar();
        c.repo.dispose();
        debugPrint = anterior;
      }
    },
  );
  test(
    'manifestos limitam HTTP a debug e regras de backup cobrem dados privados',
    () {
      final main = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      final debug = File('android/app/src/debug/AndroidManifest.xml')
          .readAsStringSync();
      final profile = File('android/app/src/profile/AndroidManifest.xml')
          .readAsStringSync();
      expect(main, contains('android:usesCleartextTraffic="false"'));
      expect(debug, contains('android:usesCleartextTraffic="true"'));
      expect(debug, contains('tools:replace="android:usesCleartextTraffic"'));
      expect(profile, isNot(contains('usesCleartextTraffic="true"')));
      expect(main, contains('android:allowBackup="false"'));
      expect(main, contains('@xml/backup_rules'));
      expect(main, contains('@xml/data_extraction_rules'));
      for (final nome in ['backup_rules', 'data_extraction_rules']) {
        final xml = File('android/app/src/main/res/xml/$nome.xml')
            .readAsStringSync();
        for (final dominio in [
          'root',
          'file',
          'database',
          'sharedpref',
          'external',
        ]) {
          final ocorrencias = '<exclude domain="$dominio" path="." />'
              .allMatches(xml)
              .length;
          expect(ocorrencias, nome == 'backup_rules' ? 1 : 2);
        }
      }
    },
  );
  test('guia atual exige preservar a instalação nos testes Android', () {
    final comandos = File('../README.md')
        .readAsLinesSync()
        .where(
          (l) =>
              l.startsWith('flutter test ') && l.contains('integration_test/'),
        )
        .toList();
    expect(comandos, isNotEmpty);
    for (final comando in comandos) {
      expect(comando, contains('--no-uninstall'), reason: comando);
    }
  });
}
