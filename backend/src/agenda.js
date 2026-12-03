import { ErroHttp } from './erros.js';

export const configuracaoPadrao = {
  dias_semana: [1, 2, 3, 4, 5, 6],
  abertura: '08:00',
  fechamento: '18:00',
};
export const statusAgendamento = ['agendado', 'em_atendimento', 'concluido', 'cancelado'];
const minutos = texto => Number(texto.slice(0, 2)) * 60 + Number(texto.slice(3));
export function lerConfiguracao(db) {
  const { duracoes, ...config } = JSON.parse(db.prepare('SELECT dados FROM configuracao_agenda WHERE id = 1').get().dados);
  return config;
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
  if (dados.duracoes !== undefined) throw new ErroHttp(400, 'Edite a duração dos serviços no menu Serviços.');
  return { dias_semana: [...dados.dias_semana].sort((a, b) => a - b),
    abertura: dados.abertura, fechamento: dados.fechamento };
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
    AND datetime(data_hora, '+' || duracao_minutos || ' minutes') > datetime(?)
    AND (profissional_id IS NULL OR ? IS NULL OR profissional_id = ? OR pet_id = ?) LIMIT 1`)
    .get(ignorarId, termino.toISOString().slice(0, -1), dados.data_hora,
      dados.profissional_id ?? null, dados.profissional_id ?? null, dados.pet_id);
  if (conflito) throw new ErroHttp(409, 'Já existe um agendamento nesse intervalo de horário.', 'HORARIO_OCUPADO');
}
