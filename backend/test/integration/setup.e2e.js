// Harness d'intégration backend complet avec PostgreSQL en mémoire (pg-mem).
// Joue le vrai serveur Express + vraies migrations SQL, sans Docker ni réseau.
// Usage : const { startApp } = require('./setup.e2e');
const path = require('path');
const fs = require('fs');
const { newDb } = require('pg-mem');

function applyMigrations(db) {
  const dir = path.join(__dirname, '..', '..', 'src', 'database', 'migrations');
  // Migration 012 ne s'applique qu'aux données historiques existantes et utilise
  // UPDATE ... FROM, absent de pg-mem. Chaque base e2e est neuve et ne contient
  // donc aucune donnée à réconcilier.
  const files = fs
    .readdirSync(dir)
    .filter((f) => f.endsWith('.sql') && f !== '012_reconcile_monthly_periods.sql')
    .sort();
  // pg-mem ne supporte pas CREATE EXTENSION, ni les fonctions/triggers plpgsql :
  // on les ignore pour le test (l'app applique les mêmes bornes côté service).
  const stripped = (sql) =>
    sql
      .replace(/CREATE\s+EXTENSION[^;]*;/gi, '')
      .replace(/CREATE\s+OR\s+REPLACE\s+FUNCTION[\s\S]*?LANGUAGE\s+plpgsql\s*;/gi, '')
      .replace(/DROP\s+TRIGGER\s+IF\s+EXISTS[^;]*;/gi, '')
      .replace(/CREATE\s+TRIGGER[\s\S]*?EXECUTE\s+FUNCTION[\s\S]*?;/gi, '')
      // Backfill historique (base vide en test) : pg-mem ne gère pas ce GROUP BY.
      .replace(/INSERT\s+INTO\s+periods[\s\S]*?GROUP\s+BY[^;]*;/gi, '')
      // Les budgets de test démarrent sans anciennes lignes à backfiller.
      .replace(/UPDATE\s+budgets\s+SET[\s\S]*?WHERE\s+start_date\s+IS\s+NULL\s+OR\s+end_date\s+IS\s+NULL\s*;/gi, '')
      // Idem pour l'attachement des anciennes transactions (base vide en test).
      .replace(/UPDATE\s+transactions\s+t[\s\S]*?IS\s+NULL\s*;/gi, '')
      // Budget categories may repeat across periods; the old wallet/category
      // uniqueness is replaced by a period-scoped index in migration 057.
      .replace(/,\s*UNIQUE\s*\(wallet_id\s*,\s*category\)/gi, '')
      // pg-mem gère mal ses index secondaires (recherches par $1 retournent des résultats périmés) :
      // le harness s'en passe — les périodes et transactions restent peu nombreuses en test.
      .replace(/CREATE\s+UNIQUE\s+INDEX[^;]*;/gi, '')
      .replace(/CREATE\s+INDEX[^;]*;/gi, '');
  db.public.none(
    'CREATE TABLE IF NOT EXISTS schema_migrations (name VARCHAR(255) PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT now())',
  );
  for (const file of files) {
    const sql = stripped(fs.readFileSync(path.join(dir, file), 'utf8'));
    db.public.none(sql);
    // Valeur inline (nom de fichier sûr, alphanumérique + tirets + .sql).
    db.public.none(`INSERT INTO schema_migrations (name) VALUES ('${file}')`);
  }
}

