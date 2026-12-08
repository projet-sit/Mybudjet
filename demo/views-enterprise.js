/* ------------------------------------------------------------------
   MyBudget — démo cliquable v2 · espace entreprise, abonnement, paiement
------------------------------------------------------------------- */

const proAvatar = `<div class="avatar" style="background:linear-gradient(145deg,#38bdf8,#0369a1)">H</div>`;

function proHead() {
  const st = subState();
  const sub = S.enterprise.subscription;
  const plan = currentPlan();
  let banner = '';
  if (st === 'trial') {
    banner = `<div class="trial">⏳ Essai gratuit — ${trialDaysLeft()} jours restants</div>`;
  } else if (st === 'subscribed' && isCanceled()) {
    banner = `<div class="trial">Résilié — accès conservé jusqu’au ${frShort(sub.endsAt)}</div>`;
  } else if (st === 'subscribed') {
    banner = `<div class="trial" style="background:rgba(16,185,129,.16);border-color:rgba(16,185,129,.45);color:#a7f3d0">✓ ${plan ? plan.name : 'Abonnement'} — jusqu’au ${frShort(sub.endsAt)}</div>`;
  } else {
    banner = `<div class="trial" style="background:rgba(244,63,94,.16);border-color:rgba(244,63,94,.4);color:#fecdd3">Essai terminé — accès métier bloqué</div>`;
  }
  return `
    <div class="pro-head">
      <div class="ph-top">
        <div>
          <div class="ph-name">${S.enterprise.name}</div>
          <div class="ph-sub">${S.enterprise.activity} · ${S.enterprise.city}</div>
        </div>
        <div class="ph-logo">H</div>
      </div>
      ${banner}
    </div>`;
}

function metric(label, value, cls = '', locked = false) {
  return `
    <div class="metric ${cls} ${locked ? 'locked' : ''}">
      <div class="m-label">${label}</div>
      <div class="m-value">${locked ? '••••••' : num(value)} <span class="cur">FCFA</span></div>
    </div>`;
}

