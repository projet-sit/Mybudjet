const nodemailer = require('nodemailer');
const { Resend } = require('resend');
const env = require('../config/env');
const ApiError = require('../utils/ApiError');

function isConfigured(configuration = env) {
  return Boolean(
    (configuration.resend.apiKey && configuration.resend.from) ||
    (configuration.brevo.apiKey && configuration.brevo.fromEmail) ||
    (configuration.smtp.host && configuration.smtp.from),
  );
}

async function sendRegistrationCode({ email, name, code, expiresMinutes }, dependencies = {}) {
  const configuration = dependencies.env || env;
  const ResendClient = dependencies.Resend || Resend;
  const createTransport = dependencies.createTransport || nodemailer.createTransport;
  const request = dependencies.fetch || globalThis.fetch;
  if (!isConfigured(configuration)) {
    throw new ApiError(
      503,
      'OTP_DELIVERY_UNAVAILABLE',
      "La vérification par e-mail n'est pas configurée. Réessaie plus tard."
    );
  }

  const subject = 'Vérification de votre adresse e-mail — MyBudget';
  const greeting = escapeHtml(name || email.split('@')[0]);
  const text = `Bonjour ${name || email.split('@')[0]},\n\nBienvenue sur MyBudget. Voici votre code de vérification : ${code}\n\nCe code expire dans ${expiresMinutes} minutes. Ne le partagez avec personne. Si vous n'avez pas demandé ce code, ignorez cet e-mail.\n\nL'équipe MyBudget`;
  const html = `<div style="margin:0;background:#f1f5f9;padding:32px 12px;font-family:Arial,sans-serif;color:#0f172a"><div style="max-width:520px;margin:auto;background:#fff;border-radius:18px;overflow:hidden"><div style="background:#0284c7;padding:24px 30px;color:#fff"><div style="font-size:13px;letter-spacing:2px;font-weight:bold">MYBUDGET</div><h1 style="margin:12px 0 0;font-size:23px">Vérifiez votre adresse e-mail</h1></div><div style="padding:28px 30px"><p>Bonjour ${greeting},</p><p>Bienvenue sur MyBudget. Utilisez ce code pour confirmer votre adresse e-mail :</p><div style="margin:24px 0;padding:18px;text-align:center;background:#eff6ff;border:1px solid #bfdbfe;border-radius:12px;color:#075985;font-size:32px;font-weight:bold;letter-spacing:8px">${code}</div><p>Ce code expire dans <strong>${expiresMinutes} minutes</strong>.</p><p style="font-size:13px;color:#475569">Pour votre sécurité, ne partagez jamais ce code. Si vous n'avez pas créé de compte MyBudget, ignorez cet e-mail.</p><p style="margin-top:28px">À bientôt,<br><strong>L'équipe MyBudget</strong></p></div></div></div>`;

  if (configuration.resend.apiKey && configuration.resend.from) {
    const resend = new ResendClient(configuration.resend.apiKey);
    const { error } = await resend.emails.send({
      from: configuration.resend.from,
      to: [email],
      subject,
      text,
      html,
    });
    if (error) {
      throw new ApiError(502, 'OTP_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    }
    return { delivered: 'resend' };
  }

  if (configuration.brevo.apiKey && configuration.brevo.fromEmail) {
    let response;
    try {
      response = await request('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: {
        accept: 'application/json',
        'api-key': configuration.brevo.apiKey,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        sender: {
          name: configuration.brevo.fromName || 'MyBudget',
          email: configuration.brevo.fromEmail,
        },
        to: [{ email }],
        subject,
        textContent: text,
        htmlContent: html,
      }),
      });
    } catch (_) {
      throw new ApiError(502, 'OTP_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    }
    if (!response.ok) {
      throw new ApiError(502, 'OTP_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    }
    return { delivered: 'brevo' };
  }

  // SMTP stays as a fallback for deployments that allow outbound SMTP.
  const transport = createTransport({
    host: configuration.smtp.host,
    port: configuration.smtp.port,
    secure: configuration.smtp.secure,
    auth: configuration.smtp.user ? { user: configuration.smtp.user, pass: configuration.smtp.password || '' } : undefined,
  });
  await transport.sendMail({
    from: configuration.smtp.from,
    to: email,
    subject,
    text,
    html,
  });
  return { delivered: 'email' };
}

async function sendPasswordResetCode({ email, code, expiresMinutes }, dependencies = {}) {
  const configuration = dependencies.env || env;
  const ResendClient = dependencies.Resend || Resend;
  const createTransport = dependencies.createTransport || nodemailer.createTransport;
  const request = dependencies.fetch || globalThis.fetch;
  if (!isConfigured(configuration)) {
    throw new ApiError(503, 'RESET_DELIVERY_UNAVAILABLE', "L'envoi du code de réinitialisation n'est pas configuré.");
  }

  const subject = 'Code de réinitialisation du mot de passe — MyBudget';
  const text = `Voici votre code de réinitialisation MyBudget : ${code}\n\nCe code expire dans ${expiresMinutes} minutes. Ne le partagez avec personne. Si vous n'avez pas demandé cette réinitialisation, ignorez cet e-mail.`;
  const html = `<div style="font-family:Arial,sans-serif;color:#0f172a;padding:24px"><h2>Réinitialisation du mot de passe</h2><p>Utilisez ce code pour choisir un nouveau mot de passe MyBudget :</p><p style="padding:16px;text-align:center;background:#eff6ff;border-radius:12px;color:#075985;font-size:30px;font-weight:bold;letter-spacing:8px">${escapeHtml(code)}</p><p>Ce code expire dans <strong>${expiresMinutes} minutes</strong>. Ne le partagez avec personne.</p><p>Si vous n'avez pas demandé cette réinitialisation, ignorez cet e-mail.</p><p>L'équipe MyBudget</p></div>`;

  if (configuration.resend.apiKey && configuration.resend.from) {
    const { error } = await new ResendClient(configuration.resend.apiKey).emails.send({ from: configuration.resend.from, to: [email], subject, text, html });
    if (error) throw new ApiError(502, 'RESET_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    return { delivered: 'resend' };
  }
  if (configuration.brevo.apiKey && configuration.brevo.fromEmail) {
    let response;
    try {
      response = await request('https://api.brevo.com/v3/smtp/email', {
        method: 'POST',
        headers: { accept: 'application/json', 'api-key': configuration.brevo.apiKey, 'content-type': 'application/json' },
        body: JSON.stringify({
          sender: { name: configuration.brevo.fromName || 'MyBudget', email: configuration.brevo.fromEmail },
          to: [{ email }], subject, textContent: text, htmlContent: html,
        }),
      });
    } catch (_) {
      throw new ApiError(502, 'RESET_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    }
    if (!response.ok) throw new ApiError(502, 'RESET_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
    return { delivered: 'brevo' };
  }
  try {
    const transport = createTransport({
      host: configuration.smtp.host,
      port: configuration.smtp.port,
      secure: configuration.smtp.secure,
      auth: configuration.smtp.user ? { user: configuration.smtp.user, pass: configuration.smtp.password || '' } : undefined,
    });
    await transport.sendMail({ from: configuration.smtp.from, to: email, subject, text, html });
  } catch (_) {
    throw new ApiError(502, 'RESET_DELIVERY_FAILED', "L'envoi du code a échoué. Réessaie plus tard.");
  }
  return { delivered: 'email' };
}

async function sendEnterpriseInvitation({ email, name, companyName, inviterName, expiresDays }, dependencies = {}) {
  const configuration = dependencies.env || env;
  const ResendClient = dependencies.Resend || Resend;
  const createTransport = dependencies.createTransport || nodemailer.createTransport;
  const request = dependencies.fetch || globalThis.fetch;
  if (!isConfigured(configuration)) {
    throw new ApiError(503, 'INVITATION_DELIVERY_UNAVAILABLE', "L'envoi des invitations par e-mail n'est pas configuré.");
  }
  const safeName = escapeHtml(name || email.split('@')[0]);
  const safeCompany = escapeHtml(companyName || 'une entreprise MyBudget');
  const safeInviter = escapeHtml(inviterName || 'Un administrateur');
  const subject = `Invitation à rejoindre ${companyName || 'un espace entreprise'} — MyBudget`;
  const text = `Bonjour ${name || email},\n\n${inviterName || 'Un administrateur'} vous invite à rejoindre ${companyName || 'un espace entreprise'} sur MyBudget. Connectez-vous à l'application avec cette adresse e-mail pour consulter et accepter l'invitation. Elle expire dans ${expiresDays} jours.\n\nL'équipe MyBudget`;
  const html = `<div style="font-family:Arial,sans-serif;color:#0f172a;padding:24px"><h2>Invitation MyBudget</h2><p>Bonjour ${safeName},</p><p>${safeInviter} vous invite à rejoindre <strong>${safeCompany}</strong>.</p><p>Connectez-vous à l'application MyBudget avec cette adresse e-mail pour accepter ou refuser l'invitation. Elle expire dans ${expiresDays} jours.</p><p>L'équipe MyBudget</p></div>`;
  if (configuration.resend.apiKey && configuration.resend.from) {
    const { error } = await new ResendClient(configuration.resend.apiKey).emails.send({ from: configuration.resend.from, to: [email], subject, text, html });
    if (error) throw new ApiError(502, 'INVITATION_DELIVERY_FAILED', "L'envoi de l'invitation a échoué.");
    return { delivered: 'resend' };
  }
  if (configuration.brevo.apiKey && configuration.brevo.fromEmail) {
    let response;
    try {
      response = await request('https://api.brevo.com/v3/smtp/email', {
        method: 'POST', headers: { accept: 'application/json', 'api-key': configuration.brevo.apiKey, 'content-type': 'application/json' },
        body: JSON.stringify({ sender: { name: configuration.brevo.fromName || 'MyBudget', email: configuration.brevo.fromEmail }, to: [{ email }], subject, textContent: text, htmlContent: html }),
      });
    } catch (_) { throw new ApiError(502, 'INVITATION_DELIVERY_FAILED', "L'envoi de l'invitation a échoué."); }
    if (!response.ok) throw new ApiError(502, 'INVITATION_DELIVERY_FAILED', "L'envoi de l'invitation a échoué.");
    return { delivered: 'brevo' };
  }
  const transport = createTransport({ host: configuration.smtp.host, port: configuration.smtp.port, secure: configuration.smtp.secure, auth: configuration.smtp.user ? { user: configuration.smtp.user, pass: configuration.smtp.password || '' } : undefined });
  await transport.sendMail({ from: configuration.smtp.from, to: email, subject, text, html });
  return { delivered: 'email' };
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[char]);
}

module.exports = { isConfigured, sendRegistrationCode, sendPasswordResetCode, sendEnterpriseInvitation };
