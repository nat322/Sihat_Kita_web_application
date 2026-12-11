[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('help', 'install', 'login', 'setup', 'cicd', 'deploy', 'urls', 'secret', 'stop-db', 'start-db')]
    [string]$Command = 'help',

    [Parameter(Position = 1)]
    [string]$Target,

    [string]$Region = 'asia-southeast1'
)

$ErrorActionPreference = 'Stop'
Set-Location -Path $PSScriptRoot

$Repo = 'sihatkita'
$Instance = 'sihatkita-db'
$DbUser = 'sihat'
$ServiceAccountName = 'sihatkita-run'
$DeployerName = 'github-deployer'
$PoolName = 'github'
$ProviderName = 'github-actions'
$Workflow = '.github/workflows/deploy.yml'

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

function Get-NativeValue([scriptblock]$Block) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $value = & $Block 2> $null
        if ($LASTEXITCODE -ne 0) { return '' }
        "$value".Trim()
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Invoke-WithRetry([string]$What, [scriptblock]$Block) {
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        if (Test-NativeOk $Block) {
            Write-Host "  $What"
            return
        }
        Write-Host "  Waiting for Google Cloud to be ready ($attempt/6)..."
        Start-Sleep -Seconds 10
    }
    & $Block
    throw "Failed: $What. See the error above."
}

function Assert-Gcloud {
    if (-not (Test-Tool 'gcloud')) { throw 'Google Cloud CLI is not installed. Run: .\sihatkita-cloud.ps1 install' }
}

function Get-Project {
    $project = Get-NativeValue { gcloud config get-value project }
    if (-not $project) { throw 'No Google Cloud project selected. Run: .\sihatkita-cloud.ps1 login' }
    $project
}

