import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/models/agendamento.dart';
import 'package:petshop_app/models/etapa_atendimento.dart';
import 'package:petshop_app/models/status_agendamento.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';

import 'agenda_screen_test.dart' show CenarioAgenda, pastaCapturas;
import 'melhorias_telas_test.dart' show tocar;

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
  Map<String, Object?> getOriginal(CenarioAgenda c) =>
      c.agendamentos.firstWhere((a) => a['id'] == 1);
  Agendamento atual() => c.repo.agendamentos.firstWhere((a) => a.id == 1);
  Future<void> editar(WidgetTester tester) async {
    await c.detalhes(tester, 1);
    await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
  }

  Future<void> menu(WidgetTester tester, String texto) async {
    await tocar(tester, find.byTooltip('Ações do atendimento'));
    await tocar(tester, find.text(texto));
  }

  setUp(() {
    c = CenarioAgenda();
    getOriginal(c).addAll({
      'acompanhamento': true,
      'profissional_id': 1,
      'duracao_minutos': 60,
      'preco_centavos': 4590,
    });
  });
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  testWidgets(
    'próxima ação acompanha o fluxo e horários não alteram a reserva',
    (tester) async {
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      final reserva = atual().dataHora;
      for (final etapa in EtapaAtendimento.values) {
        expect(atual().proximaEtapa, etapa);
        for (final outra in EtapaAtendimento.values) {
          expect(
            find.widgetWithText(FilledButton, outra.acao),
            outra == etapa ? findsOneWidget : findsNothing,
          );
        }
        await tocar(tester, find.widgetWithText(FilledButton, etapa.acao));
        expect(atual().horariosReais[etapa]!.horarioComercial.hour, 10);
        c.agora = c.agora.add(const Duration(minutes: 10));
      }
      expect(atual().status, StatusAgendamento.concluido);
      expect(atual().proximaEtapa, isNull);
      expect(atual().aguardandoRetirada, isFalse);
      expect(atual().dataHora, reserva);
      expect(atual().duracaoMinutos, 60);
      expect(atual().precoCentavos, 4590);
      expect(atual().profissionalId, 1);
      expect(find.text('Horário agendado'), findsOneWidget);
      expect(find.text('20/05/2030 10:00'), findsOneWidget);
      expect(find.text('20/05/2030 10:30'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'somente conclusão com término real indica aguardando retirada na Agenda',
    (tester) async {
      await c.repo.iniciar();
      for (final e in [
        EtapaAtendimento.chegada,
        EtapaAtendimento.inicio,
        EtapaAtendimento.conclusao,
      ]) {
        await c.repo.registrarEtapaAtendimento(1, e);
      }
      c.agendamentos.firstWhere((a) => a['id'] == 2)['status'] = 'concluido';
      await c.repo.atualizar();
      await c.abrir(tester);
      final pendente = find.descendant(
        of: find.byKey(const ValueKey('agendamento_1')),
        matching: find.text('Aguardando retirada'),
      );
      expect(pendente, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('agendamento_2')),
          matching: find.text('Aguardando retirada'),
        ),
        findsNothing,
      );
      await c.detalhes(tester, 1);
      await tocar(tester, find.text('Registrar retirada'));
      await tocar(tester, find.byTooltip('Fechar detalhes'));
      expect(pendente, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cancelamento e desfazer exigem confirmação e preservam as etapas anteriores',
    (tester) async {
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      await tocar(tester, find.text('Registrar chegada'));
      await menu(tester, 'Cancelar agendamento');
      await tocar(tester, find.text('Voltar'));
      expect(atual().status, StatusAgendamento.agendado);
      await tocar(tester, find.text('Iniciar atendimento'));
      final gravacoesAntes = c.gravacoes.length;
      await menu(tester, 'Cancelar agendamento');
      expect(
        find.textContaining('Para cancelar, desfaça primeiro'),
        findsOneWidget,
      );
      expect(c.gravacoes.length, gravacoesAntes);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      final chegada =
          atual().horariosReais[EtapaAtendimento.chegada]!.instanteUtc;
      await menu(tester, 'Desfazer último registro');
      await tocar(tester, find.text('Voltar'));
      expect(atual().status, StatusAgendamento.emAtendimento);
      await menu(tester, 'Desfazer último registro');
      await tocar(tester, find.text('Desfazer registro'));
      expect(atual().status, StatusAgendamento.agendado);
      expect(
        atual().horariosReais[EtapaAtendimento.chegada]!.instanteUtc,
        chegada,
      );
      final dados = jsonDecode(c.gravacoes.last.body) as Map;
      expect(dados['evento'], 'inicio');
      expect(dados['confirmar_descarte'], true);
      expect(dados['instante_utc'], isA<String>());
      await menu(tester, 'Cancelar agendamento');
      await tocar(
        tester,
        find.widgetWithText(TextButton, 'Cancelar agendamento'),
      );
      expect(atual().status, StatusAgendamento.cancelado);
      expect(atual().horariosReais.length, 1);
      await menu(tester, 'Reativar agendamento');
      await tocar(tester, find.text('Reativar'));
      expect(atual().proximaEtapa, EtapaAtendimento.inicio);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'histórico sem horários reais permanece consultável e corrigível, sem retirada pendente',
    (tester) async {
      getOriginal(c).addAll({'acompanhamento': false, 'status': 'concluido'});
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      expect(find.text('Registrar retirada'), findsNothing);
      expect(find.text('Horários reais · São Paulo'), findsNothing);
      expect(find.text('Observações do atendimento'), findsNothing);
      await menu(tester, 'Corrigir status do histórico');
      await tocar(tester, find.text('Em atendimento'));
      await tocar(tester, find.text('Confirmar correção'));
      expect(atual().status, StatusAgendamento.emAtendimento);
      expect(atual().horariosReais, isEmpty);
      expect(jsonDecode(c.gravacoes.last.body)['confirmar_correcao'], true);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(find.byType(NovoAgendamentoScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'observações da visita carregam, salvam, preservam acentos/linhas e podem ser apagadas',
    (tester) async {
      getOriginal(c)['observacoes'] = 'Tutor trouxe toalha.';
      (c.clientes.first['pets'] as List).first['cuidados'] = 'Patas sensíveis.';
      await c.abrir(tester);
      await editar(tester);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        'Tutor trouxe toalha.',
      );
      const texto = 'Acabamento diferente.\n  Manter franja!';
      await tester.enterText(find.byType(TextFormField), '  $texto\n ');
      await tocar(tester, find.text('Salvar Alterações'));
      expect(atual().observacoes, texto);
      expect(c.repo.clientes.single.pets.first.cuidados, 'Patas sensíveis.');
      await c.detalhes(tester, 1);
      expect(find.text(texto), findsOneWidget);
      expect(find.text('Patas sensíveis.'), findsOneWidget);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      await tester.enterText(find.byType(TextFormField), ' \n ');
      await tocar(tester, find.text('Salvar Alterações'));
      expect(atual().observacoes, '');
      await c.detalhes(tester, 1);
      expect(find.text('Observações do atendimento'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'observações entram na proteção de saída, inclusive limpeza e reversão',
    (tester) async {
      getOriginal(c)['observacoes'] = 'Toalha própria.';
      await c.abrir(tester);
      await editar(tester);
      await tester.enterText(find.byType(TextFormField), '');
      await tocar(tester, find.byType(BackButton));
      expect(find.text('Continuar editando'), findsOneWidget);
      await tocar(tester, find.text('Continuar editando'));
      await tester.enterText(find.byType(TextFormField), 'Toalha própria.');
      await tocar(tester, find.byType(BackButton));
      expect(find.byType(NovoAgendamentoScreen), findsNothing);
      expect(find.text('Descartar'), findsNothing);
      await editar(tester);
      await tester.enterText(find.byType(TextFormField), 'Alteração');
      await tocar(tester, find.byType(BackButton));
      await tocar(tester, find.text('Descartar'));
      expect(atual().observacoes, 'Toalha própria.');
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('limite visual de 500 e contador somente a partir de 400', (
    tester,
  ) async {
    await c.abrir(tester);
    await editar(tester);
    final campo = find.byType(TextFormField);
    await tester.enterText(campo, 'á' * 399);
    await tester.pumpAndSettle();
    expect(find.text('399/500'), findsNothing);
    await tester.enterText(campo, 'á' * 400);
    await tester.pumpAndSettle();
    expect(find.text('400/500'), findsOneWidget);
    await tester.enterText(campo, 'á' * 501);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(campo).controller!.text.characters.length,
      500,
    );
    await tocar(tester, find.text('Salvar Alterações'));
    expect(atual().observacoes.length, 500);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await editar(tester);
    tester.widget<TextFormField>(campo).controller!.text = 'á' * 501;
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Salvar Alterações'));
    expect(find.text('Utilize no máximo 500 caracteres.'), findsOneWidget);
    expect(c.gravacoes.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('criação envia observações e campo vazio permanece opcional', (
    tester,
  ) async {
    await c.abrir(tester);
    await tocar(tester, find.text('Novo Agendamento'));
    await tocar(tester, find.byType(DropdownButtonFormField<int>));
    await tocar(tester, find.text('Rex (Ana Maria)').last);
    await tester.enterText(find.byType(TextFormField), '  Toalha do tutor.  ');
    await tocar(tester, find.text('Confirmar Agendamento'));
    expect(
      c.repo.agendamentos.firstWhere((a) => a.id == 10).observacoes,
      'Toalha do tutor.',
    );
    expect(
      jsonDecode(c.gravacoes.last.body)['observacoes'],
      'Toalha do tutor.',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'consulta offline preserva marcações/observações e explica ação bloqueada',
    (tester) async {
      getOriginal(c)['observacoes'] = 'Toalha própria.';
      await c.repo.iniciar();
      await c.repo.registrarEtapaAtendimento(1, EtapaAtendimento.chegada);
      await c.abrir(tester);
      c.conectado = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      await c.detalhes(tester, 1);
      expect(find.text('Toalha própria.'), findsOneWidget);
      expect(find.text('20/05/2030 10:00'), findsOneWidget);
      final antes = c.gravacoes.length;
      await tocar(tester, find.text('Iniciar atendimento'));
      expect(find.text('Atualizar'), findsOneWidget);
      expect(
        find.textContaining('Sem conexão. Os dados salvos'),
        findsOneWidget,
      );
      expect(c.gravacoes.length, antes);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'modelo lê cache antigo sem inventar horários ou pendência de retirada',
    () {
      final antigo = Agendamento.fromMap({
        ...getOriginal(c),
        'status': 'concluido',
        'acompanhamento': false,
      });
      expect(antigo.observacoes, '');
      expect(antigo.horariosReais, isEmpty);
      expect(antigo.proximaEtapa, isNull);
      expect(antigo.aguardandoRetirada, isFalse);
    },
  );
  test(
    'repositório recusa observações acima do limite antes do envio',
    () async {
      await c.repo.iniciar();
      await expectLater(
        c.repo.salvarAgendamento(
          id: 1,
          petId: 1,
          dataHora: atual().dataHora,
          servico: 'Banho',
          profissionalId: 1,
          observacoes: 'á' * 501,
        ),
        throwsA(isA<StateError>()),
      );
      expect(c.gravacoes, isEmpty);
    },
  );

  test('horário comercial preserva os componentes e o dia, separado do instante UTC', () {
    final registro = RegistroAtendimento.fromMap({
      'instante_utc': '2026-12-03T01:50:00.000Z',
      'horario_comercial': '2026-12-02T22:50:00.000',
    });
    expect(registro.instanteUtc, '2026-12-03T01:50:00.000Z');
    expect(registro.horarioComercial, DateTime.utc(2026, 12, 2, 22, 50));
    expect(registro.horarioComercial.isUtc, isTrue);
  });

  for (final (largura, escala) in [(430.0, 1.0), (320.0, 2.0)]) {
    testWidgets('ficha e observações cabem em tela $largura e texto $escala', (
      tester,
    ) async {
      getOriginal(c)['observacoes'] = 'Tutor trouxe uma toalha.\nSolicitou acabamento diferente nesta visita.';
      (c.clientes.first['pets'] as List).first['cuidados'] =
          'Evitar produto perfumado. Cuidado ao manipular as patas.';
      await c.repo.iniciar();
      for (final e in [
        EtapaAtendimento.chegada,
        EtapaAtendimento.inicio,
        EtapaAtendimento.conclusao,
      ]) {
        await c.repo.registrarEtapaAtendimento(1, e);
      }
      await c.abrir(
        tester,
        largura: largura,
        altura: largura == 320 ? 640 : 932,
        escala: escala,
      );
      await c.detalhes(tester, 1);
      await c.fotografar(tester, 'atendimento_ficha_${largura.toInt()}');
      await tester.ensureVisible(find.text('Registrar retirada'));
      await tester.pumpAndSettle();
      await c.fotografar(tester, 'atendimento_fluxo_${largura.toInt()}');
      expect(tester.takeException(), isNull);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      await tester.ensureVisible(find.byType(TextFormField));
      await tester.pumpAndSettle();
      await c.fotografar(tester, 'atendimento_formulario_${largura.toInt()}');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
