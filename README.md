# CWO Student Hub

**Learn · Practice · Achieve** — a standalone learning management portal for Cyber World Organization. This project is separate from the main CWO website; it does not modify the homepage or its globe.

## What's in the repository

- `index.html`: responsive portal UI with CWO navy/blue/red visual design and reduced-motion support.
- `supabase/schema.sql`: PostgreSQL schema, auth profile trigger, roles, enrolments, course content, progress, assessments, submissions, resources, live sessions, announcements, certificates, invitations, audit log, RLS, learner-safe quiz prompt view, and public certificate verification view.
- `supabase/functions/`: secure Edge Functions for server-side quiz grading, one-time email-bound invitations, invitation acceptance, and certificate issuance.
- Cloudflare Pages can serve this as a static site; no build command is needed.

## Portal areas implemented in the UI

- Dashboard, course catalogue, learning paths and course publishing.
- Modules and lesson authoring, external resource links, lesson viewer and completion tracking.
- Learner enrolment requests, profile/role-aware navigation and progress summaries.
- Quiz and assignment setup shells, learner assignment listing, resource library, live sessions and announcements.
- Certificate list and public verification lookup through a limited-column database view.
- Admin workspace and learner directory (admin-only data protected by RLS).
- Supabase connection form, sign-in/sign-up, sign-out, and deployment checklist.

## Connect the backend (free-tier-friendly)

1. Create a Supabase project on a plan that meets your needs. Free-tier availability and limits are set by the provider.
2. Open **SQL Editor** in Supabase and run all of `supabase/schema.sql`.
3. Open **Authentication → URL Configuration**. Add your eventual Cloudflare Pages URL to Site URL and allowed redirect URLs.
4. Open the app's **Configuration** page and enter your Supabase Project URL and public anon/publishable key. These values are saved only in that browser.
5. Deploy the secure Supabase Edge Functions after linking your project (Supabase CLI required): `supabase functions deploy grade-quiz`, `supabase functions deploy create-invitation`, `supabase functions deploy accept-invitation`, and `supabase functions deploy issue-certificate`. Keep the Supabase service-role key in the provider's server-side environment only; never copy it into the app or GitHub.
6. Register your own account. New profiles start as `pending`. In Supabase **Authentication → Users**, copy your user UUID. In SQL Editor, promote your own account to admin:
   ```sql
   update public.profiles set role='admin', status='active'
   where id='YOUR-AUTH-USER-UUID';
   ```
7. Sign out and sign in again. Your admin workspace should now be available. Approve a learner by setting their profile status to `active`; assign instructor roles only to trusted staff.
8. Connect this repository to Cloudflare Pages as a **new project/site**, not the existing CWO website. Use the default branch `main`, root directory `/`, and no build command. This is the point at which the Cloudflare account connection is needed.

## Security notes — read before inviting real learners

- Never put a Supabase **service-role** key or any secret in `index.html`, GitHub, or browser storage. Only the public anon/publishable key belongs in the browser.
- RLS is enabled across the schema. Review and test policies in a staging project before adding real learner data.
- New accounts are pending until approved. Do not set public sign-up/approval expectations until your workflow is decided.
- The UI includes quiz question authoring and server-side grading, invitation creation/acceptance, learner and enrolment management, assignment submissions, and certificate issuance controls when the Edge Functions are deployed. **Email delivery, PDF certificate rendering, automated completion rules, and end-to-end security testing still need to be completed** before production use. Quiz answer keys are staff-only by design; do not expose correct answers in client code.
- The invitation table stores a token hash; generate and validate tokens only in a trusted server function. Never store raw invitation secrets in the client.
- Public certificate verification uses a limited-column view; verify its behavior against your Supabase version and policies before issuing real certificates.
- For private media, store metadata/URLs and use provider-signed, expiring URLs. A hidden URL is not access control.
- Add CAPTCHA/rate limiting and an email-delivery provider before opening public sign-up. Back up data and test account recovery before launch.

## Current status

This is a connected-ready LMS starter implementation, not yet a fully production-hardened hosted service. The frontend and database schema are committed; authentication and database workflows become live after configuration. Production-grade quiz grading, invite lifecycle automation, certificate issuance, email notifications, and end-to-end tests remain to be completed before real learners depend on it.

## Local preview

Open `index.html` in a modern browser. Without Supabase configuration the dashboard shows sample course cards only; no passwords or learner records are collected in preview mode.