function viewEnterpriseHome() {
  if (!enterpriseAllowed()) {
    const f = S.enterprise.finance;
    return `
      <div class="scr">
        ${statusbar()}
        ${appHeader('Espace entreprise', 'Ets. Horizon SARL · Cotonou')}
        ${proHead()}
        <div class="lock-card">
          <div class="lock-ic">🔒</div>
          <b>Abonnement requis pour continuer</b>
          <p>Ton essai de 14 jours est terminé. Tes factures, ta trésorerie et ton équipe restent conservés : choisis une offre pour retrouver l’accès complet.</p>
          <button type="button" class="cta mt16" data-act="go" data-to="e-sub">Choisir une offre</button>
        </div>
        <div class="metrics">
          ${metric('Chiffre d’affaires', f.ca, 'green', true)}
          ${metric('Dépenses', f.expenses, 'red', true)}
          ${metric('Bénéfice', f.ca - f.expenses, 'blue', true)}
          ${metric('Trésorerie', f.treasury, '', true)}
          ${metric('Créances', f.receivables, '', true)}
          ${metric('Dettes', f.payables, '', true)}
        </div>
        <div class="demo-note">${I.lock} Aucune donnée n’est supprimée. Le déblocage est immédiat après vérification du paiement par le serveur.</div>
      </div>
      ${proNav('home')}`;
  }
  const f = S.enterprise.finance;
  const recent = S.enterprise.documents.filter((d) => d.status !== 'paid').slice(0, 2);
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Espace entreprise', 'Ets. Horizon SARL · Cotonou')}
      ${proHead()}
      <div class="metrics">
        ${metric('Chiffre d’affaires', f.ca, 'green')}
        ${metric('Dépenses', f.expenses, 'red')}
        ${metric('Bénéfice', f.ca - f.expenses, 'blue')}
        ${metric('Trésorerie', f.treasury)}
        ${metric('Créances', f.receivables)}
        ${metric('Dettes', f.payables)}
      </div>
      <div class="section-link"><span>Factures à suivre</span><button type="button" data-act="go" data-to="e-invoices">Tout voir</button></div>
      <div class="card" style="padding:4px 14px">${recent.map(docRow).join('') || '<div class="empty">Aucune facture en attente.</div>'}</div>
      <div class="section-link"><span>Actions rapides</span></div>
      <div class="card" style="padding:4px 14px">
        ${menuRow(I.wallet, 'Trésorerie', 'Comptes pro, revenus et dépenses', { to: 'e-treasury' })}
        ${menuRow(I.doc, 'Gérer mes factures', 'Devis, factures, paiements et PDF', { to: 'e-invoices' })}
        ${menuRow(I.team, 'Collaborateurs', 'Rôles et invitations', { to: 'e-collab' })}
        ${menuRow(I.crown, 'Abonnement et paiements', 'Essai, offres, historique', { to: 'e-sub' })}
      </div>
    </div>
    ${proNav('home')}`;
}

function viewEnterpriseTreasury() {
  const e = S.enterprise;
  const total = e.accounts.reduce((sum, a) => sum + a.balance, 0);
  const filter = e.treasuryFilter || 'all';
  const movements = e.txns.filter((t) => filter === 'all' || t.type === filter);
  const income = e.txns.filter((t) => t.type === 'in').reduce((s, t) => s + t.amount, 0);
  const expense = e.txns.filter((t) => t.type === 'out').reduce((s, t) => s + t.amount, 0);
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Trésorerie', `${e.accounts.length} comptes professionnels`)}
      <div class="balcard">
        <div class="bal-label">Trésorerie disponible</div>
        <div class="bal-value">${num(total)} <span>FCFA</span></div>
        <div class="bal-row">
          <div class="bal-mini"><span>Revenus enregistrés</span><b>+ ${num(income)}</b></div>
          <div class="bal-mini"><span>Dépenses enregistrées</span><b>− ${num(expense)}</b></div>
        </div>
      </div>
      ${e.accounts.map((a) => `
        <div class="card">
          <div class="row between"><b>${a.name}</b><span class="small muted">${a.type}</span></div>
          <div style="font-size:20px;font-weight:800;margin-top:5px;font-variant-numeric:tabular-nums">${num(a.balance)} <span style="font-size:11px;color:var(--muted)">FCFA</span></div>
        </div>`).join('')}
      <div class="chips">
        <button type="button" class="chip ${filter === 'all' ? 'active' : ''}" data-act="cash-filter" data-filter="all">Tous</button>
        <button type="button" class="chip ${filter === 'in' ? 'active' : ''}" data-act="cash-filter" data-filter="in">Revenus</button>
        <button type="button" class="chip ${filter === 'out' ? 'active' : ''}" data-act="cash-filter" data-filter="out">Dépenses</button>
      </div>
      <div class="card" style="margin-top:10px;padding:4px 14px">
        ${movements.map((t) => txnRow({ ...t, cat: 'Trésorerie', wallet: t.account })).join('') || '<div class="empty">Aucun mouvement dans ce filtre.</div>'}
      </div>
      <button type="button" class="cta mt16" data-act="sheet" data-sheet="movement">Nouveau mouvement</button>
      <button type="button" class="btn outline" data-act="sheet" data-sheet="account">Ajouter un compte</button>
    </div>
    ${proNav('cash')}`;
}

