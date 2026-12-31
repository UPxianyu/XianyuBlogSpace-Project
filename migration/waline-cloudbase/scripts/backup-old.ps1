[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[A-Za-z0-9_-]+$')]
  [string]$OldEnvId
)

$ErrorActionPreference = 'Stop'
$cliPackage = '@cloudbase/cli@3.11.0'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$migrationRoot = Split-Path -Parent $scriptDir
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $scriptDir '..\..\..')).Path
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $migrationRoot ".local\backup-$timestamp"

function Invoke-Tcb {
  & pnpm dlx "--package=$cliPackage" tcb @args
  if ($LASTEXITCODE -ne 0) {
    throw "CloudBase CLI 执行失败，退出码：$LASTEXITCODE"
  }
}

New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

Push-Location $repoRoot
try {
  Invoke-Tcb env detail -e $OldEnvId --json |
    Set-Content -LiteralPath (Join-Path $backupDir 'env-detail.json') -Encoding utf8

  Invoke-Tcb function detail waline -e $OldEnvId --json |
    Set-Content -LiteralPath (Join-Path $backupDir 'function-detail.json') -Encoding utf8

  Invoke-Tcb function env pull waline -e $OldEnvId `
    --output-file (Join-Path $backupDir 'waline.env')

  foreach ($collection in @('Comment', 'Counter', 'Users')) {
    Invoke-Tcb db nosql dump $collection -e $OldEnvId `
      --file-type json --output-dir $backupDir
  }
}
finally {
  Pop-Location
}

$requiredFiles = @(
  'env-detail.json',
  'function-detail.json',
  'waline.env',
  'Comment.json',
  'Counter.json',
  'Users.json'
)
$missing = $requiredFiles | Where-Object {
  -not (Test-Path -LiteralPath (Join-Path $backupDir $_))
}
if ($missing) {
  throw "备份不完整，缺少：$($missing -join ', ')。目录：$backupDir"
}

Write-Output "旧环境数据已备份到：$backupDir"
