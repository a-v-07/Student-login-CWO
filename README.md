# CWO Student Hub

**Learn · Practice · Achieve**

A standalone, responsive learning hub for Cyber World Organization. This repository is separate from the main CWO website.

## Current state

The first commit provides a polished front-end preview with:
- Responsive dark navy interface with blue/red accents
- Animated CWO-inspired sphere and motion-reduction support
- Learning path cards and client-side category filters
- Invitation and sign-in entry points clearly marked as preview-only
- No password collection and no pretend authentication

## Planned implementation

1. Secure authentication and invitation approval (admin, instructor, learner roles)
2. Database-backed courses, modules, lessons, enrolments, and progress
3. Quizzes, assignments, feedback, and learner dashboards
4. Admin controls, invitation expiry, audit trail, and rate limiting
5. Certificates with public verification pages
6. Live session links, labs, resource URLs, and community links
7. Deployment and environment configuration

## Security and media

Do not commit API keys, service-role keys, passwords, or private media credentials. Store media URLs and metadata, and use signed/expiring URLs when the hosting provider supports them. Server-side authorization and database row-level security must be implemented before real learner data is used.

## Development

Open `index.html` in a browser for the static preview. Authentication, persistence, course management, and certificates are **not connected yet**; the UI explicitly identifies this preview limitation.
