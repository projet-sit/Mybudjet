# Mes Budgets Audit and Remediation Plan

> **For agentic workers:** Execute each task in order with a red/green test cycle and inspect the diff before release.

**Goal:** Close verified inconsistencies in the existing personal finance app while preserving enterprise support, user data and the current API/mobile architecture.

**Architecture:** Keep Flutter, Riverpod and GoRouter on mobile and keep Express/PostgreSQL as the trusted financial and notification authority. Reuse the persistent notification API and authenticated WebSocket already present. Do not add a second local alert engine, a new realtime provider, or schema changes unless tests reveal a concrete requirement.

**Tech Stack:** Flutter/Dart, Riverpod, GoRouter, Node.js, Express 5, PostgreSQL, `ws`, Flutter tests and Node's built-in test runner.

**Spec:** User's “MISSION : AUDIT, CORRECTION ET AMÉLIORATION COMPLÈTE” message in this conversation; project constraints in `AGENTS.md`.

## Global Constraints

- Preserve existing uncommitted user files and do not stage unrelated artifacts.
- Keep personal as the default for new/unselected accounts; preserve enterprise routes and backend behavior.
- Keep server-side budget calculations, notification persistence, authenticated WebSockets, and Monday–Sunday / civil-month period rules.
- Do not expose secrets or pass bearer tokens in WebSocket query strings.
- Use no new dependencies unless a tested requirement cannot be met by the existing stack.
- Run `flutter analyze`, `flutter test --concurrency=1`, backend unit and integration tests, and the documented release APK build.
- After user-authorized push, verify the Render health endpoint and report its observed status.

## Audit Findings

- Registration UI and email-verification flow already route to `/home`; the redirect treats an unset space as personal. Enterprise is still supported for existing enterprise sessions.
- The mobile password form and email-verification registration path require 10 characters plus upper/lowercase and a digit, but legacy registration, password change, and reset paths still accept weaker passwords.
- Persistent budget notifications, threshold deduplication, ownership-scoped API operations, a home badge, history screen, authenticated WebSocket, reconnect backoff and reconnect synchronization already exist.
- A disconnected legacy local-notification service uses 80/100% thresholds and is accompanied by a profile toggle that can hide the real notification badge and realtime snackbar. The same misleading toggle is duplicated in personal settings.
- Dark mode currently uses near-black surfaces despite readable theme tokens; several financial status colors remain hard-coded rather than using brightness-aware scheme colors.
- Profile-photo import already validates image signatures and size, normalizes images, and falls back to initials. No profile-photo shop or purchase flow is present in the inspected profile code.
- Budget period selection, date-only server calculations and period-specific budget reads/writes already exist; existing server tests cover week and month boundaries. Preserve and extend these contracts rather than reimplementing them.
- There is no server push provider configured. WebSocket delivery only covers a running client; the inbox remains the durable source after reconnection.

## Review Focus

- All public password-setting paths reject weak or overlong passwords while existing users can still log in with legacy credentials.
- Removing the legacy alert preference does not hide unread persistent notifications or stop WebSocket synchronization.
- Dark-mode status indicators remain legible on charcoal surfaces and light-mode appearance remains unchanged.
- New-account redirects and enterprise-session redirects remain isolated and correct.
- Weekly and monthly budget totals remain isolated at date and month boundaries.

---

### Task 1: Unify server password policy

**Files:** shared backend/mobile password policy, registration/change/reset screens and tests.

- [x] Add tests for the 10-character minimum, 72 UTF-8 byte maximum, required lowercase/uppercase/digit, and acceptance of a valid password.
- [x] Run the new tests and confirm they fail because the shared validator does not exist.
- [x] Add a shared validator and apply it to direct registration, email-code registration, password change and password reset.
- [x] Keep login verification unchanged so existing accounts remain usable.
- [x] Reuse matching client validation for registration, password changes and reset; require reset confirmation.
- [x] Run the focused policy tests, backend unit suite and backend integration suite.

### Task 2: Retire the obsolete local alert control

**Files:** `mobile/lib/services/budget_alerts_service.dart`, `mobile/test/budget_alerts_test.dart`, `mobile/lib/providers/app_prefs_provider.dart`, `mobile/lib/features/profile/profile_screen.dart`, `mobile/lib/features/profile/personal_settings_screen.dart`, `mobile/lib/features/home/home_screen.dart`, `mobile/pubspec.yaml`, `mobile/pubspec.lock`, profile/notification tests.

- [x] Add a widget regression test that the profile exposes the real notification inbox and does not expose the obsolete “Alertes de budget” visibility toggle.
- [x] Run it and confirm it fails against the current duplicated toggle.
- [x] Remove the unused 80/100% local alert implementation and the now-unused Flutter notifications dependency after confirming no other consumer exists.
- [x] Remove the visibility gate so unread count and realtime feedback always reflect the persistent server inbox.
- [x] Run notification/profile tests and the complete Flutter suite.

### Task 3: Harmonize dark surfaces and financial status colors

**Files:** `mobile/lib/core/theme/app_theme.dart`, affected home/budget/history/transaction widgets, `mobile/test/theme_preferences_test.dart` and relevant widget tests.

- [x] Add assertions that dark mode uses distinct charcoal scaffold/card/raised surfaces and readable foreground colors.
- [x] Run the new test and confirm it fails against the current near-black palette.
- [x] Update the dark palette and adapt key financial status colors for dark surfaces.
- [x] Keep per-user theme persistence and instant in-app switching intact.
- [x] Run theme, home and narrow-viewport widget tests, followed by `flutter analyze`.

### Task 4: Integrated verification and release

**Files:** none unless a test exposes a regression.

- [x] Run backend unit and integration suites, Flutter analysis and the complete Flutter suite.
- [x] Review the final diff and stage only mission files; leave pre-existing PDF edits, archives, and other user files untouched.
- [x] Build the obfuscated arm64 release APK and preserve its symbol files.
- [ ] Commit and push the reviewed changes to `main` as authorized by the user.
- [ ] Verify the resulting Render deployment and API health endpoint; report any deployment status or limitation accurately.
