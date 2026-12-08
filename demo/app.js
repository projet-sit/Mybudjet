/* ------------------------------------------------------------------
   MyBudget — démo cliquable v2 · routeur, interactions, feuilles, guide
------------------------------------------------------------------- */

const VIEWS = {
  welcome: viewWelcome,
  login: viewLogin,
  register: viewRegister,
  spaces: viewSpaces,
  'p-home': viewPersonalHome,
  'p-ops': viewPersonalOps,
  'p-budgets': viewPersonalBudgets,
  'p-savings': viewPersonalSavings,
  'p-stats': viewPersonalStats,
  'p-profile': viewPersonalProfile,
  'p-settings': () => viewSettings(true),
  'e-home': viewEnterpriseHome,
  'e-treasury': viewEnterpriseTreasury,
  'e-invoices': viewEnterpriseInvoices,
  'e-invoice': viewEnterpriseInvoice,
  'e-collab': viewEnterpriseCollaborators,
  'e-profile': viewEnterpriseProfile,
  'e-sub': viewEnterpriseSubscription,
  'e-checkout': viewCheckout,
  'e-pending': viewPending,
  'e-settings': viewEnterpriseSettings,
};

/* ---------------------------------------------------------- guide */

const SCENARIO = [
  'welcome', 'login', 'spaces',
  'p-home', 'p-ops', 'p-budgets', 'p-savings', 'p-stats',
  'e-home', 'e-treasury', 'e-invoices', 'e-collab',
  'e-sub', 'e-checkout',
];

const ROUTE_INDEX = {
  register: 0, 'p-profile': 3, 'p-settings': 3,
  'e-profile': 8, 'e-settings': 8, 'e-invoice': 10,
  'e-pending': 13,
};

const CHAPTERS = [
  { name: 'Découverte', color: '#0284c7', start: 0 },
  { name: 'Parcours personnel', color: '#059669', start: 3 },
  { name: 'Parcours entreprise', color: '#1d4ed8', start: 8 },
  { name: 'Abonnement & paiement', color: '#f59e0b', start: 12 },
];