function viewEnterpriseInvoices() {
  const e = S.enterprise;
  const filter = e.docFilter || 'all';
  const docs = e.documents.filter((d) => filter === 'all' || d.kind === filter);
  const invoices = e.documents.filter((d) => d.kind === 'facture');
  const total = invoices.reduce((s, d) => s + d.amount, 0);
  const paid = invoices.filter((d) => d.status === 'paid').reduce((s, d) => s + d.amount, 0);
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Factures', 'Décembre 2026')}
      <div class="seg">
        <button type="button" class="${filter === 'all' ? 'active' : ''}" data-act="doc-filter" data-filter="all">Toutes</button>
        <button type="button" class="${filter === 'facture' ? 'active' : ''}" data-act="doc-filter" data-filter="facture">Factures</button>
        <button type="button" class="${filter === 'devis' ? 'active' : ''}" data-act="doc-filter" data-filter="devis">Devis</button>
      </div>
      <div class="card">
        <div class="row between"><b>${invoices.length} factures</b><span class="small muted">${num(total)} FCFA</span></div>
        <div class="row between small muted mt8"><span>Encaissé : ${num(paid)}</span><span>Reste : ${num(total - paid)}</span></div>
        <div class="progress green mt8"><i style="width:${Math.round((paid / total) * 100)}%"></i></div>
      </div>
      <div class="card" style="padding:4px 14px;margin-top:10px">
        ${docs.map(docRow).join('') || '<div class="empty">Aucun document dans ce filtre.</div>'}
      </div>
      <button type="button" class="cta mt16" data-act="sheet" data-sheet="invoice">Nouvelle facture</button>
    </div>
    ${proNav('invoices')}`;
}

function viewEnterpriseInvoice() {
  const d = S.enterprise.documents.find((x) => x.id === S.openDoc);
  if (!d) return viewEnterpriseInvoices();
  const st = docStatusLabel(d.status, d.kind);
  const isQuote = d.kind === 'devis';
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader(isQuote ? 'Devis' : 'Facture', d.id, { backTo: 'e-invoices' })}
      <div class="card">
        <div class="row between"><span class="tag">${isQuote ? 'DEVIS' : 'FACTURE'}</span><span class="badge ${st.cls}">${st.label}</span></div>
        <div style="font-size:28px;font-weight:800;letter-spacing:-1px;margin-top:8px;font-variant-numeric:tabular-nums">${num(d.amount)} <span style="font-size:12px;color:var(--muted)">FCFA</span></div>
        <div class="small muted">${d.client}</div>
      </div>
      <div class="card">
        <div class="kv"><span>Client</span><b>${d.client}</b></div>
        <div class="kv"><span>Type</span><b>${isQuote ? 'Devis' : 'Facture'}</b></div>
        <div class="kv"><span>Émise le</span><b>${frShort(d.issued)}</b></div>
        <div class="kv"><span>Échéance</span><b>${frShort(d.due)}</b></div>
        <div class="kv"><span>Montant</span><b>${money(d.amount)}</b></div>
        <div class="kv total"><span>Total TTC</span><b>${money(d.amount)}</b></div>
      </div>
      <div class="card">
        <div class="kv"><span>Établi par</span><b>${S.enterprise.name}</b></div>
        <div class="kv"><span>Paiements acceptés</span><b>MTN · Moov · Celtiis</b></div>
        <div class="kv"><span>Référence</span><b>${d.id}</b></div>
      </div>
      <button type="button" class="btn light mt16" data-act="toast" data-msg="PDF généré (démo) : ${d.id}.pdf">${I.download} Télécharger le PDF</button>
      <button type="button" class="btn outline" data-act="toast" data-msg="Lien de partage copié (démo).">${I.share} Partager</button>
      ${d.status !== 'paid' ? `<button type="button" class="btn outline" data-act="remind" data-id="${d.id}">Relancer le client</button>` : ''}
      ${isQuote
        ? `<button type="button" class="btn green mt16" data-act="convert" data-id="${d.id}">Convertir en facture</button>`
        : d.status !== 'paid'
          ? `<button type="button" class="btn green mt16" data-act="mark-paid" data-id="${d.id}">Marquer comme payée</button>`
          : ''}
      <p class="small muted mt12" style="line-height:1.5">Le PDF reprend le logo, les coordonnées et les moyens de paiement de l’entreprise.</p>
    </div>
    ${proNav('invoices')}`;
}

