import '../models/agendamento.dart';

// Datas da agenda são componentes do horário comercial, sem conversão de fuso.
DateTime diaAgenda(DateTime data) =>
    DateTime.utc(data.year, data.month, data.day);
String chaveDiaAgenda(DateTime data) =>
    diaAgenda(data).toIso8601String().substring(0, 10);

Map<DateTime, List<Agendamento>> agruparAgenda(
  Iterable<Agendamento> agendamentos,
) {
  final dias = <DateTime, List<Agendamento>>{};
  for (final a in agendamentos) {
    (dias[diaAgenda(a.dataHora)] ??= []).add(a);
  }
  for (final lista in dias.values) {
    lista.sort((a, b) {
      final hora = a.dataHora.compareTo(b.dataHora);
      return hora != 0 ? hora : (a.id ?? 0).compareTo(b.id ?? 0);
    });
  }
  return dias;
}