const META = {
  welcome: {
    section: 'Découverte', tag: 'ÉCRAN 01 · DÉCOUVERTE', title: 'Bienvenue',
    desc: 'La première impression : une promesse claire, trois bénéfices concrets et deux actions évidentes. Le téléphone est entièrement cliquable.',
    points: ['Créer un compte', 'Se connecter', 'Parcourir ensuite la visite guidée'],
  },
  login: {
    section: 'Découverte', tag: 'ÉCRAN 02 · DÉCOUVERTE', title: 'Connexion',
    desc: 'Un formulaire minimal, prérempli pour la démo. La validation est réelle : un champ vide ou un e-mail invalide bloque la connexion.',
    points: ['Valider le formulaire', 'Tester un e-mail invalide', 'Créer un compte'],
  },
  register: {
    section: 'Découverte', tag: 'ÉCRAN 02 · DÉCOUVERTE', title: 'Création de compte',
    desc: 'Nom, e-mail, mot de passe. Une fois créé, le compte propose immédiatement le choix entre espace personnel et espace entreprise.',
    points: ['Remplir les trois champs', 'Créer le compte', 'Arriver au choix de l’espace'],
  },
  spaces: {
    section: 'Découverte', tag: 'ÉCRAN 03 · DÉCOUVERTE', title: 'Choix de l’espace',
    desc: 'Deux expériences réellement distinctes. Le choix est mémorisé et reste modifiable depuis le profil, sans rien perdre.',
    points: ['Choisir Personnel ou Entreprise', 'Continuer', 'Revenir plus tard via Profil'],
  },
  'p-home': {
    section: 'Parcours personnel', tag: 'ÉCRAN 04 · PARCOURS PERSONNEL', title: 'Accueil personnel',
    desc: 'Solde réel, revenus et dépenses du mois, budget restant, épargne et dernières opérations. Les chiffres se recalculent après chaque ajout.',
    points: ['Ajouter un revenu ou une dépense', 'Ouvrir les budgets', 'Toucher « Tout voir »'],
  },
  'p-ops': {
    section: 'Parcours personnel', tag: 'ÉCRAN 05 · PARCOURS PERSONNEL', title: 'Opérations',
    desc: 'Le journal complet, filtrable et cherchable en direct. Chaque ligne donne le sens, la catégorie, la date et le montant.',
    points: ['Filtrer Toutes / Revenus / Dépenses', 'Rechercher « loyer »', 'Ajouter une opération via +'],
  },
  'p-budgets': {
    section: 'Parcours personnel', tag: 'ÉCRAN 06 · PARCOURS PERSONNEL', title: 'Budgets & alertes',
    desc: 'Le budget global puis chaque catégorie avec sa jauge. La couleur change avant le dépassement, jamais après.',
    points: ['Modifier une limite', 'Voir le dépassement Logement', 'Ajouter une catégorie'],
  },
  'p-savings': {
    section: 'Parcours personnel', tag: 'ÉCRAN 07 · PARCOURS PERSONNEL', title: 'Épargne & objectifs',
    desc: 'Chaque projet a son objectif, son montant et sa progression. Verser une somme met réellement à jour la jauge.',
    points: ['Verser 50 000 FCFA', 'Créer un objectif', 'Revenir à l’accueil'],
  },
  'p-stats': {
    section: 'Parcours personnel', tag: 'ÉCRAN 08 · PARCOURS PERSONNEL', title: 'Statistiques',
    desc: 'Six mois d’historique, puis les postes de dépense classés. Les périodes changent réellement le graphique.',
    points: ['Changer 6 mois / Mois / Année', 'Lire le top dépenses', 'Revenir aux opérations'],
  },
  'p-profile': {
    section: 'Parcours personnel', tag: 'ÉCRAN 04 · PARCOURS PERSONNEL', title: 'Profil personnel',
    desc: 'Compte, espace, paramètres et déconnexion. Aucun élément de facturation ou de collaborateur ne remonte ici.',
    points: ['Changer d’espace', 'Ouvrir les paramètres', 'Se déconnecter'],
  },
  'p-settings': {
    section: 'Parcours personnel', tag: 'ÉCRAN 04 · PARCOURS PERSONNEL', title: 'Paramètres',
    desc: 'Notifications, biométrie, thème et devise. Les interrupteurs sont fonctionnels et persistent après rechargement.',
    points: ['Basculer un interrupteur', 'Vérifier la devise XOF', 'Revenir au profil'],
  },
  'e-home': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 09 · PARCOURS ENTREPRISE', title: 'Tableau de bord Pro',
    desc: 'Les six chiffres qui pilotent l’entreprise : CA, dépenses, bénéfice, trésorerie, créances et dettes. Aucun mélange avec le personnel.',
    points: ['Lire les six indicateurs', 'Toucher une facture', 'Ouvrir la trésorerie'],
  },
  'e-treasury': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 10 · PARCOURS ENTREPRISE', title: 'Trésorerie',
    desc: 'Comptes professionnels et journal des mouvements. Ajouter un compte ou un mouvement recalcule la trésorerie et le bénéfice.',
    points: ['Enregistrer un mouvement', 'Ajouter un compte', 'Filtrer revenus / dépenses'],
  },
  'e-invoices': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 11 · PARCOURS ENTREPRISE', title: 'Factures',
    desc: 'Devis et factures au même endroit, avec statut, montant et échéance. Le PDF, le partage et la relance sont à portée de main.',
    points: ['Créer une facture', 'Ouvrir FACT-0043', 'Marquer comme payée'],
  },
  'e-invoice': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 11 · PARCOURS ENTREPRISE', title: 'Détail d’une facture',
    desc: 'Le document complet avec ses actions réelles : PDF, partage, relance, encaissement et conversion d’un devis.',
    points: ['Télécharger le PDF (démo)', 'Relancer le client', 'Encaisser la facture'],
  },
  'e-collab': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 12 · PARCOURS ENTREPRISE', title: 'Collaborateurs',
    desc: 'Une équipe, des rôles clairs, des accès limités. Inviter un membre l’ajoute réellement à la liste des invitations.',
    points: ['Changer un rôle', 'Inviter un collaborateur', 'Renvoyer une invitation'],
  },
  'e-profile': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 09 · PARCOURS ENTREPRISE', title: 'Profil entreprise',
    desc: 'Abonnement, équipe, paramètres et espace. L’état de l’abonnement est toujours visible, sans ambiguïté.',
    points: ['Ouvrir l’abonnement', 'Voir les collaborateurs', 'Changer d’espace'],
  },
  'e-settings': {
    section: 'Parcours entreprise', tag: 'ÉCRAN 09 · PARCOURS ENTREPRISE', title: 'Paramètres entreprise',
    desc: 'Coordonnées, moyens de paiement acceptés et relances. Les modifications sont enregistrées dans la démo.',
    points: ['Modifier la raison sociale', 'Voir MTN / Moov / Celtiis', 'Enregistrer'],
  },
  'e-sub': {
    section: 'Abonnement & paiement', tag: 'ÉCRAN 13 · ABONNEMENT', title: 'Essai & offres',
    desc: 'L’essai de 14 jours, les offres réelles (mensuel ou annuel, −20 %) et l’historique. La résiliation conserve l’accès et les données.',
    points: ['Choisir une offre', 'Basculer mensuel / annuel', 'Résilier l’abonnement'],
  },
  'e-checkout': {
    section: 'Abonnement & paiement', tag: 'ÉCRAN 14 · PAIEMENT SASPAY', title: 'Paiement SasPay',
    desc: 'Le récapitulatif, puis les moyens de paiement réels : MTN Mobile Money, Moov Money et Celtiis Cash. Aucune activation ici.',
    points: ['Choisir MTN, Moov ou Celtiis', 'Saisir un numéro', 'Payer (simulation)'],
  },
  'e-pending': {
    section: 'Abonnement & paiement', tag: 'ÉCRAN 14 · PAIEMENT SASPAY', title: 'Vérification serveur',
    desc: 'Le paiement reste en attente tant que le serveur n’a pas confirmé. Le retour du navigateur ne suffit jamais à activer l’offre.',
    points: ['Attendre la confirmation', 'Vérifier maintenant', 'Annuler le paiement'],
  },
};

/* ---------------------------------------------------------- rendu */

const screenEl = () => $('#screen');
let toastTimer = null;
let playTimer = null;

