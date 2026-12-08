# Onboarding and profile polish implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Display the three user-provided images in onboarding, place personal settings at the bottom of the profile, and improve form usability on narrow screens.

**Architecture:** Keep the existing three-page onboarding and reuse the asset directory already declared by Flutter. Preserve source images at the project root and bundle optimized copies. Reorder existing profile widgets without changing their navigation or behavior.

**Tech Stack:** Flutter, Dart, Flutter widget tests, existing Windows image tooling.

**Spec:** `docs/superpowers/specs/2026-12-08-onboarding-profile-polish-design.md`

## Global Constraints
- Do not change existing user modifications in other files.
- Do not add dependencies.
- Keep the onboarding flow, profile actions, and navigation behavior intact.
- No enterprise/company label or content in the profile screen.

## Review Focus
- At 360×640 and landscape sizes, images and primary onboarding controls remain reachable without overflow; verify in `mobile/test/onboarding_test.dart`.
- Each slide loads the matching optimized asset; verify each page's Image provider in `mobile/test/onboarding_test.dart`.
- Profile settings remain functional after reordering, no enterprise/company copy is visible, and the screen fits a narrow viewport with enlarged text; verify in `mobile/test/profile_screen_test.dart`.
- Registration stays usable on a narrow viewport with enlarged text; password requirements and visibility controls are clear and accessible; verify in `mobile/test/register_screen_test.dart`.
- The root source images remain unchanged; compare their SHA-256 hashes before and after asset conversion.
- The existing release signing key and Android build configuration remain untouched; verify `git status` and APK build output.

---

### Task 1: Use the provided images in onboarding

**Files:**
- Create optimized copies in `mobile/assets/images/onboarding/` using stable ASCII filenames.
- Modify `mobile/lib/features/onboarding/onboarding_screen.dart` to map the offline, budget, and expenses slides to the matching files and present them with an appropriate uncropped layout.
- Test `mobile/test/onboarding_test.dart`.

**Interfaces:**
- Consumes the existing `assets/images/onboarding/` Flutter asset declaration and the three root PNG files.
- Produces three `Image.asset` widgets, one per existing slide; no route or page API changes.

- [x] Write a widget assertion for the three expected asset paths and verify the current implementation fails it.
- [x] Create optimized image copies; preserve all root PNG files and register copies through the existing directory asset declaration.
- [x] Map one image to each corresponding slide and preserve the complete image subject.
- [x] Run the focused onboarding tests and the 320×568/landscape overflow checks.

### Task 2: Group profile settings at the bottom

**Files:**
- Modify `mobile/lib/features/profile/profile_screen.dart`.
- Create `mobile/test/profile_screen_test.dart` for profile order and visible copy.

**Interfaces:**
- Keep current `onTap` callbacks, route names, and preference providers unchanged.
- Keep identity and “Mes informations” near the top; show budget/history content before a bottom “Paramètres” group; keep logout last.

- [x] Write a widget test proving settings appear after budgets/history, before logout, and no enterprise/company label is shown; verify it fails against the current layout.
- [x] Reorder the existing rows into a “Paramètres” card and remove the “Compte Personnel” badge.
- [x] Run the focused profile widget test; responsive check found and fixed a narrow-screen section-title overflow.

### Task 3: Review the registration form

**Files:**
- Modify `mobile/lib/features/auth/register_screen.dart`.
- Create `mobile/test/register_screen_test.dart`.

- [x] Add visible password requirements and accessible show/hide tooltips.
- [x] Verify the form remains scrollable on a 320×568 viewport with 1.3× text scaling.

### Task 4: Verify

**Files:**
- No additional source files; verify the planned diff and preserve the pre-existing working-tree changes.

- [x] Run `flutter test` in `mobile`; all 136 tests passed and 2 remained skipped.
- [x] Run `flutter analyze`; it reports 10 pre-existing unused-code warnings in `profile_screen.dart` and no new registration or onboarding diagnostics.
- [x] Build the direct release APK for all configured ABIs; verify arm64 version 1.3.8 (versionCode 2016), signature, and size.
- [x] Copy the arm64 APK to the project root and `flutter-apk/`; preserve the previous 1.3.7 artifact and version its debug symbols.
- [x] Push `a9836ce` to `main`, which triggers the configured Render deploy. Production API health returned HTTP 200 with the database connected; Render credentials were unavailable to inspect the deploy record directly.
