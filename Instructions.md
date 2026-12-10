# SihatKita – Developer Instructions

How to set up and work on SihatKita (CT050-3-2 WAPP, SDG 3).

| Part | Status |
| --- | --- |
| 1. Docker | Ready |
| 2. Google Cloud (staging + production) | Ready |
| 3. GitHub | Coming soon |

---

## 1. Docker

Docker gives everyone the same .NET SDK, C# libraries and PostgreSQL database inside containers. You do **not** install .NET or PostgreSQL on your laptop.

There are two ways to use it:

| Mode | Use it for | Command |
| --- | --- | --- |
| **Dev Container** | Daily coding, debugging, migrations | VS Code → *Reopen in Container* |
| **Docker Compose** | Running the finished app the way the cloud runs it | `docker compose up --build` |

### 1.0 Quick start on Windows: `sihatkita.ps1`

`sihatkita.ps1` in the project root runs every command in this guide for you. Open PowerShell in the project folder:

| Command | What it does |
| --- | --- |
| `.\sihatkita.ps1 install` | Installs WSL2, Docker Desktop, VS Code, Git and the Dev Containers extension (run PowerShell as Administrator) |
| `.\sihatkita.ps1 check` | Shows what is installed and whether Docker is running |
| `.\sihatkita.ps1 init` | Creates the Razor Pages project inside the container (Nathaniel, once) |
| `.\sihatkita.ps1 open` | Opens VS Code; then choose **Reopen in Container** |
| `.\sihatkita.ps1 up` | Builds and runs app + database + Adminer on http://localhost:8080 |
| `.\sihatkita.ps1 down` | Stops it |
| `.\sihatkita.ps1 logs` | Follows the app's logs |
| `.\sihatkita.ps1 status` | Lists running containers |
| `.\sihatkita.ps1 migrate AddEquipmentLoans` | Adds a migration and updates the dev database |
| `.\sihatkita.ps1 reset` / `reset-dev` | Deletes a local database (asks first) |

If Windows blocks the script, run it as `powershell -ExecutionPolicy Bypass -File .\sihatkita.ps1 <command>`.

The script is for a project folder on Windows. If you keep the project inside WSL (faster), use the bash commands in the sections below instead.

The sections below explain each step and what the script runs.

### 1.1 Install (once per laptop)

**Windows**

1. Open PowerShell as Administrator and run `wsl --install`, then restart.
2. Install **Docker Desktop**: https://www.docker.com/products/docker-desktop/
3. Docker Desktop → Settings → General → tick **Use the WSL 2 based engine**.
4. Keep the project **inside WSL** (for example `~/projects/SihatKita` in Ubuntu), not on `C:\`. Files on `C:\` are much slower inside containers.

**macOS**

1. Install **Docker Desktop** (pick Apple Silicon or Intel).

**Everyone**

1. Install **VS Code**: https://code.visualstudio.com/
2. In VS Code, install the **Dev Containers** extension (by Microsoft).
3. Install **Git**.
4. Check Docker works:

```bash
docker --version
docker compose version
```

Docker Desktop uses about 2–4 GB of RAM. Close it when you are not working on the project.

### 1.2 Docker files in the repository

| File | Purpose |
| --- | --- |
| `Dockerfile` | Builds the app image: .NET SDK compiles, small ASP.NET runtime image runs it |
| `docker-compose.yml` | Runs the app + PostgreSQL + Adminer together, like production |
| `.dockerignore` | Keeps `bin/`, `obj/`, `.git/`, `.env` and other junk out of the image |
| `.env.example` | Lists the secrets the app needs. Copy it to `.env` (never commit `.env`) |
| `sihatkita.ps1` | Windows helper that runs the Docker commands in this guide |
| `sihatkita-cloud.ps1` | Windows helper that sets up Google Cloud and deploys (section 2) |
| `.devcontainer/devcontainer.json` | Tells VS Code how to open the project inside a container |
| `.devcontainer/docker-compose.yml` | The dev environment: .NET SDK container + its own PostgreSQL + Adminer |

**Ports**

| Port | What | When |
| --- | --- | --- |
| 5000 | App while developing | Dev Container |
| 8082 | Adminer (dev database) | Dev Container |
| 8080 | App, production-like | Docker Compose |
| 8081 | Adminer (compose database) | Docker Compose |

### 1.3 First-time project creation (Nathaniel only, once)

Skip this section if the repo already has `SihatKita.sln` or `SihatKita.slnx` (.NET 10 creates `.slnx` by default). On Windows, `.\sihatkita.ps1 init` does steps 1–3 for you.

1. Put all the Docker files above in an empty folder and open it in VS Code.
2. Press `F1` → **Dev Containers: Reopen in Container**. Wait for the first build.
3. In the VS Code terminal (now inside the container):

```bash
dotnet new sln -n SihatKita
dotnet new webapp -n SihatKita -o SihatKita
dotnet sln add SihatKita/SihatKita.csproj
dotnet add SihatKita package Npgsql.EntityFrameworkCore.PostgreSQL --version 10.*
dotnet add SihatKita package Microsoft.EntityFrameworkCore.Design --version 10.*
dotnet new gitignore
echo ".env" >> .gitignore
```

`dotnet new webapp` is the standard empty Razor Pages project, not a site template.

4. Create `SihatKita/Data/AppDbContext.cs` (tables get added here later, one `DbSet` per table):

```csharp
using Microsoft.EntityFrameworkCore;

