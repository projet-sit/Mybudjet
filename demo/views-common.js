/* ------------------------------------------------------------------
   MyBudget — démo cliquable v2 · vues communes & espace personnel
------------------------------------------------------------------- */

const CAT_ICON = {
  Alimentation: '🛒', Logement: '🏠', Transport: '🚌', Loisirs: '🎬',
  Santé: '💊', Maison: '💡', Abonnements: '📱', Salaire: '💼',
  Business: '💼', Cadeau: '🎁', Autres: '•', Épargne: '☆',
};

const statusbar = () => `
  <div class="statusbar">
    <span>9:41</span>
    <span class="sb-right">
      <svg width="15" height="10" viewBox="0 0 15 10" fill="currentColor"><rect x="0" y="6" width="2.4" height="4" rx="0.8"/><rect x="3.6" y="4" width="2.4" height="6" rx="0.8"/><rect x="7.2" y="2" width="2.4" height="8" rx="0.8"/><rect x="10.8" y="0" width="2.4" height="10" rx="0.8"/></svg>
      <svg width="13" height="10" viewBox="0 0 13 10" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="M1 3.4a8.5 8.5 0 0 1 11 0"/><path d="M3.2 5.8a5.4 5.4 0 0 1 6.6 0"/><circle cx="6.5" cy="8.4" r="0.9" fill="currentColor" stroke="none"/></svg>
      <svg width="20" height="10" viewBox="0 0 20 10" fill="none"><rect x="0.5" y="1" width="16" height="8" rx="2.2" stroke="currentColor" stroke-width="1.2"/><rect x="2" y="2.5" width="11" height="5" rx="1.2" fill="currentColor"/><rect x="17.6" y="3.2" width="1.6" height="3.6" rx="0.8" fill="currentColor"/></svg>
    </span>
  </div>`;

function appHeader(title, sub, opts = {}) {
  const back = opts.backTo
    ? `<button class="back" data-act="go" data-to="${opts.backTo}" aria-label="Retour">${I.back}</button>`
    : '';
  const isPro = opts.pro
    || (typeof route !== 'undefined' && String(route).startsWith('e-'))
    || (typeof S !== 'undefined' && S.space === 'enterprise');
  const right = opts.right || `<div class="avatar"${isPro ? ' style="background:linear-gradient(145deg,#38bdf8,#0369a1)"' : ''}>${isPro ? 'H' : 'U'}</div>`;
  return `
    <div class="appbar">
      ${back}
      <div style="flex:1;min-width:0">
        <div class="greet">${title}</div>
        <div class="sub">${sub}</div>
      </div>
      ${right}
    </div>`;
}

function personalNav(active) {
  const item = (key, to, icon, label) =>
    `<button type="button" class="ni ${active === key ? 'active' : ''}" data-act="tab" data-to="${to}"><span class="ic">${icon}</span>${label}</button>`;
  return `
    <div class="bottomnav">
      ${item('home', 'p-home', I.home, 'Accueil')}
      ${item('ops', 'p-ops', I.ops, 'Opérations')}
      <button type="button" class="fab" data-act="sheet" data-sheet="txn" aria-label="Nouvelle opération">${I.plus}</button>
      ${item('budgets', 'p-budgets', I.pie, 'Budgets')}
      ${item('profile', 'p-profile', I.user, 'Profil')}
    </div>`;
}

function proNav(active) {
  const item = (key, to, icon, label) =>
    `<button type="button" class="ni ${active === key ? 'active' : ''}" data-act="tab" data-to="${to}"><span class="ic">${icon}</span>${label}</button>`;
  return `
    <div class="bottomnav" style="padding-bottom:20px">
      ${item('home', 'e-home', I.home, 'Accueil')}
      ${item('cash', 'e-treasury', I.wallet, 'Trésorerie')}
      ${item('invoices', 'e-invoices', I.doc, 'Factures')}
      ${item('profile', 'e-profile', I.user, 'Profil')}
    </div>`;
}