function toast(msg, tone = '') {
  const host = $('#toast');
  if (!host) return;
  host.innerHTML = `<div class="toast ${tone}">${msg}</div>`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { host.innerHTML = ''; }, 3400);
}

function render(animate = true) {
  const el = screenEl();
  el.innerHTML = (VIEWS[route] || viewWelcome)();
  el.scrollTop = 0;
  if (animate) {
    el.classList.remove('enter');
    void el.offsetWidth;
    el.classList.add('enter');
  }
  bindScreen();
  updatePanel();
}

function go(to, opts = {}) {
  if (!to) return;
  if (to === route) {
    if (!opts.silent) render();
    return;
  }
  if (!opts.replace && route) stack.push(route);
  route = to;
  const idx = SCENARIO.indexOf(route);
  if (idx >= 0) history.replaceState(null, '', `#ecran-${idx + 1}`);
  render();
}

function back() {
  const prev = stack.pop();
  if (prev) {
    route = prev;
    render();
    return;
  }
  go(S.space === 'enterprise' ? 'e-home' : 'p-home', { replace: true });
}

function scenarioIndex() {
  const exact = SCENARIO.indexOf(route);
  if (exact >= 0) return exact;
  if (ROUTE_INDEX[route] !== undefined) return ROUTE_INDEX[route];
  return S.space === 'enterprise' ? 8 : 3;
}

/* ---------------------------------------------------------- feuilles */

function sheetShell(title, subtitle, body, actions = '') {
  return `
    <div class="sheet-backdrop">
      <div class="sheet" role="dialog" aria-modal="true" aria-label="${title}">
        <div class="grabber"></div>
        <div class="sheet-head">
          <div><h3>${title}</h3>${subtitle ? `<p>${subtitle}</p>` : ''}</div>
          <button type="button" class="close-x" data-act="close-sheet" aria-label="Fermer">✕</button>
        </div>
        ${body}
        ${actions ? `<div class="sheet-actions">${actions}</div>` : ''}
      </div>
    </div>`;
}

const options = (arr, selected) =>
  arr.map((v) => `<option${v === selected ? ' selected' : ''}>${v}</option>`).join('');

