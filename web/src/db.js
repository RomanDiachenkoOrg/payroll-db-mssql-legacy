// Database access. The application only ever calls stored procedures.
const sql = require('mssql');

const config = {
  server: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 1433),
  user: process.env.DB_USER || 'sa',
  password: process.env.DB_PASSWORD || 'Payr0ll!Dev2019',
  database: process.env.DB_NAME || 'PayrollDB',
  options: { encrypt: false, trustServerCertificate: true },
  pool: { max: 10, min: 0, idleTimeoutMillis: 30000 },
};

let poolPromise;

function getPool() {
  if (!poolPromise) {
    poolPromise = new sql.ConnectionPool(config).connect().catch((err) => {
      poolPromise = null;
      throw err;
    });
  }
  return poolPromise;
}

/**
 * Executes a stored procedure.
 * @param {string} name procedure name, e.g. 'dbo.usp_Employee_Get'
 * @param {object} params plain object of parameter values (types inferred by mssql)
 * @returns {Promise<object[][]>} all result sets
 */
async function exec(name, params = {}) {
  const pool = await getPool();
  const request = pool.request();
  for (const [key, value] of Object.entries(params)) {
    request.input(key, value === '' ? null : value);
  }
  const result = await request.execute(name);
  return result.recordsets;
}

/** First result set of a procedure. */
async function rows(name, params) {
  const sets = await exec(name, params);
  return sets[0] || [];
}

/** First row of the first result set (or null). */
async function one(name, params) {
  const r = await rows(name, params);
  return r[0] || null;
}

async function close() {
  if (poolPromise) {
    const pool = await poolPromise;
    poolPromise = null;
    await pool.close();
  }
}

module.exports = { exec, rows, one, close, sql, config };