function menuRow(icon, title, sub, opts = {}) {
  return `
    <button type="button" class="doc-row" data-act="${opts.act || 'go'}"${opts.to ? ` data-to="${opts.to}"` : ''}${opts.sheet ? ` data-sheet="${opts.sheet}"` : ''}${opts.msg ? ` data-msg="${opts.msg}"` : ''}>
      <div class="d-ic">${icon}</div>
      <div class="d-info"><b>${title}</b><span>${sub}</span></div>
      <span style="color:#9fb6c5;font-size:17px">›</span>
    </button>`;
}

function txnRow(t) {
  const isIn = t.type === 'in';
  const icon = isIn ? '↑' : (CAT_ICON[t.cat] || '↓');
  return `
    <div class="txn" data-search="${(t.name + ' ' + t.cat + ' ' + (t.wallet || '') + ' ' + t.date).toLowerCase()}">
      <div class="tile ${isIn ? 'green' : 'red'}">${icon}</div>
      <div class="txn-info"><b>${t.name}</b><span>${t.cat} · ${t.date}${t.wallet ? ' · ' + t.wallet : ''}</span></div>
      <div class="txn-amt ${isIn ? 'in' : 'out'}">${isIn ? '+' : '−'} ${num(t.amount)}</div>
    </div>`;
}

function docRow(d) {
  const st = docStatusLabel(d.status, d.kind);
  return `
    <button type="button" class="doc-row" data-act="open-doc" data-id="${d.id}">
      <div class="d-ic">${I.doc}</div>
      <div class="d-info"><b>${d.id} · ${d.client}</b><span>${d.kind === 'devis' ? 'Devis' : 'Facture'} · ${frShort(d.issued)}</span></div>
      <div style="text-align:right">
        <div style="font-size:11.5px;font-weight:800;font-variant-numeric:tabular-nums">${num(d.amount)}</div>
        <span class="badge ${st.cls}" style="margin-top:3px">${st.label}</span>
      </div>
    </button>`;
}

const badgePlan = () => {
  const p = currentPlan();
  return p ? `<span class="badge blue">${p.name}</span>` : '';
};

/* ---------------------------------------------------------- découverte */

function viewWelcome() {
  return `
    <div class="scr welcome">
      ${statusbar()}
      <div class="hero">
        <div class="logo-badge">M</div>
        <h2>Votre argent,<br>enfin clair.</h2>
        <p class="lead">Suivez vos revenus et vos dépenses, tenez vos budgets et atteignez vos objectifs — seul ou avec votre entreprise.</p>
      </div>
      <div class="mini-features">
        <div class="mini-feature"><div class="mf-ic">${I.chart}</div><div><b>Vue d’ensemble</b><span>Solde, budget et épargne en un coup d’œil</span></div></div>
        <div class="mini-feature"><div class="mf-ic">${I.bell}</div><div><b>Alertes intelligentes</b><span>Prévenu avant de dépasser votre budget</span></div></div>
        <div class="mini-feature"><div class="mf-ic">${I.building}</div><div><b>Espace entreprise</b><span>Factures, trésorerie et équipe</span></div></div>
      </div>
      <button type="button" class="cta" data-act="go" data-to="register">Créer mon compte</button>
      <button type="button" class="ghost" data-act="go" data-to="login">J’ai déjà un compte</button>
      <div class="demo-note" style="margin-top:14px">${I.lock} Démo interactive : aucun paiement réel, aucune donnée envoyée.</div>
    </div>`;
}

