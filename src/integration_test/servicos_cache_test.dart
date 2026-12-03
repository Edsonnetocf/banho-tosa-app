import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/local_store.dart';

import '../test/support/fotos_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android: catálogo e valores históricos no cache SQLite, incluindo cache antigo',
    (tester) async {
      final pasta = await Directory.systemTemp.createTemp(
        'catalogo-cache-teste-',
      );
      const servidor = 'https://catalogo-teste.invalid/api';
      final estado = <String, Object?>{
        'clientes': [
          {
            'id': 7,
            'nome': 'Ana Maria',
            'telefone': '',
            'pets': [
              {
                'id': 11,
                'cliente_id': 7,
                'nome': 'Rex',
                'especie': 'Outro',
                'raca': '',
                'porte': 'Médio',
                'cuidados': 'Cuidado com as patas.',
                'preferencias': 'Tosa baixa.',
              },
            ],
          },
        ],
        'agendamentos': [
          {
            'id': 1,
            'pet_id': 11,
            'cliente_nome': 'Ana Maria',
            'pet_nome': 'Rex',
            'data_hora': '2020-01-01T03:00:00',
            'servico': 'Banho',
            'duracao_minutos': 75,
          },
        ],
        'configuracao_agenda': {
          'dias_semana': [1, 2, 3, 4, 5, 6],
          'abertura': '08:00',
          'fechamento': '18:00',
          'duracoes': {'Banho': 90, 'Tosa': 45, 'Banho e Tosa': 135},
        },
      };
      AppRepository criar(bool online) => AppRepository(
        local: LocalStore(diretorio: pasta.path),
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: servidor,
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
      final repos = <AppRepository>[];
      final local = LocalStore(diretorio: pasta.path);
      try {
        await local.salvarCache(servidor, estado);
        final origem = await local.origem();
        await local.fechar();
        final antigo = criar(false);
        repos.add(antigo);
        await antigo.iniciar();
        expect(antigo.servicos.map((s) => s.duracaoMinutos), [90, 45, 135]);
        expect(antigo.servicos.every((s) => s.precoCentavos == null), isTrue);
        expect(antigo.agendamentos.single.precoCentavos, isNull);
        expect(antigo.agendamentos.single.duracaoMinutos, 75);
        await antigo.fechar();

        estado['servicos'] = [
          {
            'id': 1,
            'nome': 'Banho especial',
            'duracao_minutos': 90,
            'preco_centavos': 7000,
            'ativo': false,
          },
          {
            'id': 2,
            'nome': 'Tosa',
            'duracao_minutos': 45,
            'preco_centavos': 0,
            'ativo': true,
          },
          {
            'id': 3,
            'nome': 'Banho e Tosa',
            'duracao_minutos': 135,
            'preco_centavos': null,
            'ativo': true,
          },
        ];
        (estado['configuracao_agenda'] as Map).remove('duracoes');
        (estado['agendamentos'] as List).first.addAll({
          'servico_id': 1,
          'preco_centavos': 4590,
        });
        final online = criar(true);
        repos.add(online);
        await online.iniciar();
        await online.fechar();
        final offline = criar(false);
        repos.add(offline);
        await offline.iniciar();
        expect(offline.offline, isTrue);
        expect(offline.podeGravar, isFalse);
        expect(offline.servicos.first.nome, 'Banho especial');
        expect(offline.servicos.first.precoCentavos, 7000);
        expect(offline.servicos.first.ativo, isFalse);
        expect(offline.servicos[1].precoCentavos, 0);
        expect(offline.servicos[2].precoCentavos, isNull);
        expect(offline.agendamentos.single.servico, 'Banho');
        expect(offline.agendamentos.single.servicoId, 1);
        expect(offline.agendamentos.single.duracaoMinutos, 75);
        expect(offline.agendamentos.single.precoCentavos, 4590);
        expect(
          offline.clientes.single.pets.single.cuidados,
          'Cuidado com as patas.',
        );
        expect(offline.clientes.single.pets.single.preferencias, 'Tosa baixa.');
        expect(await offline.local.origem(), origem);
      } finally {
        for (final repo in repos) {
          await repo.fechar();
          repo.dispose();
        }
        await local.fechar();
        await pasta.delete(recursive: true);
      }
    },
  );
}
