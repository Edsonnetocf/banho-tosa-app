import '../models/agendamento.dart';
import '../models/configuracao_agenda.dart';
import '../models/status_agendamento.dart';
import '../models/servico.dart';
import 'validacoes_cadastro.dart';

DateTime horarioComponente(DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
  d.hour,
  d.minute,
  d.second,
  d.millisecond,
);
bool mantemServico(Servico servico, Agendamento? anterior) =>
    anterior != null &&
    (anterior.servicoId != null
        ? anterior.servicoId == servico.id
        : anterior.servico == servico.nome);
int duracaoAgendamento(Servico servico, Agendamento? anterior) =>
    mantemServico(servico, anterior)
    ? anterior!.duracaoMinutos
    : servico.duracaoMinutos;
int? precoAgendamento(Servico servico, Agendamento? anterior) =>
    mantemServico(servico, anterior)
    ? anterior!.precoCentavos
    : servico.precoCentavos;

String? erroHorarioAgenda({
  required DateTime inicio,
  required Servico servico,
  required ConfiguracaoAgenda config,
  required Iterable<Agendamento> agendamentos,
  required DateTime agora,
  Agendamento? anterior,
}) {
  inicio = horarioComponente(inicio);
  if (anterior == null && horarioNoPassado(inicio, agora)) {
    return 'Escolha uma data e horário futuros.';
  }
  final mudou =
      anterior == null ||
      inicio != horarioComponente(anterior.dataHora) ||
      !mantemServico(servico, anterior);
  if (!mudou) return null;
  final duracao = duracaoAgendamento(servico, anterior);
  final minuto = inicio.hour * 60 + inicio.minute;
  if (!config.diasSemana.contains(inicio.weekday) ||
      minuto < config.abertura ||
      minuto + duracao > config.fechamento) {
    return 'Escolha um horário em que o serviço termine dentro do funcionamento.';
  }
  if (anterior?.status == StatusAgendamento.cancelado) return null;
  final fim = inicio.add(Duration(minutes: duracao));
  if (agendamentos.any(
    (a) =>
        (anterior == null || a.id != anterior.id) &&
        a.status != StatusAgendamento.cancelado &&
        inicio.isBefore(horarioComponente(a.termino)) &&
        fim.isAfter(horarioComponente(a.dataHora)),
  )) {
    return 'Já existe um agendamento nesse intervalo de horário.';
  }
  return null;
}

List<DateTime> horariosDisponiveis({
  required DateTime dia,
  required Servico servico,
  required ConfiguracaoAgenda config,
  required Iterable<Agendamento> agendamentos,
  required DateTime agora,
  Agendamento? anterior,
}) {
  final horarios = <DateTime>[];
  for (var minuto = config.abertura; minuto < config.fechamento; minuto += 15) {
    final inicio = DateTime.utc(
      dia.year,
      dia.month,
      dia.day,
      minuto ~/ 60,
      minuto % 60,
    );
    if (erroHorarioAgenda(
          inicio: inicio,
          servico: servico,
          config: config,
          agendamentos: agendamentos,
          agora: agora,
          anterior: anterior,
        ) ==
        null) {
      horarios.add(inicio);
    }
  }
  return horarios;
}