function viewLogin() {
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Connexion', 'Espace personnel', { backTo: 'welcome' })}
      <div class="page-title" style="padding-top:0">Content de vous revoir</div>
      <p class="desc">Connectez-vous pour retrouver vos comptes, vos budgets et votre épargne.</p>
      <div class="form-row"><label>Adresse e-mail</label><input class="input" id="login-email" type="email" value="ulrich@example.com" autocomplete="email" /></div>
      <div class="form-row"><label>Mot de passe</label><input class="input" id="login-pass" type="password" value="demo1234" autocomplete="current-password" /></div>
      <div class="row between mt12">
        <span class="small muted">Mot de passe oublié ?</span>
        <button type="button" class="iconbtn" style="width:auto;padding:0 8px;border:0;background:transparent;color:var(--blue);font-size:11.5px;font-weight:700" data-act="toast" data-msg="Un lien de réinitialisation serait envoyé par e-mail (démo).">Réinitialiser</button>
      </div>
      <button type="button" class="cta mt16" data-act="login">Se connecter</button>
      <button type="button" class="ghost" data-act="go" data-to="register">Créer un compte</button>
      <div class="secure mt16">${I.lock} Connexion sécurisée · session protégée</div>
    </div>`;
}

function viewRegister() {
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Créer un compte', 'Étape 1 sur 3', { backTo: 'welcome' })}
      <div class="page-title" style="padding-top:0">Bienvenue dans MyBudget</div>
      <p class="desc">Un compte, deux espaces. Vous choisirez juste après comment démarrer.</p>
      <div class="form-row"><label>Nom complet</label><input class="input" id="reg-name" placeholder="Ulrich IDOHOU" /></div>
      <div class="form-row"><label>Adresse e-mail</label><input class="input" id="reg-email" type="email" placeholder="vous@example.com" /></div>
      <div class="form-row"><label>Mot de passe</label><input class="input" id="reg-pass" type="password" placeholder="8 caractères minimum" /></div>
      <button type="button" class="cta mt16" data-act="register">Créer mon compte</button>
      <button type="button" class="ghost" data-act="go" data-to="login">J’ai déjà un compte</button>
      <div class="secure mt16">${I.lock} Données chiffrées · aucune donnée revendue</div>
    </div>`;
}

function viewSpaces() {
  const sel = S.pendingSpace || S.space;
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Choisir un espace', 'Étape 2 sur 3', { backTo: S.auth ? (S.space === 'enterprise' ? 'e-profile' : 'p-profile') : 'welcome' })}
      <div class="page-title" style="padding-top:0">Comment souhaitez-vous utiliser MyBudget ?</div>
      <p class="desc">Vous pourrez passer d’un espace à l’autre à tout moment, sans rien perdre.</p>
      <div class="space-cards mt12">
        <button type="button" class="space-card ${sel === 'personal' ? 'primary' : ''}" data-act="pick-space" data-space="personal" style="text-align:left;width:100%">
          <div class="sp-ic">${I.user}</div>
          ${sel === 'personal' ? '<div class="sp-check">✓</div>' : ''}
          <b>Espace personnel</b>
          <p>Vos revenus, dépenses, budgets et objectifs. Simple, privé, rien qu’à vous.</p>
        </button>
        <button type="button" class="space-card pro ${sel === 'enterprise' ? 'primary' : ''}" data-act="pick-space" data-space="enterprise" style="text-align:left;width:100%">
          <div class="sp-ic">${I.building}</div>
          ${sel === 'enterprise' ? '<div class="sp-check">✓</div>' : ''}
          <span class="sp-tag">ESSAI GRATUIT 14 JOURS</span>
          <b>Espace entreprise</b>
          <p>Facturation, trésorerie, équipe et rapports. Pensé pour les professionnels.</p>
        </button>
      </div>
      <button type="button" class="cta mt16" data-act="confirm-space">Continuer</button>
      <p class="small muted mt12" style="line-height:1.5">L’essai entreprise dure 14 jours. À la fin, les données sont conservées et l’accès se règle sans rien supprimer.</p>
    </div>`;
}

/* ---------------------------------------------------------- personnel */

function viewPersonalHome() {
  const p = S.personal;
  const pct = Math.min(100, Math.round((p.expense / p.budget) * 100));
  const goal = p.goals[0];
  const goalPct = Math.round((goal.saved / goal.target) * 100);
  const recent = p.txns.slice(0, 4);
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Bonjour Ulrich 👋', 'Lundi 7 décembre · Décembre 2026')}
      <div class="balcard">
        <div class="bal-label">Solde disponible</div>
        <div class="bal-value">${num(p.balance)} <span>FCFA</span></div>
        <div class="bal-row">
          <div class="bal-mini"><span><span class="dot in"></span>Revenus</span><b>${num(p.income)}</b></div>
          <div class="bal-mini"><span><span class="dot out"></span>Dépenses</span><b>${num(p.expense)}</b></div>
        </div>
      </div>
      <div class="card">
        <div class="row between"><b>Budget du mois</b><span class="small muted">${num(p.expense)} / ${num(p.budget)}</span></div>
        <div class="progress"><i style="width:${pct}%"></i></div>
        <div class="row between small muted mt8"><span>${pct} % utilisé</span><span>Reste ${num(p.budget - p.expense)} FCFA</span></div>
      </div>
      <div class="quick">
        <button type="button" data-act="sheet" data-sheet="txn" data-type="in"><span class="qi green">＋</span>Revenu</button>
        <button type="button" data-act="sheet" data-sheet="txn" data-type="out"><span class="qi red">−</span>Dépense</button>
        <button type="button" data-act="go" data-to="p-budgets"><span class="qi">◔</span>Budget</button>
        <button type="button" data-act="go" data-to="p-savings"><span class="qi amber">☆</span>Épargne</button>
      </div>
      <div class="card">
        <div class="row between"><b>Objectif épargne</b><span class="badge">${goalPct} %</span></div>
        <div class="label-sm mt8">${goal.name}</div>
        <div class="progress green"><i style="width:${goalPct}%"></i></div>
        <div class="row between small muted mt8"><span>${num(goal.saved)} FCFA</span><span>sur ${num(goal.target)}</span></div>
      </div>
      <div class="section-link"><span>Dernières opérations</span><button type="button" data-act="go" data-to="p-ops">Tout voir</button></div>
      <div class="card" style="padding:4px 14px">${recent.map(txnRow).join('')}</div>
    </div>
    ${personalNav('home')}`;
}

