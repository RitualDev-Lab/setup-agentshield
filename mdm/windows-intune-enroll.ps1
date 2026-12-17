<#
.SYNOPSIS
Zero-Touch MDM Enrollment for Windows (Microsoft Intune / Endpoint Manager)

.DESCRIPTION
Deploys C:\ProgramData\RitualDev\enroll.json, installs AgentShield + DBShield + ctxguard,
auto-discovers & wires AI coding IDEs across all local user profiles, and automatically
ships diagnostic telemetry to https://shield.ritualdev.in if any prerequisite or sync fails.
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$OrgId,

  [Parameter(Mandatory = $true)]
  [string]$EnrollToken,

  [string]$Endpoint = "https://shield.ritualdev.in",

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

$npmCmd = Get-Command npm.cmd -ErrorAction SilentlyContinue
if (-not $npmCmd) {
  foreach ($candidate in @(
    "$env:ProgramFiles\nodejs\npm.cmd",
    "${env:ProgramFiles(x86)}\nodejs\npm.cmd"
  )) {
    if (Test-Path $candidate) { $npmCmd = Get-Command $candidate; break }
  }
}

if (-not $npmCmd) {
  $msg = "npm.cmd not found on Windows endpoint under SYSTEM/Admin PATH. Deploy Node.js LTS or standalone package before running Intune enrollment."
  Write-Warning $msg
  Send-RitualDiagnostic -ErrorCode "NODE_OR_NPM_MISSING" -Summary $msg -Severity "critical"
  exit 1
}

try {
  & $npmCmd.Source install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest
  if ($LASTEXITCODE -ne 0) {
    throw "npm install exited with code $LASTEXITCODE"
  }
} catch {
  $errMsg = "Intune suite installation failed: $($_.Exception.Message)"
  Write-Warning $errMsg
  Send-RitualDiagnostic -ErrorCode "MDM_NPM_INSTALL_FAILED" -Summary $errMsg -Severity "critical"
  exit 1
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