function viewEnterpriseCollaborators() {
  const e = S.enterprise;
  const members = e.collaborators.map((c) => `
    <div class="member">
      <div class="m-av" style="${c.tone === 'green' ? 'background:#d1fae5;color:#047857' : c.tone === 'amber' ? 'background:#fef3c7;color:#b45309' : ''}">${c.name.charAt(0)}</div>
      <div class="m-info"><b>${c.name}</b><span>${c.email}</span></div>
      ${c.role === 'Propriétaire'
        ? '<span class="badge blue">Propriétaire</span>'
        : `<select class="role-select" data-role="${c.id}"><option${c.role === 'Comptable' ? ' selected' : ''}>Comptable</option><option${c.role === 'Commercial' ? ' selected' : ''}>Commercial</option><option${c.role === 'Lecture' ? ' selected' : ''}>Lecture</option></select>`}
    </div>`).join('');
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Collaborateurs', `${e.collaborators.length} membres · ${e.invitations.length} invitation`, { backTo: 'e-profile' })}
      <div class="card">${members}</div>
      ${e.invitations.length ? `
        <div class="card">
          <div class="row between"><b>Invitation en attente</b><span class="small muted">Expire le ${frShort(e.invitations[0].expires)}</span></div>
          <div class="member" style="padding-bottom:0">
            <div class="m-av">+</div>
            <div class="m-info"><b>${e.invitations[0].email}</b><span>Invité · ${e.invitations[0].role}</span></div>
            <button type="button" class="btn tiny outline" data-act="resend">Renvoyer</button>
          </div>
        </div>` : ''}
      <button type="button" class="cta mt16" data-act="sheet" data-sheet="invite">Inviter un collaborateur</button>
      <div class="secure mt16">${I.lock} Chaque rôle limite strictement ce que le membre peut voir et modifier.</div>
    </div>
    ${proNav('profile')}`;
}

function viewEnterpriseProfile() {
  const st = subState();
  const sub = S.enterprise.subscription;
  const plan = currentPlan();
  const badge = st === 'subscribed'
    ? `<span class="badge ${isCanceled() ? 'amber' : ''}" style="margin-left:6px">${isCanceled() ? 'Résilié' : 'Actif'}</span>`
    : st === 'trial'
      ? `<span class="badge amber" style="margin-left:6px">Essai ${trialDaysLeft()} j</span>`
      : `<span class="badge red" style="margin-left:6px">Expiré</span>`;
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Profil', 'Espace entreprise')}
      <div class="card">
        <div class="row between"><b>${S.enterprise.name}</b><span class="badge blue">Entreprise</span></div>
        <div class="small muted mt8">${S.enterprise.activity} · ${S.enterprise.city}</div>
        <div class="small muted">${S.enterprise.email}</div>
      </div>
      <div class="card" style="padding:4px 14px">
        ${menuRow(I.crown, 'Abonnement et paiements', `${plan ? plan.name + ' · ' : ''}${st === 'trial' ? 'essai en cours' : st === 'expired' ? 'abonnement requis' : isCanceled() ? 'résilié, accès conservé' : 'actif'}`, { to: 'e-sub' })}
        ${menuRow(I.team, 'Collaborateurs et rôles', `${S.enterprise.collaborators.length} membres · ${S.enterprise.invitations.length} invitation`, { to: 'e-collab' })}
        ${menuRow(I.settings, 'Paramètres', 'Préférences de l’espace entreprise', { to: 'e-settings' })}
        ${menuRow(I.building, 'Profil de l’entreprise', 'Coordonnées, logo, moyens de paiement', { to: 'e-settings' })}
        ${menuRow(I.swap, 'Changer d’espace', 'Revenir à l’espace personnel', { to: 'spaces' })}
      </div>
      <button type="button" class="btn outline mt16" data-act="logout">${I.logout} Se déconnecter</button>
      <div class="empty" style="border-style:solid;background:#fff">${badge.replace('margin-left:6px', 'margin-left:0')} L’espace entreprise est strictement isolé de vos finances personnelles.</div>
    </div>
    ${proNav('profile')}`;
}

/* ---------------------------------------------------------- abonnement */

