import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/app_scope.dart';
import 'package:petshop_app/models/pet.dart';
import 'package:petshop_app/screens/cliente_form_screen.dart';
import 'package:petshop_app/screens/pet_detalhes_screen.dart';
import 'package:petshop_app/theme/app_theme.dart';
import 'package:petshop_app/utils/informacoes_pet.dart';
import 'package:petshop_app/widgets/detalhes_agendamento.dart';

import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

const pastaCapturas = String.fromEnvironment('CAPTURAS_CUIDADOS');

class CenarioInformacoes {
  final captura = GlobalKey();
  final local = MemoriaLocal();
  bool online = true;
  final enviados = <Map<String, dynamic>>[];
  final pets = <Map<String, Object?>>[
    {
      'id': 11,
      'cliente_id': 7,
      'nome': 'Rex',
      'especie': 'Outro',
      'raca': '',
      'porte': 'Médio',
      'cuidados': 'Cuidado com as patas.',
      'preferencias': 'Prefere tosa baixa.',
    },
    {
      'id': 12,
      'cliente_id': 7,
      'nome': 'Luna',
      'especie': 'Outro',
      'raca': '',
      'porte': 'Pequeno',
      'cuidados': 'Evitar perfume.',
      'preferencias': '',
    },
  ];
  Map<String, Object?> estado() => {
    'clientes': [
      {'id': 7, 'nome': 'Ana Maria', 'telefone': '', 'pets': pets},
    ],
    'agendamentos': [
      {
        'id': 1,
        'pet_id': 11,
        'pet_nome': 'Rex',
        'cliente_nome': 'Ana Maria',
        'data_hora': '2030-01-01T10:00:00',
        'servico': 'Banho',
      },
    ],
  };
  late final repo = AppRepository(
    local: local,
    fotos: fotosTeste(),
    galeria: GaleriaTeste(),
    api: ApiClient(
      baseUrl: 'https://teste.invalid/api',
      client: MockClient((r) async {
        if (!online) throw http.ClientException('Sem rede');
        String? location;
        if (r.method != 'GET') {
          final corpo = jsonDecode(r.body) as Map<String, dynamic>;
          enviados.add(corpo);
          final pet = Map<String, Object?>.from((corpo['pet'] ?? corpo) as Map);
          if (r.method == 'PUT') {
            final i = pets.indexWhere((p) => p['id'] == pet['id']);
            pets[i] = {...pets[i], ...pet};
          } else {
            pets.add({...pet, 'id': 13, 'cliente_id': 7});
            location = r.url.path.endsWith('/pets')
                ? '/api/clientes/7/pets/13'
                : '/api/clientes/7';
          }
        }
        return http.Response(
          jsonEncode(estado()),
          r.method == 'POST' ? 201 : 200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'location': ?location,
          },
        );
      }),
    ),
  );

  Widget app(Widget home) => AppScope(
    repository: repo,
    child: RepaintBoundary(
      key: captura,
      child: MaterialApp(
        theme: criarTema(),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    ),
  );

  Future<void> fotografar(WidgetTester tester, String nome) async {
    if (pastaCapturas.isEmpty) return;
    await tester.runAsync(() async {
      final objeto =
          captura.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagem = await objeto.toImage(pixelRatio: 2);
      try {
        final bytes = await imagem.toByteData(format: ui.ImageByteFormat.png);
        await Directory(pastaCapturas).create(recursive: true);
        await File('$pastaCapturas/$nome.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      } finally {
        imagem.dispose();
      }
    });
  }

  Future<void> abrir(WidgetTester tester, {String modo = 'editar'}) async {
    await repo.iniciar();
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<bool>(
                  builder: (_) => ClienteFormScreen(
                    cliente: modo == 'novo' ? null : repo.clientes.single,
                    pet: modo == 'editar'
                        ? repo.clientes.single.pets.first
                        : null,
                    adicionarPet: modo == 'adicionar',
                  ),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }
}

Finder campo(String nome) => find.byKey(ValueKey('${nome}_pet'));
Future<void> preencher(WidgetTester tester, String nome, String texto) async {
  await tester.ensureVisible(campo(nome));
  await tester.enterText(campo(nome), texto);
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (pastaCapturas.isEmpty || sdk == null) return;
    for (final familia in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(familia);
      final nomes = familia == 'Roboto'
          ? ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']
          : ['materialicons-regular.otf'];
      for (final nome in nomes) {
        loader.addFont(
          File('$sdk/bin/cache/artifacts/material_fonts/$nome')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
  });
  late CenarioInformacoes c;
  setUp(() => c = CenarioInformacoes());
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  test('modelo antigo e validação de 500 caracteres visíveis', () {
    final antigo = Pet.fromMap({
      'id': 1,
      'cliente_id': 2,
      'nome': 'Rex',
      'especie': 'Cachorro',
      'raca': '',
      'porte': 'Médio',
    });
    expect(antigo.cuidados, '');
    expect(antigo.preferencias, '');
    expect(validarInformacaoPet(' \n\t '), isNull);
    for (final letra in ['á', 'a\u0301', '🐾']) {
      expect(validarInformacaoPet(letra * 500), isNull);
      expect(validarInformacaoPet(letra * 501), isNotNull);
    }
  });

  for (final modo in ['novo', 'adicionar', 'editar']) {
    testWidgets('$modo salva cuidados e preferências com múltiplas linhas', (
      tester,
    ) async {
      await c.abrir(tester, modo: modo);
      if (modo == 'editar') {
        expect(
          tester.widget<TextFormField>(campo('cuidados')).controller!.text,
          'Cuidado com as patas.',
        );
        expect(
          tester.widget<TextFormField>(campo('preferencias')).controller!.text,
          'Prefere tosa baixa.',
        );
      } else {
        expect(
          tester.widget<TextFormField>(campo('cuidados')).controller!.text,
          '',
        );
        if (modo == 'novo') {
          await tester.enterText(
            find.byKey(const ValueKey('nome_cliente')),
            'Ana Maria',
          );
        }
        await preencher(tester, 'nome', 'Bia');
      }
      await preencher(
        tester,
        'cuidados',
        '  Atenção às patas!\n  Evitar produto X.  ',
      );
      await preencher(
        tester,
        'preferencias',
        '\nTosa baixa; manter franja.\nFica agitado com o secador. ',
      );
      await tocar(
        tester,
        find.text(modo == 'editar' ? 'Salvar Alterações' : 'Salvar'),
      );
      expect(c.enviados.length, 1);
      final pet = (c.enviados.single['pet'] ?? c.enviados.single) as Map;
      expect(pet['cuidados'], 'Atenção às patas!\n  Evitar produto X.');
      expect(
        pet['preferencias'],
        'Tosa baixa; manter franja.\nFica agitado com o secador.',
      );
      expect(
        c.repo.clientes.single.pets.last.cuidados,
        modo == 'editar' ? 'Evitar perfume.' : pet['cuidados'],
      );
      expect(c.repo.clientes.single.pets[1].cuidados, 'Evitar perfume.');
      expect(find.byType(ClienteFormScreen), findsNothing);
      expect(find.text('Descartar alterações?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('editar permite limpar ambos os campos sem alterar outro pet', (
    tester,
  ) async {
    await c.abrir(tester);
    await preencher(tester, 'cuidados', ' \n\t ');
    await preencher(tester, 'preferencias', '');
    await tocar(tester, find.text('Salvar Alterações'));
    expect((c.enviados.single['pet'] as Map)['cuidados'], '');
    expect((c.enviados.single['pet'] as Map)['preferencias'], '');
    expect(c.repo.clientes.single.pets.first.cuidados, '');
    expect(c.repo.clientes.single.pets.first.preferencias, '');
    expect(c.repo.clientes.single.pets.last.cuidados, 'Evitar perfume.');
    await tester.pumpWidget(const SizedBox());
  });

  for (final nome in ['cuidados', 'preferencias']) {
    testWidgets('$nome limita entrada e só mostra contador a partir de 400', (
      tester,
    ) async {
      await c.abrir(tester);
      await preencher(tester, nome, 'á' * 399);
      expect(find.text('399/500'), findsNothing);
      await preencher(tester, nome, 'á' * 400);
      expect(find.text('400/500'), findsOneWidget);
      await preencher(tester, nome, '🐾' * 501);
      expect(
        tester.widget<TextFormField>(campo(nome)).controller!.text,
        '🐾' * 500,
      );
      expect(find.text('500/500'), findsOneWidget);
      // Valor inserido diretamente no controller também passa pelo validator.
      tester.widget<TextFormField>(campo(nome)).controller!.text = 'a' * 501;
      await tocar(tester, find.text('Salvar Alterações'));
      expect(find.text('Utilize no máximo 500 caracteres.'), findsOneWidget);
      expect(c.enviados, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      '$nome protege exclusão não salva e reverter dispensa confirmação',
      (tester) async {
        await c.abrir(tester);
        final original = tester
            .widget<TextFormField>(campo(nome))
            .controller!
            .text;
        await preencher(tester, nome, '');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Descartar alterações?'), findsOneWidget);
        await tocar(tester, find.text('Continuar editando'));
        expect(tester.widget<TextFormField>(campo(nome)).controller!.text, '');
        await preencher(tester, nome, original);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Descartar alterações?'), findsNothing);
        expect(find.byType(ClienteFormScreen), findsNothing);
        expect(c.enviados, isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'repositório preserva omissão, valida limite e restaura cache offline',
    () async {
      await c.repo.iniciar();
      Future<int?> salvar({String? cuidados, String? preferencias}) =>
          c.repo.salvarClienteComPet(
            clienteId: 7,
            petId: 11,
            nomeCliente: 'Ana Maria',
            telefone: '',
            nomePet: 'Rex',
            especie: 'Outro',
            raca: '',
            porte: 'Médio',
            cuidados: cuidados,
            preferencias: preferencias,
          );
      await salvar();
      expect((c.enviados.last['pet'] as Map).containsKey('cuidados'), isFalse);
      expect(
        (c.enviados.last['pet'] as Map).containsKey('preferencias'),
        isFalse,
      );
      expect(
        c.repo.clientes.single.pets.first.cuidados,
        'Cuidado com as patas.',
      );
      await expectLater(
        salvar(cuidados: 'a' * 501),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        salvar(preferencias: 'a' * 501),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        c.repo.adicionarPet(
          clienteId: 7,
          nomePet: 'Bia',
          especie: 'Outro',
          raca: '',
          porte: 'Médio',
          preferencias: 'a' * 501,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(c.enviados.length, 1);
      await salvar(
        cuidados: '  Não usar perfume.\nCuidado com as patas! ',
        preferencias: 'Tosa baixa.',
      );
      final reaberto = AppRepository(
        local: c.local,
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: c.repo.api.baseUrl,
          client: MockClient(
            (_) async => throw http.ClientException('Sem rede'),
          ),
        ),
      );
      try {
        await reaberto.iniciar();
        expect(reaberto.offline, isTrue);
        expect(reaberto.podeGravar, isFalse);
        expect(
          reaberto.clientes.single.pets.first.cuidados,
          'Não usar perfume.\nCuidado com as patas!',
        );
        expect(reaberto.clientes.single.pets.first.preferencias, 'Tosa baixa.');
        expect(reaberto.clientes.single.pets.last.cuidados, 'Evitar perfume.');
      } finally {
        await reaberto.fechar();
        reaberto.dispose();
      }
    },
  );

  test('cache antigo restaura pets sem os campos novos', () async {
    for (final p in c.pets) {
      p.remove('cuidados');
      p.remove('preferencias');
    }
    c.local.caches[c.repo.api.baseUrl] = c.estado();
    c.online = false;
    await c.repo.iniciar();
    expect(c.repo.offline, isTrue);
    expect(
      c.repo.clientes.single.pets.every(
        (p) => p.cuidados.isEmpty && p.preferencias.isEmpty,
      ),
      isTrue,
    );
  });

  testWidgets('ficha oculta campos vazios individualmente e consulta offline', (
    tester,
  ) async {
    await c.repo.iniciar();
    c.online = false;
    await c.repo.atualizar();
    final tutor = c.repo.clientes.single;
    await tester.pumpWidget(
      c.app(PetDetalhesScreen(cliente: tutor, pet: tutor.pets.last)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Informações do atendimento'), findsOneWidget);
    expect(find.text('Cuidados e restrições'), findsOneWidget);
    expect(find.text('Evitar perfume.'), findsOneWidget);
    expect(find.text('Preferências e observações'), findsNothing);
    c.pets.last['cuidados'] = ' \n ';
    c.online = true;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    expect(find.text('Informações do atendimento'), findsNothing);
    expect(find.text('Cuidados e restrições'), findsNothing);
    c.pets.last['preferencias'] = 'Manter franja.';
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    expect(find.text('Preferências e observações'), findsOneWidget);
    expect(find.text('Manter franja.'), findsOneWidget);
    expect(find.text('Cuidados e restrições'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'agendamento acompanha cuidados atuais, sem cópia e sem preferências',
    (tester) async {
      await c.repo.iniciar();
      await tester.pumpWidget(
        c.app(const Scaffold(body: DetalhesAgendamento(agendamentoId: 1))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cuidado com as patas.'), findsOneWidget);
      expect(find.text('Prefere tosa baixa.'), findsNothing);
      c.pets.first['cuidados'] = 'Cuidado atualizado.\nEvitar secador quente.';
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(find.text('Cuidado com as patas.'), findsNothing);
      expect(
        find.text('Cuidado atualizado.\nEvitar secador quente.'),
        findsOneWidget,
      );
      c.online = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(
        find.text('Cuidado atualizado.\nEvitar secador quente.'),
        findsOneWidget,
      );
      c.pets.first['cuidados'] = '';
      c.online = true;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(find.text('Cuidados e restrições'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'formulário em 320x640 com texto a 200% permite preencher e salvar',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await c.abrir(tester);
      await preencher(
        tester,
        'cuidados',
        'Sensível ao produto X.\nCuidado ao manipular as patas.',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cuidados e restrições (opcional)'));
      await tester.pumpAndSettle();
      await c.fotografar(tester, 'cuidados-320-fonte-200');
      await preencher(
        tester,
        'preferencias',
        'Prefere tosa baixa.\nFica agitado com o secador.',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      for (final nome in [
        'Cuidados e restrições (opcional)',
        'Preferências e observações (opcional)',
      ]) {
        final rotulo = find.text(nome);
        final entrada = campo(
          nome.startsWith('Cuidados') ? 'cuidados' : 'preferencias',
        );
        expect(
          tester.getBottomLeft(rotulo).dy,
          lessThan(tester.getTopLeft(entrada).dy),
        );
      }
      await c.fotografar(tester, 'preferencias-320-fonte-200');
      expect(tester.takeException(), isNull);
      await tocar(tester, find.text('Salvar Alterações'));
      expect(c.enviados.length, 1);
      expect(find.byType(ClienteFormScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