/** Démarre tout : base mémoire + migrations + vrai app Express sur port aléatoire. */
async function startApp() {
  const db = newDb();
  const { DataType } = require('pg-mem');
  db.public.registerFunction({
    name: 'gen_random_uuid',
    returns: 'uuid',
    // Sans « impure », pg-mem évalue la valeur par défaut UNE fois par requête
    // et réinsère le même UUID (violation de clé primaire).
    impure: true,
    implementation: () => require('crypto').randomUUID(),
  });
  // PostgreSQL fournit jsonb_typeof pour le CHECK de la migration admin.
  // pg-mem ne l'implémente pas; reproduire le type JSON observé par le test.
  db.public.registerFunction({
    name: 'jsonb_typeof',
    args: [DataType.jsonb],
    returns: DataType.text,
    implementation: (value) => {
      if (value === null) return 'null';
      if (Array.isArray(value)) return 'array';
      if (typeof value === 'object') return 'object';
      if (typeof value === 'string') return 'string';
      if (typeof value === 'boolean') return 'boolean';
      if (typeof value === 'number') return 'number';
      return null;
    },
  });
  db.public.registerFunction({
    name: 'btrim',
    args: [DataType.text],
    returns: DataType.text,
    implementation: (value) => (value == null ? null : String(value).trim()),
  });
  const textArrayType = db.public.getType(DataType.text).asArray();
  db.public.registerFunction({
    name: 'cardinality',
    args: [textArrayType],
    returns: DataType.integer,
    implementation: (arr) => (Array.isArray(arr) ? arr.length : 0),
  });
  db.public.registerOperator({
    operator: '<@',
    left: textArrayType,
    right: textArrayType,
    returns: DataType.bool,
    implementation: (left, right) =>
      Array.isArray(left) &&
      Array.isArray(right) &&
      left.every((item) => right.includes(item)),
  });
  db.public.registerFunction({
    name: 'to_char',
    args: [DataType.date, DataType.text],
    returns: DataType.text,
    impure: true,
    implementation: (d, fmt) => {
      if (!d) return null;
      const date = new Date(d);
      if (Number.isNaN(date.getTime())) return String(d);
      const pad = (n) => String(n).padStart(2, '0');
      const yyyy = date.getUTCFullYear();
      const mm = pad(date.getUTCMonth() + 1);
      const dd = pad(date.getUTCDate());
      if (fmt === 'YYYY-MM-DD') return `${yyyy}-${mm}-${dd}`;
      if (fmt === 'YYYY-MM') return `${yyyy}-${mm}`;
      return null;
    },
  });
  applyMigrations(db);

  const { Pool: MemPool } = db.adapters.createPg();

  // Les variables doivent être en place avant le premier import de config/env
  // (config/db l'importe), sinon les tokens de test sont signés avec un secret
  // aléatoire généré avant l'initialisation du serveur.
  process.env.NODE_ENV = 'test';
  process.env.JWT_SECRET = 'e2e_secret_for_tests_only_not_for_production';
  process.env.JWT_ACCESS_EXPIRES_IN = '1h';
  process.env.JWT_REFRESH_EXPIRES_IN = '30d';

  // Chaque test a une base neuve. Vider les modules applicatifs empêche les
  // services mis en cache de garder la query function de la base précédente.
  const sourceDir = path.join(__dirname, '..', '..', 'src');
  for (const modulePath of Object.keys(require.cache)) {
    if (modulePath.startsWith(sourceDir + path.sep)) delete require.cache[modulePath];
  }

  // Branche le pool pg-mem sur la config db existante AVANT que l'app ne la charge.
  const configPath = require.resolve('../../src/config/db');
  const dbModule = require(configPath);
  const pool = new MemPool();
  dbModule.pool = pool;
  dbModule.query = (text, params) => pool.query(text, params);
  dbModule.withTransaction = async (handler) => {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const result = await handler(client);
      await client.query('COMMIT');
      return result;
    } catch (err) {
      await client.query('ROLLBACK');
      throw err;
    } finally {
      client.release();
    }
  };
  dbModule.ping = async () => {
    const r = await pool.query('SELECT 1 AS ok');
    return r.rows[0].ok === 1;
  };

  const app = require('../../src/app');
  const server = await new Promise((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const port = server.address().port;
  return { server, db, pool, baseUrl: `http://127.0.0.1:${port}/api/v1` };
}

module.exports = { startApp };
