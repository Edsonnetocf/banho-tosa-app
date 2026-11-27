enum StatusAgendamento {
  agendado('agendado', 'Agendado'),
  emAtendimento('em_atendimento', 'Em atendimento'),
  concluido('concluido', 'Concluído'),
  cancelado('cancelado', 'Cancelado');

  final String codigo;
  final String rotulo;
  const StatusAgendamento(this.codigo, this.rotulo);
  bool get finalizado => this == concluido || this == cancelado;
  static StatusAgendamento deCodigo(Object? codigo) =>
      values.where((s) => s.codigo == codigo).firstOrNull ?? agendado;
}
