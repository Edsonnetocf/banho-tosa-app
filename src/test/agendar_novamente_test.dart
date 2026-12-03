import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/models/status_agendamento.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/widgets/calendario_agenda.dart';

import 'agenda_screen_test.dart' show CenarioAgenda, pastaCapturas;
import 'melhorias_telas_test.dart' show tocar, historico;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (pastaCapturas.isEmpty || sdk == null) return;
    for (final familia in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(familia);
      for (final nome
          in familia == 'Roboto'
              ? ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']
              : ['materialicons-regular.otf']) {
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
  Map<String, Object?> origem() =>
      c.agendamentos.firstWhere((a) => a['id'] == 1);
  DropdownButton<T> campo<T>(WidgetTester tester, String titulo) =>
      tester.widget<DropdownButton<T>>(
        find.descendant(
          of: find.widgetWithText(DropdownButtonFormField<T>, titulo),
          matching: find.byType(DropdownButton<T>),
        ),
      );
  Future<void> escolher(
    WidgetTester tester,
    String titulo,
    String texto,
  ) async {
    await tocar(
      tester,
      find.widgetWithText(DropdownButtonFormField<String>, titulo),
    );
    await tocar(tester, find.text(texto).last);
  }

  Future<void> repetir(WidgetTester tester) async {
    await c.detalhes(tester, 1);
    await tocar(tester, find.byKey(const ValueKey('agendar_novamente')));
  }

  setUp(() {
    c = CenarioAgenda();
    origem().addAll({
      'profissional_id': 1,
      'profissional_nome': 'Ana Profissional',
      'duracao_minutos': 60,
      'preco_centavos': 4590,
      'status': 'concluido',
      'observacoes':
          'Observação exclusiva da visita antiga.\nTutor trouxe toalha.',
      'acompanhamento': true,
      'horarios_reais': {
        for (final evento in ['chegada', 'inicio', 'conclusao', 'retirada'])
          evento: {
            'instante_utc': '2030-05-20T12:00:00.000Z',
            'horario_comercial': '2030-05-20T09:00:00.000',
          },
      },
    });
    (c.clientes.first['pets'] as List).first['cuidados'] =
        'Cuidado com as patas.';
    (c.clientes.first['pets'] as List).first['preferencias'] = 'Tosa baixa.';
  });
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  for (final status in ['concluido', 'cancelado']) {
    testWidgets(
      '$status: cria outro ID com valores atuais e preserva integralmente a origem',
      (tester) async {
        origem()['status'] = status;
        if (status == 'cancelado') {
          origem()['horarios_reais'] = {
            'chegada': (origem()['horarios_reais'] as Map)['chegada'],
          };
        }
        c.servicos.first.addAll({
          'nome': 'Banho especial',
          'duracao_minutos': 90,
          'preco_centavos': 8500,
        });
        final antes = jsonDecode(jsonEncode(origem()));
        await c.abrir(tester);
        await repetir(tester);
        expect(find.text('Novo Agendamento'), findsOneWidget);
        final formulario = tester.widget<NovoAgendamentoScreen>(
          find.byType(NovoAgendamentoScreen),
        );
        expect(formulario.agendamento, isNull);
        expect(campo<int>(tester, 'Cliente / Pet').value, 1);
        expect(campo<String>(tester, 'Serviço').value, '1');
        expect(campo<String>(tester, 'Profissional').value, '1');
        expect(find.text('Preço previsto: R\$ 85,00'), findsOneWidget);
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField))
              .controller!
              .text,
          '',
        );
        expect(c.gravacoes, isEmpty);
        expect(c.repo.agendamentos.length, 4);
        await c.novaData(tester, '22');
        await tocar(tester, find.text('Confirmar Agendamento'));
        expect(c.gravacoes.single.method, 'POST');
        expect(c.gravacoes.single.url.path, '/api/agendamentos');
        final corpo = jsonDecode(c.gravacoes.single.body) as Map;
        expect(corpo['servico'], 'Banho especial');
        expect(corpo['servico_id'], 1);
        expect(corpo['observacoes'], '');
        for (final chave in [
          'id',
          'status',
          'horarios_reais',
          'duracao_minutos',
          'preco_centavos',
        ]) {
          expect(corpo.containsKey(chave), isFalse);
        }
        final novo = c.repo.agendamentos.firstWhere((a) => a.id == 10);
        expect(novo.status, StatusAgendamento.agendado);
        expect(novo.horariosReais, isEmpty);
        expect(novo.observacoes, '');
        expect(novo.servico, 'Banho especial');
        expect(novo.duracaoMinutos, 90);
        expect(novo.precoCentavos, 8500);
        expect(novo.petId, 1);
        expect(novo.profissionalId, 1);
        expect(origem(), antes);
        expect(c.repo.agendamentos.length, 5);
        expect(
          tester
              .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
              .selecionado,
          DateTime.utc(2030, 5, 22),
        );
        expect(find.byKey(const ValueKey('agendamento_10')), findsOneWidget);
        expect(
          c.repo.clientes.single.pets.first.cuidados,
          'Cuidado com as patas.',
        );
        expect(c.repo.clientes.single.pets.first.preferencias, 'Tosa baixa.');
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final indisponivel in ['inativo', 'ausente', 'legado']) {
    testWidgets(
      '$indisponivel: exige escolha explícita sem associar por nome ou outra opção ativa',
      (tester) async {
        if (indisponivel == 'inativo') {
          c.servicos.first['ativo'] = false;
          c.profissionais.first['ativo'] = false;
          c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
        } else if (indisponivel == 'ausente') {
          origem().addAll({'servico_id': 999, 'profissional_id': 999});
        } else {
          origem().remove('servico_id');
          origem().remove('profissional_id');
        }
        await c.abrir(tester);
        await repetir(tester);
        expect(campo<String>(tester, 'Serviço').value, isNull);
        expect(campo<String>(tester, 'Profissional').value, isNull);
        expect(
          find.textContaining(
            indisponivel == 'legado'
                ? 'não tem identificador de serviço'
                : 'serviço anterior está indisponível',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            indisponivel == 'legado'
                ? 'não tem profissional definido'
                : 'profissional anterior está indisponível',
          ),
          findsOneWidget,
        );
        await tocar(tester, find.text('Confirmar Agendamento'));
        expect(c.gravacoes, isEmpty);
        // Escolher é uma alteração do usuário, mesmo quando resta uma única opção.
        await escolher(
          tester,
          'Profissional',
          indisponivel == 'inativo' ? 'Bruno' : 'Ana Profissional',
        );
        await escolher(tester, 'Serviço', 'Tosa');
        expect(campo<String>(tester, 'Serviço').value, '2');
        await tocar(tester, find.text('Confirmar Agendamento'));
        final novo = c.repo.agendamentos.firstWhere((a) => a.id == 10);
        expect(novo.servicoId, 2);
        expect(novo.profissionalId, indisponivel == 'inativo' ? 2 : 1);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'pet ausente bloqueia com explicação e mantém a ficha consultável',
    (tester) async {
      (c.clientes.first['pets'] as List).removeWhere((p) => p['id'] == 1);
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      await tocar(tester, find.byKey(const ValueKey('agendar_novamente')));
      expect(
        find.textContaining('Este pet não está mais disponível'),
        findsOneWidget,
      );
      expect(find.byType(NovoAgendamentoScreen), findsNothing);
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'preenchimento inicial não é alteração; editar, reverter e descartar não cria registro',
    (tester) async {
      await c.abrir(tester);
      await repetir(tester);
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Descartar alterações?'), findsNothing);
      await repetir(tester);
      await escolher(tester, 'Serviço', 'Tosa');
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Descartar alterações?'), findsOneWidget);
      await tocar(tester, find.text('Continuar editando'));
      await escolher(tester, 'Serviço', 'Banho');
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Descartar alterações?'), findsNothing);
      await repetir(tester);
      await tester.enterText(find.byType(TextFormField), 'Outra visita.');
      await tocar(tester, find.byType(BackButton));
      await tocar(tester, find.text('Descartar'));
      expect(c.gravacoes, isEmpty);
      expect(c.repo.agendamentos.length, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'horário inicial usa relógio comercial atual, inclusive na virada do dia',
    (tester) async {
      c.agora = DateTime(2030, 5, 20, 23, 59, 30);
      await c.abrir(tester);
      await repetir(tester);
      expect(find.text('Data: 21/05/2030'), findsOneWidget);
      expect(
        campo<DateTime>(tester, 'Horário disponível').value,
        DateTime.utc(2030, 5, 21, 8),
      );
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Descartar alterações?'), findsNothing);
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final conflito in ['pet', 'profissional']) {
    testWidgets(
      'nova duração considera conflito por $conflito e recusa escolha sobreposta',
      (tester) async {
        c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
        c.servicos.first['duracao_minutos'] = 90;
        c.agendamentos.add({
          'id': 11,
          'pet_id': conflito == 'pet' ? 1 : 2,
          'profissional_id': conflito == 'pet' ? 2 : 1,
          'cliente_nome': 'Ana Maria',
          'pet_nome': conflito == 'pet' ? 'Rex' : 'Luna',
          'servico': 'Tosa',
          'servico_id': 2,
          'data_hora': '2030-05-20T11:00:00.000',
          'duracao_minutos': 60,
        });
        await c.abrir(tester);
        await repetir(tester);
        expect(
          campo<DateTime>(tester, 'Horário disponível').value,
          DateTime.utc(2030, 5, 20, 12),
        );
        final form = find.byType(DropdownButtonFormField<DateTime>);
        tester.widget<DropdownButtonFormField<DateTime>>(form).onChanged!(
          DateTime.utc(2030, 5, 20, 10, 30),
        );
        await tester.pumpAndSettle();
        await tocar(tester, find.text('Confirmar Agendamento'));
        expect(
          find.text('Já existe um agendamento nesse intervalo de horário.'),
          findsOneWidget,
        );
        expect(c.gravacoes, isEmpty);
        tester.widget<DropdownButtonFormField<DateTime>>(form).onChanged!(
          DateTime.utc(2030, 5, 20, 12),
        );
        await tester.pumpAndSettle();
        await tocar(tester, find.text('Confirmar Agendamento'));
        expect(c.gravacoes.single.method, 'POST');
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('relógio avançou: não cria agendamento que ficou no passado', (
    tester,
  ) async {
    await c.abrir(tester);
    await repetir(tester);
    c.agora = DateTime(2030, 5, 20, 12);
    await tocar(tester, find.text('Confirmar Agendamento'));
    expect(find.text('Escolha uma data e horário futuros.'), findsOneWidget);
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'histórico permite mudar pet/serviço/profissional e retorna à Agenda na nova data',
    (tester) async {
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      await c.abrir(tester);
      await historico(tester);
      await tocar(
        tester,
        find.byKey(const ValueKey('historico_agendamento_1')),
      );
      await tocar(tester, find.text('Agendar novamente'));
      await tocar(tester, find.byType(DropdownButtonFormField<int>));
      await tocar(tester, find.text('Luna (Ana Maria)').last);
      await escolher(tester, 'Profissional', 'Bruno');
      await escolher(tester, 'Serviço', 'Tosa');
      await c.novaData(tester, '22');
      await tocar(tester, find.text('Confirmar Agendamento'));
      expect(find.byKey(const ValueKey('agendamento_10')), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(
        tester
            .widget<CalendarioAgenda>(find.byType(CalendarioAgenda))
            .selecionado,
        DateTime.utc(2030, 5, 22),
      );
      final novo = c.repo.agendamentos.firstWhere((a) => a.id == 10);
      expect(novo.petId, 2);
      expect(novo.servicoId, 2);
      expect(novo.profissionalId, 2);
      expect(origem()['status'], 'concluido');
      expect(origem()['pet_id'], 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'trocar profissional apresenta o novo registro mesmo com filtro anterior',
    (tester) async {
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      await c.abrir(tester);
      await escolher(tester, 'Profissional', 'Ana Profissional');
      await repetir(tester);
      await escolher(tester, 'Profissional', 'Bruno');
      await tocar(tester, find.text('Confirmar Agendamento'));
      expect(find.byKey(const ValueKey('agendamento_10')), findsOneWidget);
      expect(campo<String>(tester, 'Profissional').value, 'todos');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('offline bloqueia abrir e salvar, com explicação e Atualizar', (
    tester,
  ) async {
    await c.abrir(tester);
    c.conectado = false;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    await c.detalhes(tester, 1);
    await tocar(tester, find.text('Agendar novamente'));
    expect(find.text('Atualizar'), findsOneWidget);
    expect(find.byType(NovoAgendamentoScreen), findsNothing);
    expect(c.gravacoes, isEmpty);
    await tocar(tester, find.byTooltip('Fechar detalhes'));
    c.conectado = true;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await repetir(tester);
    c.conectado = false;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(NovoAgendamentoScreen)))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Confirmar Agendamento'));
    expect(find.text('Atualizar'), findsOneWidget);
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('duplo toque durante o envio cria somente um novo agendamento', (
    tester,
  ) async {
    final pendente = Completer<void>();
    c.aguardarCriacao = () => pendente.future;
    await c.abrir(tester);
    await repetir(tester);
    final salvar = find.byType(ElevatedButton);
    await tester.ensureVisible(salvar);
    await tester.pumpAndSettle();
    await tester.tap(salvar);
    await tester.pump();
    await tester.tap(salvar);
    await tester.pump();
    expect(c.gravacoes.length, 1);
    pendente.complete();
    await tester.pumpAndSettle();
    expect(c.repo.agendamentos.length, 5);
    expect(c.gravacoes.single.method, 'POST');
    await tester.pumpWidget(const SizedBox());
  });

  for (final (largura, escala) in [(430.0, 1.0), (320.0, 2.0)]) {
    testWidgets('ação e formulário cabem em tela $largura e texto $escala', (
      tester,
    ) async {
      c.servicos.first['ativo'] = false;
      c.profissionais.first['ativo'] = false;
      c.profissionais.add({'id': 2, 'nome': 'Bruno', 'ativo': true});
      await c.abrir(
        tester,
        largura: largura,
        altura: largura == 320 ? 640 : 932,
        escala: escala,
      );
      await c.detalhes(tester, 1);
      await tester.ensureVisible(find.text('Agendar novamente'));
      await tester.pumpAndSettle();
      await c.fotografar(tester, 'agendar_novamente_ficha_${largura.toInt()}');
      await tocar(tester, find.text('Agendar novamente'));
      await c.fotografar(
        tester,
        'agendar_novamente_formulario_${largura.toInt()}',
      );
      await tester.ensureVisible(
        find.widgetWithText(DropdownButtonFormField<String>, 'Serviço'),
      );
      await tester.pumpAndSettle();
      await c.fotografar(
        tester,
        'agendar_novamente_servico_${largura.toInt()}',
      );
      await tester.ensureVisible(find.text('Escolher horário'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
