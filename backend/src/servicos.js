import { ErroHttp } from './erros.js';
import { limparEspacos, chaveNome } from './validacoes.js';

export const servicosIniciais = { Banho: 60, Tosa: 60, 'Banho e Tosa': 120 };
export function listarServicos(db) {
  return db.prepare('SELECT id, nome, duracao_minutos, preco_centavos, ativo FROM servicos ORDER BY id')
    .all().map(s => ({ ...s, ativo: Boolean(s.ativo) }));
}
export function conferirDuracao(duracao, configuracao) {
  const minutos = h => Number(h.slice(0, 2)) * 60 + Number(h.slice(3));
  if (!Number.isInteger(duracao) || duracao < 5 || duracao > 480 ||
      duracao > minutos(configuracao.fechamento) - minutos(configuracao.abertura)) {
    throw new ErroHttp(400, 'A duração deve ser de 5 a 480 minutos e caber no período de funcionamento.');
  }
}
export function validarServico(db, dados, configuracao, id = null) {
  if (!dados || typeof dados !== 'object' || Array.isArray(dados) || typeof dados.nome !== 'string') {
    throw new ErroHttp(400, 'Informe os dados do serviço e um nome válido.');
  }
  const nome = limparEspacos(dados.nome);
  if (!nome || nome.length > 120 || /[\x00-\x1f\x7f]/u.test(nome)) {
    throw new ErroHttp(400, 'Informe o nome do serviço com até 120 caracteres.');
  }
  if (db.prepare('SELECT id FROM servicos WHERE nome_chave = ? AND id != ?').get(chaveNome(nome), id ?? -1)) {
    throw new ErroHttp(409, 'Já existe um serviço com esse nome, inclusive entre os inativos.', 'SERVICO_DUPLICADO');
  }
  conferirDuracao(dados.duracao_minutos, configuracao);
  const preco = dados.preco_centavos ?? null;
  if (preco !== null && (!Number.isSafeInteger(preco) || preco < 0)) {
    throw new ErroHttp(400, 'Informe o preço em centavos inteiros, não negativos, ou deixe sem informação.');
  }
  return { nome, nome_chave: chaveNome(nome), duracao_minutos: dados.duracao_minutos, preco_centavos: preco };
}

export function resolverServico(db, dados, anterior = null) {
  // Versões anteriores enviam apenas o nome; a edição conserva o vínculo mesmo após renomear.
  const id = dados.servico_id ?? (anterior?.servico === dados.servico ? anterior.servico_id : null);
  const servico = id != null
    ? db.prepare('SELECT * FROM servicos WHERE id = ?').get(id)
    : db.prepare('SELECT * FROM servicos WHERE nome_chave = ?').get(chaveNome(dados.servico ?? ''));
  if (!servico) throw new ErroHttp(400, 'Selecione um serviço disponível.', 'SERVICO_INVALIDO');
  if (!servico.ativo && anterior?.servico_id !== servico.id) {
    throw new ErroHttp(400, 'Este serviço está inativo. Selecione outro serviço.', 'SERVICO_INATIVO');
  }
  return servico;
}
