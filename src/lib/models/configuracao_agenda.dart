class ConfiguracaoAgenda {
  final List<int> diasSemana;
  final int abertura;
  final int fechamento;
  final Map<String, int> duracoes;
  const ConfiguracaoAgenda({
    this.diasSemana = const [1, 2, 3, 4, 5, 6],
    this.abertura = 8 * 60,
    this.fechamento = 18 * 60,
    this.duracoes = const {'Banho': 60, 'Tosa': 60, 'Banho e Tosa': 120},
  });
  factory ConfiguracaoAgenda.fromMap(Map<String, Object?>? dados) {
    if (dados == null) return const ConfiguracaoAgenda();
    int minuto(String texto) {
      final partes = texto.split(':').map(int.parse).toList();
      return partes[0] * 60 + partes[1];
    }

    return ConfiguracaoAgenda(
      diasSemana: List<int>.unmodifiable(
        (dados['dias_semana'] as List).cast<int>(),
      ),
      abertura: minuto(dados['abertura'] as String),
      fechamento: minuto(dados['fechamento'] as String),
      duracoes: Map<String, int>.unmodifiable(
        (dados['duracoes'] as Map).cast<String, int>(),
      ),
    );
  }
  static String hora(int minutos) =>
      '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';
  Map<String, Object?> toMap() => {
    'dias_semana': diasSemana,
    'abertura': hora(abertura),
    'fechamento': hora(fechamento),
    'duracoes': duracoes,
  };
  String? validar() {
    if (diasSemana.isEmpty ||
        diasSemana.any((d) => d < 1 || d > 7) ||
        diasSemana.toSet().length != diasSemana.length ||
        abertura < 0 ||
        fechamento > 1439 ||
        abertura >= fechamento) {
      return 'Informe dias de funcionamento e horários válidos de abertura e fechamento.';
    }
    if (!const ['Banho', 'Tosa', 'Banho e Tosa'].every(
      (s) =>
          duracoes[s] != null &&
          duracoes[s]! >= 5 &&
          duracoes[s]! <= 480 &&
          duracoes[s]! <= fechamento - abertura,
    )) {
      return 'Cada serviço deve durar entre 5 e 480 minutos e caber no período de funcionamento.';
    }
    return null;
  }
}
