import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test, describe, beforeEach, afterEach } from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { abrirBanco, consultarEstado } from '../src/database.js';
import { criarApp } from '../src/app.js';
import { configuracaoPadrao } from '../src/agenda.js';

const pet = { nome: 'Rex', especie: 'Cachorro', raca: 'Poodle', porte: 'Médio' };
describe('Melhorias da agenda e cadastro', { concurrency: false }, () => {
  let db, servidor, url, idPet, idCliente;
  async function req(metodo, caminho, corpo) {
    // Responsável explícito da fixture; o banco real não cria profissionais iniciais.
    if (metodo === 'POST' && caminho === '/agendamentos' && corpo?.profissional_id === undefined) {
      let p = db.prepare('SELECT id FROM profissionais LIMIT 1').get();
      if (!p) p = { id: Number(db.prepare("INSERT INTO profissionais(nome, nome_chave) VALUES ('Profissional Teste', 'profissional teste')").run().lastInsertRowid) };
      corpo = { ...corpo, profissional_id: p.id };
    }
    const r = await fetch(url + caminho, { method: metodo,
      headers: { 'Content-Type': 'application/json' }, body: corpo === undefined ? undefined : JSON.stringify(corpo) });
    return { status: r.status, body: await r.json(), location: r.headers.get('location') };
  }
  const agenda = (hora, servico = 'Banho') => ({ pet_id: idPet, data_hora: `2030-05-20T${hora}:00.000`, servico });
  beforeEach(async () => {
    db = abrirBanco(':memory:');
    servidor = criarApp(db, { agora: () => new Date('2026-11-26T15:00:30Z') }).listen(0, '127.0.0.1');
    await once(servidor, 'listening'); url = `http://127.0.0.1:${servidor.address().port}/api`;
    const r = await req('POST', '/clientes', { nome: 'João Silva', telefone: '62999991234', pet });
    idCliente = r.body.clientes[0].id; idPet = r.body.clientes[0].pets[0].id;
  });
  afterEach(async () => { await new Promise(r => servidor.close(r)); db.close(); });
  test('duração define intervalo e permite começar exatamente no término', async () => {
    const a = await req('POST', '/agendamentos', agenda('09:00', 'Banho e Tosa'));
    assert.equal(a.status, 201); assert.equal(a.body.agendamentos[0].duracao_minutos, 120);
    assert.equal(a.body.agendamentos[0].status, 'agendado');
    for (const hora of ['08:30', '09:30', '10:00', '10:45']) {
      const r = await req('POST', '/agendamentos', agenda(hora));
      assert.equal(r.status, 409); assert.equal(r.body.codigo, 'HORARIO_OCUPADO');
    }
    assert.equal((await req('POST', '/agendamentos', agenda('11:00'))).status, 201);
  });
  test('edição exclui o próprio intervalo da comparação e recusa sobreposição', async () => {
    const a = await req('POST', '/agendamentos', agenda('09:00'));
    const caminho = a.location.replace('/api', '');
    assert.equal((await req('PUT', caminho, agenda('09:00'))).status, 200);
    await req('POST', '/agendamentos', agenda('10:00'));
    assert.equal((await req('PUT', caminho, agenda('09:30'))).status, 409);
    assert.equal((await req('GET', caminho)).body.data_hora, '2030-05-20T09:00:00.000');
  });
  test('cancelar mantém registro, libera horário e reativar ocupado é recusado', async () => {
    const a = await req('POST', '/agendamentos', agenda('09:00'));
    const caminho = a.location.replace('/api', '');
    assert.equal((await req('PATCH', caminho + '/status', { status: 'cancelado' })).status, 200);
    assert.equal((await req('POST', '/agendamentos', agenda('09:00'))).status, 201);
    const reativar = await req('PATCH', caminho + '/status', { status: 'agendado' });
    assert.equal(reativar.status, 409);
    assert.equal((await req('GET', caminho)).body.status, 'cancelado');
    assert.equal((await req('GET', '/agendamentos')).body.length, 2);
  });
  test('todos os status são persistidos, valores desconhecidos são recusados', async () => {
    const a = await req('POST', '/agendamentos', agenda('09:00'));
    const caminho = a.location.replace('/api', '');
    // Fixture histórica: correção explícita não cria horários retroativos.
    db.prepare('UPDATE agendamentos SET acompanhamento = 0 WHERE id = ?').run(a.body.agendamentos[0].id);
    for (const status of ['em_atendimento', 'concluido', 'agendado', 'cancelado']) {
      assert.equal((await req('PATCH', caminho + '/status', { status, confirmar_correcao: true })).status, 200);
      assert.equal((await req('GET', caminho)).body.status, status);
    }
    for (const status of ['inventado', null, 1]) assert.equal((await req('PATCH', caminho + '/status', { status })).status, 400);
    assert.equal((await req('PATCH', '/agendamentos/999/status', { status: 'agendado' })).status, 404);
  });
  test('fim do serviço deve caber no expediente e dia fechado não aceita reserva', async () => {
    for (const hora of ['07:59', '17:01', '18:00']) {
      const r = await req('POST', '/agendamentos', agenda(hora));
      assert.equal(r.status, 400); assert.equal(r.body.codigo, 'FORA_FUNCIONAMENTO');
    }
    assert.equal((await req('POST', '/agendamentos', { ...agenda('09:00'), data_hora: '2030-05-19T09:00' })).status, 400);
    assert.equal((await req('POST', '/agendamentos', agenda('17:00'))).status, 201);
  });
  test('catálogo muda novas durações e preserva as existentes', async () => {
    const a = await req('POST', '/agendamentos', agenda('09:00'));
    const r = await req('PUT', '/servicos/1', { nome: 'Banho', duracao_minutos: 90, preco_centavos: null });
    assert.equal(r.status, 200); assert.equal(r.body.servicos[0].duracao_minutos, 90);
    assert.equal(r.body.agendamentos[0].duracao_minutos, 60);
    const edicao = await req('PUT', a.location.replace('/api', ''), agenda('09:00'));
    assert.equal(edicao.body.agendamentos[0].duracao_minutos, 60);
    const novo = await req('POST', '/agendamentos', agenda('10:00'));
    assert.equal(novo.status, 201); assert.equal(novo.body.agendamentos[1].duracao_minutos, 90);
    assert.equal((await req('POST', '/agendamentos', agenda('11:00'))).status, 409);
  });
  test('configuração inválida não altera os dados e o cliente não impõe a duração', async () => {
    for (const config of [{}, { ...configuracaoPadrao, dias_semana: [] },
      { ...configuracaoPadrao, dias_semana: [1, 1] }, { ...configuracaoPadrao, abertura: '19:00' },
      { ...configuracaoPadrao, fechamento: '09:00' }, { ...configuracaoPadrao, duracoes: { Banho: -1 } }]) {
      assert.equal((await req('PUT', '/configuracao-agenda', config)).status, 400);
      assert.deepEqual((await req('GET', '/estado')).body.configuracao_agenda, configuracaoPadrao);
    }
    const r = await req('POST', '/agendamentos', { ...agenda('09:00'), duracao_minutos: 1, status: 'cancelado' });
    assert.equal(r.body.agendamentos[0].duracao_minutos, 60);
    assert.equal(r.body.agendamentos[0].status, 'agendado');
  });
  test('duas reservas concorrentes não ocupam o mesmo intervalo', async () => {
    const r = await Promise.all([req('POST', '/agendamentos', agenda('09:00')), req('POST', '/agendamentos', agenda('09:30'))]);
    assert.deepEqual(r.map(i => i.status).sort(), [201, 409]);
    assert.equal((await req('GET', '/agendamentos')).body.length, 1);
  });
  test('adiciona pet sem alterar tutor e Location identifica o novo animal', async () => {
    const r = await req('POST', `/clientes/${idCliente}/pets`, { ...pet, nome: 'Luna', especie: 'Gato' });
    assert.equal(r.status, 201);
    const c = r.body.clientes[0];
    assert.equal(c.nome, 'João Silva'); assert.equal(c.telefone, '(62) 99999-1234');
    assert.equal(c.pets.length, 2); assert.equal(c.pets[0].nome, 'Luna');
    assert.equal(r.location, `/api/clientes/${idCliente}/pets/${c.pets[0].id}`);
    assert.equal((await req('POST', '/clientes/999/pets', pet)).status, 404);
    assert.equal((await req('POST', `/clientes/${idCliente}/pets`, { ...pet, nome: '1' })).status, 400);
    assert.equal((await req('GET', `/clientes/${idCliente}`)).body.pets.length, 2);
  });
  test('novo pet mantém aviso de duplicidade e exige confirmação explícita', async () => {
    const caminho = `/clientes/${idCliente}/pets`;
    assert.equal((await req('POST', caminho, { ...pet, nome: ' rex ' })).body.codigo, 'CADASTRO_DUPLICADO');
    assert.equal((await req('GET', `/clientes/${idCliente}`)).body.pets.length, 1);
    assert.equal((await req('POST', caminho, { ...pet, confirmar_duplicado: 'true' })).status, 400);
    assert.equal((await req('POST', caminho, { ...pet, confirmar_duplicado: true })).status, 201);
  });
});

