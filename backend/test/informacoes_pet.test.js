import assert from 'node:assert/strict';
import { once } from 'node:events';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { abrirBanco } from '../src/database.js';
import { criarApp } from '../src/app.js';

const petBase = { nome: 'Rex', especie: 'Cachorro', raca: '', porte: 'Médio' };
const cadastro = pet => ({ nome: 'Ana Maria', telefone: '', pet });

describe('Cuidados e preferências individuais do pet', () => {
  let db, servidor, url;
  beforeEach(async () => {
    db = abrirBanco(':memory:');
    servidor = criarApp(db).listen(0, '127.0.0.1');
    await once(servidor, 'listening');
    url = `http://127.0.0.1:${servidor.address().port}/api`;
  });
  afterEach(async () => {
    await new Promise(resolve => servidor.close(resolve));
    db.close();
  });
  async function req(metodo, caminho, corpo) {
    const r = await fetch(url + caminho, {
      method: metodo, headers: { 'Content-Type': 'application/json' },
      body: corpo === undefined ? undefined : JSON.stringify(corpo),
    });
    return { status: r.status, body: await r.json() };
  }
  const primeiroPet = r => r.body.clientes[0].pets[0];

  test('cria, consulta, edita e limpa preservando pontuação e linhas', async () => {
    const cuidados = 'Sensível ao produto X.\n  Cuidado com as patas!';
    const preferencias = 'Prefere tosa baixa; não usar perfume.';
    const criado = await req('POST', '/clientes', cadastro({ ...petBase,
      cuidados: `  ${cuidados}\n`, preferencias: ` ${preferencias} ` }));
    assert.equal(criado.status, 201);
    const pet = primeiroPet(criado), id = criado.body.clientes[0].id;
    assert.equal(pet.cuidados, cuidados);
    assert.equal(pet.preferencias, preferencias);
    assert.equal((await req('GET', `/clientes/${id}`)).body.pets[0].cuidados, cuidados);
    const editado = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id,
      cuidados: 'Evitar secador quente.', preferencias: 'Acabamento arredondado.\nManter franja.' }));
    assert.equal(editado.status, 200);
    assert.equal(primeiroPet(editado).cuidados, 'Evitar secador quente.');
    assert.equal(primeiroPet(editado).preferencias, 'Acabamento arredondado.\nManter franja.');
    const limpo = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id,
      cuidados: ' \n\t ', preferencias: '' }));
    assert.equal(limpo.status, 200);
    assert.equal(primeiroPet(limpo).cuidados, '');
    assert.equal(primeiroPet(limpo).preferencias, '');
  });

  test('requisição antiga omite campos sem apagá-los; omissão é independente', async () => {
    const criado = await req('POST', '/clientes', cadastro({ ...petBase,
      cuidados: 'Manipular patas devagar.', preferencias: 'Tosa baixa.' }));
    const pet = primeiroPet(criado), id = criado.body.clientes[0].id;
    const antigo = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, nome: 'Rex Junior' }));
    assert.equal(antigo.status, 200);
    assert.equal(primeiroPet(antigo).cuidados, pet.cuidados);
    assert.equal(primeiroPet(antigo).preferencias, pet.preferencias);
    const parcial = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, cuidados: '' }));
    assert.equal(primeiroPet(parcial).cuidados, '');
    assert.equal(primeiroPet(parcial).preferencias, pet.preferencias);
    const inverso = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, cuidados: 'Patas.' }));
    const limparPreferencia = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, preferencias: '' }));
    assert.equal(primeiroPet(limparPreferencia).cuidados, primeiroPet(inverso).cuidados);
    assert.equal(primeiroPet(limparPreferencia).preferencias, '');
  });

  test('criações antigas e inclusão via PUT começam vazias', async () => {
    const criado = await req('POST', '/clientes', cadastro(petBase));
    assert.equal(primeiroPet(criado).cuidados, '');
    assert.equal(primeiroPet(criado).preferencias, '');
    const id = criado.body.clientes[0].id;
    const adicionado = await req('POST', `/clientes/${id}/pets`, { ...petBase, nome: 'Luna' });
    assert.equal(adicionado.status, 201);
    assert.equal(adicionado.body.clientes[0].pets.find(p => p.nome === 'Luna').cuidados, '');
    const viaPut = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, nome: 'Bia' }));
    assert.equal(viaPut.status, 200);
    assert.equal(viaPut.body.clientes[0].pets.find(p => p.nome === 'Bia').preferencias, '');
  });

  test('dois pets do mesmo tutor mantêm informações independentes', async () => {
    const criado = await req('POST', '/clientes', cadastro({ ...petBase, cuidados: 'Patas sensíveis.' }));
    const primeiro = primeiroPet(criado), id = criado.body.clientes[0].id;
    const segundo = await req('POST', `/clientes/${id}/pets`, { ...petBase, nome: 'Luna',
      cuidados: 'Evitar perfume.', preferencias: 'Tosa baixa.' });
    assert.equal(segundo.status, 201);
    const luna = segundo.body.clientes[0].pets.find(p => p.nome === 'Luna');
    const editado = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: luna.id,
      nome: 'Luna', cuidados: '', preferencias: 'Manter franja.' }));
    assert.deepEqual(editado.body.clientes[0].pets.find(p => p.id === primeiro.id), primeiro);
    assert.equal(editado.body.clientes[0].pets.find(p => p.id === luna.id).preferencias, 'Manter franja.');
  });

  for (const campo of ['cuidados', 'preferencias']) {
    test(`${campo}: valida tipo e limite em criação, edição e inclusão de pet sem gravação parcial`, async () => {
      const criado = await req('POST', '/clientes', cadastro({ ...petBase, [campo]: 'Texto preservado.' }));
      const pet = primeiroPet(criado), id = criado.body.clientes[0].id;
      for (const valor of [null, 7, true, [], {}, 'á'.repeat(501)]) {
        const invalido = { ...petBase, [campo]: valor };
        assert.equal((await req('POST', '/clientes', cadastro(invalido))).status, 400);
        assert.equal((await req('POST', `/clientes/${id}/pets`, invalido)).status, 400);
        assert.equal((await req('PUT', `/clientes/${id}`, { ...cadastro({ ...invalido, id: pet.id }), nome: 'Outro Nome' })).status, 400);
      }
      const estado = (await req('GET', '/estado')).body;
      assert.equal(estado.clientes.length, 1);
      assert.equal(estado.clientes[0].nome, 'Ana Maria');
      assert.equal(estado.clientes[0].pets.length, 1);
      assert.equal(estado.clientes[0].pets[0][campo], 'Texto preservado.');
      // Mesma contagem de caracteres visíveis utilizada pelo TextFormField.
      for (const caractere of ['á', 'a\u0301', '🐾']) {
        const limite = await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, [campo]: caractere.repeat(500) }));
        assert.equal(limite.status, 200);
        assert.equal(primeiroPet(limite)[campo], caractere.repeat(500));
        assert.equal((await req('PUT', `/clientes/${id}`, cadastro({ ...petBase, id: pet.id, [campo]: caractere.repeat(501) }))).status, 400);
      }
    });
  }

  test('importação legada continua legível sem campos novos e mantém repetição protegida', async () => {
    const lote = { origem: 'legado-cuidados-123456', clientes: [{ id: 20, nome: 'Ana Maria', telefone: '' }],
      pets: [{ ...petBase, id: 30, cliente_id: 20 }], agendamentos: [] };
    const importado = await req('POST', '/importacoes', lote);
    assert.equal(importado.status, 201);
    assert.equal(primeiroPet(importado).cuidados, '');
    assert.equal(primeiroPet(importado).preferencias, '');
    const repetido = await req('POST', '/importacoes', lote);
    assert.equal(repetido.body.importacao.repetida, true);
    assert.equal(repetido.body.clientes.length, 1);
  });
});
