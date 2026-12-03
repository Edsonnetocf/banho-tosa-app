import assert from 'node:assert/strict';
import { once } from 'node:events';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { abrirBanco, consultarEstado } from '../src/database.js';
import { criarApp } from '../src/app.js';

describe('Acompanhamento da chegada à retirada', () => {
  let db, servidor, url, agora, id, reserva;
  async function req(method, caminho, dados) {
    const r = await fetch(url + caminho, { method, headers: { 'Content-Type': 'application/json' },
      body: dados === undefined ? undefined : JSON.stringify(dados) });
    return { status: r.status, body: await r.json() };
  }
  const caminho = () => `/agendamentos/${id}`;
  const registro = r => r.body.agendamentos.find(a => a.id === id);
  const ler = async () => (await req('GET', caminho())).body;
  const etapa = evento => req('POST', caminho() + '/atendimento', { evento });
  const status = (status, extra = {}) => req('PATCH', caminho() + '/status', { status, ...extra });
  const desfazer = (evento, instante, extra = {}) => req('POST', caminho() + '/atendimento/desfazer', {
    evento, instante_utc: instante, confirmar_descarte: true, ...extra,
  });
  beforeEach(async () => {
    db = abrirBanco(':memory:');
    agora = new Date('2026-12-02T23:10:30.123Z');
    servidor = criarApp(db, { agora: () => agora }).listen(0, '127.0.0.1');
    await once(servidor, 'listening'); url = `http://127.0.0.1:${servidor.address().port}/api`;
    const c = await req('POST', '/clientes', { nome: 'Ana Maria', telefone: '', pet: {
      nome: 'Rex', especie: 'Cachorro', raca: '', porte: 'Médio', cuidados: 'Patas sensíveis.', preferencias: 'Tosa baixa.',
    } });
    const p = await req('POST', '/profissionais', { nome: 'Bia' });
    await req('PUT', '/servicos/1', { nome: 'Banho', duracao_minutos: 60, preco_centavos: 4590 });
    reserva = { pet_id: c.body.clientes[0].pets[0].id, servico_id: 1,
      profissional_id: p.body.profissionais[0].id, data_hora: '2030-05-20T09:00:00.000' };
    const a = await req('POST', '/agendamentos', reserva);
    assert.equal(a.status, 201); id = a.body.agendamentos[0].id;
  });
  afterEach(async () => { await new Promise(resolve => servidor.close(resolve)); db.close(); });

  test('fluxo completo com referência UTC e exibição comercial, sem mudar a reserva', async () => {
    const original = await ler();
    assert.equal(original.acompanhamento, true); assert.deepEqual(original.horarios_reais, {});
    const estados = ['agendado', 'em_atendimento', 'concluido', 'concluido'];
    const comerciais = ['2026-12-02T21:10:30.123', '2026-12-02T22:10:30.123',
      '2026-12-02T23:10:30.123', '2026-12-03T00:10:30.123'];
    for (const [i, nome] of ['chegada', 'inicio', 'conclusao', 'retirada'].entries()) {
      agora = new Date(`2026-12-03T0${i}:10:30.123Z`);
      const r = await etapa(nome); assert.equal(r.status, 200);
      const a = registro(r); assert.equal(a.status, estados[i]);
      assert.equal(a.horarios_reais[nome].instante_utc, agora.toISOString());
      assert.equal(a.horarios_reais[nome].horario_comercial, comerciais[i]);
      for (const campo of ['id', 'pet_id', 'data_hora', 'duracao_minutos', 'preco_centavos', 'servico_id', 'profissional_id']) {
        assert.equal(a[campo], original[campo]);
      }
    }
    assert.equal((await ler()).horarios_reais.retirada.horario_comercial, '2026-12-03T00:10:30.123');
  });
  test('ações repetidas preservam o primeiro horário e não retrocedem o status', async () => {
    await etapa('chegada'); const primeiro = await ler();
    agora = new Date('2026-12-03T01:00:00Z');
    await etapa('inicio'); await etapa('conclusao'); await etapa('retirada');
    const completo = await ler();
    for (const nome of ['chegada', 'inicio', 'conclusao', 'retirada']) assert.equal((await etapa(nome)).status, 200);
    assert.deepEqual(await ler(), completo);
    assert.deepEqual(completo.horarios_reais.chegada, primeiro.horarios_reais.chegada);
  });
  test('chegadas concorrentes registram um único instante e a conclusão não muda a disponibilidade prevista', async () => {
    const respostas = await Promise.all([etapa('chegada'), etapa('chegada')]);
    assert.deepEqual(respostas.map(r => r.status), [200, 200]);
    assert.deepEqual(registro(respostas[0]).horarios_reais, registro(respostas[1]).horarios_reais);
    await etapa('inicio'); await etapa('conclusao'); await etapa('retirada');
    assert.equal((await req('POST', '/agendamentos', reserva)).status, 409);
    const inicioLivre = { ...reserva, data_hora: '2030-05-20T10:00:00.000' };
    assert.equal((await req('POST', '/agendamentos', inicioLivre)).status, 201);
  });
  test('não permite saltar etapas, status direto ou horários enviados pelo cliente', async () => {
    for (const nome of ['inicio', 'conclusao', 'retirada']) assert.equal((await etapa(nome)).status, 409);
    for (const nome of ['em_atendimento', 'concluido']) {
      assert.equal((await status(nome)).status, 409);
      assert.equal((await status(nome, { confirmar_correcao: true })).status, 409);
    }
    const editado = await req('PUT', caminho(), { ...reserva, status: 'concluido', acompanhamento: false,
      chegada_em: '2000-01-01T00:00:00Z', horarios_reais: { chegada: {} } });
    assert.equal(editado.status, 200); assert.deepEqual(registro(editado).horarios_reais, {});
    const r = await req('POST', caminho() + '/atendimento', { evento: 'chegada', instante_utc: '2000-01-01T00:00:00Z' });
    assert.equal(registro(r).horarios_reais.chegada.instante_utc, agora.toISOString());
  });
  test('valida evento, corpo e identificadores', async () => {
    for (const evento of [null, 1, {}, 'inventado', '__proto__']) assert.equal((await etapa(evento)).status, 400);
    assert.equal((await req('POST', caminho() + '/atendimento', [])).status, 400);
    assert.equal((await req('POST', '/agendamentos/999/atendimento', { evento: 'chegada' })).status, 404);
    assert.equal((await req('POST', '/agendamentos/0/atendimento', { evento: 'chegada' })).status, 400);
  });
  test('relógio anterior à etapa precedente é recusado sem gravação', async () => {
    await etapa('chegada'); const a = await ler();
    agora = new Date('2026-12-01T00:00:00Z');
    assert.equal((await etapa('inicio')).status, 409); assert.deepEqual(await ler(), a);
  });
  test('evento e status são atômicos quando o banco recusa a operação', async () => {
    await etapa('chegada'); const a = await ler();
    db.exec(`CREATE TRIGGER recusar_inicio AFTER UPDATE OF inicio_real_em ON agendamentos
      WHEN NEW.inicio_real_em IS NOT NULL BEGIN SELECT RAISE(ABORT, 'falha de teste'); END;`);
    assert.equal((await etapa('inicio')).status, 500); assert.deepEqual(await ler(), a);
  });
  test('cancelar preserva a chegada e reativar confere disponibilidade', async () => {
    await etapa('chegada'); const chegada = (await ler()).horarios_reais.chegada;
    assert.equal((await status('cancelado')).status, 200);
    assert.equal((await etapa('inicio')).status, 409);
    const outro = await req('POST', '/agendamentos', reserva); assert.equal(outro.status, 201);
    assert.equal((await status('agendado')).status, 409);
    await req('DELETE', `/agendamentos/${outro.body.agendamentos.find(a => a.id !== id).id}`);
    assert.equal((await status('agendado')).status, 200);
    assert.deepEqual((await ler()).horarios_reais.chegada, chegada);
    assert.equal((await etapa('inicio')).status, 200);
  });
  test('cancelamento depois do início exige desfazer explicitamente as marcações posteriores', async () => {
    await etapa('chegada'); await etapa('inicio'); await etapa('conclusao'); await etapa('retirada');
    for (const nome of ['retirada', 'conclusao', 'inicio']) {
      assert.equal((await status('cancelado')).status, 409);
      const a = await ler(); assert.equal((await desfazer(nome, a.horarios_reais[nome].instante_utc)).status, 200);
    }
    assert.equal((await status('cancelado')).status, 200);
    const a = await ler(); assert.ok(a.horarios_reais.chegada); assert.equal(Object.keys(a.horarios_reais).length, 1);
    assert.equal((await desfazer('chegada', a.horarios_reais.chegada.instante_utc)).status, 409);
  });
  test('correção remove só a última etapa, exige confirmação e protege contra repetição/conflito', async () => {
    await etapa('chegada'); await etapa('inicio');
    const a = await ler(), chegada = a.horarios_reais.chegada.instante_utc, inicio = a.horarios_reais.inicio.instante_utc;
    assert.equal((await desfazer('inicio', inicio, { confirmar_descarte: false })).status, 400);
    assert.equal((await desfazer('chegada', chegada)).status, 409);
    assert.equal((await desfazer('inicio', 'outro')).status, 409);
    assert.equal((await desfazer('inicio', inicio)).status, 200);
    assert.equal((await desfazer('inicio', inicio)).status, 200);
    assert.equal((await ler()).status, 'agendado'); assert.deepEqual((await ler()).horarios_reais, { chegada: a.horarios_reais.chegada });
    agora = new Date('2026-12-03T02:00:00Z'); await etapa('inicio');
    assert.equal((await desfazer('inicio', inicio)).status, 409);
    await desfazer('inicio', (await ler()).horarios_reais.inicio.instante_utc);
    await desfazer('chegada', chegada);
    assert.deepEqual((await ler()).horarios_reais, {}); assert.equal((await ler()).acompanhamento, true);
  });
  test('histórico permite correção confirmada sem inventar horários e pode iniciar novo fluxo pela chegada', async () => {
    db.prepare("UPDATE agendamentos SET acompanhamento = 0, status = 'concluido', data_hora = '2020-01-01T03:00:00.000' WHERE id = ?").run(id);
    assert.equal((await etapa('retirada')).status, 409);
    assert.equal((await status('em_atendimento')).status, 409);
    assert.equal((await status('em_atendimento', { confirmar_correcao: true })).status, 200);
    assert.deepEqual((await ler()).horarios_reais, {});
    assert.equal((await status('agendado', { confirmar_correcao: true })).status, 200);
    assert.equal((await etapa('chegada')).status, 200); assert.equal((await ler()).acompanhamento, true);
    const editado = await req('PUT', caminho(), { ...reserva, data_hora: '2020-01-01T03:00:00.000', observacoes: 'Visita antiga.' });
    assert.equal(editado.status, 200); assert.equal(registro(editado).observacoes, 'Visita antiga.');
  });
  test('observações são da visita: criar, editar, preservar omissão e limpar', async () => {
    const texto = 'Tutor trouxe uma toalha.\n  Acabamento diferente nesta visita!';
    assert.equal((await ler()).observacoes, '');
    const r = await req('PUT', caminho(), { ...reserva, observacoes: ` \n${texto}\t ` });
    assert.equal(registro(r).observacoes, texto);
    await etapa('chegada'); await etapa('inicio');
    await req('PUT', caminho(), reserva); assert.equal((await ler()).observacoes, texto);
    const outro = await req('POST', '/agendamentos', { ...reserva, data_hora: '2030-05-21T09:00:00', observacoes: 'Outro dia.' });
    assert.equal(outro.status, 201); assert.equal(registro(outro).observacoes, texto);
    assert.equal(outro.body.clientes[0].pets[0].cuidados, 'Patas sensíveis.');
    assert.equal(outro.body.clientes[0].pets[0].preferencias, 'Tosa baixa.');
    const marcas = (await ler()).horarios_reais;
    for (const valor of ['', ' \n\t ']) {
      const limpo = await req('PUT', caminho(), { ...reserva, observacoes: valor });
      assert.equal(registro(limpo).observacoes, ''); assert.deepEqual(registro(limpo).horarios_reais, marcas);
    }
  });
  test('valida tipo e 500 caracteres visuais em criação/edição, sem gravação parcial', async () => {
    for (const observacoes of [null, 2, true, {}, [], 'á'.repeat(501)]) {
      const antes = consultarEstado(db);
      assert.equal((await req('PUT', caminho(), { ...reserva, observacoes })).status, 400);
      assert.equal((await req('POST', '/agendamentos', { ...reserva, data_hora: '2030-05-21T09:00:00', observacoes })).status, 400);
      assert.deepEqual(consultarEstado(db), antes);
    }
    const texto = 'a\u0301'.repeat(500);
    assert.equal((await req('PUT', caminho(), { ...reserva, observacoes: texto })).status, 200);
    assert.equal((await ler()).observacoes, texto);
    const novo = await req('POST', '/agendamentos', { ...reserva, data_hora: '2030-05-21T09:00:00', observacoes: '  Texto novo.\nSegunda linha!  ' });
    assert.equal(novo.status, 201); assert.equal(novo.body.agendamentos.at(-1).observacoes, 'Texto novo.\nSegunda linha!');
  });
});

