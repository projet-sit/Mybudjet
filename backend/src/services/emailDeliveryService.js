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

async function sendRegistrationCode({ email, code, expiresMinutes }, dependencies = {}) {
  const configuration = dependencies.env || env;
  const ResendClient = dependencies.Resend || Resend;
  const createTransport = dependencies.createTransport || nodemailer.createTransport;
  const request = dependencies.fetch || globalThis.fetch;
  if (!isConfigured(configuration)) {
    if (configuration.exposeDevRegistrationOtp) {
      console.info(`[auth] code OTP d'inscription pour ${email}: ${code}`);
      return { delivered: 'development' };
    }
    throw new ApiError(
      503,
      'OTP_DELIVERY_UNAVAILABLE',
      "La vérification par e-mail n'est pas configurée. Réessaie plus tard."
    );
  }

  const subject = 'Ton code de vérification MyBudget';
  const text = `Ton code de vérification MyBudget est ${code}. Il expire dans ${expiresMinutes} minutes. Si tu n'as pas demandé de code, ignore ce message.`;
  const html = `<p>Ton code de vérification MyBudget :</p><p style="font-size:28px;font-weight:bold;letter-spacing:6px">${code}</p><p>Il expire dans ${expiresMinutes} minutes. Si tu n'as pas demandé de code, ignore ce message.</p>`;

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
    const response = await request('https://api.brevo.com/v3/smtp/email', {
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

module.exports = { isConfigured, sendRegistrationCode };