test('migração preserva IDs, relações, horários, recibos e sequência; reabrir não duplica', () => {
  const pasta = mkdtempSync(join(tmpdir(), 'banho-tosa-migracao-'));
  const arquivo = join(pasta, 'antigo.sqlite');
  let db = new DatabaseSync(arquivo);
  try {
    db.exec(`CREATE TABLE clientes(id INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL, telefone TEXT NOT NULL);
      CREATE TABLE pets(id INTEGER PRIMARY KEY AUTOINCREMENT, cliente_id INTEGER NOT NULL REFERENCES clientes(id) ON DELETE CASCADE,
        nome TEXT NOT NULL, especie TEXT NOT NULL, raca TEXT NOT NULL, porte TEXT NOT NULL);
      CREATE TABLE agendamentos(id INTEGER PRIMARY KEY AUTOINCREMENT, pet_id INTEGER NOT NULL REFERENCES pets(id) ON DELETE RESTRICT,
        data_hora TEXT NOT NULL UNIQUE, servico TEXT NOT NULL);
      CREATE TABLE importacoes(origem TEXT PRIMARY KEY, resultado TEXT NOT NULL);
      INSERT INTO clientes VALUES (3, 'Ana Maria', '');
      INSERT INTO pets VALUES (5, 3, 'Rex', 'Cachorro', '', 'Médio');
      INSERT INTO agendamentos VALUES (1, 5, '2020-01-01T09:00:00.000', 'Banho e Tosa');
      INSERT INTO agendamentos VALUES (2, 5, '2020-01-01T09:30:00.000', 'Banho');
      INSERT INTO agendamentos VALUES (7, 5, '2020-01-02T09:00:00.000', 'Banho');
      DELETE FROM agendamentos WHERE id = 7;
      INSERT INTO importacoes VALUES ('origem-migrada-1234', '{}');`);
    db.close(); db = abrirBanco(arquivo);
    const estado = consultarEstado(db);
    assert.equal(estado.clientes[0].id, 3); assert.equal(estado.clientes[0].pets[0].id, 5);
    assert.equal(estado.clientes[0].pets[0].cuidados, '');
    assert.equal(estado.clientes[0].pets[0].preferencias, '');
    assert.deepEqual(estado.agendamentos.map(a => a.id), [1, 2]);
    assert.deepEqual(estado.agendamentos.map(a => a.duracao_minutos), [120, 60]);
    assert.equal(estado.agendamentos[0].status, 'agendado');
    assert.equal(db.prepare('SELECT COUNT(*) n FROM importacoes').get().n, 1);
    assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), []);
    db.prepare("UPDATE agendamentos SET status = 'cancelado' WHERE id = 1").run();
    db.prepare('UPDATE pets SET cuidados = ?, preferencias = ? WHERE id = 5')
      .run('Cuidado com as patas.\nEvitar perfume.', 'Tosa baixa.');
    const criado = db.prepare("INSERT INTO agendamentos(pet_id,data_hora,servico) VALUES (5,'2020-01-01T09:00:00.000','Banho')").run();
    assert.ok(Number(criado.lastInsertRowid) > 7);
    const config = { ...configuracaoPadrao, abertura: '07:00' };
    db.prepare('UPDATE configuracao_agenda SET dados = ?').run(JSON.stringify(config));
    db.close(); db = abrirBanco(arquivo);
    assert.equal(consultarEstado(db).agendamentos.length, 3);
    assert.equal(consultarEstado(db).clientes[0].pets[0].cuidados, 'Cuidado com as patas.\nEvitar perfume.');
    assert.equal(consultarEstado(db).clientes[0].pets[0].preferencias, 'Tosa baixa.');
    assert.deepEqual(consultarEstado(db).configuracao_agenda, config);
    assert.equal(db.prepare('SELECT status FROM agendamentos WHERE id = 1').get().status, 'cancelado');
  } finally { db.close(); rmSync(pasta, { recursive: true, force: true }); }
});
