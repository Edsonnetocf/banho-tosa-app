import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/catalogo_racas.dart';
import 'package:petshop_app/data/especie_racas.dart';
import 'package:petshop_app/data/racas_api.dart';
import 'package:petshop_app/data/racas_cache.dart';
import 'package:petshop_app/data/racas_repository.dart';

import 'support/racas_fakes.dart';

void main() {
  test(
    'consulta de gatos usa Q43577 e aceita somente nomes em português',
    () async {
      final api = RacasApi(
        especie: EspecieRacas.gato,
        client: MockClient((r) async {
          final consulta = r.url.queryParameters['query']!;
          expect(consulta, contains('wd:Q43577'));
          expect(consulta, isNot(contains('wd:Q39367')));
          expect(consulta, contains('LANG(?nome) = "pt"'));
          return http.Response(
            jsonEncode({
              'results': {
                'bindings': [
                  for (final nome in [
                    'Gato siamês',
                    ' Gato persa ',
                    'Gato siamês',
                  ])
                    {
                      'nome': {
                        'type': 'literal',
                        'xml:lang': 'pt',
                        'value': nome,
                      },
                    },
                  {
                    'nome': {
                      'type': 'literal',
                      'xml:lang': 'en',
                      'value': 'Siamese cat',
                    },
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(api.fechar);
      expect(await api.consultar(), ['Gato persa', 'Gato siamês']);
    },
  );

  test(
    'cache de cachorros mantém arquivo anterior e gatos usam outro arquivo',
    () async {
      final cachorros = RacasCacheSqlite();
      final gatos = RacasCacheSqlite(especie: EspecieRacas.gato);
      expect(cachorros.nomeArquivo, 'banho_tosa_racas_cache.db');
      expect(gatos.nomeArquivo, 'banho_tosa_racas_gatos_cache.db');
      expect(gatos.nomeArquivo, isNot(cachorros.nomeArquivo));
      await cachorros.fechar();
      await gatos.fechar();
    },
  );

  test(
    'repositório de gatos configura a API e o cache da mesma espécie',
    () async {
      final repo = RacasRepository(especie: EspecieRacas.gato);
      expect(repo.api.especie, EspecieRacas.gato);
      expect((repo.cache as RacasCacheSqlite).especie, EspecieRacas.gato);
      await repo.fechar();
      repo.dispose();
    },
  );

  test(
    'falha ao atualizar gatos preserva seu catálogo sem alterar cachorros',
    () async {
      final agora = DateTime.utc(2026, 11, 26);
      final cacheGatos = CacheRacasTeste(
        CatalogoRacas(
          nomes: ['Gato siamês'],
          atualizadoEm: agora.subtract(const Duration(days: 8)),
        ),
      );
      final cacheCaes = CacheRacasTeste(
        CatalogoRacas(
          nomes: ['Poodle'],
          atualizadoEm: agora,
        ),
      );
      final gatos = RacasRepository(
        especie: EspecieRacas.gato,
        cache: cacheGatos,
        agora: () => agora,
        api: RacasApi(
          especie: EspecieRacas.gato,
          client: MockClient(
            (_) async => throw http.ClientException('Sem rede'),
          ),
        ),
      );
      final cachorros = RacasRepository(cache: cacheCaes, agora: () => agora);
      await Future.wait([gatos.carregar(), cachorros.carregar()]);
      expect(gatos.estado, EstadoRacas.erro);
      expect(gatos.nomes, ['Gato siamês']);
      expect(cachorros.estado, EstadoRacas.sucesso);
      expect(cachorros.nomes, ['Poodle']);
      expect(cacheCaes.dados!.nomes, ['Poodle']);
      await gatos.fechar();
      gatos.dispose();
      await cachorros.fechar();
      cachorros.dispose();
    },
  );
}
