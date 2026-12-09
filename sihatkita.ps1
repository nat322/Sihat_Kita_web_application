[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('help', 'install', 'check', 'init', 'open', 'env', 'up', 'down', 'logs', 'status', 'migrate', 'reset', 'reset-dev')]
    [string]$Command = 'help',

    [Parameter(Position = 1)]
    [string]$Name
)

$ErrorActionPreference = 'Stop'
Set-Location -Path $PSScriptRoot

$DevCompose = '.devcontainer/docker-compose.yml'
$Project = 'SihatKita'

function Write-Step([string]$Text) {
    Write-Host ""
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Test-Tool([string]$Tool) {
    [bool](Get-Command $Tool -ErrorAction SilentlyContinue)
}

function Assert-LastExit {
    if ($LASTEXITCODE -ne 0) { throw "Command failed (exit code $LASTEXITCODE)." }
}

function Confirm-Action([string]$Question) {
    (Read-Host "$Question [y/N]") -match '^(y|yes)$'
}

function Test-ProjectExists {
    (Test-Path "$Project.sln") -or (Test-Path "$Project.slnx")
}

function Test-NativeOk([scriptblock]$Block) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Block *> $null
        $LASTEXITCODE -eq 0
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Assert-Docker {
    if (-not (Test-Tool 'docker')) { throw 'Docker is not installed. Run: .\sihatkita.ps1 install' }
    if (-not (Test-NativeOk { docker info })) { throw 'Docker Desktop is not running. Start it and wait until it says Running.' }
}

function Invoke-InDev([string]$Bash) {
    docker compose -f $DevCompose run --rm --user vscode --workdir /workspace dev bash -lc $Bash
    Assert-LastExit
}

function Initialize-Env {
    if (Test-Path '.env') { return $true }
    Copy-Item '.env.example' '.env'
    Write-Host 'Created .env from .env.example.' -ForegroundColor Yellow
    Write-Host 'Open .env, set DB_PASSWORD (and DEEPSEEK_API_KEY if you have one), then run this again.' -ForegroundColor Yellow
    return $false
}

function Show-Help {
    Write-Host @'
SihatKita Docker helper

Usage:  .\sihatkita.ps1 <command> [name]

  install     Install WSL2, Docker Desktop, VS Code, Git and the Dev Containers extension
  check       Show what is installed and whether Docker is running
  init        Create the Razor Pages project inside the container (Nathaniel, once)
  open        Open the project in VS Code, then choose "Reopen in Container"
  env         Create .env from .env.example
  up          Build and run app + database + Adminer (http://localhost:8080)
  down        Stop the production-like setup
  logs        Follow the app's logs (Ctrl + C to stop following)
  status      List running containers for both setups
  migrate X   Add migration X and apply it to the dev database
  reset       Delete the production-like database (all local data)
  reset-dev   Delete the dev container database (all local data)

If Windows blocks the script, run it once with:
  powershell -ExecutionPolicy Bypass -File .\sihatkita.ps1 <command>
'@
}

switch ($Command) {
    'help' {
        Show-Help
    }

    'install' {
        if (-not (Test-Tool 'winget')) { throw 'winget is missing. Update "App Installer" from the Microsoft Store, then try again.' }
        $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $isAdmin) { throw 'Run PowerShell as Administrator for install (WSL2 needs it).' }
        if (-not (Confirm-Action 'Install WSL2, Docker Desktop, VS Code and Git?')) { return }

        Write-Step 'WSL2'
        if (Test-NativeOk { wsl --status }) { Write-Host 'WSL2 already installed.' } else { wsl --install }

        foreach ($id in 'Docker.DockerDesktop', 'Microsoft.VisualStudioCode', 'Git.Git') {
            Write-Step $id
            winget install -e --id $id --accept-package-agreements --accept-source-agreements
        }

        Write-Step 'Dev Containers extension'
        if (Test-Tool 'code') {
            code --install-extension ms-vscode-remote.remote-containers
        } else {
            Write-Host 'Open a new PowerShell window after restarting and run:' -ForegroundColor Yellow
            Write-Host '  code --install-extension ms-vscode-remote.remote-containers'
        }

        Write-Host ''
        Write-Host 'Done. Restart your computer, start Docker Desktop, then run: .\sihatkita.ps1 check' -ForegroundColor Green
    }

    'check' {
        Write-Step 'Tools'
        foreach ($tool in 'docker', 'git', 'code', 'wsl') {
            if (Test-Tool $tool) { Write-Host "  [ok]      $tool" -ForegroundColor Green }
            else { Write-Host "  [missing] $tool" -ForegroundColor Red }
        }

        Write-Step 'Docker'
        if (Test-Tool 'docker') {
            docker --version
            docker compose version
            if (Test-NativeOk { docker info }) { Write-Host '  Docker Desktop is running.' -ForegroundColor Green }
            else { Write-Host '  Docker Desktop is NOT running. Start it first.' -ForegroundColor Red }
        }

        Write-Step 'Project'
        if (Test-ProjectExists) { Write-Host "  [ok]      $Project solution found" -ForegroundColor Green }
        else { Write-Host "  [missing] $Project solution (run: .\sihatkita.ps1 init)" -ForegroundColor Yellow }
        if (Test-Path '.env') { Write-Host '  [ok]      .env' -ForegroundColor Green }
        else { Write-Host '  [missing] .env (run: .\sihatkita.ps1 env)' -ForegroundColor Yellow }
    }

    'init' {
        Assert-Docker
        if (Test-ProjectExists) { throw "$Project already exists. Nothing to do." }

        Write-Step 'Creating the Razor Pages project inside the container (first run downloads images)'
        Invoke-InDev 'dotnet new sln -n SihatKita && dotnet new webapp -n SihatKita -o SihatKita && dotnet sln add SihatKita/SihatKita.csproj && dotnet add SihatKita package Npgsql.EntityFrameworkCore.PostgreSQL --version 10.* && dotnet add SihatKita package Microsoft.EntityFrameworkCore.Design --version 10.* && dotnet new gitignore && echo .env >> .gitignore'

        Write-Host ''
        Write-Host 'Project created.' -ForegroundColor Green
        Write-Host 'Next: add the database code to SihatKita/Program.cs (Instructions.md, section 1.3 steps 4-5).'
    }

    'open' {
        if (-not (Test-Tool 'code')) { throw 'VS Code is not installed. Run: .\sihatkita.ps1 install' }
        code .
        Write-Host 'In VS Code: press F1 and choose "Dev Containers: Reopen in Container".' -ForegroundColor Yellow
    }

    'env' {
        if (Test-Path '.env') { Write-Host '.env already exists.' } else { [void](Initialize-Env) }
    }

    'up' {
        Assert-Docker
        if (-not (Test-ProjectExists)) { throw "No $Project project yet. Run: .\sihatkita.ps1 init" }
        if (-not (Initialize-Env)) { return }

        Write-Step 'Building and starting app, database and Adminer'
        docker compose up --build -d
        Assert-LastExit

        Write-Host ''
        Write-Host 'Running:' -ForegroundColor Green
        Write-Host '  App      http://localhost:8080'
        Write-Host '  Adminer  http://localhost:8081  (server: db, user: sihat, password: DB_PASSWORD from .env)'
        Write-Host 'Logs: .\sihatkita.ps1 logs    Stop: .\sihatkita.ps1 down'
    }

    'down' {
        Assert-Docker
        docker compose down
        Assert-LastExit
    }

    'logs' {
        Assert-Docker
        docker compose logs -f app
    }

    'status' {
        Assert-Docker
        Write-Step 'Production-like setup'
        docker compose ps
        Write-Step 'Dev container setup'
        docker compose -f $DevCompose ps
    }

    'migrate' {
        Assert-Docker
        if (-not (Test-ProjectExists)) { throw "No $Project project yet. Run: .\sihatkita.ps1 init" }
        if ($Name -notmatch '^[A-Za-z][A-Za-z0-9_]*$') { throw 'Give a migration name, e.g. .\sihatkita.ps1 migrate AddEquipmentLoans' }

        Write-Step "Adding migration $Name and updating the dev database"
        Invoke-InDev ('export PATH=$PATH:$HOME/.dotnet/tools && (dotnet tool install --global dotnet-ef > /dev/null 2>&1 || true) && dotnet ef migrations add ' + $Name + ' --project SihatKita && dotnet ef database update --project SihatKita')
        Write-Host "Migration $Name added. Commit the new files in SihatKita/Migrations." -ForegroundColor Green
    }

    'reset' {
        Assert-Docker
        if (-not (Confirm-Action 'Delete the production-like database and ALL its local data?')) { return }
        docker compose down -v
        Assert-LastExit
    }

    'reset-dev' {
        Assert-Docker
        if (-not (Confirm-Action 'Delete the dev container database and ALL its local data? (Close VS Code first.)')) { return }
        docker compose -f $DevCompose down -v
        Assert-LastExit
    }
}
