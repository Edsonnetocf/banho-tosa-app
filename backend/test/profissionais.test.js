import assert from 'node:assert/strict';
import { once } from 'node:events';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { abrirBanco, consultarEstado } from '../src/database.js';
import { criarApp } from '../src/app.js';

describe('Agendamento por profissional', () => {
  let db, servidor, url, pet1, pet2, prof1, prof2;
  async function req(method, path, body) {
    const r = await fetch(url + path, { method, headers: { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: r.status, body: await r.json(), location: r.headers.get('location') };
  }
  function dados(pet = pet1, profissional = prof1, hora = '09:00', servico = 1) {
    return { pet_id: pet, profissional_id: profissional, servico_id: servico, data_hora: `2030-05-20T${hora}` };
  }
  const criar = (...args) => req('POST', '/agendamentos', dados(...args));
  function legado(hora = '09:00', pet = pet1, status = 'agendado') {
    return Number(db.prepare(`INSERT INTO agendamentos(pet_id, data_hora, servico, servico_id, duracao_minutos, preco_centavos, status)
      VALUES (?, ?, 'Banho', 1, 60, 4590, ?)`).run(pet, `2030-05-20T${hora}:00.000`, status).lastInsertRowid);
  }
  beforeEach(async () => {
    db = abrirBanco(':memory:');
    servidor = criarApp(db, { agora: () => new Date('2026-12-02T15:00:00Z') }).listen(0, '127.0.0.1');
    await once(servidor, 'listening'); url = `http://127.0.0.1:${servidor.address().port}/api`;
    const c = await req('POST', '/clientes', { nome: 'Ana Maria', telefone: '', pet: { nome: 'Rex', especie: 'Cachorro', raca: '', porte: 'Médio' } });
    pet1 = c.body.clientes[0].pets[0].id;
    const outro = await req('POST', `/clientes/${c.body.clientes[0].id}/pets`, { nome: 'Luna', especie: 'Gato', raca: '', porte: 'Pequeno' });
    pet2 = outro.body.clientes[0].pets.find(p => p.nome === 'Luna').id;
    // A migração não cria funcionários nem atribui os registros antigos.
    assert.deepEqual((await req('GET', '/profissionais')).body, []);
    prof1 = Number((await req('POST', '/profissionais', { nome: 'Ana Profissional' })).location.split('/').at(-1));
    prof2 = Number((await req('POST', '/profissionais', { nome: 'Bruno Profissional' })).location.split('/').at(-1));
  });
  afterEach(async () => { await new Promise(r => servidor.close(r)); db.close(); });

  test('cadastro normaliza nome, mantém identificador e bloqueia duplicatas inclusive inativas', async () => {
    const criado = await req('POST', '/profissionais', { nome: '  João   da Silva  ' });
    assert.equal(criado.status, 201);
    const id = Number(criado.location.split('/').at(-1));
    assert.equal(criado.body.profissionais.find(p => p.id === id).nome, 'João da Silva');
    assert.equal((await req('POST', '/profissionais', { nome: 'JOAO  DA SILVA' })).status, 409);
    await req('PATCH', `/profissionais/${id}/ativo`, { ativo: false });
    assert.equal((await req('POST', '/profissionais', { nome: 'joão da silva' })).status, 409);
    assert.equal((await req('PUT', `/profissionais/${prof2}`, { nome: 'Joao da Silva' })).status, 409);
    const editado = await req('PUT', `/profissionais/${id}`, { nome: 'João Souza' });
    assert.deepEqual(editado.body.profissionais.find(p => p.id === id), { id, nome: 'João Souza', ativo: false });
    assert.equal((await req('PATCH', `/profissionais/${id}/ativo`, { ativo: true })).status, 200);
  });

  test('valida nome, tipo, limite, situação e identificador sem gravação parcial', async () => {
    for (const nome of ['', '  ', null, 7, true, [], 'x'.repeat(121), 'Ana\0']) {
      assert.equal((await req('POST', '/profissionais', { nome })).status, 400);
      assert.equal((await req('PUT', `/profissionais/${prof1}`, { nome })).status, 400);
    }
    for (const ativo of [0, 'true', null, [], {}]) {
      assert.equal((await req('PATCH', `/profissionais/${prof1}/ativo`, { ativo })).status, 400);
    }
    assert.equal((await req('PUT', '/profissionais/0', { nome: 'Ana' })).status, 400);
    assert.equal((await req('PUT', '/profissionais/999', { nome: 'Ana' })).status, 404);
    assert.equal((await req('PATCH', '/profissionais/999/ativo', { ativo: true })).status, 404);
    assert.equal((await req('GET', '/profissionais')).body.length, 2);
    assert.equal((await req('POST', '/profissionais', { nome: 'a'.repeat(120) })).status, 201);
  });

  test('novos atendimentos exigem um profissional ativo e existente', async () => {
    const sem = dados(); delete sem.profissional_id;
    assert.equal((await req('POST', '/agendamentos', sem)).body.codigo, 'PROFISSIONAL_OBRIGATORIO');
    for (const id of [null, 0, true, 'abc', 999]) assert.equal((await criar(pet1, id)).status, 400);
    await req('PATCH', `/profissionais/${prof1}/ativo`, { ativo: false });
    assert.equal((await criar()).body.codigo, 'PROFISSIONAL_INDISPONIVEL');
    assert.equal((await criar(pet1, prof2)).status, 201);
  });

  test('intervalos do mesmo profissional conflitam, mas o término permite encaixe exato', async () => {
    assert.equal((await criar(pet1, prof1, '09:00', 3)).status, 201);
    for (const hora of ['08:30', '09:00', '09:30', '10:45']) {
      assert.equal((await criar(pet2, prof1, hora)).body.codigo, 'HORARIO_OCUPADO');
    }
    assert.equal((await criar(pet2, prof1, '11:00')).status, 201);
  });

  test('profissionais distintos atendem simultaneamente, mas o mesmo pet não', async () => {
    assert.equal((await criar(pet1, prof1)).status, 201);
    assert.equal((await criar(pet2, prof2)).status, 201);
    assert.equal((await criar(pet1, prof2, '09:30')).body.codigo, 'HORARIO_OCUPADO');
    assert.equal((await criar(pet1, prof2, '10:00')).status, 201);
  });

  test('mudanças de profissional ou pet revalidam conflitos mesmo sem trocar horário', async () => {
    const a = (await criar(pet1, prof1)).body.agendamentos[0];
    await criar(pet2, prof2);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, dados(pet1, prof2))).status, 409);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, dados(pet2, prof1))).status, 409);
    const atual = (await req('GET', `/agendamentos/${a.id}`)).body;
    assert.equal(atual.profissional_id, prof1); assert.equal(atual.pet_id, pet1);
  });

  test('cancelamento libera intervalos e reativação confere profissional e pet novamente', async () => {
    const a = (await criar()).body.agendamentos[0];
    await req('PATCH', `/agendamentos/${a.id}/status`, { status: 'cancelado' });
    assert.equal((await criar(pet2, prof1)).status, 201);
    assert.equal((await req('PATCH', `/agendamentos/${a.id}/status`, { status: 'agendado' })).status, 409);
    await req('PATCH', '/agendamentos/2/status', { status: 'cancelado' });
    assert.equal((await criar(pet1, prof2)).status, 201);
    assert.equal((await req('PATCH', `/agendamentos/${a.id}/status`, { status: 'agendado' })).status, 409);
    await req('PATCH', '/agendamentos/3/status', { status: 'cancelado' });
    assert.equal((await req('PATCH', `/agendamentos/${a.id}/status`, { status: 'agendado' })).status, 200);
  });

  test('profissional desativado fica nos vínculos e pode ser mantido somente naquele atendimento', async () => {
    const a = (await criar()).body.agendamentos[0];
    await req('PATCH', `/profissionais/${prof1}/ativo`, { ativo: false });
    const editado = await req('PUT', `/agendamentos/${a.id}`, dados(pet1, prof1, '10:00'));
    assert.equal(editado.status, 200); assert.equal(editado.body.agendamentos[0].profissional_id, prof1);
    assert.equal((await criar(pet2, prof1, '12:00')).status, 400);
    await req('PUT', `/profissionais/${prof1}`, { nome: 'Ana Souza' });
    assert.equal((await req('GET', `/agendamentos/${a.id}`)).body.profissional_nome, 'Ana Souza');
    // Um cliente antigo omite o campo sem apagar a atribuição existente.
    const antigo = dados(pet1, prof1, '10:00'); delete antigo.profissional_id;
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, antigo)).body.agendamentos[0].profissional_id, prof1);
    assert.equal((await req('PUT', `/agendamentos/${a.id}`, dados(pet1, null, '10:00'))).status, 400);
  });

  test('registro sem profissional bloqueia todos até receber um responsável', async () => {
    const id = legado();
    assert.equal((await criar(pet2, prof1, '09:30')).status, 409);
    assert.equal((await criar(pet2, prof2, '09:30')).status, 409);
    const sem = await req('PUT', `/agendamentos/${id}`, dados(pet1, null));
    assert.equal(sem.status, 200); assert.equal(sem.body.agendamentos[0].profissional_id, null);
    assert.equal((await req('PUT', `/agendamentos/${id}`, dados())).status, 200);
    assert.equal((await criar(pet2, prof2)).status, 201);
    assert.equal((await criar(pet1, prof2, '09:30')).status, 409);
    const a = (await req('GET', `/agendamentos/${id}`)).body;
    assert.equal(a.preco_centavos, 4590); assert.equal(a.duracao_minutos, 60); assert.equal(a.servico, 'Banho');
  });

  test('legado cancelado libera todos e só reativa sem conflito', async () => {
    const id = legado('09:00', pet1, 'cancelado');
    assert.equal((await criar(pet2, prof2)).status, 201);
    assert.equal((await req('PATCH', `/agendamentos/${id}/status`, { status: 'agendado' })).status, 409);
    await req('PATCH', '/agendamentos/2/status', { status: 'cancelado' });
    assert.equal((await req('PATCH', `/agendamentos/${id}/status`, { status: 'agendado' })).status, 200);
  });

  test('atribuir profissional a um histórico conserva horário e valores sem impor o expediente atual', async () => {
    const id = legado('03:00');
    db.prepare("UPDATE agendamentos SET data_hora = '2020-01-01T03:00:00.000', duracao_minutos = 75 WHERE id = ?").run(id);
    await req('PUT', '/servicos/1', { nome: 'Banho especial', duracao_minutos: 90, preco_centavos: 9000 });
    const r = await req('PUT', `/agendamentos/${id}`, { ...dados(), data_hora: '2020-01-01T03:00:00.000' });
    assert.equal(r.status, 200);
    assert.equal(r.body.agendamentos[0].profissional_id, prof1);
    assert.equal(r.body.agendamentos[0].duracao_minutos, 75);
    assert.equal(r.body.agendamentos[0].preco_centavos, 4590);
    assert.equal(r.body.agendamentos[0].servico, 'Banho');
  });

  test('requisições concorrentes não reservam o mesmo profissional ou pet; independentes são aceitas', async () => {
    let resultados = await Promise.all([criar(pet1, prof1), criar(pet2, prof1, '09:30')]);
    assert.deepEqual(resultados.map(r => r.status).sort(), [201, 409]);
    resultados = await Promise.all([criar(pet1, prof1, '12:00'), criar(pet1, prof2, '12:30')]);
    assert.deepEqual(resultados.map(r => r.status).sort(), [201, 409]);
    resultados = await Promise.all([criar(pet1, prof1, '15:00'), criar(pet2, prof2, '15:00')]);
    assert.deepEqual(resultados.map(r => r.status), [201, 201]);
  });

  test('importação não atribui profissionais e verifica o intervalo completo contra qualquer responsável', async () => {
    await criar(pet1, prof1);
    const lote = { origem: 'profissionais-legado-12345', clientes: [{ id: 10, nome: 'Tutor Antigo', telefone: '' }],
      pets: [{ id: 20, cliente_id: 10, nome: 'Pet Antigo', especie: 'Outro', raca: '', porte: 'Médio' }],
      agendamentos: [{ id: 30, pet_id: 20, data_hora: '2030-05-20T09:30', servico: 'Banho' }] };
    assert.equal((await req('POST', '/importacoes', lote)).status, 409);
    lote.agendamentos[0].data_hora = '2020-01-01T03:00';
    const r = await req('POST', '/importacoes', lote);
    assert.equal(r.status, 201);
    assert.equal(r.body.agendamentos[0].profissional_id, null);
    assert.equal(r.body.agendamentos[0].preco_centavos, null);
  });
});

