import { ErroHttp } from './erros.js';
import { conferirIntervalo } from './agenda.js';
import { horarioComercial } from './validacoes.js';

export const etapasAtendimento = {
  chegada: { coluna: 'chegada_em', anterior: null, antes: 'agendado', depois: 'agendado' },
  inicio: { coluna: 'inicio_real_em', anterior: 'chegada_em', antes: 'agendado', depois: 'em_atendimento' },
  conclusao: { coluna: 'conclusao_em', anterior: 'inicio_real_em', antes: 'em_atendimento', depois: 'concluido' },
  retirada: { coluna: 'retirada_em', anterior: 'conclusao_em', antes: 'concluido', depois: 'concluido' },
};
export function lerAtendimento(db, id) {
  const a = db.prepare('SELECT * FROM agendamentos WHERE id = ?').get(id);
  if (!a) throw new ErroHttp(404, 'Agendamento não encontrado.');
  return a;
}
export function etapaValida(evento) {
  if (typeof evento !== 'string' || !Object.hasOwn(etapasAtendimento, evento)) {
    throw new ErroHttp(400, 'Etapa de atendimento inválida.');
  }
  return etapasAtendimento[evento];
}
export function horariosReais(a, fusoHorario) {
  return Object.fromEntries(Object.entries(etapasAtendimento).filter(([, e]) => a[e.coluna] != null)
    .map(([nome, e]) => [nome, { instante_utc: a[e.coluna],
      horario_comercial: horarioComercial(new Date(a[e.coluna]), fusoHorario) }]));
}
export function registrarEtapa(db, id, evento, agora) {
  const etapa = etapaValida(evento);
  const a = lerAtendimento(db, id);
  // Repetir uma ação já confirmada não altera nem o horário nem o status atual.
  if (a[etapa.coluna] !== null) return;
  if (a.status !== etapa.antes || (etapa.anterior && !a[etapa.anterior])) {
    throw new ErroHttp(409, 'Registre a etapa anterior e confira o status antes de continuar.', 'ORDEM_ATENDIMENTO');
  }
  const instante = agora.toISOString();
  if (etapa.anterior && instante < a[etapa.anterior]) {
    throw new ErroHttp(409, 'O relógio da API está anterior à última marcação. Tente novamente.', 'RELOGIO_ATENDIMENTO');
  }
  db.prepare(`UPDATE agendamentos SET ${etapa.coluna} = ?, status = ?, acompanhamento = 1 WHERE id = ?`)
    .run(instante, etapa.depois, id);
}
export function desfazerEtapa(db, id, corpo) {
  const etapa = etapaValida(corpo.evento);
  if (corpo.confirmar_descarte !== true || typeof corpo.instante_utc !== 'string') {
    throw new ErroHttp(400, 'Confirme explicitamente o descarte e informe o registro que será desfeito.');
  }
  const a = lerAtendimento(db, id);
  if (a[etapa.coluna] === null) return; // Uma repetição não desfaz outra etapa.
  const ultima = Object.values(etapasAtendimento).filter(e => a[e.coluna] !== null).at(-1);
  if (a[etapa.coluna] !== corpo.instante_utc || ultima !== etapa || a.status === 'cancelado') {
    throw new ErroHttp(409, 'O atendimento mudou. Atualize e desfaça somente o último registro; reative antes se estiver cancelado.', 'CORRECAO_ATENDIMENTO');
  }
  db.prepare(`UPDATE agendamentos SET ${etapa.coluna} = NULL, status = ? WHERE id = ?`).run(etapa.antes, id);
}
export function alterarStatus(db, id, status, corpo) {
  const a = lerAtendimento(db, id);
  if (status === a.status) return;
  if (status === 'cancelado') {
    if (a.inicio_real_em || a.conclusao_em || a.retirada_em) {
      throw new ErroHttp(409, 'Desfaça os registros posteriores à chegada antes de cancelar.', 'CORRECAO_ATENDIMENTO');
    }
  } else if (!(a.status === 'cancelado' && status === 'agendado')) {
    // Históricos continuam corrigíveis sem criar horários retroativos.
    const possuiMarca = Object.values(etapasAtendimento).some(e => a[e.coluna] !== null);
    if (a.acompanhamento || possuiMarca || corpo.confirmar_correcao !== true) {
      throw new ErroHttp(409, 'Use as ações do atendimento. Corrigir status sem horários reais é permitido somente em registros antigos, com confirmação.', 'ORDEM_ATENDIMENTO');
    }
  }
  if (a.status === 'cancelado' && status !== 'cancelado') conferirIntervalo(db, { ...a, status }, id, false);
  db.prepare('UPDATE agendamentos SET status = ? WHERE id = ?').run(status, id);
}
