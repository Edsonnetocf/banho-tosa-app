import { configuracaoPadrao, lerConfiguracao } from './agenda.js';
import { DatabaseSync } from 'node:sqlite';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { listarServicos, servicosIniciais } from './servicos.js';
import { chaveNome } from './validacoes.js';
import { horariosReais } from './atendimento.js';
import { listarProfissionais } from './profissionais.js';

export function abrirBanco(caminho) {
  if (caminho !== ':memory:') {
    mkdirSync(dirname(caminho), { recursive: true });
  }

  const db = new DatabaseSync(caminho);

  db.exec(`
    PRAGMA foreign_keys = ON;
    PRAGMA busy_timeout = 5000;
    CREATE TABLE IF NOT EXISTS importacoes (
      origem TEXT PRIMARY KEY,
      resultado TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS clientes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nome TEXT NOT NULL,
      telefone TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS pets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      cliente_id INTEGER NOT NULL,
      nome TEXT NOT NULL,
      especie TEXT NOT NULL,
      raca TEXT NOT NULL,
      porte TEXT NOT NULL,
      cuidados TEXT NOT NULL DEFAULT '',
      preferencias TEXT NOT NULL DEFAULT '',
      FOREIGN KEY (cliente_id)
        REFERENCES clientes (id)
        ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS agendamentos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      pet_id INTEGER NOT NULL,
      data_hora TEXT NOT NULL,
      servico TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'agendado' CHECK(status IN ('agendado','em_atendimento','concluido','cancelado')),
      duracao_minutos INTEGER NOT NULL DEFAULT 60 CHECK(duracao_minutos BETWEEN 5 AND 480),
      FOREIGN KEY (pet_id)
        REFERENCES pets (id)
        ON DELETE RESTRICT
    );
  `);

  // Acrescenta informações do pet sem recriar registros nem seus vínculos.
  executarTransacao(db, () => {
    const colunas = db.prepare('PRAGMA table_info(pets)').all();
    for (const campo of ['cuidados', 'preferencias']) {
      if (!colunas.some(c => c.name === campo)) {
        db.exec(`ALTER TABLE pets ADD COLUMN ${campo} TEXT NOT NULL DEFAULT ''`);
      }
    }
  });

  // A tabela antiga tinha UNIQUE no início: é necessário recriá-la para
  // manter cancelamentos e permitir reutilizar o horário sem apagar o histórico.
  if (!db.prepare('PRAGMA table_info(agendamentos)').all().some(c => c.name === 'status')) {
    executarTransacao(db, () => {
      const sequencia = db.prepare("SELECT seq FROM sqlite_sequence WHERE name = 'agendamentos'").get()?.seq ?? 0;
      db.exec(`CREATE TABLE agendamentos_novos (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          pet_id INTEGER NOT NULL REFERENCES pets(id) ON DELETE RESTRICT,
          data_hora TEXT NOT NULL, servico TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'agendado' CHECK(status IN ('agendado','em_atendimento','concluido','cancelado')),
          duracao_minutos INTEGER NOT NULL DEFAULT 60 CHECK(duracao_minutos BETWEEN 5 AND 480));
        INSERT INTO agendamentos_novos(id, pet_id, data_hora, servico, duracao_minutos)
          SELECT id, pet_id, data_hora, servico,
            CASE WHEN servico = 'Banho e Tosa' THEN 120 ELSE 60 END FROM agendamentos;
        DROP TABLE agendamentos;
        ALTER TABLE agendamentos_novos RENAME TO agendamentos;`);
      const maximo = db.prepare('SELECT COALESCE(MAX(id), 0) AS id FROM agendamentos').get().id;
      db.prepare("DELETE FROM sqlite_sequence WHERE name = 'agendamentos'").run();
      db.prepare('INSERT INTO sqlite_sequence(name, seq) VALUES (?, ?)').run('agendamentos', Math.max(sequencia, maximo));
      if (db.prepare('PRAGMA foreign_key_check').all().length) throw new Error('Migração não preservou os relacionamentos.');
    });
  }
  db.exec(`CREATE INDEX IF NOT EXISTS idx_agendamentos_intervalo ON agendamentos(data_hora, status);
    CREATE TABLE IF NOT EXISTS configuracao_agenda (id INTEGER PRIMARY KEY CHECK(id = 1), dados TEXT NOT NULL);`);
  db.prepare('INSERT OR IGNORE INTO configuracao_agenda(id, dados) VALUES (1, ?)').run(JSON.stringify(configuracaoPadrao));
  executarTransacao(db, () => {
    db.exec(`CREATE TABLE IF NOT EXISTS servicos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nome TEXT NOT NULL, nome_chave TEXT NOT NULL UNIQUE,
      duracao_minutos INTEGER NOT NULL CHECK(duracao_minutos BETWEEN 5 AND 480),
      preco_centavos INTEGER CHECK(preco_centavos IS NULL OR (typeof(preco_centavos) = 'integer' AND preco_centavos >= 0)),
      ativo INTEGER NOT NULL DEFAULT 1 CHECK(ativo IN (0, 1))
    );`);
    const colunas = db.prepare('PRAGMA table_info(agendamentos)').all();
    if (!colunas.some(c => c.name === 'servico_id')) {
      const config = JSON.parse(db.prepare('SELECT dados FROM configuracao_agenda WHERE id = 1').get().dados);
      for (const [nome, duracao] of Object.entries(servicosIniciais)) {
        db.prepare('INSERT INTO servicos(nome, nome_chave, duracao_minutos) VALUES (?, ?, ?)')
          .run(nome, chaveNome(nome), config.duracoes?.[nome] ?? duracao);
      }
      db.exec('ALTER TABLE agendamentos ADD COLUMN servico_id INTEGER REFERENCES servicos(id) ON DELETE RESTRICT');
      db.exec('ALTER TABLE agendamentos ADD COLUMN preco_centavos INTEGER');
      for (const a of db.prepare('SELECT DISTINCT servico FROM agendamentos').all()) {
        // Preserva também eventuais nomes históricos fora da lista inicial.
        if (!db.prepare('SELECT id FROM servicos WHERE nome_chave = ?').get(chaveNome(a.servico))) {
          db.prepare('INSERT INTO servicos(nome, nome_chave, duracao_minutos, ativo) VALUES (?, ?, 60, 0)')
            .run(a.servico, chaveNome(a.servico));
        }
        const s = db.prepare('SELECT id FROM servicos WHERE nome_chave = ?').get(chaveNome(a.servico));
        db.prepare('UPDATE agendamentos SET servico_id = ? WHERE servico = ?').run(s.id, a.servico);
      }
      delete config.duracoes;
      db.prepare('UPDATE configuracao_agenda SET dados = ? WHERE id = 1').run(JSON.stringify(config));
    }
    if (db.prepare('PRAGMA foreign_key_check').all().length) throw new Error('Migração não preservou os relacionamentos.');
  });
  executarTransacao(db, () => {
    db.exec(`CREATE TABLE IF NOT EXISTS profissionais (
      id INTEGER PRIMARY KEY AUTOINCREMENT, nome TEXT NOT NULL,
      nome_chave TEXT NOT NULL UNIQUE, ativo INTEGER NOT NULL DEFAULT 1 CHECK(ativo IN (0, 1))
    );`);
    if (!db.prepare('PRAGMA table_info(agendamentos)').all().some(c => c.name === 'profissional_id')) {
      db.exec('ALTER TABLE agendamentos ADD COLUMN profissional_id INTEGER REFERENCES profissionais(id) ON DELETE RESTRICT');
    }
  });
  executarTransacao(db, () => {
    const colunas = db.prepare('PRAGMA table_info(agendamentos)').all();
    for (const coluna of ['chegada_em', 'inicio_real_em', 'conclusao_em', 'retirada_em']) {
      if (!colunas.some(c => c.name === coluna)) db.exec(`ALTER TABLE agendamentos ADD COLUMN ${coluna} TEXT`);
    }
    if (!colunas.some(c => c.name === 'observacoes')) db.exec("ALTER TABLE agendamentos ADD COLUMN observacoes TEXT NOT NULL DEFAULT ''");
    if (!colunas.some(c => c.name === 'acompanhamento')) db.exec('ALTER TABLE agendamentos ADD COLUMN acompanhamento INTEGER NOT NULL DEFAULT 0 CHECK(acompanhamento IN (0, 1))');
  });
  return db;
}