test('migração acrescenta vínculo nulo sem inventar profissionais, sem recriar registros e sem perder dados', () => {
  const pasta = mkdtempSync(join(tmpdir(), 'profissionais-migracao-'));
  const arquivo = join(pasta, 'anterior.sqlite');
  let db = abrirBanco(arquivo);
  try {
    // Simula a versão imediatamente anterior, preservando o esquema do catálogo.
    db.exec('ALTER TABLE agendamentos DROP COLUMN profissional_id; DROP TABLE profissionais;');
    db.exec(`INSERT INTO clientes(id, nome, telefone) VALUES(7, 'Ana Maria', '');
      INSERT INTO pets(id,cliente_id,nome,especie,raca,porte,cuidados,preferencias)
        VALUES(11,7,'Rex','Outro','','Médio','Cuidado com as patas.','Tosa baixa.');
      INSERT INTO agendamentos(id,pet_id,data_hora,servico,servico_id,status,duracao_minutos,preco_centavos)
        VALUES(30,11,'2020-01-01T03:00:00.000','Banho',1,'concluido',75,4590);
      INSERT INTO importacoes VALUES('origem-preservada-12345','{}');`);
    const raiz = db.prepare("SELECT rootpage FROM sqlite_master WHERE name = 'agendamentos'").get().rootpage;
    const anterior = consultarSemProfissionais(db);
    db.close(); db = abrirBanco(arquivo);
    const estado = consultarEstado(db);
    assert.deepEqual(estado.profissionais, []);
    assert.equal(db.prepare("SELECT rootpage FROM sqlite_master WHERE name = 'agendamentos'").get().rootpage, raiz);
    assert.deepEqual(db.prepare('SELECT id,pet_id,data_hora,servico,servico_id,status,duracao_minutos,preco_centavos FROM agendamentos').get(), anterior);
    assert.equal(estado.agendamentos[0].profissional_id, null);
    assert.equal(estado.clientes[0].pets[0].cuidados, 'Cuidado com as patas.');
    db.exec("INSERT INTO profissionais(nome,nome_chave) VALUES('Ana','ana'); UPDATE agendamentos SET profissional_id = 1 WHERE id = 30;");
    db.close(); db = abrirBanco(arquivo);
    assert.equal(consultarEstado(db).agendamentos[0].profissional_id, 1);
    assert.equal(consultarEstado(db).profissionais.length, 1);
    assert.equal(db.prepare('SELECT COUNT(*) n FROM importacoes').get().n, 1);
    assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), []);
  } finally { db.close(); rmSync(pasta, { recursive: true, force: true }); }
});
function consultarSemProfissionais(db) {
  return db.prepare('SELECT id,pet_id,data_hora,servico,servico_id,status,duracao_minutos,preco_centavos FROM agendamentos').get();
}
