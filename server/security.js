'use strict';

// Security primitives for the Ludo Room server.
//
//  * signed session tokens   — every socket must present one
//  * chat sanitising         — no HTML, links, phone numbers or OTP bait
//  * per-action rate limits  — dice, moves and chat
//
// Nothing here needs Firebase, but a Firebase ID token is accepted when the
// project is configured (see verifyFirebaseIdToken).

const crypto = require('crypto');

const TOKEN_TTL_MS = 12 * 60 * 60 * 1000;
const MAX_NAME = 18;
const MAX_CHAT = 200;

// The secret is per-process unless LUDO_SESSION_SECRET is set: restarting the
// server invalidates old tokens, which is exactly what we want.
const SESSION_SECRET =
  (process.env.LUDO_SESSION_SECRET || '').trim() ||
  crypto.randomBytes(32).toString('hex');

function base64url(input) {
  return Buffer.from(input).toString('base64url');
}

function sign(payload) {
  return crypto
    .createHmac('sha256', SESSION_SECRET)
    .update(payload)
    .digest('base64url');
}

/** Issues a signed session token for a player. */
function issueSession({ uid, name, via = 'guest' }) {
  const clean = cleanName(name, 'Player');
  const body = {
    uid: String(uid || '').trim(),
    name: clean,
    via,
    exp: Date.now() + TOKEN_TTL_MS,
  };
  if (!body.uid) throw new Error('uid is required');
  const payload = base64url(JSON.stringify(body));
  return { token: `${payload}.${sign(payload)}`, session: body };
}

/** Verifies a session token. Returns the payload or null. */
function verifySession(token) {
  if (typeof token !== 'string' || token.length < 16) return null;
  const dot = token.lastIndexOf('.');
  if (dot <= 0) return null;
  const payload = token.slice(0, dot);
  const signature = token.slice(dot + 1);
  const expected = sign(payload);
  const a = Buffer.from(signature);
  const b = Buffer.from(expected);
  if (a.length !== b.length) return null;
  if (!crypto.timingSafeEqual(a, b)) return null;
  try {
    const body = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
    if (!body || typeof body.uid !== 'string' || !body.uid) return null;
    if (typeof body.exp !== 'number' || body.exp < Date.now()) return null;
    return body;
  } catch (_) {
    return null;
  }
}

function cleanName(value, fallback = 'Player') {
  const name = String(value == null ? '' : value)
    .replace(/[\u0000-\u001f<>]/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  if (!name) return fallback;
  return name.slice(0, MAX_NAME);
}

// ------------------------------------------------------------------- chat

const LINK_RE = /(https?:\/\/|www\.)\S+/i;
const TAG_RE = /<[^>]*>/g;
const PHONE_RE = /(?:\+?\d[\s().-]?){10,}/;
const OTP_RE = /\b(otp|one[\s-]?time\s?(password|code)|verification\s+code)\b/i;
const SPAM_PATTERNS = [
  /\bfree\s+(coins?|money|cash|robux)\b/i,
  /\bclick\s+here\b/i,
  /\bsubscribe\b/i,
  /\bpromo\s+code\b/i,
  /\btelegram\b/i,
  /\bwhats\s?app\s+me\b/i,
];

/**
 * Cleans a chat message and reports why it was rejected.
 * Returns { ok: true, text } or { ok: false, error }.
 */
function sanitizeChat(raw) {
  if (typeof raw !== 'string') {
    return { ok: false, error: 'Message must be text.' };
  }
  const collapsed = raw
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, '')
    .replace(/\s+/g, ' ')
    .trim();

  if (!collapsed) return { ok: false, error: 'Message is empty.' };
  if (collapsed.length > MAX_CHAT) {
    return { ok: false, error: `Keep messages under ${MAX_CHAT} characters.` };
  }
  if (LINK_RE.test(collapsed)) {
    return { ok: false, error: 'Links are not allowed in chat.' };
  }
  if (/<[^>]*>/.test(collapsed)) {
    return { ok: false, error: 'HTML is not allowed in chat.' };
  }
  if (PHONE_RE.test(collapsed)) {
    return { ok: false, error: 'Do not share phone numbers in chat.' };
  }
  if (OTP_RE.test(collapsed)) {
    return { ok: false, error: 'Never share OTPs or codes in chat.' };
  }
  for (const pattern of SPAM_PATTERNS) {
    if (pattern.test(collapsed)) {
      return { ok: false, error: 'That looks like spam, try something else.' };
    }
  }

  // Strip any leftover markup instead of echoing it to other players.
  const text = collapsed.replace(TAG_RE, '').trim();
  if (!text) return { ok: false, error: 'Message is empty.' };
  return { ok: true, text };
}

