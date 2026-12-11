# SihatKita

**SihatKita** ("Our Health") is a web application for a community health NGO in the Klang Valley, built for SDG 3: Good Health and Well-being. It turns the NGO's work into six things young Malaysians can do online: book, learn, track, borrow, donate and analyse.

CT050-3-2 Web Applications (WAPP) group assignment, Asia Pacific University.

| Environment | Link |
| --- | --- |
| Production | [ADD PROD URL] |
| Staging | [ADD STAGING URL] |

## The problem

Young adults (18 to 30) rarely donate blood, lack basic first aid skills, track no daily health habits and know little about what they eat. The NGO runs blood drives, first aid training, equipment lending and health outreach, but has no single place to reach them.

## Aim

Move users from *reading* about health to *taking health actions*, while giving the NGO one place to run its campaigns.

**Objectives**

1. Increase blood donation sign-ups through online drive booking.
2. Teach first aid through interactive scenarios instead of static articles.
3. Help users build healthy habits and understand their meals.
4. Let the NGO lend medical equipment and raise funds online.
5. Give NGO admins one dashboard to manage content, users and campaigns.

## Features and owners

Each member owns one feature, with its own pages, tables and full create, read, update and delete (CRUD).

| # | Feature | Owner | What the user does |
| --- | --- | --- | --- |
| 1 | Blood Donation Drive Booking | Nathaniel | Checks eligibility, books a slot at a drive, reschedules or cancels |
| 2 | First Aid Scenario Simulator | Zheng Loong | Plays branching emergency scenarios and gets a score |
| 3 | AI Meal Analyzer | Chiew An Jie | Uploads a meal photo, gets a calorie estimate and feedback for their health profile |
| 4 | Health Habit Tracker | Daniel | Logs water, sleep and steps daily, sees streaks and trends |
| 5 | Medical Equipment Lending | Yong Soon | Requests a wheelchair, crutches or BP monitor; admin approves; returns by the due date |
| 6 | Medical Aid Fundraiser | Rui En | Pledges to a campaign and watches its progress bar grow |

**Shared modules**

| Module | Owner |
| --- | --- |
| Registration, login, roles (Member, Admin), admin shell and analytics | Nathaniel |
| Docker, Google Cloud hosting, CI/CD | Nathaniel |
| Layout and navigation | Yong Soon |
| Public pages (Home, About, Health Info) | Zheng Loong |
| Badge system | Daniel |
| Each feature's admin pages and member dashboard card | That feature's owner |

## Tech stack

| Layer | Choice |
| --- | --- |
| Framework | ASP.NET Core Razor Pages (.NET 10), C# |
| Database | PostgreSQL with Entity Framework Core (code-first migrations) |
| Front end | Razor pages, HTML5, CSS, JavaScript, Bootstrap |
| AI | DeepSeek API (meal photo analysis) |
| Development | Docker Dev Containers, VS Code |
| Hosting | Google Cloud Run (app) and Cloud SQL (database), Singapore region |
| CI/CD | GitHub Actions: build check on pull requests, automatic deploy on merge |

## How it is hosted

```text
Browser ──HTTPS──> Cloud Run (SihatKita app) ──> Cloud SQL (PostgreSQL)
                                │
                                ├──> DeepSeek API (meal photos)
                                └──> Secret Manager (passwords, API key)
```

| Branch | Deploys to |
| --- | --- |
| `main` | Production |
| `staging` | Staging |
| `feature/<name>-<task>` | Nothing; merged into `staging` through a pull request |

## Getting started

New to the project? Follow **[Instructions.md](Instructions.md)**. Setup is one command (`.\sihatkita.ps1 setup`) and takes about 20 minutes.

## Project structure

```text
SihatKita/
├── Pages/              Razor pages, one folder per feature
├── Areas/Admin/Pages/  Admin pages
├── Models/             Database entities
├── Data/               AppDbContext and seed data
├── Migrations/         Database migrations
└── wwwroot/            CSS, JavaScript, images, third-party libraries (lib/)
```

## Third-party code

The lecturer allows libraries as long as they are credited, not claimed as our own work.

| Library or service | Used for | Source |
| --- | --- | --- |
| Bootstrap | Base CSS (comes with the Razor Pages template) | github.com/twbs/bootstrap |
| DeepSeek API | Recognising food in meal photos | platform.deepseek.com |

Every library added later (for example Chart.js or a QR code library) is listed here and credited in the report.
