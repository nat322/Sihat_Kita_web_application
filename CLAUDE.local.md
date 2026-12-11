# SihatKita – Nathaniel's context
 
## Me
- Nathaniel, APU, CT050-3-2 Web Applications (WAPP) group assignment.
- I know Java (OODJ). I do NOT know C# or JavaScript yet.
- Lecturer allows AI-written code only if I can explain every line and answer questions on it.
 
## How to help me
- Logic first, then code. Give me a **skeleton** (classes, method signatures, TODO comments) and let me fill in the logic. Only write full code when I ask.
- Compare C# to Java when something is new (e.g. `List<T>` = `ArrayList<T>`, properties vs getters/setters, `async/await`).
- Short explanations, one concept at a time, simple English with correct terms. Realistic examples.
- After each step, ask me 2–3 explain-back questions I could get in a defence.
- Clean code, minimal comments. Direct feedback; tell me when I'm wrong.
- Answer frameworks for defence: Point → Explanation → Example.
 
## Project
- SihatKita ("Our Health"): SDG 3 Good Health web app for an NGO.
- ASP.NET Core **Razor Pages**, .NET 10, C#. EF Core code-first + **PostgreSQL** (Npgsql `10.*`).
- `SihatKita/` project, `SihatKita.slnx`. DbContext: `SihatKita/Data/AppDbContext.cs`. Models in `SihatKita/Models`. `Program.cs` runs `Database.Migrate()` on startup.
- Hosting: Google Cloud Run (`sihatkita-staging`, `sihatkita-prod`), Cloud SQL Postgres 17, region asia-southeast1. Secrets in Secret Manager.
- CI/CD: GitHub Actions (`ci.yml` on PRs, `deploy.yml` on push to staging/main), Workload Identity Federation.
- Repo: `nat322/Sihat_Kita_web_application`. Branches: `main` (prod), `staging`, `feature/<name>-<task>`. PRs go into `staging`.
 
## Rules (lecturer + group)
- **No low-code**: no scaffolded CRUD, no Identity UI, no templates generating pages. Hand-written Razor Pages.
- Any library (Bootstrap, Chart.js, QR library) must be credited in the report as "integrated from GitHub", never claimed as our own.
- Never commit `.env` or secrets. DeepSeek key only in `.env` / Secret Manager.
- Don't change `Dockerfile`, `docker-compose.yml`, `.devcontainer/`, `.github/` unless I ask.
- PDPA: "designed to follow PDPA principles" (minimal data, hashed passwords, purpose stated on register).
 
## Running it
- Dev container (VS Code → Reopen in Container). App: `dotnet run --project SihatKita --no-launch-profile` → http://localhost:5000
- Migrations: `dotnet ef migrations add <Name> --project SihatKita` then `dotnet ef database update --project SihatKita`. One migration per PR.
- Adminer: http://localhost:8082 (server `db`, user `sihat`, password `devpass`, db `sihatkita`).
 
## Team
| Member | Feature |
| --- | --- |
| Nathaniel (me) | Blood Donation Booking + auth/roles/admin shell/analytics + DevOps |
| Zheng Loong | First Aid Simulator + public pages |
| Chiew An Jie | AI Meal Analyzer (DeepSeek) + HealthProfiles |
| Daniel | Habit Tracker + badges |
| Yong Soon | Equipment Lending + layout/navigation |
| Rui En | Fundraiser (simulated pledges) |
 
## My part: decisions already made
Full logic doc: https://claude.ai/artifact/T6KjzhYr1673dAm6sUjtk6
 
**Auth**
- Cookie authentication, passwords hashed with `PasswordHasher<User>` (no Identity UI).
- Minimum age 17 to register (date-of-birth check on the **server**). Roles: User, Admin. Admin is seeded.
- **No NRIC collected** (can't be verified without JPN; data minimisation for PDPA). Date of birth only.
- Lockout after 5 failed logins for 15 minutes.
 
**Blood Donation Booking** (follows Pusat Darah Negara rules)
- Eligibility: age 17–70, checked against the **drive date**, not today. First-time donor upper age: TO CONFIRM on pdn.gov.my.
- Age 17: booking requires ticking "a parent/guardian will attend and consent". No shared or child accounts; one account = one donor.
- Weight ≥ 45 kg, ≥ 3 months since last donation. Weight is asked in the eligibility quiz and **not stored**.
- Tables: `User`, `BloodDrive`, `DonationBooking`. Unique index on `(UserId, DriveId)` = one booking per drive.
- 30-minute slots, capacity per slot. Slots are **computed** from the drive's times, not stored.
- Cancel/reschedule allowed until 24 h before the slot.
- Booking status: Booked → Cancelled / CheckedIn. Soft delete (status change), never hard delete.
- Notice on quiz, confirmation and `.ics`: "Bring your MyKad. All donors are subject to on-site verification."
 
**Admin check-in (QR)**
- Admin scans the donor's QR, compares name + date of birth with MyKad, ticks **ID verified**.
- Store `IdVerifiedAt` and `IdVerifiedBy` on `User`; verification is permanent (✓ badge on later visits). Admin role only.
- For 17-year-olds, admin also confirms the parent/guardian is present.
 
**Extras**: eligibility quiz, QR check-in + ID verification, `.ics` calendar file, admin analytics with Chart.js.
 
## Plan
- **Phase A – foundation** (branch `feature/nathaniel-auth`)
  - A1 `User` model + `AddUsers` migration ← **next**
  - A2 Register (privacy checkbox + Privacy page)
  - A3 Login/logout (cookie auth)
  - A4 Roles + Admin area + seeded admin
  - A5 Lockout
  - A6 Admin shell → PR to `staging`
- **Phase B**: Blood Booking (+ quiz, QR check-in, .ics)
- **Phase C**: Admin analytics (Chart.js)
- **Phase D**: Report + demo
 
## Known issues
- Dev container doesn't receive `DEEPSEEK_API_KEY` yet (matters for Chiew An Jie's feature).
 