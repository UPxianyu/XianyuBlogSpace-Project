[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[A-Za-z0-9_-]+$')]
  [string]$NewEnvId,

  [string]$OldEnvFile,

  [string[]]$SecureDomains = @('upxianyu.cn', 'upxianyu.github.io'),

  [string]$SiteName = '咸鱼的博客',

  [string]$SiteUrl = 'https://upxianyu.cn',

  [switch]$CommentAudit,

  [switch]$PrepareOnly
)

$ErrorActionPreference = 'Stop'
$cliPackage = '@cloudbase/cli@3.11.0'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$migrationRoot = Split-Path -Parent $scriptDir
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $scriptDir '..\..\..')).Path
$localDir = Join-Path $migrationRoot '.local'
$configPath = Join-Path $localDir 'cloudbaserc.json'
$functionDir = (Resolve-Path -LiteralPath (Join-Path $migrationRoot 'fn\waline')).Path

function Invoke-Tcb {
  & pnpm dlx "--package=$cliPackage" tcb @args
  if ($LASTEXITCODE -ne 0) {
    throw "CloudBase CLI 执行失败，退出码：$LASTEXITCODE"
  }
}

$envVars = [ordered]@{}

if ($OldEnvFile) {
  $resolvedEnvFile = (Resolve-Path -LiteralPath $OldEnvFile).Path
  foreach ($line in Get-Content -LiteralPath $resolvedEnvFile) {
    if ($line -match '^\s*#' -or $line -notmatch '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)\s*$') {
      continue
    }

    $name = $Matches[1]
    $value = $Matches[2].Trim()
    if (
      $value.Length -ge 2 -and
      (($value.StartsWith('"') -and $value.EndsWith('"')) -or
        ($value.StartsWith("'") -and $value.EndsWith("'")))
    ) {
      $value = $value.Substring(1, $value.Length - 2)
    }

    if ($name -match '^(TCB_|TENCENTCLOUD_)') {
      continue
    }
    $envVars[$name] = $value
  }
}

$commentHost = "$NewEnvId.service.tcloudbase.com"
$allowedDomains = @($SecureDomains) + @($commentHost) |
  Where-Object { $_ } |
  Select-Object -Unique

$envVars['TCB_ENV'] = $NewEnvId
$envVars['SECURE_DOMAINS'] = $allowedDomains -join ','
$envVars['SERVER_URL'] = "https://$commentHost/waline"
$envVars['SITE_NAME'] = $SiteName
$envVars['SITE_URL'] = $SiteUrl
if ($CommentAudit) {
  $envVars['COMMENT_AUDIT'] = 'true'
}

$config = [ordered]@{
  '$schema' = 'https://static.cloudbase.net/cli/cloudbaserc.schema.json'
  version = '2.1'
  envId = $NewEnvId
  functionRoot = 'migration/waline-cloudbase/fn'
  functions = @(
    [ordered]@{
      name = 'waline'
      type = 'Event'
      runtime = 'Nodejs20.19'
      handler = 'index.main'
      timeout = 30
      memorySize = 256
      installDependency = $true
      isWaitInstall = $true
      dir = 'migration/waline-cloudbase/fn/waline'
      envVariables = $envVars
    }
  )
}

New-Item -ItemType Directory -Path $localDir -Force | Out-Null
$config | ConvertTo-Json -Depth 10 |
  Set-Content -LiteralPath $configPath -Encoding utf8

if ($PrepareOnly) {
  Write-Output "仅生成部署配置：$configPath"
  return
}

Push-Location $repoRoot
try {
  Invoke-Tcb function deploy waline `
    -e $NewEnvId `
    --config-file $configPath `
    --cwd $repoRoot `
    --dir $functionDir `
    --path /waline `
    --runtime Nodejs20.19 `
    --force
}
finally {
  Pop-Location
}

Write-Output "Waline 云函数已部署到：$NewEnvId"
Write-Output "候选服务地址：https://$NewEnvId.service.tcloudbase.com/waline"
Write-Output "管理后台：https://$NewEnvId.service.tcloudbase.com/waline/ui"
