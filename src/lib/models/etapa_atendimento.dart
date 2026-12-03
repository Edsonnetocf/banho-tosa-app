enum EtapaAtendimento {
  chegada('chegada', 'Chegada', 'Registrar chegada'),
  inicio('inicio', 'Início real', 'Iniciar atendimento'),
  conclusao('conclusao', 'Término real', 'Concluir atendimento'),
  retirada('retirada', 'Retirada', 'Registrar retirada');

  final String codigo;
  final String rotulo;
  final String acao;
  const EtapaAtendimento(this.codigo, this.rotulo, this.acao);
}

class RegistroAtendimento {
  final String instanteUtc;
  // UTC funciona como marca neutra para os componentes comerciais da API.
  // Evita normalização pelo horário de verão do aparelho; não é o instante real.
  final DateTime horarioComercial;
  const RegistroAtendimento(this.instanteUtc, this.horarioComercial);

  factory RegistroAtendimento.fromMap(Map map) => RegistroAtendimento(
    map['instante_utc'] as String,
    DateTime.parse('${map['horario_comercial']}Z'),
  );
}