// ------------------------------------------------------------ rate limits

class RateLimiter {
  constructor() {
    this.buckets = new Map();
  }

  /**
   * @param {string} key  usually `${socketId}:${action}`
   * @param {number} limit how many calls are allowed
   * @param {number} windowMs window length in milliseconds
   */
  allow(key, limit, windowMs) {
    const now = Date.now();
    const bucket = this.buckets.get(key);
    if (!bucket || bucket.resetAt <= now) {
      this.buckets.set(key, { count: 1, resetAt: now + windowMs });
      return { ok: true, retryIn: 0 };
    }
    if (bucket.count < limit) {
      bucket.count += 1;
      return { ok: true, retryIn: 0 };
    }
    return {
      ok: false,
      retryIn: Math.max(1, Math.ceil((bucket.resetAt - now) / 1000)),
    };
  }

  forget(key) {
    this.buckets.delete(key);
  }

  /** Drops expired buckets so the map cannot grow forever. */
  sweep() {
    const now = Date.now();
    for (const [key, bucket] of this.buckets) {
      if (bucket.resetAt <= now) this.buckets.delete(key);
    }
  }
}

// ------------------------------------------------------- firebase (optional)

const FIREBASE_CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
let certCache = { at: 0, certs: {} };

async function firebaseCerts() {
  if (Date.now() - certCache.at < 60 * 60 * 1000) return certCache.certs;
  const response = await fetch(FIREBASE_CERTS_URL, { method: 'GET' });
  if (!response.ok) throw new Error(`cert fetch failed: ${response.status}`);
  const certs = await response.json();
  certCache = { at: Date.now(), certs };
  return certs;
}

function decodeSegment(segment) {
  return JSON.parse(Buffer.from(segment, 'base64url').toString('utf8'));
}

/**
 * Verifies a Firebase ID token (RS256, Google certificates).
 * Only used when FIREBASE_PROJECT_ID is configured; a missing or bad token is
 * always rejected. Never trusts client-provided claims.
 */
async function verifyFirebaseIdToken(idToken, projectId) {
  if (!projectId) return null;
  if (typeof idToken !== 'string' || idToken.split('.').length !== 3) return null;
  const [head, body, signature] = idToken.split('.');
  let header;
  let claims;
  try {
    header = decodeSegment(head);
    claims = decodeSegment(body);
  } catch (_) {
    return null;
  }
  if (header.alg !== 'RS256' || !header.kid) return null;
  if (claims.aud !== projectId) return null;
  if (claims.iss !== `https://securetoken.google.com/${projectId}`) return null;
  if (typeof claims.exp !== 'number' || claims.exp * 1000 < Date.now()) return null;
  if (!claims.sub) return null;

  const certs = await firebaseCerts();
  const pem = certs[header.kid];
  if (!pem) return null;
  const verifier = crypto.createVerify('RSA-SHA256');
  verifier.update(`${head}.${body}`);
  const valid = verifier.verify(pem, Buffer.from(signature, 'base64url'));
  if (!valid) return null;

  return {
    uid: String(claims.sub),
    name: cleanName(claims.name || (claims.email || 'Player').split('@')[0]),
    via: 'firebase',
    exp: claims.exp * 1000,
  };
}

module.exports = {
  MAX_CHAT,
  SESSION_TTL_MS: TOKEN_TTL_MS,
  issueSession,
  verifySession,
  cleanName,
  sanitizeChat,
  RateLimiter,
  verifyFirebaseIdToken,
};
