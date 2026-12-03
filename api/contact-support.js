/**
 * /api/contact-support — sends a support request from profile.html's
 * Help Center "Contact Support" form to packmatesai@gmail.com via Resend.
 * Guards: CORS · JWT auth via Supabase REST · per-user rate limit ·
 * input sanitisation/size caps, same pattern as destination-brief.js.
 */
const { checkRateLimit } = require('./_rate-limit');

const ALLOWED_ORIGINS = ['https://packmatesai.com', 'https://www.packmatesai.com'];
const MAX_CALLS_PER_HOUR = 5; // per authenticated user - a real support need is never this frequent
const MAX_NAME_LEN = 120;
const MAX_EMAIL_LEN = 254;
const MAX_MESSAGE_LEN = 4000;

function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[c]));
}

module.exports = async function handler(req, res) {
  /* ── CORS ── */
  const origin = req.headers.origin || '';
  if (ALLOWED_ORIGINS.includes(origin)) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
  }
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ error: 'Method not allowed.' });

  /* ── Payload size guard ── */
  const contentLength = parseInt(req.headers['content-length'] || '0', 10);
  if (contentLength > 8192) return res.status(413).json({ error: 'Request too large.' });
  const rawBody = JSON.stringify(req.body || '');
  if (rawBody.length > 8192) return res.status(413).json({ error: 'Request too large.' });

  const SB_URL = process.env.SUPABASE_URL;
  const SB_KEY = process.env.SUPABASE_ANON_KEY;
  const SERVICE_KEY = process.env.SUPABASE_SERVICE_KEY;
  const RESEND_KEY = process.env.RESEND_API_KEY;
  if (!SB_URL || !SB_KEY || !SERVICE_KEY || !RESEND_KEY)
    return res.status(500).json({ error: 'Server configuration error.' });

  /* ── Auth: verify Supabase JWT (Contact Support only ever shows inside
     profile.html, which already requires a session to view) ── */
  const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, '').trim();
  if (!token) return res.status(401).json({ error: 'Authentication required.' });

  let userId, accountEmail;
  try {
    const userRes = await fetch(`${SB_URL}/auth/v1/user`, {
      headers: { apikey: SB_KEY, Authorization: `Bearer ${token}` },
    });
    if (!userRes.ok) return res.status(401).json({ error: 'Invalid or expired session. Please log in again.' });
    const userData = await userRes.json();
    userId = userData?.id;
    accountEmail = userData?.email;
    if (!userId) return res.status(401).json({ error: 'Invalid session.' });
  } catch {
    return res.status(401).json({ error: 'Could not verify session.' });
  }

  /* ── Rate limiting: 5 / hour / user (see destination-brief.js for why
     this is backed by api_rate_limits rather than a client-writable
     profiles column) ── */
  let rateLimitWrite = Promise.resolve();
  const rl = await checkRateLimit({
    userId, endpoint: 'contact-support', maxPerHour: MAX_CALLS_PER_HOUR, SB_URL, SERVICE_KEY,
  });
  if (!rl.allowed) {
    return res.status(429).json({ error: `Too many requests. Please try again in about ${rl.resetIn} minute(s).` });
  }
  rateLimitWrite = rl.writePromise || Promise.resolve();

  /* ── Validate + sanitize input ── */
  const body = req.body || {};
  const name = String(body.name ?? '').trim().slice(0, MAX_NAME_LEN);
  const email = String(body.email ?? accountEmail ?? '').trim().slice(0, MAX_EMAIL_LEN);
  const message = String(body.message ?? '').trim().slice(0, MAX_MESSAGE_LEN);

  if (!name) return res.status(400).json({ error: 'Please enter your name.' });
  if (!message) return res.status(400).json({ error: 'Please describe your issue.' });
  const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  if (!EMAIL_RE.test(email)) return res.status(400).json({ error: 'Please enter a valid email address.' });

  try {
    const emailRes = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${RESEND_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from: 'Packmates AI <support@packmatesai.com>',
        to: 'packmatesai@gmail.com',
        reply_to: email,
        subject: `Support request from ${name}`,
        html: buildSupportEmailHtml({ name, email, message, userId, accountEmail }),
      }),
    });
    await rateLimitWrite;
    if (!emailRes.ok) {
      console.error('[contact-support] Resend error:', await emailRes.text());
      return res.status(500).json({ error: 'Failed to send your message. Please try again.' });
    }
  } catch (e) {
    await rateLimitWrite;
    console.error('[contact-support] send error:', e);
    return res.status(500).json({ error: 'Failed to send your message. Please try again.' });
  }

  return res.status(200).json({ success: true });
};

function buildSupportEmailHtml({ name, email, message, userId, accountEmail }) {
  const safeName = escapeHtml(name);
  const safeEmail = escapeHtml(email);
  const safeMessage = escapeHtml(message).replace(/\n/g, '<br>');
  const safeAccountEmail = escapeHtml(accountEmail || '');
  const safeUserId = escapeHtml(userId || '');
  return `<!doctype html>
<html>
  <body style="margin:0;padding:0;background:#eef1f5;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#eef1f5;padding:32px 16px;">
      <tr>
        <td align="center">
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#ffffff;border-radius:16px;overflow:hidden;box-shadow:0 4px 20px rgba(13,51,71,0.12);">
            <tr>
              <td style="background:linear-gradient(135deg,#5f9d30,#0d3347);padding:24px 28px;">
                <div style="color:#ffffff;font-size:18px;font-weight:700;">New support request</div>
              </td>
            </tr>
            <tr>
              <td style="padding:28px;">
                <p style="margin:0 0 6px;color:#0a1f2e;font-size:14px;"><strong>Name:</strong> ${safeName}</p>
                <p style="margin:0 0 6px;color:#0a1f2e;font-size:14px;"><strong>Reply-to email:</strong> ${safeEmail}</p>
                <p style="margin:0 0 16px;color:#7a9aad;font-size:12px;"><strong>Account:</strong> ${safeAccountEmail} (user id ${safeUserId})</p>
                <div style="margin-top:12px;padding:16px;background:#f7fafc;border-radius:10px;color:#0a1f2e;font-size:14px;line-height:1.6;">
                  ${safeMessage}
                </div>
              </td>
            </tr>
          </table>
        </td>
      </tr>
    </table>
  </body>
</html>`;
}
