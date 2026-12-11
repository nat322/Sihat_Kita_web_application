# SihatKita – Setup and Workflow

## 1. First-time setup (about 20 minutes)

You need Windows 10/11 and about 15 GB free space. Everything else is installed for you.

**1. Install Git** (skip if `git --version` already works):

```powershell
winget install -e --id Git.Git
```

Close PowerShell and open a new one in the folder where you keep projects (for example `D:\Projects`).

**2. Get the project and run setup:**

```powershell
git clone https://github.com/nat322/Sihat_Kita_web_application.git
cd Sihat_Kita_web_application
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
.\sihatkita.ps1 setup
```

`setup` installs whatever is missing (WSL2, Docker Desktop, VS Code), starts Docker, creates your `.env`, downloads the dev images and opens VS Code.

- If it opens an **Administrator window**, click Yes. When it finishes, **restart your PC** and run `.\sihatkita.ps1 setup` again (normal PowerShell, project folder).
- The first time Docker Desktop opens, accept its terms. You can skip signing in.

**3. Open the project inside the container:** in VS Code, click **Reopen in Container** in the pop-up (or `F1` → **Dev Containers: Reopen in Container**). The first time takes a few minutes.

**4. Run the app** in the VS Code terminal:

```bash
dotnet run --project SihatKita --no-launch-profile
```

Open http://localhost:5000. Stop with `Ctrl + C`.

## 2. Daily work

Never work directly on `main` or `staging`. Each task gets its own branch:

```powershell
git checkout staging
git pull
git checkout -b feature/<your-name>-<task>
```

Commit and push as you go:

```powershell
git add .
git commit -m "Add equipment request page"
git push -u origin feature/<your-name>-<task>
```

When the task works, open a **pull request into `staging`** on GitHub. A check builds your code automatically; a red X means fix it before merging. Merging into `staging` updates the staging website; Nathaniel merges `staging` into `main` at each checkpoint, which updates the production website.

Run `git pull` on `staging` every couple of days and merge it into your branch, so conflicts stay small.

## 3. Database

Your tables live in `SihatKita/Models` and are registered in `SihatKita/Data/AppDbContext.cs`. After adding or changing a model, create a migration (in the VS Code container terminal):

```bash
git pull
dotnet ef migrations add AddEquipment --project SihatKita
dotnet ef database update --project SihatKita
```

Pull first, one migration per pull request, and name it after what changed. Commit the files in `SihatKita/Migrations`.

To look at your data: http://localhost:8082 (Adminer) → System **PostgreSQL**, Server **db**, Username **sihat**, Password **devpass**, Database **sihatkita**.

## 4. `sihatkita.ps1` commands

Run these in PowerShell, in the project folder:

| Command | What it does |
| --- | --- |
| `.\sihatkita.ps1 setup` | First-time setup, safe to run again |
| `.\sihatkita.ps1 check` | Shows what is installed and running |
| `.\sihatkita.ps1 open` | Opens VS Code |
| `.\sihatkita.ps1 up` | Runs the app like production on http://localhost:8080 |
| `.\sihatkita.ps1 down` | Stops it |
| `.\sihatkita.ps1 logs` | Shows the app's logs |
| `.\sihatkita.ps1 migrate AddEquipment` | Adds a migration called `AddEquipment` from PowerShell instead of the container |
| `.\sihatkita.ps1 reset-dev` | Wipes your local dev database (close VS Code first) |

Example, checking everything is ready:

```powershell
cd D:\Projects\Sihat_Kita_web_application
.\sihatkita.ps1 check
```

## 5. Rules

1. Never commit `.env` or put passwords or API keys in code. Need the DeepSeek key for testing? Ask Nathaniel privately and put it in `.env` as `DEEPSEEK_API_KEY`.
2. Do not edit `Dockerfile`, `docker-compose.yml`, `.devcontainer/` or `.github/` without telling Nathaniel.
3. Write your own code. Any library you add (Chart.js, a QR library) must be credited in the report as integrated from GitHub.

## 6. Troubleshooting

| Problem | Fix |
| --- | --- |
| `.\sihatkita.ps1` is not recognized | You are in the wrong folder: `cd` into the project folder first |
| Script is blocked | Run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once |
| Docker not running | Open Docker Desktop and wait for **Engine running** |
| Port already in use | `.\sihatkita.ps1 down`, or close the other app using it |
| `.devcontainer` changes ignored | `F1` → **Dev Containers: Rebuild Container** |
| Anything else | Send the full error text to the group chat |
