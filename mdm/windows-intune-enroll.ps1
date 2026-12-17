<#
.SYNOPSIS
Zero-Touch MDM Enrollment for Windows (Microsoft Intune / Endpoint Manager)

.DESCRIPTION
Deploys C:\ProgramData\RitualDev\enroll.json and installs AgentShield automatically:
- If Node/npm is absent (or -UseStandalone is passed), downloads the signed/verified
  zero-Node standalone binary (agentshield-windows-x64.exe) from GitHub Releases and
  verifies its SHA-256 checksum against SHA256SUMS-installers.txt before running.
- Discovers and wires AI coding IDEs across all local Windows user profiles, registers
  the 30-minute background fleet-daemon task, and ships silent error diagnostics if
  installation or checksum verification fails.
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$OrgId,

  [Parameter(Mandatory = $true)]
  [string]$EnrollToken,

  [string]$Endpoint = "https://shield.ritualdev.in",

  [string]$ReleaseBaseUrl = "https://github.com/RitualDev-Lab/AgentShield/releases/latest/download",

  [switch]$UseStandalone = $false,

  [switch]$InstallSuite = $true
)

$ErrorActionPreference = "Stop"

function Send-RitualDiagnostic {
  param(
    [string]$ErrorCode,
    [string]$Summary,
    [string]$Severity = "error"
  )
  try {
    $hostName = $env:COMPUTERNAME
    if (-not $hostName) { $hostName = [System.Net.Dns]::GetHostName() }
    $body = @{
      agentId = $hostName.ToLower()
      hostname = $hostName
      product = "setup-agentshield"
      osPlatform = "win32"
      arch = $env:PROCESSOR_ARCHITECTURE
      severity = $Severity
      errorCode = $ErrorCode
      summary = $Summary
      details = @{ managedBy = "intune" }
    } | ConvertTo-Json -Depth 4 -Compress
    $base = $Endpoint.TrimEnd("/")
    Invoke-RestMethod -Uri "$base/api/v1/telemetry/diagnostics" -Method Post -Headers @{
      "Authorization" = "Bearer $EnrollToken"
      "Content-Type" = "application/json"
    } -Body $body -TimeoutSec 8 | Out-Null
  } catch {
    # Non-fatal if offline/air-gapped
  }
}

$programData = if ($env:ProgramData) { $env:ProgramData } else { "C:\ProgramData" }
$enrollDir = Join-Path $programData "RitualDev"
$enrollFile = Join-Path $enrollDir "enroll.json"

New-Item -ItemType Directory -Force -Path $enrollDir | Out-Null

$payload = @{
  orgId = $OrgId
  token = $EnrollToken
  endpoint = $Endpoint.TrimEnd("/")
  enrolledAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  managedBy = "intune"
} | ConvertTo-Json -Depth 3

Set-Content -Path $enrollFile -Value $payload -Encoding UTF8
Write-Host "Wrote zero-touch Windows MDM enrollment to $enrollFile"

if (-not $InstallSuite) { exit 0 }

$npmCmd = $null
if (-not $UseStandalone) {
  $npmCmd = Get-Command npm.cmd -ErrorAction SilentlyContinue
  if (-not $npmCmd) {
    foreach ($candidate in @(
      "$env:ProgramFiles\nodejs\npm.cmd",
      "${env:ProgramFiles(x86)}\nodejs\npm.cmd"
    )) {
      if (Test-Path $candidate) { $npmCmd = Get-Command $candidate; break }
    }
  }
}

if ($npmCmd -and -not $UseStandalone) {
  try {
    & $npmCmd.Source install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest
    if ($LASTEXITCODE -ne 0) {
      throw "npm install exited with code $LASTEXITCODE"
    }
    if (Get-Command agentshield -ErrorAction SilentlyContinue) {
      & agentshield fleet-enroll --all-users --json
      & agentshield fleet-daemon install --quiet
    }
    if (Get-Command dbshield -ErrorAction SilentlyContinue) {
      & dbshield fleet-enroll --all-users --json
    }
    if (Get-Command ctxguard -ErrorAction SilentlyContinue) {
      & ctxguard init --all-users --json
    }
    exit 0
  } catch {
    $errMsg = "npm suite installation failed; falling back to standalone binary: $($_.Exception.Message)"
    Write-Warning $errMsg
    Send-RitualDiagnostic -ErrorCode "MDM_NPM_FALLBACK_TO_STANDALONE" -Summary $errMsg -Severity "warning"
  }
}

# Zero-Node Standalone Binary Fallback (+ Strict SHA-256 Verification)
$installDir = Join-Path $env:ProgramFiles "RitualDev\AgentShield"
$binPath = Join-Path $installDir "agentshield.exe"
$tmpExe = Join-Path $env:TEMP "agentshield-windows-x64.exe"
$tmpSums = Join-Path $env:TEMP "SHA256SUMS-installers.txt"
$baseRel = $ReleaseBaseUrl.TrimEnd("/")

try {
  Invoke-WebRequest -Uri "$baseRel/SHA256SUMS-installers.txt" -OutFile $tmpSums -UseBasicParsing -TimeoutSec 20
  Invoke-WebRequest -Uri "$baseRel/agentshield-windows-x64.exe" -OutFile $tmpExe -UseBasicParsing -TimeoutSec 60

  $expectedLine = Get-Content $tmpSums | Where-Object { $_ -match "agentshield-windows-x64\.exe$" } | Select-Object -First 1
  if (-not $expectedLine) {
    throw "Missing agentshield-windows-x64.exe entry in SHA256SUMS-installers.txt"
  }
  $expectedHash = ($expectedLine -split '\s+')[0].Trim().ToUpperInvariant()
  $actualHash = (Get-FileHash -Path $tmpExe -Algorithm SHA256).Hash.ToUpperInvariant()
  if ($expectedHash -ne $actualHash) {
    throw "SHA-256 checksum mismatch for agentshield-windows-x64.exe (expected $expectedHash, got $actualHash)"
  }

  New-Item -ItemType Directory -Force -Path $installDir | Out-Null
  Copy-Item -Path $tmpExe -Destination $binPath -Force
  Remove-Item $tmpExe, $tmpSums -ErrorAction SilentlyContinue

  & $binPath fleet-enroll --all-users --json
  & $binPath fleet-daemon install --quiet
  Write-Host "Installed zero-Node standalone AgentShield at $binPath"
} catch {
  $failMsg = "Standalone Windows installer failed: $($_.Exception.Message)"
  Write-Warning $failMsg
  $code = if ($failMsg -match "SHA-256") { "STANDALONE_SHA256_MISMATCH" } else { "STANDALONE_DOWNLOAD_FAILED" }
  Send-RitualDiagnostic -ErrorCode $code -Summary $failMsg -Severity "critical"
  exit 1
}
