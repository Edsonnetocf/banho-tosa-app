import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/models/configuracao_agenda.dart';
import 'package:petshop_app/models/status_agendamento.dart';

import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

void main() {
  test(
    'configuração, status e duração são restaurados do cache sem conexão',
    () async {
      final local = MemoriaLocal();
      const config = ConfiguracaoAgenda(
        abertura: 540,
      );
      final estado = {
        'clientes': [],
        'configuracao_agenda': {
          ...config.toMap(),
          'duracoes': {'Banho': 90, 'Tosa': 60, 'Banho e Tosa': 120},
        },
        'agendamentos': [
          {
            'id': 1,
            'pet_id': 7,
            'cliente_nome': 'Ana Maria',
            'pet_nome': 'Rex',
            'data_hora': '2030-05-20T09:00:00.000',
            'servico': 'Banho',
            'status': 'concluido',
            'duracao_minutos': 75,
          },
        ],
      };
      AppRepository criar(bool online) => AppRepository(
        local: local,
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: 'https://teste.invalid/api',
          client: MockClient((_) async {
            if (!online) throw http.ClientException('Sem rede');
            return http.Response(
              jsonEncode(estado),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final primeiro = criar(true);
      await primeiro.iniciar();
      await primeiro.fechar();
      primeiro.dispose();
      final reaberto = criar(false);
      await reaberto.iniciar();
      expect(reaberto.offline, isTrue);
      expect(reaberto.podeGravar, isFalse);
      expect(reaberto.configuracaoAgenda.toMap(), config.toMap());
      expect(reaberto.servicos.first.duracaoMinutos, 90);
      expect(reaberto.agendamentos.single.status, StatusAgendamento.concluido);
      expect(reaberto.agendamentos.single.duracaoMinutos, 75);
      await reaberto.fechar();
      reaberto.dispose();
    },
  );
  test(
    'configuração recusada pela API preserva valores e cache anteriores',
    () async {
      final local = MemoriaLocal();
      final estado = {
        'clientes': [],
        'agendamentos': [],
        'configuracao_agenda': const ConfiguracaoAgenda().toMap(),
      };
      final repo = AppRepository(
        local: local,
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: 'https://teste.invalid/api',
          client: MockClient(
            (r) async => r.method == 'GET'
                ? http.Response(
                    jsonEncode(estado),
                    200,
                    headers: {
                      'content-type': 'application/json; charset=utf-8',
                    },
                  )
                : http.Response(
                    jsonEncode({'mensagem': 'Configuração recusada.'}),
                    400,
                    headers: {
                      'content-type': 'application/json; charset=utf-8',
                    },
                  ),
          ),
        ),
      );
      await repo.iniciar();
      await expectLater(
        repo.salvarConfiguracaoAgenda(const ConfiguracaoAgenda(abertura: 540)),
        throwsA(isA<ApiException>()),
      );
      expect(repo.configuracaoAgenda.abertura, 480);
      expect(
        (local.caches['https://teste.invalid/api']!['configuracao_agenda']
            as Map)['abertura'],
        '08:00',
      );
      expect(repo.podeGravar, isTrue);
      await repo.fechar();
      repo.dispose();
    },
  );
}
