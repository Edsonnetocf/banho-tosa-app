import 'status_agendamento.dart';
import 'etapa_atendimento.dart';

class Agendamento {
  final int? id;
  final int? petId;
  final String clienteNome;
  final String petNome;
  final DateTime dataHora;
  final String servico;
  final int? servicoId;
  final int? precoCentavos;
  final int? profissionalId;
  final String? profissionalNome;
  final StatusAgendamento status;
  final int duracaoMinutos;
  final String observacoes;
  final bool acompanhamento;
  final Map<EtapaAtendimento, RegistroAtendimento> horariosReais;

  bool get aguardandoRetirada =>
      acompanhamento &&
      status == StatusAgendamento.concluido &&
      horariosReais.containsKey(EtapaAtendimento.conclusao) &&
      !horariosReais.containsKey(EtapaAtendimento.retirada);

  EtapaAtendimento? get ultimaEtapa =>
      EtapaAtendimento.values.where(horariosReais.containsKey).lastOrNull;

  EtapaAtendimento? get proximaEtapa {
    if (status == StatusAgendamento.cancelado) return null;
    if (status == StatusAgendamento.agendado) {
      return horariosReais.containsKey(EtapaAtendimento.chegada)
          ? EtapaAtendimento.inicio
          : EtapaAtendimento.chegada;
    }
    if (status == StatusAgendamento.emAtendimento &&
        horariosReais.containsKey(EtapaAtendimento.inicio)) {
      return EtapaAtendimento.conclusao;
    }
    if (aguardandoRetirada) return EtapaAtendimento.retirada;
    return null;
  }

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
    this.profissionalId,
    this.profissionalNome,
    this.status = StatusAgendamento.agendado,
    this.observacoes = '',
    this.acompanhamento = false,
    this.horariosReais = const {},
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
      profissionalId: map['profissional_id'] as int?,
      profissionalNome: map['profissional_nome'] as String?,
      status: StatusAgendamento.deCodigo(map['status']),
      duracaoMinutos: map['duracao_minutos'] as int?,
      observacoes: (map['observacoes'] as String? ?? '').trim(),
      acompanhamento:
          map['acompanhamento'] == true || map['acompanhamento'] == 1,
      horariosReais: {
        for (final etapa in EtapaAtendimento.values)
          if ((map['horarios_reais'] as Map?)?[etapa.codigo]
              case final Map registro)
            etapa: RegistroAtendimento.fromMap(registro),
      },
    );
  }
}