function openSheet(name, data = {}) {
  let html = '';
  if (name === 'txn') {
    sheetPick = data.type || 'out';
    html = sheetShell('Nouvelle opération', 'Le solde et le budget se mettent à jour', `
      <div class="seg" id="txn-type">
        <button type="button" data-act="pick" data-pick="in" class="${sheetPick === 'in' ? 'active' : ''}">Revenu</button>
        <button type="button" data-act="pick" data-pick="out" class="${sheetPick === 'out' ? 'active' : ''}">Dépense</button>
      </div>
      <div class="form-row"><label>Montant (FCFA)</label><input class="input" id="txn-amount" inputmode="numeric" placeholder="0" /></div>
      <div class="form-row"><label>Catégorie</label>
        <select class="input" id="txn-cat">
          <optgroup label="Dépenses">${options(['Alimentation', 'Logement', 'Transport', 'Loisirs', 'Santé', 'Maison', 'Abonnements', 'Autres'])}</optgroup>
          <optgroup label="Revenus">${options(['Salaire', 'Business', 'Cadeau', 'Bourse'])}</optgroup>
        </select>
      </div>
      <div class="form-row"><label>Note</label><input class="input" id="txn-note" placeholder="Ex. Courses au marché" /></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-txn">Enregistrer</button></div>
    `);
  } else if (name === 'budget') {
    const cats = S.personal.categories.map((c) => c.name);
    const current = data.name || cats[0];
    const cat = S.personal.categories.find((c) => c.name === current);
    html = sheetShell('Budget d’une catégorie', 'Définis une limite mensuelle', `
      <div class="form-row"><label>Catégorie</label><select class="input" id="budget-cat">${options(cats, current)}</select></div>
      <div class="form-row"><label>Limite mensuelle (FCFA)</label><input class="input" id="budget-limit" inputmode="numeric" value="${cat ? cat.limit : ''}" placeholder="80000" /></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-budget">Enregistrer</button></div>
    `);
  } else if (name === 'goal') {
    html = sheetShell('Nouvel objectif', 'Un projet, un montant, une progression', `
      <div class="form-row"><label>Nom de l’objectif</label><input class="input" id="goal-name" placeholder="Ex. Voyage à Lomé" /></div>
      <div class="form-row"><label>Montant cible (FCFA)</label><input class="input" id="goal-target" inputmode="numeric" placeholder="300000" /></div>
      <div class="sheet-actions"><button type="button" class="btn green" data-act="save-goal">Créer l’objectif</button></div>
    `);
  } else if (name === 'account') {
    html = sheetShell('Nouveau compte pro', 'Banque ou mobile money', `
      <div class="form-row"><label>Nom du compte</label><input class="input" id="acc-name" placeholder="Ex. BNI Pro" /></div>
      <div class="form-row"><label>Type</label><select class="input" id="acc-type">${options(['Banque', 'MTN', 'Moov', 'Celtiis', 'Espèces'])}</select></div>
      <div class="form-row"><label>Solde initial (FCFA)</label><input class="input" id="acc-balance" inputmode="numeric" placeholder="0" /></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-account">Créer le compte</button></div>
    `);
  } else if (name === 'movement') {
    sheetPick = 'in';
    html = sheetShell('Nouveau mouvement', 'Trésorerie de l’entreprise', `
      <div class="seg" id="mov-type">
        <button type="button" data-act="pick" data-pick="in" class="active">Revenu</button>
        <button type="button" data-act="pick" data-pick="out">Dépense</button>
      </div>
      <div class="form-row"><label>Compte</label><select class="input" id="mov-account">${options(S.enterprise.accounts.map((a) => a.name))}</select></div>
      <div class="form-row"><label>Libellé</label><input class="input" id="mov-label" placeholder="Ex. Vente comptoir" /></div>
      <div class="form-row"><label>Montant (FCFA)</label><input class="input" id="mov-amount" inputmode="numeric" placeholder="0" /></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-movement">Enregistrer</button></div>
    `);
  } else if (name === 'invoice') {
    sheetPick = data.kind || 'facture';
    html = sheetShell('Nouveau document', 'Facture ou devis', `
      <div class="seg" id="inv-type">
        <button type="button" data-act="pick" data-pick="facture" class="${sheetPick === 'facture' ? 'active' : ''}">Facture</button>
        <button type="button" data-act="pick" data-pick="devis" class="${sheetPick === 'devis' ? 'active' : ''}">Devis</button>
      </div>
      <div class="form-row"><label>Client</label><input class="input" id="inv-client" placeholder="Nom du client" /></div>
      <div class="form-row"><label>Montant (FCFA)</label><input class="input" id="inv-amount" inputmode="numeric" placeholder="0" /></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-invoice">Créer le document</button></div>
    `);
  } else if (name === 'invite') {
    html = sheetShell('Inviter un collaborateur', 'Un e-mail, un rôle, un accès limité', `
      <div class="form-row"><label>Adresse e-mail</label><input class="input" id="invite-email" type="email" placeholder="prenom@entreprise.bj" /></div>
      <div class="form-row"><label>Rôle</label><select class="input" id="invite-role">${options(['Comptable', 'Commercial', 'Lecture'])}</select></div>
      <div class="sheet-actions"><button type="button" class="btn" data-act="save-invite">Envoyer l’invitation</button></div>
    `);
  } else if (name === 'cancel') {
    const sub = S.enterprise.subscription;
    const plan = currentPlan();
    html = sheetShell('Résilier l’abonnement ?', 'Aucune donnée n’est supprimée', `
      <p class="desc">${plan ? plan.name + ' · ' : ''}L’accès reste ouvert jusqu’au <b>${sub.endsAt ? frDate(sub.endsAt) : 'terme de la période'}</b>. Ensuite, l’espace entreprise est bloqué mais toutes tes factures, ta trésorerie et ton équipe restent conservées.</p>
      <div class="demo-note" style="margin-top:14px">Après résiliation, tu peux reprendre une offre à tout moment. L’historique des paiements est conservé.</div>
      <div class="sheet-actions">
        <button type="button" class="btn outline" data-act="close-sheet">Garder l’abonnement</button>
        <button type="button" class="btn danger" data-act="confirm-cancel">Résilier</button>
      </div>
    `);
  } else if (name === 'logout') {
    html = sheetShell('Se déconnecter ?', 'La démo conserve les données locales', `
      <p class="desc">Tu reviendras à l’écran de bienvenue. Les données de démonstration restent enregistrées sur cet appareil.</p>
      <div class="sheet-actions">
        <button type="button" class="btn outline" data-act="close-sheet">Annuler</button>
        <button type="button" class="btn danger" data-act="confirm-logout">Se déconnecter</button>
      </div>
    `);
  }
  $('#sheet').innerHTML = html;
  sheetOpen = true;
}

function closeSheet() {
  const host = $('#sheet');
  if (host) host.innerHTML = '';
  sheetOpen = false;
}

/* ---------------------------------------------------------- actions */

const val = (id) => {
  const el = document.getElementById(id);
  return el ? el.value.trim() : '';
};

const intVal = (id) => {
  const raw = val(id).replace(/[^\d-]/g, '');
  return parseInt(raw, 10);
};

