import 'package:petshop_app/models/servico.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petshop_app/models/agendamento.dart';
import 'package:petshop_app/models/cliente.dart';
import 'package:petshop_app/models/pet.dart';
import 'package:petshop_app/models/status_agendamento.dart';
import 'package:petshop_app/models/configuracao_agenda.dart';
import 'package:petshop_app/utils/busca_clientes.dart';
import 'package:petshop_app/utils/horarios_agenda.dart';

void main() {
  final cliente = Cliente(
    id: 1,
    nome: 'João da Conceição',
    telefone: '(62) 99999-1234',
    pets: [
      Pet(id: 1, nome: 'Rex', especie: 'Cachorro', raca: '', porte: 'Médio'),
    ],
  );
  test(
    'busca por nome ignora acentos, caixa e espaços; telefone ignora máscara',
    () {
      for (final busca in [
        'joao',
        'CONCEICAO',
        ' João ',
        '62999991234',
        '(62) 99999',
        '99999-1234',
        '1234',
        '',
      ]) {
        expect(clienteCorrespondeBusca(cliente, busca), isTrue, reason: busca);
      }
      for (final busca in ['Rex', 'Maria', '111111', 'Maria1234', '() -']) {
        expect(clienteCorrespondeBusca(cliente, busca), isFalse, reason: busca);
      }
    },
  );
  const config = ConfiguracaoAgenda();
  final agora = DateTime.utc(2030, 5, 20, 7);
  final reservado = Agendamento(
    id: 1,
    petId: 1,
    clienteNome: 'Ana',
    petNome: 'Rex',
    dataHora: DateTime(2030, 5, 20, 9),
    servico: 'Banho e Tosa',
  );
  String? validar(
    int hora,
    int minuto, {
    List<Agendamento>? agenda,
    String servico = 'Banho',
    Agendamento? anterior,
  }) => erroHorarioAgenda(
    inicio: DateTime(2030, 5, 20, hora, minuto),
    servico: Servico(
      id: servico == 'Banho e Tosa' ? 3 : 1,
      nome: servico,
      duracaoMinutos: servico == 'Banho e Tosa' ? 120 : 60,
    ),
    config: config,
    agendamentos: agenda ?? [reservado],
    agora: agora,
    anterior: anterior,
  );
  test(
    'intervalos contidos e parciais conflitam; término permite encaixe exato',
    () {
      expect(validar(8, 0), isNull);
      for (final (hora, minuto) in [(8, 30), (9, 0), (9, 30), (10, 45)]) {
        expect(validar(hora, minuto), contains('intervalo'));
      }
      expect(validar(11, 0), isNull);
      expect(validar(17, 0), isNull);
      expect(validar(17, 15), contains('funcionamento'));
      expect(validar(7, 45), contains('funcionamento'));
    },
  );
  test('cancelado libera o intervalo e edição não conflita consigo mesma', () {
    final cancelado = Agendamento(
      id: 1,
      clienteNome: 'Ana',
      petNome: 'Rex',
      dataHora: reservado.dataHora,
      servico: reservado.servico,
      status: StatusAgendamento.cancelado,
    );
    expect(validar(9, 0, agenda: [cancelado]), isNull);
    expect(validar(9, 0, servico: 'Banho e Tosa', anterior: reservado), isNull);
  });
  test('sugestões consideram dia, relógio, término e todos os intervalos', () {
    final horarios = horariosDisponiveis(
      dia: agora,
      servico: const Servico(id: 1, nome: 'Banho', duracaoMinutos: 60),
      config: config,
      agendamentos: [reservado],
      agora: DateTime(2030, 5, 20, 10, 0, 30),
    );
    expect(horarios.first, DateTime.utc(2030, 5, 20, 11));
    expect(horarios.last, DateTime.utc(2030, 5, 20, 17));
    expect(
      horariosDisponiveis(
        dia: DateTime(2030, 5, 19),
        servico: const Servico(id: 1, nome: 'Banho', duracaoMinutos: 60),
        config: config,
        agendamentos: [],
        agora: DateTime(2026),
      ),
      isEmpty,
    );
    expect(
      horariosDisponiveis(
        dia: agora,
        servico: const Servico(id: 1, nome: 'Banho', duracaoMinutos: 60),
        config: config,
        agendamentos: [],
        agora: DateTime(2030, 5, 20, 17, 0, 1),
      ),
      isEmpty,
    );
  });
  test('catálogo novo não muda duração previamente registrada', () {
    const banhoTosa = Servico(id: 3, nome: 'Banho e Tosa', duracaoMinutos: 180);
    const banho = Servico(id: 1, nome: 'Banho', duracaoMinutos: 90);
    expect(duracaoAgendamento(banhoTosa, reservado), 120);
    expect(duracaoAgendamento(banho, null), 90);
    expect(const ConfiguracaoAgenda(diasSemana: []).validar(), isNotNull);
    expect(
      const ConfiguracaoAgenda(abertura: 1080, fechamento: 480).validar(),
      isNotNull,
    );
    expect(const ConfiguracaoAgenda(fechamento: 540).validar(), isNull);
  });
  test(
    'cache antigo recebe status e duração padrão sem apagar os registros',
    () {
      final a = Agendamento.fromMap({
        'id': 1,
        'pet_id': 1,
        'cliente_nome': 'Ana',
        'pet_nome': 'Rex',
        'data_hora': '2030-05-20T09:00:00.000',
        'servico': 'Banho e Tosa',
      });
      expect(a.status, StatusAgendamento.agendado);
      expect(a.duracaoMinutos, 120);
      expect(a.termino, DateTime.utc(2030, 5, 20, 11));
      expect(ConfiguracaoAgenda.fromMap(null).abertura, 480);
    },
  );
}
