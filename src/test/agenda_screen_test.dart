import 'package:petshop_app/models/configuracao_agenda.dart';
import 'package:petshop_app/models/servico.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/main.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/utils/dias_agenda.dart';
import 'package:petshop_app/widgets/agendamento_tile.dart';
import 'package:petshop_app/widgets/calendario_agenda.dart';
import 'package:petshop_app/widgets/detalhes_agendamento.dart';

import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

const pastaCapturas = String.fromEnvironment('CAPTURAS_AGENDA');

class CenarioAgenda {
  DateTime agora = DateTime(2030, 5, 20, 10, 0, 30);
  bool conectado = true;
  bool falharExclusao = false;
  bool falharStatus = false;
  bool avisarDuplicidadePet = false;
  bool adicionarPetConcorrente = false;
  Future<void> Function()? aguardarCriacao;
  Map<String, Object?> config = const ConfiguracaoAgenda().toMap();
  final servicos = Servico.doCacheAntigo(null).map((s) => s.toMap()).toList();
  final profissionais = <Map<String, Object?>>[
    {'id': 1, 'nome': 'Ana Profissional', 'ativo': true},
  ];
  Map<String, Object?> estado() => {
    'clientes': clientes,
    'agendamentos': agendamentos,
    'configuracao_agenda': config,
    'servicos': servicos,
    'profissionais': profissionais,
  };
  final gravacoes = <http.Request>[];
  late final AppRepository repo;
  final captura = GlobalKey();
  final clientes = [
    {
      'id': 1,
      'nome': 'Ana Maria',
      'telefone': '(62) 99999-1234',
      'pets': [
        {
          'id': 1,
          'cliente_id': 1,
          'nome': 'Rex',
          'especie': 'Cachorro',
          'raca': 'Poodle',
          'porte': 'Pequeno',
        },
        {
          'id': 2,
          'cliente_id': 1,
          'nome': 'Luna',
          'especie': 'Gato',
          'raca': 'Gato persa',
          'porte': 'Pequeno',
        },
      ],
    },
  ];
  final agendamentos = <Map<String, Object?>>[
    {
      'id': 2,
      'pet_id': 2,
      'pet_nome': 'Luna',
      'cliente_nome': 'Ana Maria',
      'servico': 'Tosa',
      'servico_id': 2,
      'data_hora': '2030-05-20T16:00:00.000',
    },
    {
      'id': 1,
      'pet_id': 1,
      'pet_nome': 'Rex',
      'cliente_nome': 'Ana Maria',
      'servico': 'Banho',
      'servico_id': 1,
      'data_hora': '2030-05-20T09:00:00.000',
    },
    {
      'id': 3,
      'pet_id': 1,
      'pet_nome': 'Rex',
      'cliente_nome': 'Ana Maria',
      'servico': 'Banho e Tosa',
      'servico_id': 3,
      'data_hora': '2030-05-21T10:00:00.000',
    },
    {
      'id': 4,
      'pet_id': 2,
      'pet_nome': 'Luna',
      'cliente_nome': 'Ana Maria',
      'servico': 'Banho',
      'servico_id': 1,
      'data_hora': '2030-05-19T08:00:00.000',
    },
  ];
  CenarioAgenda() {
    repo = AppRepository(
      local: MemoriaLocal(),
      fotos: fotosTeste(),
      galeria: GaleriaTeste(),
      api: ApiClient(
        agora: () => agora,
        client: MockClient((r) async {
          if (!conectado) throw http.ClientException('Sem rede');
          if (r.method != 'GET') {
            gravacoes.add(r);
            if (r.method == 'POST' && r.url.path.endsWith('/agendamentos')) {
              await aguardarCriacao?.call();
            }
            if (r.url.path.contains('/profissionais')) {
              final dados = Map<String, Object?>.from(
                jsonDecode(r.body) as Map,
              );
              if (r.method == 'POST') {
                profissionais.add({
                  ...dados,
                  'id': profissionais.length + 1,
                  'ativo': true,
                });
              } else {
                final id = int.parse(
                  r.url.pathSegments[r.method == 'PATCH'
                      ? r.url.pathSegments.length - 2
                      : r.url.pathSegments.length - 1],
                );
                profissionais.firstWhere((p) => p['id'] == id).addAll(dados);
              }
              return json(estado(), r.method == 'POST' ? 201 : 200);
            }
            if (r.url.path.contains('/servicos')) {
              final dados = Map<String, Object?>.from(
                jsonDecode(r.body) as Map,
              );
              if (r.method == 'POST') {
                servicos.add({
                  ...dados,
                  'id': servicos.length + 1,
                  'ativo': true,
                });
              } else {
                final id = int.parse(
                  r.url.pathSegments[r.method == 'PATCH'
                      ? r.url.pathSegments.length - 2
                      : r.url.pathSegments.length - 1],
                );
                final s = servicos.firstWhere((s) => s['id'] == id);
                s.addAll(dados);
              }
              return json(estado(), r.method == 'POST' ? 201 : 200);
            }
            if (r.url.pathSegments.contains('atendimento')) {
              final dados = jsonDecode(r.body) as Map;
              final id = int.parse(r.url.pathSegments[2]);
              final a = agendamentos.firstWhere((a) => a['id'] == id);
              final marcas = Map<String, Object?>.from(
                a['horarios_reais'] as Map? ?? {},
              );
              final evento = dados['evento'] as String;
              if (r.url.pathSegments.last == 'desfazer') {
                marcas.remove(evento);
                a['status'] = {
                  'chegada': 'agendado',
                  'inicio': 'agendado',
                  'conclusao': 'em_atendimento',
                  'retirada': 'concluido',
                }[evento];
              } else if (!marcas.containsKey(evento)) {
                marcas[evento] = {
                  'instante_utc': DateTime.utc(
                    agora.year,
                    agora.month,
                    agora.day,
                    agora.hour + 3,
                    agora.minute,
                    agora.second,
                  ).toIso8601String(),
                  'horario_comercial': agora.toIso8601String(),
                };
                a['status'] = {
                  'chegada': 'agendado',
                  'inicio': 'em_atendimento',
                  'conclusao': 'concluido',
                  'retirada': 'concluido',
                }[evento];
              }
              a['horarios_reais'] = marcas;
              a['acompanhamento'] = true;
              return json(estado());
            }
            if (r.method == 'PATCH') {
              if (falharStatus) {
                return json({
                  'mensagem': 'Horário ocupado.',
                  'codigo': 'HORARIO_OCUPADO',
                }, 409);
              }
              final id = int.parse(
                r.url.pathSegments[r.url.pathSegments.length - 2],
              );
              final dados = jsonDecode(r.body) as Map;
              agendamentos.firstWhere((a) => a['id'] == id)['status'] =
                  dados['status'];
              return json(estado());
            }
            if (r.url.pathSegments.last == 'configuracao-agenda') {
              config = Map<String, Object?>.from(jsonDecode(r.body) as Map);
              return json(estado());
            }
            if (r.url.pathSegments.last == 'pets') {
              final dados = Map<String, Object?>.from(
                jsonDecode(r.body) as Map,
              );
              if (avisarDuplicidadePet &&
                  dados['confirmar_duplicado'] != true) {
                return json({
                  'mensagem': 'Cadastro duplicado.',
                  'codigo': 'CADASTRO_DUPLICADO',
                }, 409);
              }
              clientes.first['pets'] = <Object?>[
                ...clientes.first['pets'] as List,
                {...dados, 'id': 42, 'cliente_id': 1},
              ];
              if (adicionarPetConcorrente) {
                clientes.first['pets'] = <Object?>[
                  ...clientes.first['pets'] as List,
                  {...dados, 'id': 43, 'cliente_id': 1},
                ];
              }
              return json(estado(), 201, {
                'location': '/api/clientes/1/pets/42',
              });
            }
            final id = int.tryParse(r.url.pathSegments.last);
            if (r.method == 'DELETE') {
              if (falharExclusao) {
                return json({'mensagem': 'Não foi possível excluir.'}, 409);
              }
              agendamentos.removeWhere((a) => a['id'] == id);
            } else {
              final dados = jsonDecode(r.body) as Map<String, dynamic>;
              final petId = dados['pet_id'] as int;
              final novoId = id ?? 10;
              final anterior = agendamentos
                  .where((a) => a['id'] == novoId)
                  .firstOrNull;
              agendamentos.removeWhere((a) => a['id'] == novoId);
              agendamentos.add({
                ...?anterior,
                'acompanhamento': anterior?['acompanhamento'] ?? true,
                'observacoes': anterior?['observacoes'] ?? '',
                ...dados,
                'id': novoId,
                'status': anterior == null
                    ? 'agendado'
                    : anterior['status'] ?? 'agendado',
                'duracao_minutos':
                    anterior != null && anterior['servico'] == dados['servico']
                    ? (anterior['duracao_minutos'] ??
                          (dados['servico'] == 'Banho e Tosa' ? 120 : 60))
                    : servicos.firstWhere(
                        (s) => s['id'] == dados['servico_id'],
                      )['duracao_minutos'],
                'preco_centavos':
                    anterior != null && anterior['servico'] == dados['servico']
                    ? anterior['preco_centavos']
                    : servicos.firstWhere(
                        (s) => s['id'] == dados['servico_id'],
                      )['preco_centavos'],
                'pet_nome': petId == 1 ? 'Rex' : 'Luna',
                'cliente_nome': 'Ana Maria',
              });
            }
          }
          return json(estado());
        }),
      ),
    );
  }
  http.Response json(
    Object dados, [
    int status = 200,
    Map<String, String> cabecalhos = const {},
  ]) => http.Response(
    jsonEncode(dados),
    status,
    headers: {'content-type': 'application/json; charset=utf-8', ...cabecalhos},
  );