function handleAction(el) {
  const act = el.dataset.act;

  switch (act) {
    case 'go':
      go(el.dataset.to);
      break;
    case 'back':
      back();
      break;
    case 'tab':
      go(el.dataset.to, { replace: true });
      break;
    case 'close-sheet':
      closeSheet();
      break;
    case 'pick': {
      const target = el.dataset.pick;
      sheetPick = target;
      const group = el.closest('.seg');
      if (group) $$('button', group).forEach((b) => b.classList.toggle('active', b === el));
      if (el.closest('#inv-type')) {
        const cat = document.getElementById('inv-client');
        if (cat) cat.placeholder = target === 'devis' ? 'Client du devis' : 'Nom du client';
      }
      break;
    }
    case 'sheet':
      openSheet(el.dataset.sheet, el.dataset);
      break;
    case 'toast':
      toast(el.dataset.msg || 'Action effectuée (démo).');
      break;
    case 'login': {
      const email = val('login-email');
      const pass = val('login-pass');
      if (!email || !email.includes('@')) { toast('Saisis une adresse e-mail valide.', 'err'); return; }
      if (pass.length < 4) { toast('Le mot de passe est trop court.', 'err'); return; }
      S.auth = true;
      S.personal.email = email;
      S.pendingSpace = S.space;
      save();
      go('spaces', { replace: true });
      toast('Connexion réussie.', 'ok');
      break;
    }
    case 'register': {
      const name = val('reg-name');
      const email = val('reg-email');
      const pass = val('reg-pass');
      if (!name) { toast('Indique ton nom complet.', 'err'); return; }
      if (!email || !email.includes('@')) { toast('Saisis une adresse e-mail valide.', 'err'); return; }
      if (pass.length < 8) { toast('Le mot de passe doit faire 8 caractères minimum.', 'err'); return; }
      S.auth = true;
      S.personal.name = name;
      S.personal.email = email;
      S.pendingSpace = S.space;
      save();
      go('spaces', { replace: true });
      toast('Compte créé. Choisis ton espace.', 'ok');
      break;
    }
    case 'pick-space':
      S.pendingSpace = el.dataset.space;
      save();
      render(false);
      break;
    case 'confirm-space':
      S.space = S.pendingSpace || 'personal';
      S.auth = true;
      save();
      go(S.space === 'enterprise' ? 'e-home' : 'p-home', { replace: true });
      toast(S.space === 'enterprise' ? 'Espace entreprise · essai de 14 jours.' : 'Espace personnel ouvert.', 'ok');
      break;
    case 'filter':
      S.personal.filter = el.dataset.filter;
      save();
      render(false);
      break;
    case 'stats':
      S.personal.statsPeriod = el.dataset.period;
      save();
      render(false);
      break;
    case 'cash-filter':
      S.enterprise.treasuryFilter = el.dataset.filter;
      save();
      render(false);
      break;
    case 'doc-filter':
      S.enterprise.docFilter = el.dataset.filter;
      save();
      render(false);
      break;
    case 'period':
      S.enterprise.planPeriod = el.dataset.period;
      save();
      render(false);
      break;
    case 'deposit': {
      const goal = S.personal.goals.find((g) => g.id === el.dataset.id);
      if (!goal) return;
      if (goal.saved >= goal.target) { toast('Cet objectif est déjà atteint.', 'warn'); return; }
      goal.saved = Math.min(goal.target, goal.saved + 50000);
      save();
      render(false);
      toast(goal.saved >= goal.target ? `Objectif « ${goal.name} » atteint 🎉` : 'Versement de 50 000 FCFA enregistré.', 'ok');
      break;
    }
    case 'toggle': {
      const key = el.dataset.key;
      S.settings[key] = !S.settings[key];
      save();
      render(false);
      break;
    }
    case 'save-txn': {
      const amount = intVal('txn-amount');
      if (!amount || amount <= 0) { toast('Saisis un montant valide.', 'err'); return; }
      const typeEl = document.querySelector('#txn-type .active');
      const type = typeEl ? typeEl.dataset.pick : 'out';
      const cat = val('txn-cat') || 'Autres';
      const note = val('txn-note') || (type === 'in' ? cat : cat);
      const p = S.personal;
      const txn = { id: S.seq++, type, name: note, cat, date: '07 déc.', month: 'Déc.', amount, wallet: 'Espèces' };
      p.txns.unshift(txn);
      if (type === 'in') {
        p.income += amount;
        p.balance += amount;
      } else {
        p.expense += amount;
        p.balance -= amount;
        const category = p.categories.find((c) => c.name === cat);
        if (category) category.spent += amount;
      }
      save();
      closeSheet();
      render(false);
      toast(type === 'in' ? 'Revenu ajouté.' : 'Dépense ajoutée.', 'ok');
      break;
    }
    case 'save-budget': {
      const name = val('budget-cat');
      const limit = intVal('budget-limit');
      if (!limit || limit <= 0) { toast('Saisis une limite valide.', 'err'); return; }
      const cat = S.personal.categories.find((c) => c.name === name);
      if (cat) cat.limit = limit;
      else S.personal.categories.push({ name, limit, spent: 0 });
      save();
      closeSheet();
      render(false);
      toast(`Budget « ${name} » enregistré.`, 'ok');
      break;
    }
    case 'save-goal': {
      const name = val('goal-name');
      const target = intVal('goal-target');
      if (!name) { toast('Donne un nom à l’objectif.', 'err'); return; }
      if (!target || target <= 0) { toast('Saisis un montant cible valide.', 'err'); return; }
      S.personal.goals.push({ id: `g${S.seq++}`, name, target, saved: 0 });
      save();
      closeSheet();
      render(false);
      toast('Objectif créé.', 'ok');
      break;
    }
    case 'save-account': {
      const name = val('acc-name');
      const type = val('acc-type');
      const balance = intVal('acc-balance') || 0;
      if (!name) { toast('Donne un nom au compte.', 'err'); return; }
      S.enterprise.accounts.push({ id: `a${S.seq++}`, name, type, balance });
      S.enterprise.finance.treasury += balance;
      save();
      closeSheet();
      render(false);
      toast('Compte ajouté.', 'ok');
      break;
    }
    case 'save-movement': {
      const amount = intVal('mov-amount');
      if (!amount || amount <= 0) { toast('Saisis un montant valide.', 'err'); return; }
      const typeEl = document.querySelector('#mov-type .active');
      const type = typeEl ? typeEl.dataset.pick : 'in';
      const accountName = val('mov-account');
      const label = val('mov-label') || (type === 'in' ? 'Encaissement' : 'Dépense');
      const account = S.enterprise.accounts.find((a) => a.name === accountName);
      if (account) account.balance += type === 'in' ? amount : -amount;
      S.enterprise.finance.treasury += type === 'in' ? amount : -amount;
      if (type === 'in') S.enterprise.finance.ca += amount;
      else S.enterprise.finance.expenses += amount;
      S.enterprise.txns.unshift({ id: S.seq++, type, name: label, date: '07 déc.', account: accountName, amount });
      save();
      closeSheet();
      render(false);
      toast('Mouvement enregistré.', 'ok');
      break;
    }
    case 'save-invoice': {
      const typeEl = document.querySelector('#inv-type .active');
      const kind = typeEl ? typeEl.dataset.pick : 'facture';
      const client = val('inv-client');
      const amount = intVal('inv-amount');
      if (!client) { toast('Indique le client.', 'err'); return; }
      if (!amount || amount <= 0) { toast('Saisis un montant valide.', 'err'); return; }
      const count = S.enterprise.documents.filter((d) => d.kind === kind).length;
      const id = kind === 'facture' ? `FACT-${String(45 + count).padStart(4, '0')}` : `DEV-${String(20 + count).padStart(4, '0')}`;
      S.enterprise.documents.unshift({
        id, kind, client, amount,
        status: kind === 'facture' ? 'pending' : 'draft',
        issued: ISO_TODAY,
        due: addMonthsIso(ISO_TODAY, 1),
      });
      if (kind === 'facture') S.enterprise.finance.receivables += amount;
      save();
      closeSheet();
      render(false);
      toast(`${kind === 'facture' ? 'Facture' : 'Devis'} ${id} créé.`, 'ok');
      break;
    }
    case 'save-invite': {
      const email = val('invite-email');
      if (!email || !email.includes('@')) { toast('Saisis une adresse e-mail valide.', 'err'); return; }
      const role = val('invite-role') || 'Comptable';
      if (S.enterprise.invitations.some((i) => i.email === email)) {
        toast('Cette adresse est déjà invitée.', 'warn');
        return;
      }
      S.enterprise.invitations.push({ email, role, expires: addMonthsIso(ISO_TODAY, 0).replace('-07', '-12') });
      save();
      closeSheet();
      render(false);
      toast(`Invitation envoyée à ${email}.`, 'ok');
      break;
    }
    case 'resend':
      if (S.enterprise.invitations[0]) {
        S.enterprise.invitations[0].expires = '2026-12-12';
        save();
        toast('Invitation renvoyée.', 'ok');
      }
      break;
    case 'open-doc':
      S.openDoc = el.dataset.id;
      go('e-invoice');
      break;
    case 'mark-paid': {
      const d = S.enterprise.documents.find((x) => x.id === el.dataset.id);
      if (!d || d.status === 'paid') return;
      d.status = 'paid';
      S.enterprise.finance.receivables = Math.max(0, S.enterprise.finance.receivables - d.amount);
      S.enterprise.finance.treasury += d.amount;
      if (S.enterprise.accounts[0]) S.enterprise.accounts[0].balance += d.amount;
      S.enterprise.txns.unshift({ id: S.seq++, type: 'in', name: `Règlement ${d.id}`, date: '07 déc.', account: S.enterprise.accounts[0] ? S.enterprise.accounts[0].name : 'BNI Pro', amount: d.amount });
      save();
      render(false);
      toast(`Facture ${d.id} encaissée.`, 'ok');
      break;
    }
    case 'remind': {
      const d = S.enterprise.documents.find((x) => x.id === el.dataset.id);
      toast(`Relance envoyée à ${d ? d.client : 'le client'} (démo).`, 'ok');
      break;
    }
    case 'convert': {
      const d = S.enterprise.documents.find((x) => x.id === el.dataset.id);
      if (!d) return;
      const count = S.enterprise.documents.filter((x) => x.kind === 'facture').length;
      const newId = `FACT-${String(45 + count).padStart(4, '0')}`;
      d.id = newId;
      d.kind = 'facture';
      d.status = 'pending';
      S.openDoc = newId;
      S.enterprise.finance.receivables += d.amount;
      save();
      render(false);
      toast(`Devis converti en facture ${newId}.`, 'ok');
      break;
    }
    case 'save-enterprise':
      S.enterprise.name = val('ent-name') || S.enterprise.name;
      S.enterprise.activity = val('ent-activity') || S.enterprise.activity;
      S.enterprise.city = val('ent-city') || S.enterprise.city;
      S.enterprise.email = val('ent-email') || S.enterprise.email;
      S.enterprise.phone = val('ent-phone') || S.enterprise.phone;
      save();
      render(false);
      toast('Profil de l’entreprise enregistré.', 'ok');
      break;
    case 'refresh':
      render(false);
      toast('Statut synchronisé avec le serveur (démo).', 'ok');
      break;
    case 'choose': {
      const plan = planById(el.dataset.plan);
      if (!plan) return;
      S.checkout = {
        planId: plan.id,
        period: S.enterprise.planPeriod || 'monthly',
        method: 'mtn',
      };
      save();
      go('e-checkout');
      break;
    }
    case 'method':
      if (!S.checkout) return;
      S.checkout.method = el.dataset.method;
      save();
      render(false);
      break;
    case 'pay': {
      const c = S.checkout;
      const plan = c ? planById(c.planId) : null;
      if (!c || !plan) return;
      const phone = val('pay-phone').replace(/\D/g, '');
      if (phone.length < 8) { toast('Saisis un numéro valide (8 chiffres minimum).', 'err'); return; }
      const id = `PAY-${S.seq++}`;
      const amount = planAmount(plan, c.period);
      S.enterprise.payments.push({
        id, planId: plan.id, period: c.period, method: c.method,
        amount, status: 'pending', createdAt: ISO_TODAY, paidAt: null,
      });
      c.paymentId = id;
      save();
      go('e-pending', { replace: false });
      toast('Paiement initié — en attente de confirmation serveur.', 'warn');
      clearTimeout(pendingTimer);
      pendingTimer = setTimeout(() => confirmPayment(id, true), 3400);
      break;
    }
    case 'verify-payment':
      confirmPayment(el.dataset.id);
      break;
    case 'cancel-payment': {
      const p = S.enterprise.payments.find((x) => x.id === el.dataset.id);
      if (p && p.status === 'pending') p.status = 'cancelled';
      clearTimeout(pendingTimer);
      S.checkout = null;
      save();
      go('e-sub', { replace: true });
      toast('Paiement annulé — aucun montant prélevé.', 'warn');
      break;
    }
    case 'confirm-cancel': {
      const sub = S.enterprise.subscription;
      const until = sub.endsAt || S.enterprise.trialEnds;
      sub.status = 'canceled';
      sub.endsAt = until;
      sub.canceledAt = ISO_TODAY;
      save();
      closeSheet();
      render(false);
      toast(`Abonnement résilié — accès conservé jusqu’au ${frDate(until)}.`, 'warn');
      break;
    }
    case 'logout':
      openSheet('logout');
      break;
    case 'confirm-logout':
      S.auth = false;
      save();
      closeSheet();
      stack = [];
      go('welcome', { replace: true });
      toast('Déconnecté.', '');
      break;
    default:
      break;
  }
}

