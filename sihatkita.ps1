[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('help', 'setup', 'check', 'open', 'up', 'down', 'logs', 'status', 'migrate', 'reset', 'reset-dev')]
    [string]$Command = 'help',

    [Parameter(Position = 1)]
    [string]$Name,

    [switch]$InstallOnly
)

$ErrorActionPreference = 'Stop'
Set-Location -Path $PSScriptRoot

$DevCompose = '.devcontainer/docker-compose.yml'
$Project = 'SihatKita'
$DockerExe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
$Tools = [ordered]@{
    git    = 'Git.Git'
    docker = 'Docker.DockerDesktop'
    code   = 'Microsoft.VisualStudioCode'
}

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

function Confirm-Action([string]$Question) {
    (Read-Host "$Question [y/N]") -match '^(y|yes)$'
}

function Test-Admin {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Update-SessionPath {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Test-ProjectExists {
    (Test-Path "$Project.sln") -or (Test-Path "$Project.slnx")
}

function Test-DockerRunning {
    (Test-Tool 'docker') -and (Test-NativeOk { docker info })
}

function Assert-Docker {
    if (-not (Test-Tool 'docker')) { throw 'Docker is not installed. Run: .\sihatkita.ps1 setup' }
    if (-not (Test-DockerRunning)) { throw 'Docker Desktop is not running. Start it and wait until it says Engine running.' }
}

function Start-DockerDesktop {
    if (Test-DockerRunning) { return }
    if (-not (Test-Path $DockerExe)) { throw 'Docker Desktop is not installed. Run: .\sihatkita.ps1 setup' }
    Write-Host 'Starting Docker Desktop (first start can take a minute; accept the terms if asked)...'
    Start-Process $DockerExe
    for ($i = 0; $i -lt 36; $i++) {
        Start-Sleep -Seconds 5
        if (Test-DockerRunning) { Write-Host 'Docker is running.' -ForegroundColor Green; return }
    }
    throw 'Docker Desktop did not start within 3 minutes. Open it manually, wait for "Engine running", then run setup again.'
}

function New-LocalPassword {
    $chars = [char[]](48..57 + 65..90 + 97..122)
    -join (1..20 | ForEach-Object { $chars | Get-Random })
}

function Initialize-Env {
    if (Test-Path '.env') { return }
    $text = (Get-Content '.env.example' -Raw) -replace '(?m)^DB_PASSWORD=.*$', "DB_PASSWORD=$(New-LocalPassword)"
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.env'), $text, (New-Object Text.UTF8Encoding($false)))
    Write-Host 'Created .env with a random local database password.' -ForegroundColor Green
}

function Install-Missing {
    $missing = @($Tools.Keys | Where-Object { -not (Test-Tool $_) })
    $needWsl = -not (Test-NativeOk { wsl --status })
    if (-not $missing -and -not $needWsl) { return $false }

    if (-not (Test-Tool 'winget')) { throw 'winget is missing. Update "App Installer" from the Microsoft Store, then run setup again.' }

    if (-not (Test-Admin)) {
        Write-Host 'Some tools are missing. A new Administrator window will open to install them (click Yes).' -ForegroundColor Yellow
        Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" setup -InstallOnly"
        exit
    }

    if ($needWsl) {
        Write-Step 'Installing WSL2'
        wsl --install --no-distribution | Out-Host
    }
    foreach ($tool in $missing) {
        Write-Step "Installing $tool"
        winget install -e --id $Tools[$tool] --accept-package-agreements --accept-source-agreements | Out-Host
    }
    Update-SessionPath
    return $true
}

function Show-Help {
    Write-Host @'
SihatKita helper

Usage:  .\sihatkita.ps1 <command> [name]

  setup       Everything for a new laptop: installs missing tools, starts Docker,
              creates .env, downloads the dev images and opens VS Code
  check       Show what is installed and running
  open        Open the project in VS Code (then: Reopen in Container)
  up          Run the app like production on http://localhost:8080
  down        Stop it
  logs        Follow the app's logs
  status      List running containers
  migrate X   Add database migration X and apply it, e.g. migrate AddEquipment
  reset       Delete the local production-like database (asks first)
  reset-dev   Delete the dev container database (asks first)
'@
}

switch ($Command) {
    'help' { Show-Help }

    'setup' {
        Write-Step 'Checking tools (WSL2, Git, Docker Desktop, VS Code)'
        $installed = Install-Missing
        if ($InstallOnly) {
            Write-Host ''
            Write-Host 'Install finished. RESTART your PC, then open a normal PowerShell in the project folder and run:' -ForegroundColor Green
            Write-Host '  .\sihatkita.ps1 setup'
            Read-Host 'Press Enter to close'
            return
        }
        if ($installed) {
            Write-Host 'Restart your PC, then run .\sihatkita.ps1 setup again.' -ForegroundColor Yellow
            return
        }
        Write-Host 'All tools installed.' -ForegroundColor Green

        Write-Step 'VS Code extensions'
        $extensions = @(code --list-extensions)
        foreach ($ext in 'ms-vscode-remote.remote-containers', 'ms-dotnettools.csdevkit') {
            if ($extensions -contains $ext) { Write-Host "  $ext already installed" }
            else { code --install-extension $ext | Out-Null; Write-Host "  Installed $ext" }
        }

        Write-Step 'Docker Desktop'
        Start-DockerDesktop

        Write-Step 'Local settings (.env)'
        Initialize-Env

        Write-Step 'Downloading the dev container images (first time only, a few minutes)'
        docker compose -f $DevCompose pull
        Assert-LastExit

        Write-Step 'Opening VS Code'
        code .
        Write-Host ''
        Write-Host 'Setup complete.' -ForegroundColor Green
        Write-Host 'In VS Code, click "Reopen in Container" in the pop-up (or F1 > Dev Containers: Reopen in Container).'
    }

    'check' {
        Write-Step 'Tools'
        $wsl = Test-NativeOk { wsl --status }
        Write-Host ("  {0,-10} {1}" -f $(if ($wsl) { '[ok]' } else { '[missing]' }), 'wsl')
        foreach ($tool in $Tools.Keys) {
            Write-Host ("  {0,-10} {1}" -f $(if (Test-Tool $tool) { '[ok]' } else { '[missing]' }), $tool)
        }
        Write-Step 'Docker'
        if (Test-DockerRunning) { Write-Host '  Docker Desktop is running.' -ForegroundColor Green }
        else { Write-Host '  Docker Desktop is NOT running.' -ForegroundColor Red }
        Write-Step 'Project'
        Write-Host ("  {0,-10} {1}" -f $(if (Test-ProjectExists) { '[ok]' } else { '[missing]' }), "$Project solution")
        Write-Host ("  {0,-10} {1}" -f $(if (Test-Path '.env') { '[ok]' } else { '[missing]' }), '.env (run setup)')
    }

    'open' {
        if (-not (Test-Tool 'code')) { throw 'VS Code is not installed. Run: .\sihatkita.ps1 setup' }
        code .
        Write-Host 'In VS Code: click "Reopen in Container" (or F1 > Dev Containers: Reopen in Container).' -ForegroundColor Yellow
    }

    'up' {
        Start-DockerDesktop
        Initialize-Env
        Write-Step 'Building and starting app, database and Adminer'
        docker compose up --build -d
        Assert-LastExit
        Write-Host ''
        Write-Host 'Running:' -ForegroundColor Green
        Write-Host '  App      http://localhost:8080'
        Write-Host '  Adminer  http://localhost:8081  (server: db, user: sihat, password: DB_PASSWORD in .env)'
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
        if ($Name -notmatch '^[A-Za-z][A-Za-z0-9_]*$') { throw 'Give a migration name, e.g. .\sihatkita.ps1 migrate AddEquipment' }
        Write-Step "Adding migration $Name and updating the dev database"
        docker compose -f $DevCompose run --rm --user vscode --workdir /workspace dev bash -lc ('export PATH=$PATH:$HOME/.dotnet/tools && (dotnet tool install --global dotnet-ef > /dev/null 2>&1 || true) && dotnet ef migrations add ' + $Name + ' --project SihatKita && dotnet ef database update --project SihatKita')
        Assert-LastExit
        Write-Host "Migration $Name added. Commit the new files in SihatKita/Migrations." -ForegroundColor Green
    }

    'reset' {
        Assert-Docker
        if (-not (Confirm-Action 'Delete the local production-like database and ALL its data?')) { return }
        docker compose down -v
        Assert-LastExit
    }

    'reset-dev' {
        Assert-Docker
        if (-not (Confirm-Action 'Delete the dev container database and ALL its data? (Close VS Code first.)')) { return }
        docker compose -f $DevCompose down -v
        Assert-LastExit
    }
}