function Read-Secret([string]$Prompt) {
    $secure = Read-Host -Prompt $Prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function New-Password {
    $chars = [char[]](48..57 + 65..90 + 97..122)
    -join (1..28 | ForEach-Object { $chars | Get-Random })
}

function Test-Secret([string]$Name) {
    Test-NativeOk { gcloud secrets describe $Name }
}

function Set-Secret([string]$Name, [string]$Value) {
    if (-not (Test-Secret $Name)) {
        gcloud secrets create $Name --replication-policy=automatic --quiet
        Assert-LastExit
    }
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($tmp, $Value, (New-Object Text.UTF8Encoding($false)))
        gcloud secrets versions add $Name "--data-file=$tmp" --quiet
        Assert-LastExit
    } finally {
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Show-Help {
    Write-Host @'
SihatKita Google Cloud helper

Usage:  .\sihatkita-cloud.ps1 <command> [target]

  install          Install the Google Cloud CLI (gcloud)
  login            Sign in and choose the Google Cloud project
  setup            One-time setup: APIs, image registry, Cloud SQL, databases,
                   secrets (asks for the DeepSeek API key) and the service account
  cicd             One-time: let GitHub Actions deploy (no keys stored) and
                   fill in .github/workflows/deploy.yml
  deploy staging   Build the Docker image, push it and deploy the staging site
  deploy prod      Same, for the production site
  urls             Show both website addresses
  secret NAME      Replace a secret's value, e.g. secret deepseek-api-key
  stop-db          Stop Cloud SQL to save money (sites stop working)
  start-db         Start Cloud SQL again

Region: asia-southeast1 (Singapore). Change with -Region if needed.
'@
}

switch ($Command) {
    'help' {
        Show-Help
    }

    'install' {
        if (-not (Test-Tool 'winget')) { throw 'winget is missing. Update "App Installer" from the Microsoft Store, then try again.' }
        winget install -e --id Google.CloudSDK --accept-package-agreements --accept-source-agreements
        Write-Host 'Done. Open a NEW PowerShell window, then run: .\sihatkita-cloud.ps1 login' -ForegroundColor Green
    }

    'login' {
        Assert-Gcloud
        gcloud auth login
        Assert-LastExit
        $project = Read-Host 'Google Cloud project ID (from the console, e.g. sihatkita-123456)'
        gcloud config set project $project
        Assert-LastExit
        gcloud config set run/region $Region
        Assert-LastExit
        Write-Host "Using project $project in $Region." -ForegroundColor Green
    }

    'setup' {
        Assert-Gcloud
        $project = Get-Project
        $connection = "${project}:${Region}:${Instance}"
        $serviceAccount = "$ServiceAccountName@$project.iam.gserviceaccount.com"

        Write-Step "Checking billing for $project"
        $billing = Get-NativeValue { gcloud billing projects describe $project '--format=value(billingEnabled)' }
        if ($billing -eq 'False') { throw 'Billing is not enabled. In the console: Billing > Link a billing account (free trial or your AI Pro credits), then run setup again.' }
        if (-not $billing) { Write-Host 'Could not check billing automatically. Make sure a billing account is linked, or the next steps will fail.' -ForegroundColor Yellow }

        Write-Step 'Enabling APIs (Cloud Run, Cloud SQL, Artifact Registry, Secret Manager, IAM)'
        gcloud services enable run.googleapis.com sqladmin.googleapis.com artifactregistry.googleapis.com secretmanager.googleapis.com iam.googleapis.com
        Assert-LastExit

        Write-Step 'Docker image registry'
        if (Test-NativeOk { gcloud artifacts repositories describe $Repo --location $Region }) {
            Write-Host 'Already exists.'
        } else {
            gcloud artifacts repositories create $Repo --repository-format=docker --location $Region --quiet
            Assert-LastExit
        }

        Write-Step 'Cloud SQL PostgreSQL instance (first time takes 5-10 minutes)'
        if (Test-NativeOk { gcloud sql instances describe $Instance }) {
            Write-Host 'Already exists.'
        } else {
            gcloud sql instances create $Instance --database-version=POSTGRES_17 --edition=ENTERPRISE --tier=db-f1-micro --region $Region --storage-size=10 --availability-type=zonal --quiet
            Assert-LastExit
        }

        Write-Step 'Databases: sihatkita_staging and sihatkita_prod'
        foreach ($db in 'sihatkita_staging', 'sihatkita_prod') {
            if (Test-NativeOk { gcloud sql databases describe $db --instance $Instance }) {
                Write-Host "$db already exists."
            } else {
                gcloud sql databases create $db --instance $Instance --quiet
                Assert-LastExit
            }
        }

        Write-Step "Database user $DbUser (password is generated once and kept in Secret Manager)"
        $password = Get-NativeValue { gcloud secrets versions access latest --secret=db-password }
        if (-not $password) { $password = New-Password }
        if (Test-NativeOk { gcloud sql users describe $DbUser --instance $Instance }) {
            gcloud sql users set-password $DbUser --instance $Instance "--password=$password" --quiet
        } else {
            gcloud sql users create $DbUser --instance $Instance "--password=$password" --quiet
        }
        Assert-LastExit

        Write-Step 'Secrets'
        Set-Secret 'db-password' $password
        Set-Secret 'db-conn-staging' "Host=/cloudsql/$connection;Database=sihatkita_staging;Username=$DbUser;Password=$password"
        Set-Secret 'db-conn-prod' "Host=/cloudsql/$connection;Database=sihatkita_prod;Username=$DbUser;Password=$password"

        if (Test-Secret 'deepseek-api-key') {
            Write-Host 'deepseek-api-key already exists. Change it with: .\sihatkita-cloud.ps1 secret deepseek-api-key'
        } else {
            $key = Read-Secret 'DeepSeek API key (hidden: paste with RIGHT-CLICK, then Enter; Enter alone skips)'
            if ($key) { Set-Secret 'deepseek-api-key' $key }
            else { Write-Host 'Skipped. Add it later with: .\sihatkita-cloud.ps1 secret deepseek-api-key' -ForegroundColor Yellow }
        }

        Write-Step "Service account $ServiceAccountName (lets the sites read secrets and reach Cloud SQL)"
        if (-not (Test-NativeOk { gcloud iam service-accounts describe $serviceAccount })) {
            gcloud iam service-accounts create $ServiceAccountName --display-name 'SihatKita Cloud Run' --quiet
            Assert-LastExit
        }
        foreach ($role in 'roles/cloudsql.client', 'roles/secretmanager.secretAccessor') {
            Invoke-WithRetry "Granted $role" { gcloud projects add-iam-policy-binding $project --member "serviceAccount:$serviceAccount" --role $role --condition=None --quiet }
        }

        Write-Host ''
        Write-Host 'Setup complete. Next: .\sihatkita-cloud.ps1 deploy staging' -ForegroundColor Green
    }

    'cicd' {
        Assert-Gcloud
        $project = Get-Project
        $projectNumber = Get-NativeValue { gcloud projects describe $project '--format=value(projectNumber)' }
        if (-not $projectNumber) { throw 'Could not read the project number. Run: .\sihatkita-cloud.ps1 login' }

        $remote = Get-NativeValue { git remote get-url origin }
        if ($remote -notmatch 'github\.com[:/](?<repo>[^/]+/[^/]+?)(\.git)?$') { throw "Could not read the GitHub repo from git remote: $remote" }
        $repo = $Matches['repo']
        if (-not (Test-Path $Workflow)) { throw "$Workflow is missing. Add the workflow files first." }

        $deployer = "$DeployerName@$project.iam.gserviceaccount.com"
        $runtime = "$ServiceAccountName@$project.iam.gserviceaccount.com"
        $provider = "projects/$projectNumber/locations/global/workloadIdentityPools/$PoolName/providers/$ProviderName"
        $principal = "principalSet://iam.googleapis.com/projects/$projectNumber/locations/global/workloadIdentityPools/$PoolName/attribute.repository/$repo"

        Write-Step 'Enabling APIs (IAM Credentials, Security Token Service)'
        gcloud services enable iamcredentials.googleapis.com sts.googleapis.com
        Assert-LastExit

        Write-Step 'Workload identity pool'
        if (Test-NativeOk { gcloud iam workload-identity-pools describe $PoolName --location=global }) {
            Write-Host 'Already exists.'
        } else {
            gcloud iam workload-identity-pools create $PoolName --location=global --display-name='GitHub Actions' --quiet
            Assert-LastExit
        }

        Write-Step "GitHub provider (only $repo may sign in)"
        $flags = [IO.Path]::GetTempFileName()
        try {
            $yaml = "--issuer-uri: https://token.actions.githubusercontent.com`n" +
                    "--attribute-mapping: google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref`n" +
                    "--attribute-condition: `"assertion.repository=='$repo'`"`n"
            [IO.File]::WriteAllText($flags, $yaml, (New-Object Text.UTF8Encoding($false)))
            if (Test-NativeOk { gcloud iam workload-identity-pools providers describe $ProviderName --location=global --workload-identity-pool=$PoolName }) {
                gcloud iam workload-identity-pools providers update-oidc $ProviderName --location=global --workload-identity-pool=$PoolName "--flags-file=$flags" --quiet
            } else {
                gcloud iam workload-identity-pools providers create-oidc $ProviderName --location=global --workload-identity-pool=$PoolName "--flags-file=$flags" --quiet
            }
            Assert-LastExit
        } finally {
            Remove-Item $flags -Force -ErrorAction SilentlyContinue
        }

        Write-Step "Deployer service account $DeployerName"
        if (-not (Test-NativeOk { gcloud iam service-accounts describe $deployer })) {
            gcloud iam service-accounts create $DeployerName --display-name 'GitHub Actions deployer' --quiet
            Assert-LastExit
        }
        foreach ($role in 'roles/run.admin', 'roles/artifactregistry.writer', 'roles/secretmanager.viewer') {
            Invoke-WithRetry "Granted $role" { gcloud projects add-iam-policy-binding $project --member "serviceAccount:$deployer" --role $role --condition=None --quiet }
        }
        Invoke-WithRetry "Deployer may run the sites as $ServiceAccountName" { gcloud iam service-accounts add-iam-policy-binding $runtime --member "serviceAccount:$deployer" --role roles/iam.serviceAccountUser --quiet }
        Invoke-WithRetry "GitHub repo $repo may act as $DeployerName" { gcloud iam service-accounts add-iam-policy-binding $deployer --member $principal --role roles/iam.workloadIdentityUser --quiet }

        Write-Step "Filling in $Workflow"
        $text = [IO.File]::ReadAllText((Resolve-Path $Workflow))
        $text = $text -replace '(?m)^(\s*PROJECT_ID:).*$', "`$1 $project"
        $text = $text -replace '(?m)^(\s*REGION:).*$', "`$1 $Region"
        $text = $text -replace '(?m)^(\s*WIF_PROVIDER:).*$', "`$1 $provider"
        $text = $text -replace '(?m)^(\s*DEPLOYER_SA:).*$', "`$1 $deployer"
        [IO.File]::WriteAllText((Resolve-Path $Workflow), $text, (New-Object Text.UTF8Encoding($false)))

        Write-Host ''
        Write-Host 'CI/CD connected. Commit and push the workflow files:' -ForegroundColor Green
        Write-Host '  git add .github sihatkita-cloud.ps1'
        Write-Host '  git commit -m "Add CI/CD with GitHub Actions"'
        Write-Host '  git push'
    }

    'deploy' {
        Assert-Gcloud
        if ($Target -notin 'staging', 'prod') { throw 'Choose a target: .\sihatkita-cloud.ps1 deploy staging   (or prod)' }
        if (-not (Test-Tool 'docker')) { throw 'Docker is not installed.' }
        if (-not (Test-NativeOk { docker info })) { throw 'Docker Desktop is not running. Start it first.' }
        if (-not ((Test-Path 'SihatKita.sln') -or (Test-Path 'SihatKita.slnx'))) { throw 'No SihatKita project found in this folder.' }

        $project = Get-Project
        $connection = "${project}:${Region}:${Instance}"
        $serviceAccount = "$ServiceAccountName@$project.iam.gserviceaccount.com"
        $service = "sihatkita-$Target"
        $image = "$Region-docker.pkg.dev/$project/$Repo/sihatkita:$Target-$(Get-Date -Format 'yyyyMMdd-HHmm')"
        $environment = if ($Target -eq 'prod') { 'Production' } else { 'Staging' }

        $secrets = "ConnectionStrings__Default=db-conn-${Target}:latest"
        if (Test-Secret 'deepseek-api-key') { $secrets += ',DeepSeek__ApiKey=deepseek-api-key:latest' }
        else { Write-Host 'No deepseek-api-key secret yet: the AI Meal Analyzer will not work on this deploy.' -ForegroundColor Yellow }

        Write-Step 'Building the Docker image'
        gcloud auth configure-docker "$Region-docker.pkg.dev" --quiet
        Assert-LastExit
        docker build --platform linux/amd64 -t $image .
        Assert-LastExit

        Write-Step 'Pushing the image to Artifact Registry'
        docker push $image
        Assert-LastExit

        Write-Step "Deploying $service to Cloud Run"
        gcloud run deploy $service `
            --image $image `
            --region $Region `
            --service-account $serviceAccount `
            --add-cloudsql-instances $connection `
            --set-secrets $secrets `
            --set-env-vars "ASPNETCORE_ENVIRONMENT=$environment" `
            --allow-unauthenticated `
            --memory 512Mi `
            --max-instances 2 `
            --quiet
        Assert-LastExit

        $url = Get-NativeValue { gcloud run services describe $service --region $Region '--format=value(status.url)' }
        Write-Host ''
        Write-Host "$service is live: $url" -ForegroundColor Green
    }

    'urls' {
        Assert-Gcloud
        foreach ($service in 'sihatkita-staging', 'sihatkita-prod') {
            $url = Get-NativeValue { gcloud run services describe $service --region $Region '--format=value(status.url)' }
            if (-not $url) { $url = '(not deployed yet)' }
            Write-Host ("{0,-20} {1}" -f $service, $url)
        }
    }

    'secret' {
        Assert-Gcloud
        if (-not $Target) { throw 'Name the secret, e.g. .\sihatkita-cloud.ps1 secret deepseek-api-key' }
        $value = Read-Secret "New value for $Target (hidden: paste with RIGHT-CLICK, then Enter)"
        if (-not $value) { throw 'Empty value. Nothing changed.' }
        Set-Secret $Target $value
        Write-Host "Saved. Redeploy so the sites pick it up: .\sihatkita-cloud.ps1 deploy staging" -ForegroundColor Green
    }

    'stop-db' {
        Assert-Gcloud
        gcloud sql instances patch $Instance --activation-policy=NEVER --quiet
        Assert-LastExit
        Write-Host 'Cloud SQL stopped. Both sites will show errors until: .\sihatkita-cloud.ps1 start-db' -ForegroundColor Yellow
    }

    'start-db' {
        Assert-Gcloud
        gcloud sql instances patch $Instance --activation-policy=ALWAYS --quiet
        Assert-LastExit
        Write-Host 'Cloud SQL started.' -ForegroundColor Green
    }
}
