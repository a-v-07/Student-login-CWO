# CWO Student Hub — Cloudflare authentication backend

This is a small, separate Cloudflare Worker + D1 backend scaffold for the Student Hub. It does **not** change the main CWO website or its homepage globe, and it does not touch the existing Supabase project.

## What it provides

- Separate admin and student login modes at `POST /api/login`.
- One admin identity configured using Cloudflare Worker secrets (not committed to GitHub).
- Student accounts stored in D1; passwords are salted and hashed with PBKDF2-HMAC-SHA-256 (310,000 iterations).
- Admin-only student creation/listing endpoints.
- Random session tokens in Secure, HttpOnly, SameSite=Strict cookies; only a SHA-256 hash of each session token is stored in D1.
- Eight-hour sessions, logout, session inspection, same-origin checks, and basic per-username/IP login throttling.
- No public student self-registration endpoint.

## Important status

This is backend code, **not a deployed or production-verified service**. The existing portal UI has not yet been wired to these endpoints. Do not use it for real student accounts until deployed, tested, and connected to the frontend. The existing Supabase database has not been migrated, modified, or deleted.

## Setup (Cloudflare dashboard)

1. Create a D1 database named `cwo-student-hub` in Cloudflare.
2. In that D1 database, run `worker/schema.sql`.
3. Replace `REPLACE_WITH_YOUR_D1_DATABASE_ID` in `wrangler.toml` with the ID shown by Cloudflare.
4. Create a Worker named `cwo-student-hub-auth` and deploy the contents of this `worker` folder (or connect this repository to a separate Worker project). Do not replace the static Pages site with the Worker.
5. Add the following **Worker secrets** in Cloudflare Settings → Variables and Secrets:
   - `ADMIN_USERNAME`: choose your admin username.
   - `ADMIN_PASSWORD_HASH`: generated hash in the format `saltHex:hashHex` using the helper below.
   - `SESSION_SECRET`: a long random secret (at least 32 random bytes, hex-encoded).
6. Configure the Worker API under the same origin as the portal, or set up a deliberate same-origin route. The cookie is Secure and will not work on plain HTTP.
7. Test login, logout, inactive accounts, rate limiting, and admin-only access before connecting real users.

## Generate an admin password hash locally

Requires Node.js. Run this locally in a trusted terminal; never paste the password into chat or commit it to GitHub.

```bash
node --input-type=module -e 'import {pbkdf2Sync,randomBytes} from "node:crypto"; import {readline} from "node:readline/promises"; import {stdin,stdout} from "node:process"; const rl=readline({input:stdin,output:stdout}); const p=await rl.question("Admin password (12+ characters): "); rl.close(); if(p.length<12) throw Error("Use at least 12 characters"); const s=randomBytes(16); console.log(s.toString("hex")+":"+pbkdf2Sync(p,s,310000,32,"sha256").toString("hex"));'
```

Paste only the generated hash into the Cloudflare **Worker secret** named `ADMIN_PASSWORD_HASH`; do not save it in this repository. Choose a unique password and keep it in a password manager.

## API

- `GET /api/health` — basic service status.
- `POST /api/login` JSON: `{"role":"admin"|"student","username":"…","password":"…"}`.
- `POST /api/logout` — revoke current session.
- `GET /api/me` — current session, if any.
- `GET /api/admin/students` — admin-only list; never returns password hashes.
- `POST /api/admin/students` JSON: `{"username":"student.id","password":"temporary password at least 12 characters" }` — admin-only account creation.

## Security limits before production

This is a minimal starting point, not a security certification. Add a managed bot/abuse protection layer and stronger edge rate limiting; consider requiring password changes on first login, account recovery, audit logs, and periodic session cleanup. Review the deployment's origin/cookie routing and test against the exact Cloudflare configuration. Avoid collecting real passwords until these checks pass.