function viewPersonalOps() {
  const p = S.personal;
  const filtered = p.txns.filter((t) => p.filter === 'all' || t.type === p.filter);
  const groups = ['Déc.', 'Nov.']
    .map((m) => {
      const items = filtered.filter((t) => t.month === m);
      if (!items.length) return '';
      const total = items.reduce((sum, t) => sum + (t.type === 'in' ? t.amount : -t.amount), 0);
      return `
        <div class="card">
          <div class="row between"><b>${m === 'Déc.' ? 'Décembre' : 'Novembre'}</b><span class="small muted">${total >= 0 ? '+' : '−'} ${num(Math.abs(total))} FCFA</span></div>
          ${items.map(txnRow).join('')}
        </div>`;
    })
    .join('');
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Opérations', `${p.txns.length} opérations · 2026`, {
        right: `<button type="button" class="iconbtn" data-act="go" data-to="p-stats" aria-label="Statistiques">${I.chart}</button>`,
      })}
      <div class="search">${I.search}<input id="q" type="search" placeholder="Rechercher un montant, une catégorie…" /></div>
      <div class="chips">
        <button type="button" class="chip ${p.filter === 'all' ? 'active' : ''}" data-act="filter" data-filter="all">Toutes</button>
        <button type="button" class="chip ${p.filter === 'in' ? 'active' : ''}" data-act="filter" data-filter="in">Revenus</button>
        <button type="button" class="chip ${p.filter === 'out' ? 'active' : ''}" data-act="filter" data-filter="out">Dépenses</button>
      </div>
      <div id="ops-list">${groups || '<div class="empty">Aucune opération dans ce filtre.</div>'}</div>
    </div>
    ${personalNav('ops')}`;
}

function viewPersonalBudgets() {
  const p = S.personal;
  const pct = Math.min(100, Math.round((p.expense / p.budget) * 100));
  const cats = p.categories
    .map((c) => {
      const percent = Math.round((c.spent / c.limit) * 100);
      const over = c.spent - c.limit;
      const tone = percent >= 100 ? 'red' : percent >= 75 ? 'amber' : 'green';
      return `
        <div class="card">
          <div class="row between">
            <span class="label-sm">${CAT_ICON[c.name] || '•'} ${c.name}</span>
            <span class="small muted">${num(c.spent)} / ${num(c.limit)}</span>
          </div>
          <div class="progress ${tone} mt8"><i style="width:${Math.min(100, percent)}%"></i></div>
          <div class="row between mt8">
            <span class="small muted">${percent >= 100 ? `Dépassement de ${num(over)} FCFA` : `${percent} % utilisé`}</span>
            <button type="button" class="btn tiny outline" data-act="sheet" data-sheet="budget" data-name="${c.name}">Modifier</button>
          </div>
        </div>`;
    })
    .join('');
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Budgets', 'Décembre 2026')}
      <div class="card">
        <div class="row between"><b>Budget global</b><span class="badge ${pct >= 100 ? 'red' : pct >= 75 ? 'amber' : ''}">${pct} %</span></div>
        <div class="progress mt8"><i style="width:${pct}%"></i></div>
        <div class="row between small muted mt8"><span>${num(p.expense)} dépensés</span><span>sur ${num(p.budget)}</span></div>
      </div>
      ${cats}
      <div class="secure mt16">${I.bell} Alerte : le budget Logement est dépassé de 2 500 FCFA</div>
      <button type="button" class="cta mt16" data-act="sheet" data-sheet="budget">Ajouter une catégorie</button>
    </div>
    ${personalNav('budgets')}`;
}

