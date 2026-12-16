<#
.SYNOPSIS
Zero-Touch MDM Enrollment for Windows (Microsoft Intune / Endpoint Manager)

.DESCRIPTION
Deploys C:\ProgramData\RitualDev\enroll.json so AgentShield, DBShield, and ctxguard
pull locked organization rules from https://shield.ritualdev.in automatically
without requiring developers to run manual login commands.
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

$programData = if ($env:ProgramData) { $env:ProgramData } else { "C:\ProgramData" }
$enrollDir = Join-Path $programData "RitualDev"
$enrollFile = Join-Path $enrollDir "enroll.json"

New-Item -ItemType Directory -Force -Path $enrollDir | Out-Null

$payload = @{
  orgId = $OrgId
  token = $EnrollToken
  endpoint = $Endpoint
  enrolledAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  managedBy = "intune"
} | ConvertTo-Json -Depth 3

Set-Content -Path $enrollFile -Value $payload -Encoding UTF8
Write-Host "Wrote zero-touch Windows MDM enrollment to $enrollFile"

if ($InstallSuite -and (Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
  & npm.cmd install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest
  if (Get-Command agentshield -ErrorAction SilentlyContinue) { & agentshield policy sync }
  if (Get-Command dbshield -ErrorAction SilentlyContinue) { & dbshield policy sync }
}
