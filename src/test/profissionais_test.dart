import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/models/agendamento.dart';
import 'package:petshop_app/models/configuracao_agenda.dart';
import 'package:petshop_app/models/profissional.dart';
import 'package:petshop_app/models/servico.dart';
import 'package:petshop_app/models/status_agendamento.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/screens/profissionais_screen.dart';
import 'package:petshop_app/utils/horarios_agenda.dart';
import 'package:petshop_app/widgets/calendario_agenda.dart';

import 'agenda_screen_test.dart' show CenarioAgenda, pastaCapturas;
import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

Finder seletor(String nome) =>
    find.widgetWithText(DropdownButtonFormField<String>, nome);
DropdownButton<String> menu(WidgetTester tester, String nome) =>
    tester.widget<DropdownButton<String>>(
      find.descendant(
        of: seletor(nome),
        matching: find.byType(DropdownButton<String>),
      ),
    );
Future<void> escolher(WidgetTester tester, String nome, String texto) async {
  await tocar(tester, seletor(nome));
  await tocar(tester, find.text(texto).last);
}

Future<void> pet(WidgetTester tester, String nome) async {
  await tocar(tester, find.byType(DropdownButtonFormField<int>));
  await tocar(tester, find.text(nome).last);
}

Future<void> profissionais(WidgetTester tester) async {
  await tocar(tester, find.byTooltip('Mais opções'));
  await tocar(tester, find.text('Profissionais'));
}

