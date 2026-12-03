import 'status_agendamento.dart';

class Agendamento {
  final int? id;
  final int? petId;
  final String clienteNome;
  final String petNome;
  final DateTime dataHora;
  final String servico;
  final int? servicoId;
  final int? precoCentavos;
  final StatusAgendamento status;
  final int duracaoMinutos;
  // Soma os componentes comerciais sem aplicar mudanças de fuso do aparelho.
  DateTime get termino => DateTime.utc(
    dataHora.year,
    dataHora.month,
    dataHora.day,
    dataHora.hour,
    dataHora.minute,
  ).add(Duration(minutes: duracaoMinutos));

  Agendamento({
    this.id,
    this.petId,
    required this.clienteNome,
    required this.petNome,
    required this.dataHora,
    required this.servico,
    this.servicoId,
    this.precoCentavos,
    this.status = StatusAgendamento.agendado,
    int? duracaoMinutos,
  }) : duracaoMinutos =
           duracaoMinutos ?? (servico == 'Banho e Tosa' ? 120 : 60);

  factory Agendamento.fromMap(Map<String, Object?> map) {
    return Agendamento(
      id: map['id'] as int,
      petId: map['pet_id'] as int,
      clienteNome: map['cliente_nome'] as String,
      petNome: map['pet_nome'] as String,
      dataHora: DateTime.parse(map['data_hora'] as String),
      servico: map['servico'] as String,
      servicoId: map['servico_id'] as int?,
      precoCentavos: map['preco_centavos'] as int?,
      status: StatusAgendamento.deCodigo(map['status']),
      duracaoMinutos: map['duracao_minutos'] as int?,
    );
  }
}
