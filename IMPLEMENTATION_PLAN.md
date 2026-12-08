# MyBudget Admin Panel Implementation Plan

## Project Overview
Enhancing existing admin panel for MyBudget SaaS platform with full administration capabilities.

## Existing Infrastructure (Already Built)

### Backend
- Express server with PostgreSQL
- Admin authentication: TOTP 2FA, JWT, CSRF, rate limiting, IP allowlist
- Admin routes: `/admin/api/v1/auth`, `/admin/api/v1`
- Admin tables in DB: admins, admin_sessions, admin_login_attempts, admin_auth_challenges, admin_audit_log
- Subscription system: subscription_plans, enterprise_subscriptions, enterprise_profiles
- SasPay webhook handling
- Email service: Resend + Brevo/SMTP

### Frontend (admin-web)
- Vite + React + TypeScript
- Login screen with TOTP setup
- DashboardModule, UsersModule, CompaniesModule
- Role-based access: super_admin, finance, support, lecture_seule
- Dark/light theme
- API client with auth token management and CSRF

### Database
- Admin tables already created with append-only audit log trigger
- Subscription plans, enterprise profiles/subscriptions

## Implementation Phases

### Phase 1: Enhance Dashboard (Début)
- Add comprehensive metrics: users, companies, subscriptions, payments, emails
- Add interactive graphs with filters (today/7d/30d/90d/custom)
- Separate MyBudjet revenues from enterprise transaction volumes

### Phase 2: Users Management
- Enhance existing UsersModule with more fields
- Add search, filtering, last login, activity history
- Suspend/reactivate with TOTP confirmation

### Phase 3: Companies/Enterprises Management
- Enhance existing CompaniesModule
- Add owner info, subscription status, collaborator count
- Detailed company view with admin actions

### Phase 4: Subscriptions Management
- Add admin panel for subscription oversight
- List all subscriptions with filters
- Modify plans, extend trials, suspend/reactivate
- Traceable modifications

### Phase 5: Payments SasPay Supervision
- Add payments monitoring section
- Separate MyBudjet payments from enterprise payments
- Display transaction statuses, amounts, dates
- Never present enterprise transactions as MyBudjet revenue

### Phase 6: Email/Brevo Supervision
- Add email monitoring section
- Track verification emails, OTP, delivery status
- Retry failed emails when safe
- Never expose OTP codes or Brevo secrets

### Phase 7: Activity Journal & Audit
- Enhance existing admin_audit_log
- Display administrative actions with full context
- Protected against modifications (append-only trigger already exists)

### Phase 8: Technical Supervision
- Create platform status page
- Backend/DB/API availability indicators
- API response times
- No secrets exposed

### Phase 9: Admin Settings
- Password modification
- Session management
- Security preferences
- Alert configuration

### Phase 10: Design & UX
- Modern minimalist design
- Responsive layout (mobile/tablet/desktop)
- Professional color scheme
- All pages accessible

### Phase 11: Security Hardening
- CSRF protection (already implemented)
- Rate limiting (already implemented)
- XSS protection (Helmet already used)
- SQL injection prevention (parameterized queries)
- Brute force protection (rate limiting + account locking)
- Session fixation protection (regenerate tokens)

### Phase 12: Deployment to Render
- Deploy frontend to Render
- Configure environment variables
- Setup HTTPS
- Create SUPER_ADMIN account
- Verify access and protection

## Security Requirements (Absolute)
- Never expose secrets in frontend or Git
- Server-side access control (never just frontend hiding)
- JWT secrets from environment variables only
- TOTP encryption key from environment variables
- IP allowlist configuration
- Rate limiting already in place
- Append-only audit log (trigger already exists)
- No hardcoded passwords
- No public admin registration

## Deployment Goal
Deploy functional admin panel at `https://admin-mybudget.<domain>` with all sections connected to real production data.