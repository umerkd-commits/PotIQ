# PotIQ

**Product name:** PotIQ.

PotIQ is a multi-tenant platform for snooker and billiards clubs. It connects club operators, players, and spectators through one account system and one shared backend. Clubs are the primary paying customers. The platform is a digital operating system for snooker and billiards clubs, not only a scoring app.

This repository is in the architecture phase. The Flutter project in `cueiq_mobile/` is the original scaffold and is preserved. Club dashboard, public web, platform administration, and the Supabase backend are specified and not yet created.

## Read these first

| Document | Purpose |
| --- | --- |
| [PROJECT_GUIDE.md](PROJECT_GUIDE.md) | Coding rules, module boundaries, and instructions for developers and AI agents |
| [PRODUCT_REQUIREMENTS.md](PRODUCT_REQUIREMENTS.md) | Product vision, audiences, roles, and feature requirements |
| [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) | Applications, tenancy, security, live matches, and data flow |
| [SCORING_RULES.md](SCORING_RULES.md) | Eight game formats, engine boundaries, and unresolved rules |
| [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md) | Proposed PostgreSQL schema, relationships, and Row Level Security |
| [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) | Phases, gates, and the next milestone |
| [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) | Visual direction, tokens, and component guidelines |
| [CHANGELOG.md](CHANGELOG.md) | Meaningful project changes |

## Current status

Confirmed and present:

- Local Git repository on `main`, with no remote configured.
- `cueiq_mobile/`, a Flutter application scaffold for Android, iOS, and the default desktop and web targets.
- Package name `cueiq_mobile`. Android application id `com.cueiq.cueiq_mobile`. iOS bundle id `com.cueiq.cueiqMobile`. These identifiers, the Android label, and the repository directory still use the previous CueIQ name. They were not renamed with the brand.

Not present yet:

- Club dashboard, public web, and platform administration applications.
- Supabase project, migrations, and Edge Functions.
- Scoring engines, billing, tournaments, and authentication flows.
- Production database tables.

Application implementation waits for explicit approval. The open questions that block that work are collected in [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md).