function viewPersonalSavings() {
  const goals = S.personal.goals;
  const total = goals.reduce((sum, g) => sum + g.saved, 0);
  const target = goals.reduce((sum, g) => sum + g.target, 0);
  const cards = goals
    .map((g) => {
      const pct = Math.round((g.saved / g.target) * 100);
      const tone = pct >= 75 ? 'green' : pct >= 40 ? '' : 'amber';
      return `
        <div class="card">
          <div class="row between"><b>${g.name}</b><span class="badge ${tone === 'amber' ? 'amber' : ''}">${pct} %</span></div>
          <div class="progress ${tone} mt8"><i style="width:${Math.min(100, pct)}%"></i></div>
          <div class="row between small muted mt8"><span>${num(g.saved)} FCFA</span><span>Reste ${num(Math.max(0, g.target - g.saved))}</span></div>
          <button type="button" class="btn tiny light mt12" data-act="deposit" data-id="${g.id}">Verser 50 000 FCFA</button>
        </div>`;
    })
    .join('');
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Épargne', `${goals.length} objectifs actifs`)}
      <div class="balcard">
        <div class="bal-label">Total épargné</div>
        <div class="bal-value">${num(total)} <span>FCFA</span></div>
        <div class="bal-row"><div class="bal-mini"><span>Objectif global</span><b>${num(target)} FCFA</b></div></div>
      </div>
      ${cards}
      <button type="button" class="cta green mt16" data-act="sheet" data-sheet="goal">Ajouter un objectif</button>
    </div>
    ${personalNav('budgets')}`;
}

const STATS = {
  '6m': { label: 'Juillet → décembre 2026', labels: ['Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'], values: [42, 58, 36, 74, 52, 88] },
  month: { label: 'Décembre 2026 · par semaine', labels: ['S1', 'S2', 'S3', 'S4'], values: [30, 55, 40, 70] },
  year: { label: '2026 · par trimestre', labels: ['T1', 'T2', 'T3', 'T4'], values: [34, 61, 49, 82] },
};

function viewPersonalStats() {
  const p = S.personal;
  const st = STATS[p.statsPeriod] || STATS['6m'];
  const top = [...p.categories].sort((a, b) => b.spent - a.spent).slice(0, 3);
  const max = Math.max(...top.map((c) => c.spent));
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Statistiques', st.label)}
      <div class="seg">
        <button type="button" class="${p.statsPeriod === '6m' ? 'active' : ''}" data-act="stats" data-period="6m">6 mois</button>
        <button type="button" class="${p.statsPeriod === 'month' ? 'active' : ''}" data-act="stats" data-period="month">Mois</button>
        <button type="button" class="${p.statsPeriod === 'year' ? 'active' : ''}" data-act="stats" data-period="year">Année</button>
      </div>
      <div class="card">
        <div class="row between"><b>Solde net</b><span class="badge">+ ${num(p.income - p.expense)}</span></div>
        <div class="bars">
          ${st.labels.map((l, i) => `<div class="bar ${st.values[i] >= 70 ? 'hi' : ''}"><i style="height:${st.values[i]}%"></i><span>${l}</span></div>`).join('')}
        </div>
        <div class="legend"><span><i style="background:#38bdf8"></i>Revenus</span><span><i style="background:#059669"></i>Excédent</span></div>
      </div>
      <div class="card">
        <div class="label-sm">Top dépenses</div>
        ${top.map((c, i) => `
          <div class="${i === 0 ? 'mt12' : 'mt12'}">
            <div class="row between small"><span>${CAT_ICON[c.name] || '•'} ${c.name}</span><b>${num(c.spent)}</b></div>
            <div class="progress ${i === 0 ? 'red' : i === 1 ? 'amber' : ''} mt8"><i style="width:${Math.round((c.spent / max) * 100)}%"></i></div>
          </div>`).join('')}
      </div>
      <div class="card">
        <div class="row between"><span class="label-sm">Revenus du mois</span><b>${num(p.income)} FCFA</b></div>
        <div class="row between mt12"><span class="label-sm">Dépenses du mois</span><b>${num(p.expense)} FCFA</b></div>
        <div class="hr"></div>
        <div class="row between"><span class="label-sm">Épargne nette</span><b style="color:var(--green)">+ ${num(p.income - p.expense)} FCFA</b></div>
      </div>
    </div>
    ${personalNav('ops')}`;
}

