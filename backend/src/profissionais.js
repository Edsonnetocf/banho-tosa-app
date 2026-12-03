import { ErroHttp } from './erros.js';
import { limparEspacos, chaveNome } from './validacoes.js';

export function listarProfissionais(db) {
  return db.prepare('SELECT id, nome, ativo FROM profissionais ORDER BY id').all()
    .map(p => ({ ...p, ativo: Boolean(p.ativo) }));
}

export function validarProfissional(db, dados, id = null) {
  if (!dados || typeof dados !== 'object' || Array.isArray(dados) || typeof dados.nome !== 'string') {
    throw new ErroHttp(400, 'Informe o nome do profissional.');
  }
  const nome = limparEspacos(dados.nome);
  if (!nome || nome.length > 120 || /[\x00-\x1f\x7f]/u.test(nome)) {
    throw new ErroHttp(400, 'Informe o nome do profissional com até 120 caracteres.');
  }
  const nome_chave = chaveNome(nome);
  if (db.prepare('SELECT id FROM profissionais WHERE nome_chave = ? AND id != ?').get(nome_chave, id ?? -1)) {
    throw new ErroHttp(409, 'Já existe um profissional com esse nome, inclusive entre os inativos.', 'PROFISSIONAL_DUPLICADO');
  }
  return { nome, nome_chave };
}

export function conferirProfissional(db, informado, anterior) {
  const id = informado === undefined ? anterior?.profissional_id ?? null : informado;
  // Somente registros que já eram sem responsável podem continuar assim.
  if (id === null) {
    if (anterior && anterior.profissional_id === null) return null;
    throw new ErroHttp(400, 'Selecione um profissional ativo.', 'PROFISSIONAL_OBRIGATORIO');
  }
  const profissional = db.prepare('SELECT id, ativo FROM profissionais WHERE id = ?').get(id);
  if (!profissional || (!profissional.ativo && anterior?.profissional_id !== id)) {
    throw new ErroHttp(400, 'Selecione um profissional ativo.', 'PROFISSIONAL_INDISPONIVEL');
  }
  return id;
}
