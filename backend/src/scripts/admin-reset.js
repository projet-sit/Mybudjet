const readline = require('node:readline/promises');
const { stdin, stdout } = require('node:process');
const db = require('../config/db');
const { validateStrongPassword, hashPassword } = require('../admin/security');
const { readAdminConfig } = require('../admin/config');
const { sendTelegram } = require('../admin/alerts');

async function readSecret(prompt) {
  if (!stdin.isTTY || typeof stdin.setRawMode !== 'function') throw new Error('Une console interactive est requise.');
  stdout.write(prompt);
  stdin.setRawMode(true);
  stdin.resume();
  return new Promise((resolve, reject) => {
    let value = '';
    const finish = (error) => {
      stdin.setRawMode(false); stdin.pause(); stdin.removeListener('data', onData); stdout.write('\n');
      error ? reject(error) : resolve(value);
    };
    const onData = (chunk) => {
      for (const character of chunk.toString('utf8')) {
        if (character === '\u0003') return finish(new Error('Interrompu.'));
        if (character === '\r' || character === '\n') return finish();
        if (character === '\u007f' || character === '\b') value = value.slice(0, -1);
        else if (character >= ' ') value += character;
      }
    };
    stdin.on('data', onData);
  });
}

async function main() {
  const rl = readline.createInterface({ input: stdin, output: stdout });
  try {
    const email = (await rl.question('E-mail exact de l’administrateur à réinitialiser : ')).trim().toLowerCase();
    const confirmation = (await rl.question(`Pour confirmer, tape RESET ${email} : `)).trim();
    if (confirmation !== `RESET ${email}`) throw new Error('Confirmation incorrecte.');
    const found = await db.query('SELECT id,email FROM admins WHERE lower(email)=$1', [email]);
    const admin = found.rows[0];
    if (!admin) throw new Error('Administrateur introuvable.');
    rl.close();
    const password = await readSecret('Nouveau mot de passe fort (12 caractères minimum) : ');
    const problem = validateStrongPassword(password);
    if (problem) throw new Error(problem);
    if (password !== await readSecret('Confirme le nouveau mot de passe : ')) throw new Error('Les mots de passe ne correspondent pas.');
    const passwordHash = await hashPassword(password);
    await db.withTransaction(async (tx) => {
      await tx.query('UPDATE admins SET password_hash=$2,totp_secret_encrypted=NULL,pending_totp_secret_encrypted=NULL,totp_enabled=FALSE,backup_codes_hashes=\'[]\'::jsonb,last_totp_counter=NULL,failed_login_count=0,locked_until=NULL,last_password_changed_at=now() WHERE id=$1', [admin.id, passwordHash]);
      await tx.query('UPDATE admin_sessions SET revoked_at=now() WHERE admin_id=$1 AND revoked_at IS NULL', [admin.id]);
      await tx.query('UPDATE admin_auth_challenges SET consumed_at=now() WHERE admin_id=$1 AND consumed_at IS NULL', [admin.id]);
      await tx.query("INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent) VALUES($1,'admin.access.reset','admin',$1,'{}'::jsonb,'local-cli','node admin:reset')", [admin.id]);
    });
    await sendTelegram(readAdminConfig(), `Alerte MyBudget Admin : accès réinitialisé pour ${email}. La 2FA sera réactivée à la prochaine connexion.`);
    console.log(`Accès réinitialisé pour ${email}. Toutes ses sessions ont été révoquées; la 2FA sera réinitialisée à la prochaine connexion.`);
  } finally {
    if (!rl.closed) rl.close();
    await db.pool.end();
  }
}

main().catch((error) => {
  console.error(`Réinitialisation admin impossible : ${error.message}`);
  process.exitCode = 1;
});