function viewPersonalProfile() {
  const p = S.personal;
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Profil', 'Compte personnel')}
      <div class="card" style="display:flex;align-items:center;gap:12px">
        <div class="avatar" style="width:46px;height:46px;border-radius:15px;font-size:17px">U</div>
        <div style="flex:1">
          <div style="font-size:14.5px;font-weight:800">${p.name}</div>
          <div class="small muted">${p.email}</div>
        </div>
        <span class="badge">Personnel</span>
      </div>
      <div class="card" style="padding:4px 14px">
        ${menuRow(I.swap, 'Changer d’espace', 'Basculer entre vos espaces', { to: 'spaces' })}
        ${menuRow(I.chart, 'Statistiques et rapports', 'Six mois d’historique et top dépenses', { to: 'p-stats' })}
        ${menuRow(I.settings, 'Paramètres', 'Notifications, sécurité, langue', { to: 'p-settings' })}
        ${menuRow(I.bell, 'Aide et support', 'FAQ, contact, version 1.3.8+16', { act: 'toast', to: '', msg: 'Aide : support@mybudget.app (démo).' })}
      </div>
      <button type="button" class="btn outline mt16" data-act="logout">${I.logout} Se déconnecter</button>
      <div class="empty" style="border-style:solid;background:#fff">Vos données personnelles restent privées : rien de cet espace n’est partagé avec un autre compte.</div>
    </div>
    ${personalNav('profile')}`;
}

function viewSettings(personal) {
  const st = S.settings;
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Paramètres', personal ? 'Espace personnel' : 'Espace entreprise', { backTo: personal ? 'p-profile' : 'e-profile' })}
      <div class="card">
        <div class="switchrow"><div>Notifications<span>Alertes budget et rappels d’échéance</span></div><button type="button" class="switch ${st.notifs ? 'on' : ''}" data-act="toggle" data-key="notifs" aria-label="Notifications"></button></div>
        <div class="switchrow"><div>Déverrouillage biométrique<span>Empreinte ou visage à l’ouverture</span></div><button type="button" class="switch ${st.biometric ? 'on' : ''}" data-act="toggle" data-key="biometric" aria-label="Biométrie"></button></div>
        <div class="switchrow"><div>Thème sombre<span>Confort visuel le soir</span></div><button type="button" class="switch ${st.dark ? 'on' : ''}" data-act="toggle" data-key="dark" aria-label="Thème sombre"></button></div>
      </div>
      <div class="card">
        <div class="kv"><span>Langue</span><b>Français</b></div>
        <div class="kv"><span>Devise</span><b>XOF (FCFA)</b></div>
        <div class="kv"><span>Version</span><b>1.3.8+16</b></div>
      </div>
      <button type="button" class="btn outline mt16" data-act="toast" data-msg="Les préférences sont enregistrées localement (démo).">Enregistrer les préférences</button>
    </div>
    ${personal ? personalNav('profile') : proNav('profile')}`;
}