/* ---------------------------------------------------------- paiement */

function confirmPayment(id, auto = false) {
  const payment = S.enterprise.payments.find((p) => p.id === id);
  if (!payment) {
    if (route === 'e-pending') go('e-sub', { replace: true });
    return;
  }
  if (payment.status !== 'pending') {
    toast(`Ce paiement est déjà ${fmtPaymentStatus(payment.status).toLowerCase()}.`, 'warn');
    if (route === 'e-pending') go('e-sub', { replace: true });
    return;
  }
  const plan = planById(payment.planId);
  if (!plan) return;

  clearTimeout(pendingTimer);
  payment.status = 'paid';
  payment.paidAt = ISO_TODAY;

  const sub = S.enterprise.subscription;
  const renewal = (sub.status === 'active' || sub.status === 'canceled') && sub.endsAt && sub.endsAt > ISO_TODAY;
  const start = renewal ? sub.endsAt : ISO_TODAY;
  const months = payment.period === 'yearly' ? 12 : 1;

  S.enterprise.subscription = {
    status: 'active',
    planId: payment.planId,
    endsAt: addMonthsIso(start, months),
    canceledAt: null,
  };
  S.enterprise.planPeriod = payment.period;
  S.checkout = null;
  save();

  const until = S.enterprise.subscription.endsAt;
  if (route === 'e-pending' || route === 'e-checkout') {
    go('e-sub', { replace: true });
  } else {
    render(false);
  }
  toast(`${auto ? 'Paiement confirmé par le serveur' : 'Paiement confirmé'} — ${plan.name} activé jusqu’au ${frShort(until)}.`, 'ok');
}

