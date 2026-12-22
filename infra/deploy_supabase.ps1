# SkyPatch 1-Command Supabase Deployment Script
# Usage:
#   .\infra\deploy_supabase.ps1 -ProjectRef YOUR_PROJECT_REF
#
# Prerequisites:
#   1. Create a free Supabase project at https://supabase.com/dashboard
#   2. Fill in infra\.env with your Cloudflare R2 credentials (Ed25519 keys are already generated!)
#   3. Run `npx supabase login` once beforehand

param(
  [Parameter(Mandatory = $true)]
  [string]$ProjectRef,
  [switch]$SkipDbPush,
  [switch]$SkipSecrets
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$EnvFile = Join-Path $PSScriptRoot ".env"

if (-not (Test-Path $EnvFile)) {
  throw "Missing $EnvFile. Copy infra/.env.example to infra/.env first."
}

Push-Location $RepoRoot
try {
  Write-Host "1/4 Linking Supabase project $ProjectRef..." -ForegroundColor Cyan
  npx supabase link --project-ref $ProjectRef

  if (-not $SkipDbPush) {
    Write-Host "2/4 Pushing PostgreSQL schema migration..." -ForegroundColor Cyan
    npx supabase db push
  } else {
    Write-Host "2/4 Skipping db push (apply SQL via Supabase SQL Editor)." -ForegroundColor Yellow
  }

  if (-not $SkipSecrets) {
    Write-Host "3/4 Uploading Edge Function secrets from infra/.env..." -ForegroundColor Cyan
    $secretArgs = @()
    Get-Content $EnvFile | ForEach-Object {
      $line = $_.Trim()
      if ($line -and -not $line.StartsWith("#") -and $line.Contains("=")) {
        $idx = $line.IndexOf("=")
        $key = $line.Substring(0, $idx).Trim()
        $val = $line.Substring($idx + 1).Trim()
        if ($key -match "^(SKYPATCH_|R2_)" -and $val -and -not $val.StartsWith("YOUR_")) {
          $secretArgs += "$key=$val"
        }
      }
    }
    if ($secretArgs.Count -gt 0) {
      npx supabase secrets set @secretArgs
    }
  } else {
    Write-Host "3/4 Skipping secrets upload." -ForegroundColor Yellow
  }

  Write-Host "4/4 Deploying Edge Functions (sign-release, sync, telemetry, billing-webhook) via cloud API (no Docker)..." -ForegroundColor Cyan
  npx supabase functions deploy sign-release --use-api
  npx supabase functions deploy sync --no-verify-jwt --use-api
  npx supabase functions deploy telemetry --no-verify-jwt --use-api
  npx supabase functions deploy billing-webhook --no-verify-jwt --use-api

  Write-Host "`nSkyPatch backend deployed to https://$ProjectRef.supabase.co" -ForegroundColor Green
} finally {
  Pop-Location
}
