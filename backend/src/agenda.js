import { ErroHttp } from './erros.js';

export const configuracaoPadrao = {
  dias_semana: [1, 2, 3, 4, 5, 6],
  abertura: '08:00',
  fechamento: '18:00',
  duracoes: { Banho: 60, Tosa: 60, 'Banho e Tosa': 120 },
};
export const statusAgendamento = ['agendado', 'em_atendimento', 'concluido', 'cancelado'];
const minutos = texto => Number(texto.slice(0, 2)) * 60 + Number(texto.slice(3));
export function lerConfiguracao(db) {
  return JSON.parse(db.prepare('SELECT dados FROM configuracao_agenda WHERE id = 1').get().dados);
}
export function validarConfiguracao(dados) {
  const hora = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
  if (!dados || !Array.isArray(dados.dias_semana) || !dados.dias_semana.length ||
      !dados.dias_semana.every(d => Number.isInteger(d) && d >= 1 && d <= 7) ||
      new Set(dados.dias_semana).size !== dados.dias_semana.length ||
      typeof dados.abertura !== 'string' || !hora.test(dados.abertura) ||
      typeof dados.fechamento !== 'string' || !hora.test(dados.fechamento) ||
      minutos(dados.abertura) >= minutos(dados.fechamento)) {
    throw new ErroHttp(400, 'Informe dias de funcionamento e horários válidos de abertura e fechamento.');
  }
  const janela = minutos(dados.fechamento) - minutos(dados.abertura);
  if (!dados.duracoes || !Object.keys(configuracaoPadrao.duracoes).every(s =>
    Number.isInteger(dados.duracoes[s]) && dados.duracoes[s] >= 5 &&
    dados.duracoes[s] <= 480 && dados.duracoes[s] <= janela)) {
    throw new ErroHttp(400, 'Cada serviço deve durar entre 5 e 480 minutos e caber no período de funcionamento.');
  }
  return { dias_semana: [...dados.dias_semana].sort((a, b) => a - b),
    abertura: dados.abertura, fechamento: dados.fechamento,
    duracoes: Object.fromEntries(Object.keys(configuracaoPadrao.duracoes).map(s => [s, dados.duracoes[s]])) };
}

// Intervalos são [início, fim): outro atendimento pode começar na hora de término.
export function conferirIntervalo(db, dados, ignorarId = -1, validarFuncionamento = true) {
  const inicio = new Date(`${dados.data_hora}Z`);
  const termino = new Date(inicio.getTime() + dados.duracao_minutos * 60000);
  if (validarFuncionamento) {
    const config = lerConfiguracao(db);
    const minuto = inicio.getUTCHours() * 60 + inicio.getUTCMinutes();
    if (!config.dias_semana.includes(inicio.getUTCDay() || 7) ||
        minuto < minutos(config.abertura) ||
        minuto + dados.duracao_minutos > minutos(config.fechamento)) {
      throw new ErroHttp(400, 'Escolha um horário em que o serviço termine dentro do funcionamento.', 'FORA_FUNCIONAMENTO');
    }
  }
  if (dados.status === 'cancelado') return;
  const conflito = db.prepare(`SELECT id FROM agendamentos
    WHERE status != 'cancelado' AND id != ? AND data_hora < ?
    AND datetime(data_hora, '+' || duracao_minutos || ' minutes') > datetime(?) LIMIT 1`)
    .get(ignorarId, termino.toISOString().slice(0, -1), dados.data_hora);
  if (conflito) throw new ErroHttp(409, 'Já existe um agendamento nesse intervalo de horário.', 'HORARIO_OCUPADO');
}
