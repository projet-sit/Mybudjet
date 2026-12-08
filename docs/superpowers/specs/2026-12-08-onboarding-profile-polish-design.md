# Onboarding images and personal profile layout

## Intent
Use the three MyBudget images already placed at the project root in the three onboarding slides. Make the profile screen read as a normal personal-finance profile, with its settings grouped at the bottom and no enterprise label or copy. Keep the registration form comfortable on narrow screens and make password guidance and visibility controls clear.

## Goals
- Map the offline, budget, and expense image to the matching onboarding slide.
- Preserve the root originals and bundle optimized copies through the existing onboarding asset directory.
- Keep the current three-slide text, navigation, skip, signup, and login behavior.
- Keep profile identity and personal information first, budgets and history next, and a single Settings section before logout.
- Remove the “Compte Personnel” badge and avoid enterprise/company wording in the profile UI.
- Keep the registration form scrollable on small screens and show password requirements before validation.
- Give password visibility controls descriptive accessibility tooltips.

## Non-goals
- No changes to authentication behavior, routes, backend, or enterprise functionality outside the profile screen.
- No dependency additions and no changes to the root images.

## Approach
Use one provided image per existing onboarding slide, preserving each image's aspect ratio and optimizing bundled copies to control APK size. Reorder existing profile rows into a clear bottom “Paramètres” section while keeping their current callbacks and destinations. This fits the existing page structure and keeps the feature scope local.

## Acceptance
All three slides render their matching provided image without layout overflow. Profile settings appear after budget/history content, before logout; no enterprise/company label appears there, and existing settings actions remain wired. The registration form remains usable at 320×568 with enlarged text; password guidance is visible and visibility controls have descriptive tooltips.
