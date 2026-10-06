# Security Review

Last reviewed: 2026-10-06

## Scope and assumptions

This review covers the current Jeoparty Phoenix application workspace, including authentication, authenticated LiveView routes, party and deck tenancy, host/player authorization, PubSub messages, game input handling, database queries, background jobs, runtime configuration, secrets handling, browser security controls, and locked dependencies.

The repository has no commit history, so there is no immutable baseline commit to record. Every file in the current workspace was treated as in scope, including uncommitted concurrent work. The deployment is assumed to terminate TLS at a trusted reverse proxy and to keep `SECRET_KEY_BASE`, database credentials, and mail-provider credentials outside the repository.

Roles and trust boundaries:

- Anonymous visitors may request a passwordless login link.
- Authenticated users may create a party or join one with its random party code.
- Active party members may send gameplay input only to their current party.
- Party hosts may control rounds and may access only decks they own.
- PostgreSQL, the configured mail provider, and deployment configuration are trusted infrastructure.

## Executive summary

Four code findings were confirmed and fixed. The most important issue allowed a malicious party member to submit an arbitrary URL as a stylus image, causing a host browser to request that URL, and to send oversized realtime values. Passwordless login requests also had no per-account cooldown, and production session cookies were not explicitly marked `Secure`. Party LiveViews additionally subscribed to party PubSub topics before confirming membership.

No SQL injection, server-side request forgery, command execution, unsafe deserialization, stored HTML injection, cross-party deck access, committed secrets, retired packages, or dependency advisories were found. HEEx escapes player and host text, raw SQL uses positional parameters, magic-link tokens are random, hashed at rest, short-lived, and one-time use, and mutating browser routes are CSRF protected.

## Resolved findings

### SEC-001 — Untrusted controller payload crossed the host browser boundary

- Severity: Medium
- Status: Resolved
- Reachability: An authenticated active member of a party in controller test mode could send a forged `gamepad_input` LiveView event. The server accepted any stylus string and the host rendered it as an image `src`.
- Impact: The attacker could make the host browser issue requests to attacker-selected or local-network URLs, disclose the host IP to a tracking endpoint, and consume host/server memory and PubSub bandwidth with large values.
- Fix: Stylus values now accept only base64 PNG data URLs with a valid PNG signature and a 512 KB decoded limit. Text is limited to 500 bytes, controller buttons/phases are allowlisted, joystick coordinates are numeric and bounded, and the host stream retains at most 50 inputs.
- Evidence: `lib/jeoparty_web/live/party_live/game.ex` and the regression test in `test/jeoparty_web/live/party_live/game_test.exs`.

### SEC-002 — Unlimited repeated magic-link delivery per account

- Severity: Medium
- Status: Resolved
- Reachability: Any anonymous visitor could repeatedly submit the same email address to the login LiveView. Every request inserted a token and invoked the mail adapter.
- Impact: Email bombing, mail-provider cost, unnecessary token accumulation, and degraded login availability for a targeted address.
- Fix: Login-token reservation now locks the user row and enforces a 60-second per-account cooldown before invoking the mail provider. Failed deliveries remove the reserved token. The generic response remains unchanged, so the control does not introduce account enumeration.
- Evidence: `lib/jeoparty/accounts.ex` and the regression test in `test/jeoparty/accounts_test.exs`.

### SEC-003 — Production authentication cookies lacked an explicit Secure attribute

- Severity: Medium
- Status: Resolved
- Reachability: Session and remember-me cookie options did not set `secure: true`. Production redirects HTTP and enables HSTS, but a cookie without `Secure` can still be exposed on an initial insecure request in some deployment or first-visit scenarios.
- Impact: Disclosure of a bearer session token could allow account takeover until the database-backed session expires or is revoked.
- Fix: Both cookies are explicitly `HttpOnly`; production compilation enables `Secure`, while development and test continue to work over local HTTP. Existing `SameSite=Lax`, session renewal, token expiry, and logout revocation remain intact.
- Evidence: `config/prod.exs`, `lib/jeoparty_web/endpoint.ex`, and `lib/jeoparty_web/user_auth.ex`.

### SEC-004 — Party PubSub subscription occurred before authorization

- Severity: Low
- Status: Resolved
- Reachability: An authenticated non-member could mount a party URL with a known code. The LiveView subscribed its process to the party topic before redirecting the user to the join screen.
- Impact: The subscription window was brief and no confirmed confidential data rendered, but it unnecessarily crossed the party boundary and could process a broadcast before navigation completed.
- Fix: Game and host-room LiveViews subscribe only after host or active-member authorization succeeds.
- Evidence: `lib/jeoparty_web/live/party_live/game.ex` and `lib/jeoparty_web/live/party_live/show.ex`.

## Open operational findings

### SEC-005 — Login abuse across rotating email addresses needs an edge-wide limit

- Severity: Medium
- Status: Open — operational owner required
- Evidence: The login flow intentionally creates passwordless accounts for previously unseen valid email addresses. SEC-002 limits repeated requests for one account, but a distributed attacker can rotate email addresses and source traffic.
- Recommendation: Apply an IP- and network-aware rate limit at the trusted ingress or CDN for `/users/log-in` and LiveView connection/event traffic. Add mail-provider send caps and alerts. A proxy control is preferred because an in-process ETS limiter would be node-local, lose state on restart, and trust proxy headers incorrectly unless the deployment topology is known.
- Verification: Exercise the production hostname through the ingress and confirm excess requests receive a throttling response without invoking the mail provider. Verify trusted-proxy handling before using forwarded client IP headers.

## Reviewed controls and non-findings

- All application party, game, settings, and deck routes are inside the existing authenticated browser scope and `live_session :require_authenticated_user`. This review did not add or move routes.
- Party mutations recheck host or active-member identity in context functions. Deck lookup and selection include the authenticated owner ID. Jeopardy attempt and response resolution verify the active session and party.
- Browser requests use CSRF protection and secure browser headers. Production forces TLS with HSTS.
- User-supplied strings are rendered through HEEx escaping. The only `raw/1` use renders SVG generated locally from a server-built join URL, not player HTML.
- Raw SQL statements use positional parameters. No dynamic shell execution, unsafe atom creation from user input, filesystem access from request parameters, or unsafe binary deserialization was found.
- Party codes use 40 bits from `:crypto.strong_rand_bytes/1` and require authentication before application access.
- Secret-like pattern review found runtime environment references and test placeholders only; no committed credential was identified.
- `mix hex.audit` reported no retired packages or known security advisories for the lockfile on 2026-10-06.

## Verification performed

- Targeted account and game LiveView regression tests: 52 passed.
- Production-environment application compilation with warnings treated as errors: passed. Dependency compilation emitted upstream warnings, but the Jeoparty application compiled cleanly.
- Full `mix precommit`: passed with 124 tests, strict Credo reporting no issues, Dialyzer reporting zero errors, ExDNA reporting no duplication, and Reach architecture/smell checks reporting no issues.