export function executarTransacao(db, operacao) {
  db.exec('BEGIN IMMEDIATE');

  try {
    const resultado = operacao();

    db.exec('COMMIT');

    return resultado;
  } catch (erro) {
    db.exec('ROLLBACK');

    throw erro;
  }
}

export function listarClientes(db) {
  const clientes = db.prepare(`
    SELECT id, nome, telefone
    FROM clientes
    ORDER BY nome COLLATE NOCASE
  `).all();

  const pets = db.prepare(`
    SELECT id, cliente_id, nome, especie, raca, porte, cuidados, preferencias
    FROM pets
    ORDER BY nome COLLATE NOCASE
  `).all();

  return clientes.map((cliente) => ({
    ...cliente,
    pets: pets.filter((pet) => pet.cliente_id === cliente.id)
  }));
}

export function consultarEstado(db, fusoHorario = 'America/Sao_Paulo') {
  const clientes = listarClientes(db);

  const agendamentos = db.prepare(`
    SELECT
      a.id,
      a.pet_id,
      a.data_hora,
      a.servico,
      a.status,
      a.duracao_minutos,
      a.servico_id,
      a.preco_centavos,
      a.profissional_id,
      a.observacoes,
      a.acompanhamento,
      a.chegada_em, a.inicio_real_em, a.conclusao_em, a.retirada_em,
      profissional.nome AS profissional_nome,
      p.nome AS pet_nome,
      c.nome AS cliente_nome
    FROM agendamentos a
    INNER JOIN pets p ON p.id = a.pet_id
    INNER JOIN clientes c ON c.id = p.cliente_id
    LEFT JOIN profissionais profissional ON profissional.id = a.profissional_id
    ORDER BY a.data_hora
  `).all().map(a => {
    const { chegada_em, inicio_real_em, conclusao_em, retirada_em, ...dados } = a;
    return { ...dados, acompanhamento: Boolean(a.acompanhamento), horarios_reais: horariosReais(a, fusoHorario) };
  });

  return {
    clientes,
    agendamentos,
    servicos: listarServicos(db),
    profissionais: listarProfissionais(db),
    configuracao_agenda: lerConfiguracao(db)
  };
}
