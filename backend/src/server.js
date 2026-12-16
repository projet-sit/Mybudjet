const app = require('./app');
const env = require('./config/env');

const server = app.listen(env.port, () => {
  const dbTarget = env.database.connectionString
    ? 'DATABASE_URL (hébergement managé)'
    : `${env.database.host}:${env.database.port}/${env.database.database}`;
  console.log(`\nMYBUDGET API démarrée : http://localhost:${env.port}/api/v1/health`);
  console.log(`Environnement : ${env.nodeEnv}`);
  console.log(`Base PostgreSQL : ${dbTarget}`);
});
require('./services/notificationHub').initialize(server);
if (env.nodeEnv !== 'test') {
  require('./services/securityAlertWorker').startSecurityAlertWorker();
  // refreshActiveBlocks est fail-open : si la DB n'est pas prête au démarrage,
  // le blocage d'IP ne fonctionne pas tant que la première requête n'est pas reçue.
  void require('./middlewares/securityMonitor').refreshActiveBlocks(true).catch(() => {});
}

module.exports = server;
