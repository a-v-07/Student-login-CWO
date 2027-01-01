const PBKDF2_ITERATIONS = 310000;
const SESSION_TTL_SECONDS = 60 * 60 * 8;
const encoder = new TextEncoder();

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...extraHeaders },
  });
}
function fail(message, status = 400) { return json({ error: message }, status); }
function bytesToHex(bytes) { return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join(""); }
function hexToBytes(hex) { return new Uint8Array((hex.match(/.{1,2}/g) || []).map((b) => parseInt(b, 16))); }
function randomHex(length = 32) {
  const b = new Uint8Array(length);
  crypto.getRandomValues(b);
  return bytesToHex(b);
}
async function sha256(value) {
  return bytesToHex(await crypto.subtle.digest("SHA-256", encoder.encode(value)));
}
async function verifyPassword(password, stored) {
  try {
    const [saltHex, expectedHex] = stored.split(":");
    if (!saltHex || !expectedHex) return false;
    const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
    const derived = await crypto.subtle.deriveBits(
      { name: "PBKDF2", salt: hexToBytes(saltHex), iterations: PBKDF2_ITERATIONS, hash: "SHA-256" },
      key,
      256,
    );
    const actual = bytesToHex(derived);
    return actual.length === expectedHex.length && timingSafeEqual(actual, expectedHex);
  } catch { return false; }
}
function timingSafeEqual(a, b) {
  let diff = a.length ^ b.length;
  const n = Math.max(a.length, b.length);
  for (let i = 0; i < n; i++) diff |= (a.charCodeAt(i % (a.length || 1)) || 0) ^ (b.charCodeAt(i % (b.length || 1)) || 0);
  return diff === 0;
}
function cookieValue(request, name) {
  const cookies = request.headers.get("Cookie") || "";
  for (const part of cookies.split(";")) {
    const [key, ...value] = part.trim().split("=");
    if (key === name) return value.join("=");
  }
  return "";
}
function sessionCookie(token, maxAge = SESSION_TTL_SECONDS) {
  return `cwo_session=${token}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${maxAge}`;
}
function isSameOrigin(request) {
  const origin = request.headers.get("Origin");
  if (!origin) return true;
  try { return new URL(origin).origin === new URL(request.url).origin; } catch { return false; }
}
async function bodyJson(request) {
  const len = Number(request.headers.get("content-length") || 0);
  if (len > 12000) throw new Error("Request too large");
  return await request.json();
}
async function sessionFor(request, env) {
  const token = cookieValue(request, "cwo_session");
  if (!token || token.length > 200) return null;
  const tokenHash = await sha256(token);
  const row = await env.DB.prepare(
    "SELECT s.user_id, s.role, s.expires_at, u.username, u.status FROM sessions s LEFT JOIN users u ON u.id=s.user_id WHERE s.token_hash=? AND s.expires_at>?"
  ).bind(tokenHash, Math.floor(Date.now() / 1000)).first();
  if (!row) return null;
  if (row.role === "student" && row.status !== "active") return null;
  return { ...row, tokenHash };
}
async function recordAttempt(env, key) {
  const now = Math.floor(Date.now() / 1000);
  await env.DB.prepare("DELETE FROM login_attempts WHERE attempted_at < ?").bind(now - 3600).run();
  const row = await env.DB.prepare("SELECT COUNT(*) AS count FROM login_attempts WHERE attempt_key=? AND attempted_at>?")
    .bind(key, now - 900).first();
  await env.DB.prepare("INSERT INTO login_attempts (attempt_key, attempted_at) VALUES (?, ?)").bind(key, now).run();
  return Number(row?.count || 0) >= 10;
}
async function login(request, env) {
  if (!env.DB || !env.ADMIN_USERNAME || !env.ADMIN_PASSWORD_HASH || !env.SESSION_SECRET) {
    return fail("Authentication service is not configured yet.", 503);
  }
  let body;
  try { body = await bodyJson(request); } catch { return fail("Invalid request body."); }
  const username = String(body.username || "").trim().toLowerCase();
  const password = String(body.password || "");
  const role = body.role === "admin" ? "admin" : "student";
  if (!username || !password || username.length > 120 || password.length > 1024) return fail("Enter your username and password.");
  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const attemptKey = await sha256(`${ip}:${username}`);
  if (await recordAttempt(env, attemptKey)) return fail("Too many login attempts. Try again in 15 minutes.", 429);

  let userId, actualUsername, sessionRole;
  if (role === "admin") {
    const validName = timingSafeEqual(username, String(env.ADMIN_USERNAME).trim().toLowerCase());
    const validPassword = await verifyPassword(password, env.ADMIN_PASSWORD_HASH);
    if (!validName || !validPassword) return fail("Invalid username or password.", 401);
    userId = "admin";
    actualUsername = String(env.ADMIN_USERNAME);
    sessionRole = "admin";
  } else {
    const user = await env.DB.prepare("SELECT id, username, password_hash, status FROM users WHERE username=?").bind(username).first();
    const valid = user ? await verifyPassword(password, user.password_hash) : await verifyPassword(password, env.DUMMY_PASSWORD_HASH || "00:00");
    if (!user || !valid || user.status !== "active") return fail("Invalid username or password, or account not active.", 401);
    userId = user.id;
    actualUsername = user.username;
    sessionRole = "student";
  }

  const token = randomHex(32);
  const now = Math.floor(Date.now() / 1000);
  await env.DB.prepare("INSERT INTO sessions (token_hash, user_id, role, expires_at, created_at) VALUES (?, ?, ?, ?, ?)")
    .bind(await sha256(token), userId, sessionRole, now + SESSION_TTL_SECONDS, now).run();
  await env.DB.prepare("DELETE FROM login_attempts WHERE attempt_key=?").bind(attemptKey).run();
  return json({ ok: true, user: { username: actualUsername, role: sessionRole } }, 200, { "set-cookie": sessionCookie(token) });
}
async function createStudent(request, env, session) {
  if (session?.role !== "admin") return fail("Admin access required.", 403);
  let body;
  try { body = await bodyJson(request); } catch { return fail("Invalid request body."); }
  const username = String(body.username || "").trim().toLowerCase();
  const password = String(body.password || "");
  if (!/^[a-z0-9][a-z0-9._-]{2,39}$/.test(username)) return fail("Username must be 3–40 characters: letters, numbers, dots, underscores or hyphens.");
  if (password.length < 12 || password.length > 1024) return fail("Use a temporary password of at least 12 characters.");
  const exists = await env.DB.prepare("SELECT id FROM users WHERE username=?").bind(username).first();
  if (exists) return fail("That username already exists.", 409);
  const salt = randomHex(16);
  const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", salt: hexToBytes(salt), iterations: PBKDF2_ITERATIONS, hash: "SHA-256" }, key, 256);
  const passwordHash = `${salt}:${bytesToHex(bits)}`;
  const id = crypto.randomUUID();
  const now = Math.floor(Date.now() / 1000);
  await env.DB.prepare("INSERT INTO users (id, username, password_hash, status, created_at) VALUES (?, ?, ?, 'active', ?)")
    .bind(id, username, passwordHash, now).run();
  return json({ ok: true, student: { id, username, status: "active" } }, 201);
}
async function handle(request, env) {
  const url = new URL(request.url);
  if (!isSameOrigin(request)) return fail("Cross-origin request blocked.", 403);
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: { "allow": "GET, POST, OPTIONS" } });
  if (url.pathname === "/api/health" && request.method === "GET") return json({ ok: true, service: "CWO Student Hub auth" });
  if (url.pathname === "/api/login" && request.method === "POST") return login(request, env);
  if (url.pathname === "/api/logout" && request.method === "POST") {
    const token = cookieValue(request, "cwo_session");
    if (token && env.DB) await env.DB.prepare("DELETE FROM sessions WHERE token_hash=?").bind(await sha256(token)).run();
    return json({ ok: true }, 200, { "set-cookie": sessionCookie("", 0) });
  }
  if (url.pathname === "/api/me" && request.method === "GET") {
    const session = await sessionFor(request, env);
    return session ? json({ authenticated: true, user: { username: session.username || env.ADMIN_USERNAME, role: session.role } }) : json({ authenticated: false }, 401);
  }
  if (url.pathname === "/api/admin/students" && request.method === "POST") {
    const session = await sessionFor(request, env);
    return createStudent(request, env, session);
  }
  if (url.pathname === "/api/admin/students" && request.method === "GET") {
    const session = await sessionFor(request, env);
    if (session?.role !== "admin") return fail("Admin access required.", 403);
    const result = await env.DB.prepare("SELECT id, username, status, created_at FROM users ORDER BY created_at DESC").all();
    return json({ students: result.results || [] });
  }
  return fail("Not found.", 404);
}
export default {
  async fetch(request, env) {
    try { return await handle(request, env); }
    catch { return fail("Request could not be completed.", 500); }
  },
};