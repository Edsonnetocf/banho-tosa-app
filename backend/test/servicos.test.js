import assert from 'node:assert/strict';
import { once } from 'node:events';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { abrirBanco, consultarEstado } from '../src/database.js';
import { criarApp } from '../src/app.js';
import { configuracaoPadrao } from '../src/agenda.js';

describe('Catálogo de serviços e preços previstos', () => {
  let db, servidor, url, petId;
  const banho = { nome: 'Banho', duracao_minutos: 60, preco_centavos: null };
  async function req(method, caminho, body) {
    // Responsável explícito da fixture; o banco real não cria profissionais iniciais.
    if (method === 'POST' && caminho === '/agendamentos' && body?.profissional_id === undefined) {
      let p = db.prepare('SELECT id FROM profissionais LIMIT 1').get();
      if (!p) p = { id: Number(db.prepare("INSERT INTO profissionais(nome, nome_chave) VALUES ('Profissional Teste', 'profissional teste')").run().lastInsertRowid) };
      body = { ...body, profissional_id: p.id };
    }
    const r = await fetch(url + caminho, { method, headers: { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: r.status, body: await r.json(), location: r.headers.get('location') };
  }
  const agendar = (hora = '09:00', servico_id = 1) => req('POST', '/agendamentos',
    { pet_id: petId, servico_id, data_hora: `2030-05-20T${hora}` });
  beforeEach(async () => {
    db = abrirBanco(':memory:');
    servidor = criarApp(db, { agora: () => new Date('2026-12-02T15:00:00Z') }).listen(0, '127.0.0.1');
    await once(servidor, 'listening');
    url = `http://127.0.0.1:${servidor.address().port}/api`;
    const c = await req('POST', '/clientes', { nome: 'Ana Maria', telefone: '', pet: {
      nome: 'Rex', especie: 'Cachorro', raca: '', porte: 'Médio', cuidados: 'Cuidado com as patas.', preferencias: 'Tosa baixa.' } });
    petId = c.body.clientes[0].pets[0].id;
  });
  afterEach(async () => { await new Promise(r => servidor.close(r)); db.close(); });

  test('serviços iniciais têm IDs, durações conhecidas e preço não informado', async () => {
    const r = await req('GET', '/servicos');
    assert.deepEqual(r.body.map(s => [s.id, s.nome, s.duracao_minutos, s.preco_centavos, s.ativo]),
      [[1, 'Banho', 60, null, true], [2, 'Tosa', 60, null, true], [3, 'Banho e Tosa', 120, null, true]]);
    assert.equal('duracoes' in (await req('GET', '/estado')).body.configuracao_agenda, false);
  });

  test('cadastra, normaliza, edita e diferencia zero de preço ausente', async () => {
    const r = await req('POST', '/servicos', { nome: '  Hidratação   especial  ', duracao_minutos: 45 });
    assert.equal(r.status, 201);
    const id = Number(r.location.split('/').at(-1));
    assert.ok(id > 3);
    const s = r.body.servicos.find(s => s.id === id);
    assert.equal(s.nome, 'Hidratação especial'); assert.equal(s.preco_centavos, null);
    const editado = await req('PUT', `/servicos/${id}`, { nome: 'Hidratação', duracao_minutos: 30, preco_centavos: 0 });
    assert.equal(editado.status, 200);
    assert.equal(editado.body.servicos.find(s => s.id === id).preco_centavos, 0);
    const limpo = await req('PUT', `/servicos/${id}`, { nome: 'Hidratação', duracao_minutos: 30, preco_centavos: null });
    assert.equal(limpo.body.servicos.find(s => s.id === id).preco_centavos, null);
    assert.equal(limpo.body.clientes[0].pets[0].cuidados, 'Cuidado com as patas.');
    assert.equal(limpo.body.clientes[0].pets[0].preferencias, 'Tosa baixa.');
  });

  test('recusa duplicatas por acentos, caixa e espaços, inclusive inativos', async () => {
    await req('POST', '/servicos', { nome: 'Hidratação especial', duracao_minutos: 30 });
    for (const nome of [' HIDRATACAO  ESPECIAL ', 'hidratação especial', 'Hidratação especial']) {
      assert.equal((await req('POST', '/servicos', { nome, duracao_minutos: 30 })).status, 409);
    }
    await req('PATCH', '/servicos/1/ativo', { ativo: false });
    assert.equal((await req('POST', '/servicos', { ...banho, nome: ' banho ' })).status, 409);
    assert.equal((await req('PUT', '/servicos/2', banho)).status, 409);
    assert.equal((await req('PUT', '/servicos/1', banho)).status, 200);
    assert.equal((await req('GET', '/servicos')).body[0].ativo, false);
  });

  test('valida nome, duração, preço em centavos e identificadores sem gravar', async () => {
    for (const nome of ['', '  ', null, 7, 'a'.repeat(121), 'Inválido\0']) {
      assert.equal((await req('POST', '/servicos', { ...banho, nome })).status, 400);
    }
    for (const duracao_minutos of [null, 0, 4, 481, 30.5, '60', true]) {
      assert.equal((await req('PUT', '/servicos/1', { ...banho, duracao_minutos })).status, 400);
    }
    for (const preco_centavos of [-1, 1.1, 0.001, '45,90', '4590', true, [], {}, 9007199254740992]) {
      assert.equal((await req('PUT', '/servicos/1', { ...banho, preco_centavos })).status, 400);
      assert.equal((await req('POST', '/servicos', { ...banho, nome: 'Teste', preco_centavos })).status, 400);
    }
    assert.equal((await req('PUT', '/servicos/999', banho)).status, 404);
    assert.equal((await req('PATCH', '/servicos/999/ativo', { ativo: true })).status, 404);
    assert.equal((await req('PATCH', '/servicos/1/ativo', { ativo: 0 })).status, 400);
    assert.equal((await req('PUT', '/servicos/0', banho)).status, 400);
    assert.deepEqual((await req('GET', '/servicos')).body[0], { ...banho, id: 1, ativo: true });
    assert.equal((await req('POST', '/servicos', { nome: 'a'.repeat(120), duracao_minutos: 5, preco_centavos: 9007199254740991 })).status, 201);
  });

  test('agendamento registra valores do servidor e preserva histórico após renomear e mudar preço', async () => {
    await req('PUT', '/servicos/1', { ...banho, duracao_minutos: 45, preco_centavos: 4590 });
    const criado = await req('POST', '/agendamentos', { pet_id: petId, servico_id: 1, servico: 'Nome adulterado',
      duracao_minutos: 5, preco_centavos: 1, data_hora: '2030-05-20T09:00' });
    assert.equal(criado.status, 201);
    const a = criado.body.agendamentos[0];
    assert.equal(a.servico, 'Banho'); assert.equal(a.duracao_minutos, 45); assert.equal(a.preco_centavos, 4590);
    await req('PUT', '/servicos/1', { nome: 'Banho especial', duracao_minutos: 90, preco_centavos: 7000 });
    assert.deepEqual((await req('GET', `/agendamentos/${a.id}`)).body, a);
    const editado = await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 1, data_hora: '2030-05-20T10:00' });
    const atual = editado.body.agendamentos[0];
    assert.equal(atual.servico, 'Banho'); assert.equal(atual.duracao_minutos, 45); assert.equal(atual.preco_centavos, 4590);
    // Cliente antigo pode editar pelo nome histórico, mesmo após renomear.
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico: 'Banho', data_hora: '2030-05-20T10:00' })).status, 200);
    const novo = await agendar('12:00');
    assert.equal(novo.body.agendamentos[1].servico, 'Banho especial');
    assert.equal(novo.body.agendamentos[1].duracao_minutos, 90);
    assert.equal(novo.body.agendamentos[1].preco_centavos, 7000);
    await req('PUT', '/servicos/2', { nome: 'Tosa', duracao_minutos: 30, preco_centavos: 0 });
    const troca = await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 2, data_hora: '2030-05-20T10:00' });
    assert.equal(troca.body.agendamentos[0].preco_centavos, 0);
    assert.equal(troca.body.agendamentos[0].duracao_minutos, 30);
    assert.equal(troca.body.agendamentos[0].servico, 'Tosa');
  });

  test('preço ausente no registro não recebe valor do catálogo durante edição', async () => {
    const criado = await agendar();
    const a = criado.body.agendamentos[0];
    assert.equal(a.preco_centavos, null);
    await req('PUT', '/servicos/1', { ...banho, preco_centavos: 5000 });
    const editado = await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 1, data_hora: '2030-05-20T10:00' });
    assert.equal(editado.body.agendamentos[0].preco_centavos, null);
  });

  test('desativação bloqueia novas seleções e mantém edição e cancelamento dos registros', async () => {
    const criado = await agendar();
    const a = criado.body.agendamentos[0];
    await req('PATCH', '/servicos/1/ativo', { ativo: false });
    assert.equal((await agendar('11:00')).body.codigo, 'SERVICO_INATIVO');
    assert.equal((await req('POST', '/agendamentos', { pet_id: petId, servico: 'Banho', data_hora: '2030-05-20T11:00' })).status, 400);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 1, data_hora: '2030-05-20T10:00' })).status, 200);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 2, data_hora: '2030-05-20T10:00' })).status, 200);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, { pet_id: petId, servico_id: 1, data_hora: '2030-05-20T10:00' })).status, 400);
    assert.equal((await req('PATCH', `/agendamentos/${a.id}/status`, { status: 'cancelado' })).status, 200);
    await req('PATCH', '/servicos/1/ativo', { ativo: true });
    assert.equal((await agendar('10:00')).status, 201);
  });

  test('serviço personalizado usa duração para conflitos, fim do expediente e cancelamentos', async () => {
    const s = await req('POST', '/servicos', { nome: 'Hidratação', duracao_minutos: 90, preco_centavos: 12345 });
    const id = s.body.servicos.at(-1).id;
    assert.equal((await agendar('09:00', id)).status, 201);
    assert.equal((await agendar('10:00', 2)).body.codigo, 'HORARIO_OCUPADO');
    assert.equal((await agendar('10:30', 2)).status, 201);
    assert.equal((await agendar('17:00', id)).body.codigo, 'FORA_FUNCIONAMENTO');
    assert.equal((await agendar('11:30', 999)).status, 400);
    assert.equal((await req('PATCH', '/agendamentos/1/status', { status: 'cancelado' })).status, 200);
    assert.equal((await agendar('09:00', id)).status, 201);
  });

  test('expediente valida serviços ativos, reativação valida duração e configuração não edita catálogo', async () => {
    const curto = { ...configuracaoPadrao, fechamento: '09:00' };
    assert.equal((await req('PUT', '/configuracao-agenda', curto)).status, 400);
    await req('PATCH', '/servicos/3/ativo', { ativo: false });
    assert.equal((await req('PUT', '/configuracao-agenda', curto)).status, 200);
    assert.equal((await req('PATCH', '/servicos/3/ativo', { ativo: true })).status, 400);
    assert.equal((await req('PUT', '/servicos/1', { ...banho, duracao_minutos: 90 })).status, 400);
    assert.equal((await req('PUT', '/configuracao-agenda', { ...curto, duracoes: { Banho: 5 } })).status, 400);
    assert.equal((await req('GET', '/servicos')).body[0].duracao_minutos, 60);
  });

  test('importação mantém nome, duração legada e preço ausente após mudanças no catálogo', async () => {
    await req('PUT', '/servicos/1', { nome: 'Banho especial', duracao_minutos: 90, preco_centavos: 9990 });
    await req('PATCH', '/servicos/1/ativo', { ativo: false });
    const r = await req('POST', '/importacoes', { origem: 'catalogo-legado-123456',
      clientes: [{ id: 10, nome: 'Tutor Legado', telefone: '' }],
      pets: [{ id: 20, cliente_id: 10, nome: 'Pet Legado', especie: 'Outro', raca: '', porte: 'Médio' }],
      agendamentos: [{ id: 30, pet_id: 20, servico: 'Banho', data_hora: '2020-01-01T03:00' }] });
    assert.equal(r.status, 201);
    const a = r.body.agendamentos[0];
    assert.equal(a.servico_id, 1); assert.equal(a.servico, 'Banho'); assert.equal(a.duracao_minutos, 60); assert.equal(a.preco_centavos, null);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, { pet_id: a.pet_id, servico_id: 1, data_hora: a.data_hora })).status, 200);
  });
});