function subStatusCard() {
  const st = subState();
  const sub = S.enterprise.subscription;
  const plan = currentPlan();
  let color = '#0284c7';
  let soft = 'rgba(2,132,199,.12)';
  let icon = '⏳';
  let title = '';
  let subtitle = '';
  if (st === 'subscribed') {
    const canceled = isCanceled();
    color = canceled ? '#f59e0b' : '#059669';
    soft = canceled ? 'rgba(245,158,11,.14)' : 'rgba(5,150,105,.12)';
    icon = canceled ? '⏱' : '✓';
    title = canceled ? 'Abonnement résilié' : 'Abonnement actif';
    subtitle = canceled
      ? `${plan ? plan.name + ' · ' : ''}Accès conservé jusqu’au ${frDate(sub.endsAt)}. Aucune donnée n’est supprimée.`
      : `${plan ? plan.name + ' · ' : ''}Jusqu’au ${frDate(sub.endsAt)}.`;
  } else if (st === 'trial') {
    color = '#0284c7';
    soft = 'rgba(2,132,199,.12)';
    icon = '⏳';
    title = `Essai gratuit — ${trialDaysLeft()} jours restants`;
    subtitle = `Fin de l’essai le ${frDate(S.enterprise.trialEnds)}. Accès complet, sans paiement, et aucune donnée n’est supprimée.`;
  } else {
    color = '#f59e0b';
    soft = 'rgba(245,158,11,.14)';
    icon = '🔒';
    title = 'Abonnement requis';
    subtitle = 'Ton essai est terminé. Tes données restent conservées : choisis une offre pour retrouver l’accès complet.';
  }
  return `
    <div class="card" style="border-color:${color};background:linear-gradient(160deg,#fff,#fff)">
      <div class="row" style="align-items:flex-start;gap:11px">
        <div class="sp-ic" style="background:${soft};color:${color};margin:0;font-size:17px">${icon}</div>
        <div style="flex:1">
          <div style="font-size:14.5px;font-weight:800">${title}</div>
          <div class="small muted mt8" style="line-height:1.45">${subtitle}</div>
        </div>
      </div>
    </div>`;
}

function planCard(plan) {
  const period = S.enterprise.planPeriod || 'monthly';
  const amount = planAmount(plan, period);
  const isCurrent = S.enterprise.subscription.planId === plan.id && subState() === 'subscribed';
  return `
    <div class="plan ${plan.recommended ? 'featured' : ''}">
      <div class="p-top">
        <b>${plan.name}${plan.recommended ? ' <span class="badge blue" style="font-size:9px">Recommandé</span>' : ''}${isCurrent ? ' <span class="badge">Actuelle</span>' : ''}</b>
        <span class="p-price">${num(amount)} <span>/${period === 'yearly' ? 'an' : 'mois'}</span></span>
      </div>
      <p class="small muted" style="margin:4px 0 0">${plan.description}</p>
      <ul>${plan.features.map((f) => `<li>${f}</li>`).join('')}</ul>
      <button type="button" class="p-cta" data-act="choose" data-plan="${plan.id}">
        ${isCurrent ? 'Renouveler avec SasPay' : 'Payer avec SasPay'}
      </button>
    </div>`;
}

function paymentTile(p) {
  const method = METHODS.find((m) => m.id === p.method);
  const date = p.paidAt || p.createdAt;
  const tone = p.status === 'paid' ? 'green' : p.status === 'pending' ? 'amber' : p.status === 'failed' ? 'red' : 'blue';
  return `
    <div class="card" style="margin-top:8px">
      <div class="row between">
        <div>
          <div style="font-size:13px;font-weight:800">${money(p.amount)}</div>
          <div class="small muted">${fmtPaymentStatus(p.status)} · ${frShort(date)}${method ? ' · ' + method.short : ''}</div>
        </div>
        ${p.status === 'pending'
          ? `<button type="button" class="btn tiny light" data-act="verify-payment" data-id="${p.id}">Vérifier</button>`
          : `<span class="badge ${tone}" style="text-transform:none">${fmtPaymentStatus(p.status)}</span>`}
      </div>
    </div>`;
}