/* ---------------------------------------------------------- liaisons */

function bindScreen() {
  const q = document.getElementById('q');
  if (q) {
    q.addEventListener('input', () => {
      const needle = q.value.trim().toLowerCase();
      $$('[data-search]').forEach((row) => {
        row.style.display = row.dataset.search.includes(needle) ? '' : 'none';
      });
    });
  }
  $$('[data-role]').forEach((sel) => {
    sel.addEventListener('change', () => {
      const member = S.enterprise.collaborators.find((c) => c.id === sel.dataset.role);
      if (member) {
        member.role = sel.value;
        save();
        toast(`Rôle de ${member.name} : ${sel.value}.`, 'ok');
      }
    });
  });
}

/* ---------------------------------------------------------- panneau */

function buildChrome() {
  const chapters = $('#chapters');
  chapters.innerHTML = CHAPTERS.map((c, i) => `
    <button type="button" data-chapter="${i}" style="--sw:${c.color}">
      <span class="swatch"></span>${c.name}
    </button>`).join('');
  $$('button', chapters).forEach((btn) => {
    btn.addEventListener('click', () => {
      const chapter = CHAPTERS[Number(btn.dataset.chapter)];
      go(SCENARIO[chapter.start]);
    });
  });

  const dots = $('#dots');
  dots.innerHTML = SCENARIO.map((r, i) => `<button type="button" data-goto="${i}" aria-label="Écran ${i + 1}"></button>`).join('');
  $$('button', dots).forEach((btn) => {
    btn.addEventListener('click', () => go(SCENARIO[Number(btn.dataset.goto)]));
  });
}

