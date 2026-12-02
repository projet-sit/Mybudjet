const readline = require('node:readline/promises');
const { stdin, stdout } = require('node:process');
const db = require('../config/db');
const { validateStrongPassword, hashPassword } = require('../admin/security');

async function readSecret(prompt) {
  if (!stdin.isTTY || typeof stdin.setRawMode !== 'function') throw new Error('Une console interactive est requise.');
  stdout.write(prompt);
  stdin.setRawMode(true);
  stdin.resume();
  return new Promise((resolve, reject) => {
    let value = '';
    const done = (error) => {
      stdin.setRawMode(false);
      stdin.pause();
      stdin.removeListener('data', onData);
      stdout.write('\n');
      error ? reject(error) : resolve(value);
    };
    const onData = (chunk) => {
      for (const character of chunk.toString('utf8')) {
        if (character === '\u0003') return done(new Error('Interrompu.'));
        if (character === '\r' || character === '\n') return done();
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
    const email = (await rl.question('E-mail du premier super administrateur : ')).trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) throw new Error('Adresse e-mail invalide.');
    const existing = await db.query('SELECT count(*)::int AS count FROM admins');
    if (existing.rows[0].count !== 0) throw new Error('Un administrateur existe déjà. Aucun compte n’a été créé.');
    rl.close();
    const password = await readSecret('Mot de passe (12 caractères minimum, non courant) : ');
    const problem = validateStrongPassword(password);
    if (problem) throw new Error(problem);
    const confirmation = await readSecret('Confirme le mot de passe : ');
    if (password !== confirmation) throw new Error('Les mots de passe ne correspondent pas.');
    const passwordHash = await hashPassword(password);
    await db.withTransaction(async (tx) => {
      // Recheck under a table lock so two simultaneous invocations cannot create multiple first admins.
      await tx.query('LOCK TABLE admins IN EXCLUSIVE MODE');
      const count = await tx.query('SELECT count(*)::int AS count FROM admins');
      if (count.rows[0].count !== 0) throw new Error('Un administrateur existe déjà. Aucun compte n’a été créé.');
      const created = await tx.query("INSERT INTO admins(email,password_hash,role,status) VALUES($1,$2,'super_admin','actif') RETURNING id", [email, passwordHash]);
      await tx.query(
        `INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent)
         VALUES($1,'admin.create.initial','admin',$1,$2::jsonb,'local-cli','node admin:create')`,
        [created.rows[0].id, JSON.stringify({ email, role: 'super_admin', createdBy: 'bootstrap_cli' })]
      );
    });
    console.log(`Compte super administrateur créé pour ${email}. La 2FA sera configurée à sa première connexion.`);
  } finally {
    if (!rl.closed) rl.close();
    await db.pool.end();
  }
}

main().catch((error) => {
  console.error(`Création admin impossible : ${error.message}`);
  process.exitCode = 1;
});