namespace SihatKita.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
}
```

5. Connect the database in `SihatKita/Program.cs` and apply migrations on start-up, so a fresh `docker compose up` always has the latest tables. Add `using Microsoft.EntityFrameworkCore;` and `using SihatKita.Data;` at the top, then:

```csharp
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("Default")));

var app = builder.Build();

using (var scope = app.Services.CreateScope())
{
    scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.Migrate();
}
```

The connection string comes from the `ConnectionStrings__Default` environment variable that the compose files set. Never hard-code it in `appsettings.json`.

### 1.4 Daily development (Dev Container)

1. Open the project folder in VS Code.
2. `F1` → **Dev Containers: Reopen in Container** (VS Code usually offers this in a pop-up).
3. Run the app:

```bash
dotnet run --project SihatKita --no-launch-profile
```

4. Open http://localhost:5000
5. Stop with `Ctrl + C`.

`--no-launch-profile` makes the app use port 5000 from the container settings instead of a random port.

The first time takes a few minutes (downloading images, restoring packages). After that, reopening takes seconds.

### 1.5 Run the full app like production (Docker Compose)

Run these from a terminal **outside** the Dev Container, in the project root:

```bash
cp .env.example .env
```

Edit `.env` and set a `DB_PASSWORD` (and `DEEPSEEK_API_KEY` if you have one). Then:

```bash
docker compose up --build
```

| Open | What |
| --- | --- |
| http://localhost:8080 | The app |
| http://localhost:8081 | Adminer |

Stop with `Ctrl + C`, or run `docker compose down`.

### 1.6 Database tasks

**Add a migration** (inside the Dev Container):

```bash
git pull
dotnet ef migrations add AddEquipmentLoans --project SihatKita
dotnet ef database update --project SihatKita
```

Always pull the latest `staging` branch before adding a migration. Name it after what changed.

**Look at the data** with Adminer:

| Field | Dev Container (port 8082) | Docker Compose (port 8081) |
| --- | --- | --- |
| System | PostgreSQL | PostgreSQL |
| Server | `db` | `db` |
| Username | `sihat` | `sihat` |
| Password | `devpass` | your `DB_PASSWORD` from `.env` |
| Database | `sihatkita` | `sihatkita` |

**Wipe the local database and start fresh** (deletes all local data):

```bash
docker compose down -v
```

For the Dev Container database: close VS Code, then run `docker compose -f .devcontainer/docker-compose.yml down -v`.

### 1.7 Rules

1. Never put passwords or API keys in code, the `Dockerfile` or a compose file you commit. They go in `.env` locally and in Secret Manager in the cloud.
2. `devpass` is for your laptop only. It is never used in the cloud.
3. Do not commit `.env`, `bin/` or `obj/`.
4. If you change the `Dockerfile` or compose files, tell the group: everyone must rebuild (`F1` → **Dev Containers: Rebuild Container**).
5. Before pushing, check that `docker compose up --build` still starts the app.

### 1.8 Troubleshooting

| Problem | Fix |
| --- | --- |
| `docker: command not found` / cannot connect to the Docker daemon | Start Docker Desktop and wait until it says *Running* |
| Port already in use (5000, 8080, 8081, 8082) | Stop the other app using it, or run `docker compose down` on the other setup |
| Everything is very slow on Windows | Move the project from `C:\` into WSL (`~/projects`) |
| `dotnet ef: command not found` | `dotnet tool install --global dotnet-ef`, then reopen the terminal |
| App cannot connect to the database | Check the `db` container is running: `docker compose ps` |
| Changes to `.devcontainer` files are ignored | `F1` → **Dev Containers: Rebuild Container** |
| Image tag not found (`dotnet:10.0`) | Check the current tag on https://mcr.microsoft.com and update `.devcontainer/docker-compose.yml` |

---

## 2. Google Cloud (staging + production)

Two live websites run the same Docker image: **staging** for testing everyone's merged work, and **production** for the demo and marking. Both share one managed database server. Everything is in Singapore (`asia-southeast1`), the closest region to Malaysia.

| Resource | Name | Purpose |
| --- | --- | --- |
| Cloud Run service | `sihatkita-staging` | Staging website |
| Cloud Run service | `sihatkita-prod` | Production website |
| Cloud SQL (PostgreSQL 17, smallest size) | `sihatkita-db` | One database server with two databases: `sihatkita_staging`, `sihatkita_prod` |
| Artifact Registry | `sihatkita` | Stores the Docker images |
| Secret Manager | `db-password`, `db-conn-staging`, `db-conn-prod`, `deepseek-api-key` | Passwords, connection strings and the API key |
| Service account | `sihatkita-run` | Lets the websites read secrets and reach Cloud SQL |

### 2.1 Before you start (Nathaniel, once)

1. **Create the project:** https://console.cloud.google.com → project picker → **New project** → name it `SihatKita`. Note the **project ID** (for example `sihatkita-123456`).
2. **Link billing:** Billing → link a billing account to the project. A new account gets the USD 300 free trial for 90 days. Also claim the monthly Google Cloud credit that comes with Google AI Pro (through the Google Developer Program) and apply it to the same billing account.
3. **Set a budget alert:** Billing → Budgets & alerts → create a budget of USD 10 a month with alerts at 50%, 90% and 100%. An alert emails you; it does not stop spending.
4. **Get a DeepSeek API key:** https://platform.deepseek.com → sign up → **API keys** → create a key and copy it (it is shown once). DeepSeek is prepaid, so top up a small amount first. Keep the key private: never commit it or paste it in the group chat. Locally it goes in `.env` as `DEEPSEEK_API_KEY`; the setup script stores it in Secret Manager for the cloud.

### 2.2 Set up and deploy

Run in PowerShell, in the project root, with Docker Desktop running:

```powershell
.\sihatkita-cloud.ps1 install          # Google Cloud CLI; then open a NEW PowerShell window
.\sihatkita-cloud.ps1 login            # sign in, enter the project ID
.\sihatkita-cloud.ps1 setup            # one time, about 10 minutes; asks for the DeepSeek key (hidden)
.\sihatkita-cloud.ps1 deploy staging   # build image, push, deploy staging
.\sihatkita-cloud.ps1 deploy prod      # same for production
.\sihatkita-cloud.ps1 urls             # show both website addresses
```

`setup` is safe to run again: it skips anything that already exists and keeps the database password. The project must exist first (`.\sihatkita.ps1 init`), and it must apply migrations on start-up (section 1.3 steps 4-5), because the cloud databases start empty.

### 2.3 How the app gets its settings in the cloud

The cloud uses the same setting names as `docker-compose.yml`, so the code never changes between laptop and cloud.

| Setting | Cloud value comes from | Used for |
| --- | --- | --- |
| `ConnectionStrings__Default` | Secret `db-conn-staging` or `db-conn-prod` | Database connection |
| `DeepSeek__ApiKey` | Secret `deepseek-api-key` | AI Meal Analyzer |
| `ASPNETCORE_ENVIRONMENT` | `Staging` or `Production` | Error pages, logging |

### 2.4 Saving money

| Action | How |
| --- | --- |
| Stop the database in weeks nobody tests | `.\sihatkita-cloud.ps1 stop-db` (both sites stop working) |
| Start it again, before testing or the demo | `.\sihatkita-cloud.ps1 start-db` (takes a few minutes) |
| Websites | Cloud Run scales to zero when idle and is capped at 2 instances. The first visit after a quiet period takes a few seconds |
| Check spending | Billing → Reports, once a week |

### 2.5 Rules

1. Only the project Owner (Nathaniel) runs `setup`. Groupmates do not need Google Cloud access to develop.
2. Deploy **staging** whenever `staging` changes. Deploy **prod** only from `main`, at checkpoints. GitHub Actions will take this over later (section 3).
3. New DeepSeek key: `.\sihatkita-cloud.ps1 secret deepseek-api-key`, then deploy again.
4. Start the database at least 30 minutes before the demo, and open the production site once to wake it up.

### 2.6 Troubleshooting

| Problem | Fix |
| --- | --- |
| `gcloud` not found right after install | Open a new PowerShell window |
| "Billing is not enabled" | Link a billing account to the project (2.1 step 2) |
| Permission denied | `.\sihatkita-cloud.ps1 login` with the project Owner's Google account |
| Docker push denied | `gcloud auth configure-docker asia-southeast1-docker.pkg.dev` |
| Website shows an error page | Console → Cloud Run → the service → **Logs**. Common causes: database stopped (`start-db`), or a migration missing |
| AI Meal Analyzer fails only in the cloud | Check the `deepseek-api-key` secret exists and your DeepSeek balance is not empty |

---

## 3. GitHub and CI/CD

Repository: `github.com/zl0465/HCI_Sihat_Kita_web_application`. Branches: `main` (production), `staging` (shared testing) and short-lived `feature/<name>-<task>` branches.

### 3.1 Daily workflow

```powershell
git checkout staging
git pull
git checkout -b feature/yongsoon-equipment-request
# ... work, then:
git add .
git commit -m "Add equipment request page"
git push -u origin feature/yongsoon-equipment-request
```

Then open a **pull request into `staging`** on GitHub. Pull `staging` into your branch every couple of days so conflicts stay small.

### 3.2 What GitHub Actions does

| Workflow | Runs when | What it does |
| --- | --- | --- |
| `ci.yml` | A pull request into `staging` or `main` | Builds the app and the Docker image. A red X means do not merge |
| `deploy.yml` | A push or merge into `staging` | Deploys the staging website |
| `deploy.yml` | A push or merge into `main` | Deploys the production website |

Results: the **Actions** tab on GitHub. A finished deploy shows the website address in its summary.

### 3.3 One-time setup (Nathaniel)

GitHub signs in to Google Cloud with Workload Identity Federation: Google trusts GitHub's own login token for this one repository, so no key is stored anywhere and no GitHub admin rights are needed.

1. Put the workflow files in `.github/workflows/` (`ci.yml`, `deploy.yml`).
2. Run `.\sihatkita-cloud.ps1 cicd`. It connects the repo to Google Cloud and fills in the settings at the top of `deploy.yml`.
3. Commit and push. The push to `main` runs the first deploy.

If the repository is renamed or moved to another account, run `.\sihatkita-cloud.ps1 cicd` again, since the trust is tied to the repo name.
