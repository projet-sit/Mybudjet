const { Pool } = require('pg');
const crypto = require('crypto');
const env = require('./env');
const logger = require('../utils/logger');

function statementFingerprint(sql) {
  // A stable identifier for grouping timings; never write SQL text or values to logs.
  return crypto.createHash('sha256').update(String(sql).replace(/\s+/g, ' ').trim()).digest('hex').slice(0, 12);
}

async function measuredQuery(run, sql) {
  const startedAt = process.hrtime.bigint();
  try {
    return await run();
  } finally {
    const durationMs = Number(process.hrtime.bigint() - startedAt) / 1e6;
    if (durationMs >= env.database.slowQueryMs) {
      logger.warn('db_slow_query', {
        statementId: statementFingerprint(sql),
        durationMs: Math.round(durationMs * 10) / 10,
      });
    }
  }
}

const poolOptions = {
  max: env.database.poolMax,
  idleTimeoutMillis: env.database.idleTimeoutMillis,
  connectionTimeoutMillis: env.database.connectionTimeoutMillis,
};

const pool = new Pool(
  env.database.connectionString
    ? {
        ...poolOptions,
        connectionString: env.database.connectionString,
        ssl: env.database.ssl,
      }
    : {
        ...poolOptions,
        host: env.database.host,
        port: env.database.port,
        database: env.database.database,
        user: env.database.user,
        password: env.database.password,
      }
);

pool.on('error', (err) => {
  console.error('[db] erreur inattendue du pool PostgreSQL :', err.message);
});

async function query(text, params) {
  return measuredQuery(() => pool.query(text, params), text);
}

async function withTransaction(handler) {
  const client = await pool.connect();
  const timedClient = {
    query: (text, params) => measuredQuery(() => client.query(text, params), text),
  };
  try {
    await timedClient.query('BEGIN');
    const result = await handler(timedClient);
    await timedClient.query('COMMIT');
    return result;
  } catch (err) {
    await timedClient.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

async function ping() {
  const { rows } = await query('SELECT 1 AS ok');
  return rows[0].ok === 1;
}

module.exports = { pool, query, withTransaction, ping };