function viewEnterpriseSubscription() {
  const st = subState();
  const period = S.enterprise.planPeriod || 'monthly';
  const payments = [...S.enterprise.payments].reverse();
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Abonnement', 'Espace entreprise', {
        backTo: 'e-profile',
        right: `<button type="button" class="iconbtn" data-act="refresh" aria-label="Rafraîchir">${I.refresh}</button>`,
      })}
      ${subStatusCard()}
      <div class="row between mt16"><b style="font-size:13.5px">${st === 'subscribed' ? 'Changer d’offre' : 'Choisir une offre'}</b></div>
      <div class="period-toggle">
        <button type="button" class="${period === 'monthly' ? 'active' : ''}" data-act="period" data-period="monthly">Mensuel</button>
        <button type="button" class="${period === 'yearly' ? 'active' : ''}" data-act="period" data-period="yearly">Annuel <small>− 20 %</small></button>
      </div>
      ${PLANS.map(planCard).join('')}
      <div class="section-link"><span>Historique des paiements</span><button type="button" data-act="refresh">Actualiser</button></div>
      ${payments.length ? payments.map(paymentTile).join('') : '<div class="empty">Aucun paiement pour le moment.</div>'}
      ${st === 'subscribed' && currentPlan() ? `
        <button type="button" class="btn outline mt16" data-act="sheet" data-sheet="cancel" style="color:var(--expenseRed);border-color:#f6c7d2">Résilier l’abonnement</button>
        <p class="small muted mt8" style="line-height:1.5">La résiliation conserve l’accès jusqu’à la fin de la période déjà payée. Aucune donnée n’est supprimée.</p>` : ''}
      <div class="demo-note">${I.lock} Démo : l’activation est simulée. En production, elle n’a lieu qu’après vérification serveur du webhook SasPay signé — jamais sur un simple retour d’URL.</div>
    </div>
    ${proNav('profile')}`;
}

function viewCheckout() {
  const c = S.checkout;
  const plan = c ? planById(c.planId) : null;
  if (!c || !plan) return viewEnterpriseSubscription();
  const amount = planAmount(plan, c.period);
  const method = METHODS.find((m) => m.id === c.method) || METHODS[0];
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Paiement', 'SasPay · environnement sécurisé', { backTo: 'e-sub' })}
      <div class="page-title" style="padding-top:0">Finaliser l’abonnement</div>
      <p class="desc">Offre ${plan.name} · ${S.enterprise.name}</p>
      <div class="pay-summary">
        <div class="ps-row"><span>Abonnement ${plan.name}</span><b>${money(amount)}</b></div>
        <div class="ps-row"><span>Période</span><b>${c.period === 'yearly' ? '12 mois' : '1 mois'}</b></div>
        <div class="ps-row"><span>Frais</span><b>0 FCFA</b></div>
        <div class="ps-total"><span>Total</span><b>${money(amount)}</b></div>
      </div>
      <div class="row between mt16"><b style="font-size:13px">Moyen de paiement</b><span class="badge blue">SasPay</span></div>
      ${METHODS.map((m) => `
        <button type="button" class="method ${c.method === m.id ? 'active' : ''}" data-act="method" data-method="${m.id}">
          <span class="logo ${m.cls}">${m.short}</span>
          <span class="m-body"><b>${m.name}</b><span>${m.hint}</span></span>
          <span class="tick">✓</span>
        </button>`).join('')}
      <div class="form-row"><label>Numéro ${method.name}</label><input class="input" id="pay-phone" inputmode="tel" value="01 97 00 00 00" /></div>
      <button type="button" class="cta mt16" data-act="pay">Payer ${money(amount)}</button>
      <div class="secure mt12">${I.lock} Activation uniquement après confirmation du serveur. Aucune donnée supprimée.</div>
      <div class="demo-note">Démo : le paiement est simulé. En production, SasPay ouvre sa page hébergée (MTN, Moov ou Celtiis), puis le serveur vérifie le webhook signé avant d’activer l’offre.</div>
      <p class="small muted mt12" style="line-height:1.5">En cas d’annulation, aucun montant n’est prélevé et l’essai reprend son cours normal.</p>
    </div>`;
}