function updatePanel() {
  const meta = META[route] || META['p-home'];
  const color = (CHAPTERS.find((c) => c.name === meta.section) || CHAPTERS[0]).color;
  document.documentElement.style.setProperty('--chapter', color);
  $('#eyebrow').textContent = meta.tag;
  $('#title').textContent = meta.title;
  $('#desc').textContent = meta.desc;
  $('#points').innerHTML = meta.points.map((p) => `<li>${p}</li>`).join('');

  const idx = scenarioIndex();
  $$('#dots button').forEach((b, i) => b.classList.toggle('active', i === idx));
  $('#counter').textContent = `${pad(idx + 1)} / ${pad(SCENARIO.length)}`;

  $$('#chapters button').forEach((b, i) => {
    const start = CHAPTERS[i].start;
    const end = i + 1 < CHAPTERS.length ? CHAPTERS[i + 1].start : SCENARIO.length;
    b.classList.toggle('active', idx >= start && idx < end);
  });

  $('#prev').disabled = idx === 0;
  $('#next').disabled = idx === SCENARIO.length - 1;
  document.title = `${meta.title} — Démo MyBudget`;
}

/* ---------------------------------------------------------- navigation guidée */

function tourStep(delta) {
  stopPlay();
  const idx = scenarioIndex();
  const next = Math.min(SCENARIO.length - 1, Math.max(0, idx + delta));
  if (next === idx) return;
  go(SCENARIO[next]);
}

function startPlay() {
  const play = $('#play');
  play.classList.add('playing');
  play.textContent = '❚❚';
  if (scenarioIndex() >= SCENARIO.length - 1) go(SCENARIO[0]);
  playTimer = setInterval(() => {
    if (scenarioIndex() >= SCENARIO.length - 1) { stopPlay(); return; }
    go(SCENARIO[scenarioIndex() + 1]);
  }, 7200);
}

function stopPlay() {
  const play = $('#play');
  if (!play) return;
  play.classList.remove('playing');
  play.textContent = '▶';
  clearInterval(playTimer);
  playTimer = null;
}

/* ---------------------------------------------------------- init */

function init() {
  buildChrome();

  $('#phone').addEventListener('click', (e) => {
    if (e.target.classList && e.target.classList.contains('sheet-backdrop')) {
      closeSheet();
      return;
    }
    const el = e.target.closest('[data-act]');
    if (!el) return;
    e.preventDefault();
    handleAction(el);
  });

  $('#prev').addEventListener('click', () => tourStep(-1));
  $('#next').addEventListener('click', () => tourStep(1));
  $('#play').addEventListener('click', () => {
    if (playTimer) stopPlay();
    else startPlay();
  });

  document.addEventListener('keydown', (e) => {
    if (e.target && ['INPUT', 'SELECT', 'TEXTAREA'].includes(e.target.tagName)) return;
    if (e.key === 'ArrowRight' || e.key === 'PageDown') { e.preventDefault(); tourStep(1); }
    else if (e.key === 'ArrowLeft' || e.key === 'PageUp') { e.preventDefault(); tourStep(-1); }
    else if (e.key === 'Home') { stopPlay(); go(SCENARIO[0]); }
    else if (e.key === 'End') { stopPlay(); go(SCENARIO[SCENARIO.length - 1]); }
    else if (e.key === 'Escape') { stopPlay(); closeSheet(); }
  });

  let sx = null;
  let sy = null;
  const phone = $('#phone');
  phone.addEventListener('pointerdown', (e) => { sx = e.clientX; sy = e.clientY; });
  phone.addEventListener('pointerup', (e) => {
    if (sx === null) return;
    const dx = e.clientX - sx;
    const dy = e.clientY - sy;
    sx = null;
    sy = null;
    if (Math.abs(dx) > 65 && Math.abs(dx) > Math.abs(dy) * 1.5) {
      dx < 0 ? tourStep(1) : tourStep(-1);
    }
  });

  $('#reset').addEventListener('click', () => {
    if (confirm('Réinitialiser la démo ? Les données de test seront effacées.')) {
      localStorage.removeItem(KEY);
      history.replaceState(null, '', location.pathname);
      location.reload();
    }
  });

  $('#expire').addEventListener('click', () => {
    if (subState() === 'subscribed') {
      toast('Un abonnement actif ne dépend plus de l’essai.', 'warn');
      return;
    }
    S.enterprise.subscription.status = 'expired';
    S.enterprise.subscription.endsAt = '2026-12-06';
    S.enterprise.trialEnds = '2026-12-06';
    save();
    go('e-home', { replace: true });
    toast('Essai terminé : accès métier bloqué, données conservées.', 'warn');
  });

  const hash = location.hash.match(/ecran-(\d+)/);
  if (hash) {
    const idx = Math.min(Math.max(Number(hash[1]) - 1, 0), SCENARIO.length - 1);
    route = SCENARIO[idx];
  } else if (S.auth) {
    route = S.space === 'enterprise' ? 'e-home' : 'p-home';
  } else {
    route = 'welcome';
  }

  render(false);
}

document.addEventListener('DOMContentLoaded', init);