Finder acao(int id, String texto) => find.descendant(
  of: find.byKey(ValueKey('profissional_$id')),
  matching: find.text(texto),
);
Future<void> nome(WidgetTester tester, String texto) async {
  final campo = find.byKey(const ValueKey('nome_profissional'));
  await tester.ensureVisible(campo);
  await tester.enterText(campo, texto);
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
      for (final arquivo
          in familia == 'Roboto'
              ? ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']
              : ['materialicons-regular.otf']) {
        loader.addFont(
          File('$sdk/bin/cache/artifacts/material_fonts/$arquivo')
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

  test('disponibilidade considera profissional, pet, término, cancelamento e legado global', () {
    const servico = Servico(id: 1, nome: 'Banho', duracaoMinutos: 60);
    Agendamento a({
      int? profissional = 1,
      int pet = 1,
      StatusAgendamento status = StatusAgendamento.agendado,
    }) => Agendamento(
      id: 1,
      petId: pet,
      profissionalId: profissional,
      clienteNome: 'Ana',
      petNome: 'Rex',
      dataHora: DateTime(2030, 5, 20, 9),
      servico: 'Banho',
      servicoId: 1,
      duracaoMinutos: 90,
      status: status,
    );
    String? validar(
      Agendamento reservado,
      int? profissional,
      int pet,
      int hora,
      int minuto,
    ) => erroHorarioAgenda(
      inicio: DateTime(2030, 5, 20, hora, minuto),
      servico: servico,
      config: const ConfiguracaoAgenda(),
      agendamentos: [reservado],
      agora: DateTime(2030, 5, 20, 7),
      profissionalId: profissional,
      petId: pet,
    );
    expect(validar(a(), 1, 2, 9, 30), contains('intervalo'));
    expect(validar(a(), 2, 1, 9, 30), contains('intervalo'));
    expect(validar(a(), 2, 2, 9, 30), isNull);
    expect(validar(a(), 1, 1, 10, 30), isNull);
    expect(validar(a(profissional: null), 2, 2, 9, 30), contains('intervalo'));
    expect(
      validar(a(status: StatusAgendamento.cancelado), 1, 1, 9, 30),
      isNull,
    );
    final historico = a(profissional: null);
    expect(
      erroHorarioAgenda(
        inicio: historico.dataHora,
        servico: servico,
        config: const ConfiguracaoAgenda(),
        agendamentos: [historico],
        agora: DateTime(2040),
        anterior: historico,
        profissionalId: 2,
        petId: 1,
      ),
      isNull,
    );
    expect(validarNomeProfissional('  '), isNotNull);
    expect(validarNomeProfissional('a' * 121), isNotNull);
    expect(validarNomeProfissional('João da Silva'), isNull);
  });

  testWidgets(
    'cadastro, edição e ativação/desativação preservam identificador e vínculos',
    (tester) async {
      await c.abrir(tester);
      await profissionais(tester);
      await tocar(tester, find.text('Cadastrar profissional'));
      await nome(tester, '  João   da Silva  ');
      await tocar(tester, find.text('Salvar profissional'));
      expect(c.repo.profissionais.last.nome, 'João da Silva');
      final id = c.repo.profissionais.last.id;
      await tocar(tester, acao(id, 'Editar'));
      await nome(tester, 'João Souza');
      await tocar(tester, find.text('Salvar profissional'));
      expect(c.repo.profissionais.last.id, id);
      await tocar(tester, acao(id, 'Desativar'));
      await tocar(tester, find.text('Voltar'));
      expect(c.repo.profissionais.last.ativo, isTrue);
      await tocar(tester, acao(id, 'Desativar'));
      await tocar(tester, find.widgetWithText(TextButton, 'Desativar').last);
      expect(c.repo.profissionais.last.ativo, isFalse);
      expect(c.repo.agendamentos.length, 4);
      await tocar(tester, acao(id, 'Ativar'));
      expect(find.text('Ativar profissional?'), findsOneWidget);
      await tocar(tester, find.widgetWithText(TextButton, 'Ativar').last);
      expect(c.repo.profissionais.last.ativo, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('nome obrigatório, contador, descarte e reversão de alterações', (
    tester,
  ) async {
    await c.abrir(tester);
    await profissionais(tester);
    await tocar(tester, find.text('Cadastrar profissional'));
    await tocar(tester, find.text('Salvar profissional'));
    expect(find.text('Informe o nome do profissional.'), findsOneWidget);
    expect(c.gravacoes, isEmpty);
    await nome(tester, 'a' * 96);
    expect(find.text('96/120'), findsOneWidget);
    await nome(tester, 'a' * 121);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('nome_profissional')),
          )
          .controller!
          .text
          .length,
      120,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Descartar alterações?'), findsOneWidget);
    await tocar(tester, find.text('Continuar editando'));
    expect(find.byType(ProfissionalFormScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Descartar'));
    await tocar(tester, acao(1, 'Editar'));
    await nome(tester, 'Ana Souza');
    await nome(tester, 'Ana Profissional');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Descartar alterações?'), findsNothing);
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'único ativo é selecionado ao abrir sem gerar alterações não salvas',
    (tester) async {
      await c.abrir(tester);
      await tocar(tester, find.text('Novo Agendamento'));
      expect(menu(tester, 'Profissional').value, '1');
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Descartar alterações?'), findsNothing);
      expect(find.byType(NovoAgendamentoScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'múltiplos ativos exigem escolha e a seleção participa do descarte',
    (tester) async {
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      await c.abrir(tester);
      await tocar(tester, find.text('Novo Agendamento'));
      expect(menu(tester, 'Profissional').value, isNull);
      await escolher(tester, 'Profissional', 'Bruno');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar alterações?'), findsOneWidget);
      await tocar(tester, find.text('Continuar editando'));
      expect(menu(tester, 'Profissional').value, '2');
      await pet(tester, 'Rex (Ana Maria)');
      await tocar(tester, find.text('Confirmar Agendamento'));
      expect(c.repo.agendamentos.last.profissionalId, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'nenhum ativo oferece acesso ao cadastro e permite retornar para agendar',
    (tester) async {
      c.profissionais.clear();
      await c.abrir(tester);
      await tocar(tester, find.text('Novo Agendamento'));
      expect(
        find.text('Cadastre ou ative um profissional para novos agendamentos.'),
        findsOneWidget,
      );
      await tocar(tester, find.text('Profissionais'));
      await tocar(tester, find.text('Cadastrar profissional'));
      await nome(tester, 'Ana Souza');
      await tocar(tester, find.text('Salvar profissional'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tocar(tester, find.byType(BackButton));
      expect(menu(tester, 'Profissional').value, '1');
      await pet(tester, 'Rex (Ana Maria)');
      await tocar(tester, find.text('Confirmar Agendamento'));
      expect(c.repo.agendamentos.last.profissionalId, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'inativo vinculado permanece na edição sem entrar em novas seleções',
    (tester) async {
      c.profissionais.first['ativo'] = false;
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      c.agendamentos.firstWhere((a) => a['id'] == 1).addAll({
        'profissional_id': 1,
        'preco_centavos': 4590,
      });
      await c.abrir(tester);
      await tocar(tester, find.text('Novo Agendamento'));
      expect(menu(tester, 'Profissional').items!.map((i) => i.value), ['2']);
      await tocar(tester, find.byType(BackButton));
      await c.detalhes(tester, 1);
      expect(find.text('Ana Profissional'), findsOneWidget);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(menu(tester, 'Profissional').value, '1');
      expect(find.text('Ana Profissional (inativo)'), findsOneWidget);
      await tocar(tester, find.text('Salvar Alterações'));
      final a = c.repo.agendamentos.firstWhere((a) => a.id == 1);
      expect(a.profissionalId, 1);
      expect(a.precoCentavos, 4590);
      expect(a.duracaoMinutos, 60);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'selecionar profissional e pet recalcula os horários e trocar serviço aplica duração',
    (tester) async {
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      c.agendamentos.clear();
      c.agendamentos.addAll([
        {
          'id': 1,
          'pet_id': 1,
          'profissional_id': 1,
          'pet_nome': 'Rex',
          'cliente_nome': 'Ana Maria',
          'servico': 'Banho',
          'servico_id': 1,
          'data_hora': '2030-05-20T12:00:00.000',
          'duracao_minutos': 60,
        },
        {
          'id': 2,
          'pet_id': 2,
          'profissional_id': 2,
          'pet_nome': 'Luna',
          'cliente_nome': 'Ana Maria',
          'servico': 'Banho',
          'servico_id': 1,
          'data_hora': '2030-05-20T13:00:00.000',
          'duracao_minutos': 60,
        },
      ]);
      await c.abrir(tester);
      await tocar(tester, find.text('Novo Agendamento'));
      Set<int> horas() => tester
          .widget<DropdownButton<DateTime>>(
            find.descendant(
              of: find.byType(DropdownButtonFormField<DateTime>),
              matching: find.byType(DropdownButton<DateTime>),
            ),
          )
          .items!
          .map((i) => i.value!)
          .where((v) => v.minute == 0)
          .map((v) => v.hour)
          .toSet();
      await escolher(tester, 'Profissional', 'Ana Profissional');
      await pet(tester, 'Luna (Ana Maria)');
      expect(horas().contains(12), isFalse);
      expect(horas().contains(13), isFalse);
      await escolher(tester, 'Profissional', 'Bruno');
      expect(horas().contains(12), isTrue);
      await pet(tester, 'Rex (Ana Maria)');
      expect(horas().contains(12), isFalse);
      await escolher(tester, 'Profissional', 'Ana Profissional');
      expect(horas().contains(13), isTrue);
      await escolher(tester, 'Serviço', 'Banho e Tosa');
      expect(horas().contains(11), isFalse);
      expect(horas().contains(13), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'filtro mantém data e visão e afeta lista, contagem, calendário e consulta offline',
    (tester) async {
      c.profissionais.addAll([
        {'id': 2, 'nome': 'Bruno', 'ativo': false},
        {'id': 3, 'nome': 'Inativo sem registros', 'ativo': false},
      ]);
      c.agendamentos.firstWhere((a) => a['id'] == 1)['profissional_id'] = 1;
      c.agendamentos.firstWhere((a) => a['id'] == 2)['profissional_id'] = 2;
      c.agendamentos.firstWhere((a) => a['id'] == 3)['profissional_id'] = 1;
      await c.abrir(tester);
      expect(menu(tester, 'Profissional').value, 'todos');
      expect(menu(tester, 'Profissional').items!.map((i) => i.value), [
        'todos',
        '1',
        '2',
      ]);
      await escolher(tester, 'Profissional', 'Ana Profissional');
      expect(find.text('1 atendimento'), findsOneWidget);
      var calendario = tester.widget<CalendarioAgenda>(
        find.byType(CalendarioAgenda),
      );
      final selecionado = calendario.selecionado;
      expect(calendario.dias.keys.toSet(), {
        DateTime.utc(2030, 5, 20),
        DateTime.utc(2030, 5, 21),
      });
      expect(find.byKey(const ValueKey('agendamento_2')), findsNothing);
      await tocar(tester, find.text('Abrir calendário'));
      await escolher(tester, 'Profissional', 'Bruno (inativo)');
      calendario = tester.widget<CalendarioAgenda>(
        find.byType(CalendarioAgenda),
      );
      expect(calendario.selecionado, selecionado);
      expect(calendario.mesCompleto, isTrue);
      expect(calendario.dias.keys.toSet(), {DateTime.utc(2030, 5, 20)});
      await tocar(tester, find.text('Recolher calendário'));
      expect(find.text('Profissional: Bruno'), findsOneWidget);
      c.conectado = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(menu(tester, 'Profissional').value, '2');
      expect(find.text('Profissional: Bruno'), findsOneWidget);
      c.conectado = true;
      c.agora = DateTime(2030, 5, 21, 10);
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
            .selecionado,
        selecionado,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'legado sem responsável continua editável e pode receber profissional',
    (tester) async {
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      expect(find.text('Sem profissional definido'), findsAtLeastNWidgets(1));
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(menu(tester, 'Profissional').value, 'sem');
      await tocar(tester, find.text('Salvar Alterações'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).profissionalId,
        isNull,
      );
      await c.detalhes(tester, 1);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      await escolher(tester, 'Profissional', 'Ana Profissional');
      await tocar(tester, find.text('Salvar Alterações'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).profissionalId,
        1,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'consulta de profissionais offline bloqueia gravações com explicação',
    (tester) async {
      await c.abrir(tester);
      c.conectado = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      await profissionais(tester);
      expect(find.text('Ana Profissional'), findsOneWidget);
      await tocar(tester, find.text('Cadastrar profissional'));
      expect(
        find.textContaining('Sem conexão. Os dados salvos'),
        findsOneWidget,
      );
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('cache antigo mantém lista vazia e vínculo nulo; cache atual preserva profissionais e preços', () async {
    final local = MemoriaLocal();
    final antigo = {...c.estado()}..remove('profissionais');
    local.caches[c.repo.api.baseUrl] = antigo;
    AppRepository criar() => AppRepository(
      local: local,
      fotos: fotosTeste(),
      galeria: GaleriaTeste(),
      api: ApiClient(
        baseUrl: c.repo.api.baseUrl,
        client: MockClient((_) async => throw http.ClientException('Sem rede')),
      ),
    );
    final repoAntigo = criar();
    await repoAntigo.iniciar();
    expect(repoAntigo.profissionais, isEmpty);
    expect(
      repoAntigo.agendamentos.every((a) => a.profissionalId == null),
      isTrue,
    );
    await repoAntigo.fechar();
    repoAntigo.dispose();
    local.caches[c.repo.api.baseUrl] = c.estado();
    c.agendamentos.first['profissional_id'] = 1;
    c.agendamentos.first['preco_centavos'] = 4590;
    final reaberto = criar();
    await reaberto.iniciar();
    expect(reaberto.offline, isTrue);
    expect(reaberto.podeGravar, isFalse);
    expect(reaberto.profissionais.single.id, 1);
    expect(reaberto.agendamentos.first.profissionalId, 1);
    expect(reaberto.agendamentos.first.precoCentavos, 4590);
    await reaberto.fechar();
    reaberto.dispose();
  });

  for (final (largura, escala) in [(430.0, 1.0), (320.0, 2.0)]) {
    testWidgets(
      'profissionais e agendamento cabem em largura $largura com texto $escala',
      (tester) async {
        await c.abrir(tester, largura: largura, altura: 640, escala: escala);
        await profissionais(tester);
        await tocar(tester, acao(1, 'Editar'));
        await nome(tester, 'Ana Souza Profissional');
        await c.fotografar(tester, 'profissional-$largura-$escala');
        await tocar(tester, find.text('Salvar profissional'));
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await tocar(tester, find.byType(BackButton));
        await c.fotografar(tester, 'agenda-profissionais-$largura-$escala');
        await tocar(tester, find.text('Novo Agendamento'));
        await pet(tester, 'Rex (Ana Maria)');
        expect(menu(tester, 'Profissional').value, '1');
        await tester.ensureVisible(seletor('Profissional'));
        await tester.pumpAndSettle();
        await c.fotografar(tester, 'agendamento-profissional-$largura-$escala');
        await tocar(tester, find.text('Confirmar Agendamento'));
        expect(c.repo.agendamentos.last.profissionalId, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