function viewPending() {
  const c = S.checkout;
  if (!c) return viewEnterpriseSubscription();
  const payment = S.enterprise.payments.find((p) => p.id === c.paymentId);
  const method = METHODS.find((m) => m.id === (payment ? payment.method : c.method)) || METHODS[0];
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Paiement en attente', 'Vérification serveur', { backTo: 'e-sub' })}
      <div class="pending-box">
        <div class="spin"></div>
        <b>Paiement en attente de confirmation…</b>
        <p>Après avoir payé, l’activation est vérifiée automatiquement côté serveur. Tu peux revenir sur cet écran à tout moment.</p>
      </div>
      <div class="card">
        <div class="kv"><span>Montant</span><b>${money(payment ? payment.amount : 0)}</b></div>
        <div class="kv"><span>Moyen</span><b>${method.name}</b></div>
        <div class="kv"><span>Référence</span><b>${payment ? payment.id : '—'}</b></div>
        <div class="kv"><span>Statut</span><b>En attente</b></div>
      </div>
      <button type="button" class="cta mt16" data-act="verify-payment" data-id="${payment ? payment.id : ''}">J’ai payé — vérifier</button>
      <button type="button" class="btn outline" data-act="cancel-payment" data-id="${payment ? payment.id : ''}">Annuler le paiement</button>
      <div class="demo-note">${I.lock} Démo : la vérification aboutit automatiquement après quelques secondes, comme un webhook SasPay.</div>
    </div>`;
}

function viewEnterpriseSettings() {
  return `
    <div class="scr">
      ${statusbar()}
      ${appHeader('Paramètres', 'Espace entreprise', { backTo: 'e-profile' })}
      <div class="card">
        <div class="form-row"><label>Raison sociale</label><input class="input" id="ent-name" value="${S.enterprise.name}" /></div>
        <div class="form-row"><label>Activité</label><input class="input" id="ent-activity" value="${S.enterprise.activity}" /></div>
        <div class="form-row"><label>Ville</label><input class="input" id="ent-city" value="${S.enterprise.city}" /></div>
        <div class="form-row"><label>E-mail</label><input class="input" id="ent-email" value="${S.enterprise.email}" /></div>
        <div class="form-row"><label>Téléphone</label><input class="input" id="ent-phone" value="${S.enterprise.phone}" /></div>
        <button type="button" class="cta mt16" data-act="save-enterprise">Enregistrer</button>
      </div>
      <div class="card">
        <div class="label-sm">Moyens de paiement acceptés sur les factures</div>
        <div class="row mt12" style="gap:6px;flex-wrap:wrap">
          <span class="badge" style="background:#fff4cc;color:#7a5b00">MTN MoMo</span>
          <span class="badge" style="background:#e0edff;color:#1e4fa3">Moov Money</span>
          <span class="badge" style="background:#d9f7e6;color:#047857">Celtiis Cash</span>
        </div>
      </div>
      <div class="card">
        <div class="switchrow"><div>Relances automatiques<span>Rappel avant et après échéance</span></div><button type="button" class="switch ${S.settings.notifs ? 'on' : ''}" data-act="toggle" data-key="notifs" aria-label="Relances"></button></div>
        <div class="switchrow"><div>Accès comptable<span>Partager les exports avec le comptable</span></div><button type="button" class="switch ${S.settings.biometric ? 'on' : ''}" data-act="toggle" data-key="biometric" aria-label="Accès comptable"></button></div>
      </div>
      <div class="demo-note">${I.lock} En production, ces réglages sont enregistrés côté serveur et isolés par entreprise.</div>
    </div>
    ${proNav('profile')}`;
}