  Future<void> abrir(
    WidgetTester tester, {
    double largura = 430,
    double altura = 932,
    double escala = 1,
  }) async {
    tester.view.physicalSize = Size(largura * 2, altura * 2);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = escala;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await repo.iniciar();
    await repo.fotos.carregar();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captura,
        child: BanhoTosaApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  Future<void> dia(WidgetTester tester, String data) async {
    final alvo = find.byKey(ValueKey('dia_agenda_$data'));
    // Rola apenas a lista vertical, sem deslocar o PageView do calendário.
    await tester
        .state<ScrollableState>(rolagem)
        .position
        .ensureVisible(
          tester.renderObject(alvo),
          alignment: 0.5,
        );
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  Finder get rolagem => find
      .descendant(
        of: find.byKey(const ValueKey('rolagem_agenda')),
        matching: find.byType(Scrollable),
      )
      .first;
  Future<void> detalhes(WidgetTester tester, int id) async {
    final card = find.byKey(ValueKey('agendamento_$id'));
    await tester.scrollUntilVisible(card, 120, scrollable: rolagem);
    await tester.pumpAndSettle();
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Future<void> novaData(
    WidgetTester tester,
    String numero, {
    bool proximoMes = false,
  }) async {
    await tester.tap(find.text('Escolher data'));
    await tester.pumpAndSettle();
    final dialogo = find.byType(DatePickerDialog);
    final local = MaterialLocalizations.of(tester.element(dialogo));
    if (proximoMes) {
      await tester.tap(
        find.descendant(
          of: dialogo,
          matching: find.byTooltip(local.nextMonthTooltip),
        ),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(of: dialogo, matching: find.text(numero)).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, local.okButtonLabel));
    await tester.pumpAndSettle();
  }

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
  late CenarioAgenda c;
  setUp(() => c = CenarioAgenda());
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  test(
    'agrupamento usa componentes da data e não altera a ordem original',
    () async {
      await c.repo.iniciar();
      final antes = c.repo.agendamentos.map((a) => a.id).toList();
      final grupos = agruparAgenda(c.repo.agendamentos);
      expect(grupos[DateTime.utc(2030, 5, 20)]!.map((a) => a.id), [1, 2]);
      expect(grupos[DateTime.utc(2030, 5, 21)]!.single.id, 3);
      expect(
        diaAgenda(DateTime(2030, 5, 20, 23, 59)),
        DateTime.utc(2030, 5, 20),
      );
      expect(c.repo.agendamentos.map((a) => a.id), antes);
    },
  );

  testWidgets(
    'semana em português mostra marcadores e apenas os horários do dia',
    (tester) async {
      final semantica = tester.ensureSemantics();
      try {
        await c.abrir(tester);
        expect(find.text('Maio de 2030'), findsOneWidget);
        expect(
          tester
              .widgetList<AgendamentoTile>(find.byType(AgendamentoTile))
              .map((w) => w.agendamento.id),
          [1, 2],
        );
        expect(
          find.byKey(const ValueKey('marcador_agenda_2030-05-20')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp('2 agendamentos')), findsOneWidget);
        await c.dia(tester, '2030-05-21');
        expect(find.byKey(const ValueKey('agendamento_3')), findsOneWidget);
        expect(find.byKey(const ValueKey('agendamento_1')), findsNothing);
        await c.dia(tester, '2030-05-22');
        expect(find.text('Nenhum agendamento neste dia.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('marcador_agenda_2030-05-22')),
          findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      } finally {
        semantica.dispose();
      }
    },
  );

  testWidgets('navegação de mês trata dia 31 e Hoje retorna à data comercial', (
    tester,
  ) async {
    c.agora = DateTime(2030, 1, 31, 10);
    await c.abrir(tester);
    await tester.tap(find.text('Abrir calendário'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Próximo mês'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
          .selecionado,
      DateTime.utc(2030, 2, 28),
    );
    expect(find.text('Fevereiro de 2030'), findsOneWidget);
    await tester.tap(find.text('Hoje'));
    await tester.pumpAndSettle();
    expect(find.text('Janeiro de 2030'), findsOneWidget);
    expect(
      tester
          .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
          .selecionado,
      DateTime.utc(2030, 1, 31),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('semana ocupa uma faixa e o mês recolhe ao escolher outra data', (
    tester,
  ) async {
    await c.abrir(tester);
    CalendarioAgenda calendario() =>
        tester.widget<CalendarioAgenda>(find.byType(CalendarioAgenda));
    expect(calendario().mesCompleto, isFalse);
    for (final numero in [19, 20, 21, 22, 23, 24, 25]) {
      expect(
        find.byKey(ValueKey('dia_agenda_2030-05-$numero')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('dia_agenda_2030-05-01')), findsNothing);
    final alturaSemanal = tester.getSize(find.byType(CalendarioAgenda)).height;
    await c.dia(tester, '2030-05-21');
    await tester.tap(find.text('Abrir calendário'));
    await tester.pumpAndSettle();
    expect(calendario().mesCompleto, isTrue);
    expect(calendario().selecionado, DateTime.utc(2030, 5, 21));
    expect(
      tester.getSize(find.byType(CalendarioAgenda)).height,
      greaterThan(alturaSemanal + 150),
    );
    await tester.tap(find.text('Recolher calendário'));
    await tester.pumpAndSettle();
    expect(calendario().selecionado, DateTime.utc(2030, 5, 21));
    expect(calendario().mesCompleto, isFalse);
    await tester.tap(find.text('Abrir calendário'));
    await tester.pumpAndSettle();
    await c.dia(tester, '2030-05-30');
    expect(calendario().mesCompleto, isFalse);
    expect(calendario().selecionado, DateTime.utc(2030, 5, 30));
    // A semana inclui o sábado do mês seguinte e ele continua selecionável.
    await c.dia(tester, '2030-06-01');
    expect(calendario().selecionado, DateTime.utc(2030, 6, 1));
    expect(find.text('Junho de 2030'), findsOneWidget);
    await tester.tap(find.text('Hoje'));
    await tester.pumpAndSettle();
    expect(calendario().mesCompleto, isFalse);
    expect(calendario().selecionado, DateTime.utc(2030, 5, 20));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('setas e deslize mudam sete dias, inclusive na virada do ano', (
    tester,
  ) async {
    c.agora = DateTime(2030, 12, 30, 10);
    await c.abrir(tester);
    DateTime selecionado() => tester
        .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
        .selecionado;
    await tester.tap(find.byTooltip('Próxima semana'));
    await tester.pumpAndSettle();
    expect(selecionado(), DateTime.utc(2031, 1, 6));
    expect(find.text('Janeiro de 2031'), findsOneWidget);
    await tester.tap(find.byTooltip('Semana anterior'));
    await tester.pumpAndSettle();
    expect(selecionado(), DateTime.utc(2030, 12, 30));
    await tester.drag(
      find.byKey(const ValueKey('calendario_agenda')),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(selecionado(), DateTime.utc(2031, 1, 6));
    await tester.tap(find.text('Hoje'));
    await tester.pumpAndSettle();
    expect(selecionado(), DateTime.utc(2030, 12, 30));
    expect(find.byKey(const ValueKey('dia_agenda_2031-01-01')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('trocar de aba e atualizar dados preserva o dia e a visão', (
    tester,
  ) async {
    await c.abrir(tester);
    await c.dia(tester, '2030-05-21');
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).first);
    await tester.pumpAndSettle();
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
          .selecionado,
      DateTime.utc(2030, 5, 21),
    );
    expect(find.byKey(const ValueKey('agendamento_3')), findsOneWidget);
    expect(
      tester
          .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
          .mesCompleto,
      isFalse,
    );
    await tester.tap(find.text('Abrir calendário'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).first);
    await tester.pumpAndSettle();
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    final calendario = tester.widget<CalendarioAgenda>(
      find.byType(CalendarioAgenda),
    );
    expect(calendario.mesCompleto, isTrue);
    expect(calendario.selecionado, DateTime.utc(2030, 5, 21));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'novo agendamento recebe o dia escolhido e acompanha mudança de data ao salvar',
    (tester) async {
      await c.abrir(tester);
      await c.dia(tester, '2030-05-21');
      await tester.tap(find.text('Novo Agendamento'));
      await tester.pumpAndSettle();
      expect(find.text('Data: 21/05/2030'), findsOneWidget);
      expect(
        tester
            .widget<NovoAgendamentoScreen>(find.byType(NovoAgendamentoScreen))
            .dataInicial,
        DateTime.utc(2030, 5, 21),
      );
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rex (Ana Maria)').last);
      await tester.pumpAndSettle();
      await c.novaData(tester, '22');
      await tester.tap(find.text('Confirmar Agendamento'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
            .selecionado,
        DateTime.utc(2030, 5, 22),
      );
      expect(find.byKey(const ValueKey('agendamento_10')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('marcador_agenda_2030-05-22')),
        findsOneWidget,
      );
      expect(c.gravacoes.single.method, 'POST');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('ficha mostra dados do pet e edição acompanha o mês de destino', (
    tester,
  ) async {
    await c.abrir(tester);
    await c.detalhes(tester, 1);
    expect(find.byType(DetalhesAgendamento), findsOneWidget);
    expect(find.text('Poodle'), findsOneWidget);
    expect(find.text('Pequeno'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Editar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Editar'));
    await tester.pumpAndSettle();
    await c.novaData(tester, '4', proximoMes: true);
    await tester.tap(find.text('Salvar Alterações'));
    await tester.pumpAndSettle();
    expect(c.gravacoes.single.method, 'PUT');
    expect(
      tester
          .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
          .selecionado,
      DateTime.utc(2030, 6, 4),
    );
    expect(find.text('Junho de 2030'), findsOneWidget);
    expect(find.byKey(const ValueKey('agendamento_1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'exclusão pode ser cancelada; falha preserva agenda; sucesso atualiza lista',
    (tester) async {
      await c.abrir(tester);
      Future<void> pedirExclusao() async {
        await c.detalhes(tester, 1);
        await tester.ensureVisible(find.widgetWithText(TextButton, 'Excluir'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
        await tester.pumpAndSettle();
      }

      await pedirExclusao();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(c.gravacoes, isEmpty);
      c.falharExclusao = true;
      await pedirExclusao();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(c.repo.agendamentos.any((a) => a.id == 1), isTrue);
      c.falharExclusao = false;
      await pedirExclusao();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(c.repo.agendamentos.any((a) => a.id == 1), isFalse);
      expect(find.byKey(const ValueKey('agendamento_1')), findsNothing);
      expect(find.byKey(const ValueKey('agendamento_2')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('marcador_agenda_2030-05-20')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'histórico continua consultável e novo agendamento passado recebe orientação',
    (tester) async {
      await c.abrir(tester);
      await c.dia(tester, '2030-05-19');
      expect(find.byKey(const ValueKey('agendamento_4')), findsOneWidget);
      await tester.tap(find.text('Novo Agendamento'));
      await tester.pumpAndSettle();
      expect(
        find.text('Escolha hoje ou uma data futura para agendar.'),
        findsOneWidget,
      );
      expect(find.byType(NovoAgendamentoScreen), findsNothing);
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'consulta offline mantém calendário e ficha sem ações de gravação',
    (tester) async {
      await c.abrir(tester);
      c.conectado = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(c.repo.offline, isTrue);
      await c.detalhes(tester, 1);
      expect(find.text('Poodle'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Editar'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Excluir'), findsNothing);
      await tester.tap(find.byTooltip('Fechar detalhes'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNull,
      );
      expect(find.textContaining('Consulta offline'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('fim do dia não oferece um novo horário já passado', (
    tester,
  ) async {
    c.agora = DateTime(2030, 5, 20, 23, 59, 30);
    await c.abrir(tester);
    await tester.tap(find.text('Novo Agendamento'));
    await tester.pumpAndSettle();
    expect(
      find.text('Não há mais horários futuros neste dia. Escolha outra data.'),
      findsOneWidget,
    );
    expect(find.byType(NovoAgendamentoScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (largura, escala) in [(430.0, 1.0), (320.0, 1.6)]) {
    testWidgets('agenda e ficha cabem em largura $largura com texto $escala', (
      tester,
    ) async {
      final sombrasDesabilitadas = debugDisableShadows;
      if (pastaCapturas.isNotEmpty) debugDisableShadows = false;
      try {
        await c.abrir(
          tester,
          largura: largura,
          altura: largura == 430 ? 932 : 720,
          escala: escala,
        );
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'semana-${largura.toInt()}');
        await tester.tap(find.text('Abrir calendário'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'mes-${largura.toInt()}');
        await tester.ensureVisible(find.text('Recolher calendário'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Recolher calendário'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await c.detalhes(tester, 1);
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'detalhes-${largura.toInt()}');
        await tester.pumpWidget(const SizedBox());
      } finally {
        debugDisableShadows = sombrasDesabilitadas;
      }
    });
  }
}