test('migração idempotente preserva registros e relacionamentos, sem horários presumidos', () => {
  const pasta = mkdtempSync(join(tmpdir(), 'atendimento-migracao-'));
  const arquivo = join(pasta, 'teste.sqlite'); let db;
  try {
    db = abrirBanco(arquivo);
    db.exec(`INSERT INTO clientes(id,nome,telefone) VALUES(7,'Tutor','');
      INSERT INTO pets(id,cliente_id,nome,especie,raca,porte,cuidados,preferencias) VALUES(11,7,'Rex','Outro','','Médio','Patas.','Tosa baixa.');
      INSERT INTO profissionais(id,nome,nome_chave) VALUES(8,'Ana','ana');
      INSERT INTO agendamentos(id,pet_id,data_hora,servico,servico_id,status,duracao_minutos,preco_centavos,profissional_id)
      VALUES(30,11,'2020-01-01T03:00:00.000','Banho',1,'concluido',75,4590,8);`);
    for (const coluna of ['chegada_em', 'inicio_real_em', 'conclusao_em', 'retirada_em', 'observacoes', 'acompanhamento']) {
      db.exec(`ALTER TABLE agendamentos DROP COLUMN ${coluna}`);
    }
    const pet = db.prepare('SELECT * FROM pets').get(); db.close();
    for (let i = 0; i < 2; i++) {
      db = abrirBanco(arquivo); const a = consultarEstado(db).agendamentos[0];
      assert.equal(a.id, 30); assert.equal(a.pet_id, 11); assert.equal(a.profissional_id, 8); assert.equal(a.servico_id, 1);
      assert.equal(a.status, 'concluido'); assert.equal(a.duracao_minutos, 75); assert.equal(a.preco_centavos, 4590);
      assert.equal(a.data_hora, '2020-01-01T03:00:00.000'); assert.equal(a.observacoes, '');
      assert.equal(a.acompanhamento, false); assert.deepEqual(a.horarios_reais, {});
      assert.deepEqual(db.prepare('SELECT * FROM pets').get(), pet);
      assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), []); db.close(); db = null;
    }
  } finally { db?.close(); rmSync(pasta, { recursive: true }); }
});