test('migração do catálogo preserva tabelas, vínculos, duração antiga, sequência e configuração personalizada', () => {
  const pasta = mkdtempSync(join(tmpdir(), 'catalogo-migracao-'));
  const arquivo = join(pasta, 'antigo.sqlite');
  let db = new DatabaseSync(arquivo);
  try {
    db.exec(`CREATE TABLE clientes(id INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL, telefone TEXT NOT NULL);
      CREATE TABLE pets(id INTEGER PRIMARY KEY AUTOINCREMENT, cliente_id INTEGER NOT NULL REFERENCES clientes(id),
        nome TEXT NOT NULL, especie TEXT NOT NULL, raca TEXT NOT NULL, porte TEXT NOT NULL, cuidados TEXT NOT NULL DEFAULT '', preferencias TEXT NOT NULL DEFAULT '');
      CREATE TABLE agendamentos(id INTEGER PRIMARY KEY AUTOINCREMENT, pet_id INTEGER NOT NULL REFERENCES pets(id),
        data_hora TEXT NOT NULL, servico TEXT NOT NULL, status TEXT NOT NULL, duracao_minutos INTEGER NOT NULL);
      CREATE TABLE configuracao_agenda(id INTEGER PRIMARY KEY, dados TEXT NOT NULL);
      CREATE TABLE importacoes(origem TEXT PRIMARY KEY, resultado TEXT NOT NULL);
      INSERT INTO clientes VALUES(7, 'Ana Maria', '');
      INSERT INTO pets VALUES(11, 7, 'Rex', 'Outro', '', 'Médio', 'Cuidado com as patas.', 'Tosa baixa.');
      INSERT INTO agendamentos VALUES(30, 11, '2020-01-01T03:00:00.000', 'Banho', 'concluido', 75);
      INSERT INTO agendamentos VALUES(99, 11, '2020-01-02T03:00:00.000', 'Tosa', 'agendado', 60);
      DELETE FROM agendamentos WHERE id = 99;
      INSERT INTO importacoes VALUES('origem-antiga-123456', '{}');`);
    db.prepare('INSERT INTO configuracao_agenda VALUES(1, ?)').run(JSON.stringify({ ...configuracaoPadrao,
      duracoes: { Banho: 90, Tosa: 45, 'Banho e Tosa': 135 } }));
    const raiz = db.prepare("SELECT rootpage FROM sqlite_master WHERE name = 'agendamentos'").get().rootpage;
    db.close(); db = abrirBanco(arquivo);
    const estado = consultarEstado(db), a = estado.agendamentos[0];
    assert.equal(db.prepare("SELECT rootpage FROM sqlite_master WHERE name = 'agendamentos'").get().rootpage, raiz);
    assert.equal(a.id, 30); assert.equal(a.pet_id, 11); assert.equal(a.status, 'concluido');
    assert.equal(a.duracao_minutos, 75); assert.equal(a.preco_centavos, null); assert.equal(a.servico_id, 1);
    assert.deepEqual(estado.servicos.map(s => s.duracao_minutos), [90, 45, 135]);
    assert.equal(estado.clientes[0].pets[0].cuidados, 'Cuidado com as patas.');
    assert.equal(estado.clientes[0].pets[0].preferencias, 'Tosa baixa.');
    assert.equal(db.prepare('SELECT COUNT(*) n FROM importacoes').get().n, 1);
    assert.equal('duracoes' in JSON.parse(db.prepare('SELECT dados FROM configuracao_agenda').get().dados), false);
    db.prepare('UPDATE servicos SET nome = ?, nome_chave = ?, ativo = 0, preco_centavos = 0 WHERE id = 1').run('Banho especial', 'banho especial');
    db.close(); db = abrirBanco(arquivo);
    assert.equal(consultarEstado(db).servicos.length, 3);
    assert.equal(consultarEstado(db).servicos[0].ativo, false);
    assert.equal(consultarEstado(db).servicos[0].preco_centavos, 0);
    assert.equal(consultarEstado(db).agendamentos[0].servico, 'Banho');
    const novo = db.prepare("INSERT INTO agendamentos(pet_id,data_hora,servico,status,duracao_minutos,servico_id) VALUES(11,'2030-01-01T09:00','Tosa','agendado',45,2)").run();
    assert.ok(Number(novo.lastInsertRowid) > 99);
    assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), []);
  } finally { db.close(); rmSync(pasta, { recursive: true, force: true }); }
});
