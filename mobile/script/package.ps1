# 统一构建 TV、Android 和 Windows 发行包，并支持内网 OTA 原子发布与静态分发站生成。
# 复用 Flutter、应用元数据与 NSIS，将验证后的产物收集到 build/dist；加 -Push 时推送至共享内网更新站。
#requires -Version 5.1
[CmdletBinding()]
param(
    [Alias('p')]
    [ValidateSet('tv', 'android', 'win')]
    [string]$Platform,

    [switch]$Push,
    [switch]$InitDeploy,
    [string]$DeployProps = '',
    [string]$Note = '',
    [int]$VersionCode = 0,
    [switch]$NoAutoBump,
    [string]$LanUpdateUrl = '',
    [string]$StageDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$MobileDir = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $MobileDir
$OutputDir = Join-Path $MobileDir 'build/dist'
$Platforms = if ($Platform) { @($Platform) } else { @('tv', 'android', 'win') }
$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

# 以 UTF-8 无 BOM 写入文本，统一 LF 换行，兼容 Linux Nginx 与 PowerShell 5.1。
function Write-Utf8NoBom {
    param([string]$Path, [string]$Text)

    $Parent = Split-Path -Parent $Path
    if ($Parent) { New-Item -ItemType Directory -Force -Path $Parent | Out-Null }
    [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $Utf8NoBom)
}

function Escape-PosixSingle {
    param([string]$Value)

    return "'" + ($Value -replace "'", "'`"'`"'") + "'"
}

function Escape-Html {
    param([string]$Text)

    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function Resolve-DeployPropsPath {
    param([string]$CustomPath)

    if (-not [string]::IsNullOrWhiteSpace($CustomPath)) {
        if ([System.IO.Path]::IsPathRooted($CustomPath)) { return $CustomPath }
        return Join-Path $MobileDir $CustomPath
    }
    return Join-Path $MobileDir 'deploy.properties'
}

function Read-PropertiesFile {
    param([string]$Path)

    $Map = @{}
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $Map }
    foreach ($RawLine in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        $Line = $RawLine.Trim()
        if (-not $Line -or $Line.StartsWith('#') -or $Line.StartsWith(';')) { continue }
        $Eq = $Line.IndexOf('=')
        if ($Eq -le 0) { continue }
        $Key = $Line.Substring(0, $Eq).Trim()
        $Val = $Line.Substring($Eq + 1).Trim()
        $Map[$Key] = $Val
    }
    return $Map
}

# 读取内网发布配置（环境变量优先于 deploy.properties）；仅发布阶段要求必填项齐全。
function Get-DeployConfig {
    param([string]$CustomPath, [switch]$Optional)

    $PropsPath = Resolve-DeployPropsPath -CustomPath $CustomPath
    $FileProps = Read-PropertiesFile -Path $PropsPath

    function Pick-ConfigValue {
        param([string]$Key, [string]$EnvName, [string]$DefaultVal = '')
        $EnvVal = [Environment]::GetEnvironmentVariable($EnvName)
        if (-not [string]::IsNullOrWhiteSpace($EnvVal)) { return $EnvVal.Trim() }
        if ($FileProps.ContainsKey($Key) -and -not [string]::IsNullOrWhiteSpace($FileProps[$Key])) {
            return $FileProps[$Key].Trim()
        }
        return $DefaultVal
    }

    $SshHost = Pick-ConfigValue 'sshHost' 'LUMA_DEPLOY_HOST'
    $SshUser = Pick-ConfigValue 'sshUser' 'LUMA_DEPLOY_USER'
    $SshPortRaw = Pick-ConfigValue 'sshPort' 'LUMA_DEPLOY_PORT' '22'
    $SshKeyPath = Pick-ConfigValue 'sshKeyPath' 'LUMA_DEPLOY_KEY'
    $RemoteDir = (Pick-ConfigValue 'remoteDir' 'LUMA_DEPLOY_DIR').TrimEnd('/')
    $PublicUrl = (Pick-ConfigValue 'publicUrl' 'LUMA_DEPLOY_URL').TrimEnd('/')
    $KeepRaw = Pick-ConfigValue 'keepHistory' 'LUMA_DEPLOY_KEEP' '10'

    if (-not $SshHost -or -not $SshUser -or -not $RemoteDir) {
        if ($Optional) {
            if (-not $PublicUrl -and $SshHost) { $PublicUrl = "http://${SshHost}:8090/luma" }
            return [pscustomobject]@{
                Configured = $false
                PropsPath  = $PropsPath
                PublicUrl  = $PublicUrl
            }
        }
        throw "未找到有效的内网发布配置（$PropsPath）。请先运行 .\script\package.ps1 -InitDeploy 或参考 deploy.properties.example 配置。"
    }

    $SshPort = 22
    if (-not [int]::TryParse($SshPortRaw, [ref]$SshPort) -or $SshPort -lt 1 -or $SshPort -gt 65535) {
        throw "deploy.properties 中 sshPort 非法：'$SshPortRaw'"
    }
    $KeepHistory = 10
    if (-not [int]::TryParse($KeepRaw, [ref]$KeepHistory) -or $KeepHistory -lt 1 -or $KeepHistory -gt 100) {
        throw "deploy.properties 中 keepHistory 需在 1..100 之间：'$KeepRaw'"
    }
    if (-not $RemoteDir.StartsWith('/')) {
        throw "remoteDir 必须为 Linux 绝对路径（以 / 开头），当前为：'$RemoteDir'"
    }
    if ($RemoteDir -match '[\r\n]') {
        throw 'remoteDir 包含非法换行符。'
    }
    if ($SshKeyPath -and -not [System.IO.Path]::IsPathRooted($SshKeyPath)) {
        $SshKeyPath = Join-Path $MobileDir $SshKeyPath
    }
    if ($SshKeyPath -and -not (Test-Path -LiteralPath $SshKeyPath -PathType Leaf)) {
        throw "指定的 SSH 私钥不存在：$SshKeyPath"
    }
    if (-not $PublicUrl) {
        $PublicUrl = "http://${SshHost}:8090/luma"
    }

    return [pscustomobject]@{
        Configured  = $true
        PropsPath   = $PropsPath
        SshHost     = $SshHost
        SshUser     = $SshUser
        SshPort     = $SshPort
        SshKeyPath  = $SshKeyPath
        RemoteDir   = $RemoteDir
        PublicUrl   = $PublicUrl
        KeepHistory = $KeepHistory
    }
}

function Get-SshCommonArgs {
    param($Cfg, [switch]$ForScp, [switch]$BatchOnly)

    $ArgsList = @()
    if ($ForScp) { $ArgsList += @('-P', "$($Cfg.SshPort)") } else { $ArgsList += @('-p', "$($Cfg.SshPort)") }
    $ArgsList += @('-o', 'ConnectTimeout=8')
    if ($BatchOnly) { $ArgsList += @('-o', 'BatchMode=yes') }
    if ($Cfg.SshKeyPath) { $ArgsList += @('-i', $Cfg.SshKeyPath) }
    return $ArgsList
}

function Try-ParseJson {
    param([string]$JsonText)

    if ([string]::IsNullOrWhiteSpace($JsonText)) { return $null }
    try { return ($JsonText | ConvertFrom-Json) } catch { return $null }
}

# 读取指定轨道已发布的 version.json（优先走内网 HTTP，失败回退 SSH 或本地演练目录）。
function Get-ExistingTrackManifest {
    param($Cfg, [string]$Track, [string]$LocalStageDir)

    if ($LocalStageDir) {
        $StageManifest = Join-Path (Join-Path $LocalStageDir $Track) 'version.json'
        if (Test-Path -LiteralPath $StageManifest -PathType Leaf) {
            return Try-ParseJson -JsonText (Get-Content -LiteralPath $StageManifest -Raw -Encoding UTF8)
        }
        return $null
    }

    if ($Cfg -and $Cfg.Configured -and $Cfg.PublicUrl) {
        try {
            $Url = "$($Cfg.PublicUrl)/$Track/version.json"
            $Resp = Invoke-WebRequest -Uri $Url -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop
            $RawJson = if ($Resp.RawContentStream -and $Resp.RawContentStream.Length -gt 0) {
                $Utf8NoBom.GetString($Resp.RawContentStream.ToArray())
            } else {
                [string]$Resp.Content
            }
            $Parsed = Try-ParseJson -JsonText $RawJson
            if ($Parsed) { return $Parsed }
        } catch {
            # 首次发布或站点暂不可达时静默回退 SSH。
        }
    }

    if ($Cfg -and $Cfg.Configured) {
        $SshExe = Get-Command 'ssh' -ErrorAction SilentlyContinue
        if ($null -ne $SshExe) {
            $RemoteJson = "$($Cfg.RemoteDir)/$Track/version.json"
            $SshArgs = @(Get-SshCommonArgs -Cfg $Cfg -BatchOnly)
            $SshArgs += "$($Cfg.SshUser)@$($Cfg.SshHost)"
            $SshArgs += "cat $(Escape-PosixSingle $RemoteJson) 2>/dev/null || true"
            $PrevPref = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                $Out = & $SshExe.Source @SshArgs 2>$null
                if ($LASTEXITCODE -eq 0 -and $Out) {
                    $Parsed = Try-ParseJson -JsonText ($Out -join "`n")
                    if ($Parsed) { return $Parsed }
                }
            } finally {
                $ErrorActionPreference = $PrevPref
            }
        }
    }
    return $null
}

function Get-LocalStatePath {
    return Join-Path $OutputDir '.lan-state.json'
}

function Read-LocalLastBuildNumber {
    $StatePath = Get-LocalStatePath
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return 0 }
    $Obj = Try-ParseJson -JsonText (Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8)
    if ($Obj -and $Obj.PSObject.Properties['versionCode']) {
        return [int]$Obj.versionCode
    }
    return 0
}

function Get-GitInfo {
    $Git = Get-Command 'git' -ErrorAction SilentlyContinue
    if ($null -eq $Git) { return [pscustomobject]@{ Commit = ''; Subject = '' } }
    $PrevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        Push-Location $RepoRoot
        try {
            $ShaLines = @(& $Git.Source rev-parse --short HEAD 2>$null)
            $ShaExit = $LASTEXITCODE
            $SubjLines = @(& $Git.Source log -1 --pretty=%s 2>$null)
            $SubjExit = $LASTEXITCODE
            if ($ShaExit -ne 0 -or $SubjExit -ne 0) {
                return [pscustomobject]@{ Commit = ''; Subject = '' }
            }
            return [pscustomobject]@{
                Commit  = if ($ShaLines.Count -gt 0 -and $ShaLines[0]) { ([string]$ShaLines[0]).Trim() } else { '' }
                Subject = if ($SubjLines.Count -gt 0 -and $SubjLines[0]) { ([string]$SubjLines[0]).Trim() } else { '' }
            }
        } finally {
            Pop-Location
        }
    } finally {
        $ErrorActionPreference = $PrevPref
    }
}

# 交互式初始化 mobile/deploy.properties 并验证 SSH 连通性与远端目录。
function Invoke-InitDeploy {
    $PropsPath = Resolve-DeployPropsPath -CustomPath $DeployProps
    if (Test-Path -LiteralPath $PropsPath -PathType Leaf) {
        $Overwrite = Read-Host "已存在 $PropsPath，是否覆盖重写？(y/N)"
        if ($Overwrite -notin @('y', 'Y', 'yes', 'YES')) {
            Write-Host '已取消。' -ForegroundColor Yellow
            return
        }
    }

    $SshHost = (Read-Host '请输入 Linux/NAS 内网主机 IP 或域名 (默认 192.168.31.9)').Trim()
    if (-not $SshHost) { $SshHost = '192.168.31.9' }
    $SshUser = (Read-Host '请输入 SSH 用户名 (默认 lcg)').Trim()
    if (-not $SshUser) { $SshUser = 'lcg' }
    $SshPort = (Read-Host '请输入 SSH 端口 (默认 22)').Trim()
    if (-not $SshPort) { $SshPort = '22' }
    $RemoteDir = (Read-Host '请输入远端站点 Luma 目录 (默认 /home/lcg/qingscan-ota/www/luma)').Trim()
    if (-not $RemoteDir) { $RemoteDir = '/home/lcg/qingscan-ota/www/luma' }
    $PublicUrl = (Read-Host "请输入客户端访问基址 (默认 http://${SshHost}:8090/luma)").Trim().TrimEnd('/')
    if (-not $PublicUrl) { $PublicUrl = "http://${SshHost}:8090/luma" }
    $SshKeyPath = (Read-Host '可选：自定义 SSH 私钥路径 (直接回车使用默认 ~/.ssh 密钥)').Trim()
    $KeepHistory = (Read-Host '每条轨道保留历史安装包数量 (默认 10)').Trim()
    if (-not $KeepHistory) { $KeepHistory = '10' }

    $Content = @(
        '# 轻影 Luma 内网 OTA 自动发布配置（已被 .gitignore 忽略）',
        "sshHost=$SshHost",
        "sshUser=$SshUser",
        "sshPort=$SshPort",
        "sshKeyPath=$SshKeyPath",
        "remoteDir=$RemoteDir",
        "publicUrl=$PublicUrl",
        "keepHistory=$KeepHistory"
    ) -join "`n"
    Write-Utf8NoBom -Path $PropsPath -Text ($Content + "`n")
    Write-Host "[OK] 已写入配置：$PropsPath" -ForegroundColor Green

    $Cfg = Get-DeployConfig -CustomPath $PropsPath
    $SshExe = Get-Command 'ssh' -ErrorAction SilentlyContinue
    if ($null -ne $SshExe) {
        Write-Host "--> 正在测试 SSH 连通性并初始化远端目录 $($Cfg.RemoteDir) ..." -ForegroundColor Cyan
        $DirsToCreate = @(
            "$($Cfg.RemoteDir)/android/releases",
            "$($Cfg.RemoteDir)/tv/releases",
            "$($Cfg.RemoteDir)/win/releases"
        ) | ForEach-Object { Escape-PosixSingle $_ }
        $SshArgs = @(Get-SshCommonArgs -Cfg $Cfg) + @(
            "$($Cfg.SshUser)@$($Cfg.SshHost)",
            "mkdir -p $($DirsToCreate -join ' ') && echo LUMA_SSH_OK"
        )
        & $SshExe.Source @SshArgs
        if ($LASTEXITCODE -eq 0) {
            Write-Host '[OK] SSH 连通正常，远端目录已就绪。' -ForegroundColor Green
        } else {
            Write-Warning 'SSH 测试未通过，请确认免密公钥或网络连通后再执行 -Push。'
        }
    }
}

function Get-TrackMeta {
    param([ValidateSet('android', 'tv', 'win')][string]$Track)

    switch ($Track) {
        'android' {
            return [pscustomobject]@{
                Track          = 'android'
                Title          = 'Android 手机'
                Subtitle       = 'arm64-v8a 正式签名 APK'
                LatestFile     = 'latest.apk'
                FilePattern    = 'luma-*-android-arm64-v8a.apk'
                ActionLabel    = '下载并安装手机版 APK'
                SupportsObt    = $true
            }
        }
        'tv' {
            return [pscustomobject]@{
                Track          = 'tv'
                Title          = 'Android TV / 电视盒子'
                Subtitle       = 'armeabi-v7a + arm64-v8a 双架构 APK'
                LatestFile     = 'latest.apk'
                FilePattern    = 'luma-*-android-tv-armv7-arm64.apk'
                ActionLabel    = '下载并安装 TV 版 APK'
                SupportsObt    = $true
            }
        }
        'win' {
            return [pscustomobject]@{
                Track          = 'win'
                Title          = 'Windows 10/11 x64'
                Subtitle       = 'NSIS 桌面安装程序（含 VC++ 与 libmpv）'
                LatestFile     = 'latest-setup.exe'
                FilePattern    = 'luma-*-windows-x64-setup.exe'
                ActionLabel    = '下载 Windows 安装包 (.exe)'
                SupportsObt    = $false
            }
        }
    }
}

# 生成单轨道 Obtainium 零正则订阅页（仅含一条最新 APK 链接）。
function Build-ObtainiumHtml {
    param($Release, [string]$TrackTitle)

    $Ver = Escape-Html $Release.versionName
    $Path = Escape-Html $Release.filePath
    $Built = Escape-Html $Release.builtAt
    $NoteHtml = Escape-Html $Release.note
    $Sha = Escape-Html $Release.sha256
    $TitleHtml = Escape-Html "轻影 Luma ($TrackTitle) $Ver"
    return @"
<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
  <title>$TitleHtml</title>
</head>
<body>
  <h1>$TitleHtml</h1>
  <p><a href="$Path">Luma $Ver</a></p>
  <p>versionCode: $($Release.versionCode) | builtAt: $Built | sha256: $Sha</p>
  <p>$NoteHtml</p>
</body>
</html>
"@
}

# 生成聚合 Android 手机、Android TV 与 Windows x64 的内网静态下载与回滚首页。
function Build-UnifiedIndexHtml {
    param([hashtable]$TrackManifests, [string]$PublicUrl, [string]$ProductName)

    $Sections = New-Object System.Collections.Generic.List[string]
    foreach ($Track in @('android', 'tv', 'win')) {
        $Meta = Get-TrackMeta -Track $Track
        $Manifest = $TrackManifests[$Track]
        if ($null -eq $Manifest) {
            $Sections.Add(@"
    <section class="card">
      <div class="card-head">
        <div>
          <span class="badge">$(Escape-Html $Meta.Title)</span>
          <h2>暂未发布</h2>
          <div class="muted">$(Escape-Html $Meta.Subtitle)</div>
        </div>
      </div>
    </section>
"@)
            continue
        }

        $Ver = Escape-Html ([string]$Manifest.versionName)
        $Code = [int]$Manifest.versionCode
        $FilePath = Escape-Html "$Track/$([string]$Manifest.filePath)"
        $FileName = Escape-Html ([string]$Manifest.fileName)
        $Built = Escape-Html ([string]$Manifest.builtAt)
        $SizeMb = '{0:N2} MiB' -f ([double]$Manifest.sizeBytes / 1MB)
        $Sha = Escape-Html ([string]$Manifest.sha256)
        $Commit = Escape-Html ([string]$Manifest.gitCommit)
        $NoteText = if ($Manifest.note) { [string]$Manifest.note } else { '常规优化与问题修复' }
        $NoteHtml = Escape-Html $NoteText

        $ObtBlock = ''
        if ($Meta.SupportsObt) {
            $ObtUrl = Escape-Html "$PublicUrl/$Track/obtainium.html"
            $InputId = "obt-$Track"
            $ObtBlock = @"
      <div class="sub-box">
        <div class="muted">Obtainium 零正则订阅地址：</div>
        <div class="copy-box">
          <input id="$InputId" readonly value="$ObtUrl" onclick="this.select()">
          <button class="btn-sm" type="button" onclick="copyText('$InputId')">复制</button>
        </div>
      </div>
"@
        }

        $HistRows = New-Object System.Collections.Generic.List[string]
        $HistoryItems = if ($Manifest.PSObject.Properties['history'] -and $Manifest.history) { @($Manifest.history) } else { @() }
        foreach ($Item in $HistoryItems) {
            if (-not $Item) { continue }
            $HVer = Escape-Html ([string]$Item.versionName)
            $HCode = [int]$Item.versionCode
            $HPath = Escape-Html "$Track/$([string]$Item.filePath)"
            $HFile = Escape-Html ([string]$Item.fileName)
            $HTime = Escape-Html ([string]$Item.builtAt)
            $HSize = '{0:N2} MiB' -f ([double]$Item.sizeBytes / 1MB)
            $HNote = Escape-Html ([string]$Item.note)
            $HistRows.Add(@"
        <li class="hist-item">
          <div class="hist-meta">
            <strong>v$HVer</strong> <span class="muted">(#$HCode · $HSize · $HTime)</span>
            <div class="hist-note">$HNote</div>
          </div>
          <a class="btn-sm" href="$HPath" download="$HFile">下载</a>
        </li>
"@)
        }
        $HistHtml = $HistRows -join "`n"

        $Sections.Add(@"
    <section class="card">
      <span class="badge">$(Escape-Html $Meta.Title)</span>
      <h2>v$Ver <span class="muted">(#$Code)</span></h2>
      <div class="muted">$(Escape-Html $Meta.Subtitle) · $SizeMb · $Built</div>
      <div class="note">$NoteHtml</div>
      <a class="btn" href="$FilePath" download="$FileName">$(Escape-Html $Meta.ActionLabel)</a>
      <div class="kv">
        <span class="muted">提交</span><code>$Commit</code>
        <span class="muted">SHA-256</span><code>$Sha</code>
      </div>
$ObtBlock
      <details class="hist-wrap">
        <summary>历史版本与回滚（共 $($HistoryItems.Count) 个）</summary>
        <ul class="hist">
$HistHtml
        </ul>
      </details>
    </section>
"@)
    }

    $CardsHtml = $Sections -join "`n"
    $SafeProduct = Escape-Html $ProductName
    return @"
<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
  <title>$SafeProduct · 内网更新站</title>
  <style>
    :root { --bg:#f7f5f0; --card:#fffdf9; --ink:#1d1b18; --muted:#686258; --accent:#c46a1c; --accent-soft:#fdf1e4; --line:#e8e2d7; }
    * { box-sizing:border-box; }
    body { margin:0; padding:24px 16px 48px; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:var(--bg); color:var(--ink); }
    .wrap { max-width:980px; margin:0 auto; }
    header { margin-bottom:18px; }
    header h1 { margin:0 0 6px; font-size:26px; }
    .grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(290px,1fr)); gap:16px; }
    .card { background:var(--card); border:1px solid var(--line); border-radius:18px; padding:20px; box-shadow:0 6px 20px rgba(29,27,24,.05); display:flex; flex-direction:column; }
    .badge { display:inline-block; align-self:flex-start; padding:4px 10px; border-radius:999px; font-size:12px; background:var(--accent-soft); color:var(--accent); font-weight:600; }
    h2 { margin:10px 0 4px; font-size:22px; }
    .muted { color:var(--muted); font-size:13px; }
    .note { margin:12px 0; padding:12px 14px; background:#f6f3ec; border-radius:12px; font-size:14px; line-height:1.5; white-space:pre-wrap; }
    .btn { display:block; width:100%; text-align:center; padding:13px 16px; border-radius:12px; background:var(--accent); color:#fff; text-decoration:none; font-weight:600; font-size:15px; }
    .btn:active { opacity:.88; }
    .kv { display:grid; grid-template-columns:68px 1fr; gap:6px 10px; font-size:12px; margin-top:14px; }
    .kv code { word-break:break-all; font-family:ui-monospace,SFMono-Regular,Consolas,monospace; color:#3d3830; }
    .sub-box { margin-top:14px; padding-top:12px; border-top:1px solid var(--line); }
    .copy-box { display:flex; gap:8px; margin-top:8px; }
    .copy-box input { flex:1; min-width:0; padding:8px 10px; border:1px solid var(--line); border-radius:8px; font-size:12px; background:#f6f3ec; color:var(--ink); }
    .btn-sm { display:inline-block; padding:6px 12px; border-radius:8px; border:1px solid var(--accent); color:var(--accent); text-decoration:none; font-size:12px; font-weight:600; background:#fff; cursor:pointer; white-space:nowrap; }
    .hist-wrap { margin-top:14px; padding-top:12px; border-top:1px solid var(--line); }
    .hist-wrap summary { cursor:pointer; font-size:13px; font-weight:600; color:var(--ink); }
    ul.hist { list-style:none; margin:10px 0 0; padding:0; }
    .hist-item { display:flex; align-items:center; justify-content:space-between; gap:10px; padding:8px 0; border-top:1px solid var(--line); }
    .hist-item:first-child { border-top:none; }
    .hist-note { font-size:12px; color:var(--muted); margin-top:2px; }
  </style>
</head>
<body>
  <div class="wrap">
    <header>
      <h1>$SafeProduct · 内网更新站</h1>
      <div class="muted">客户端已内置内网自动检查更新；也可在此直接下载或回滚历史版本。</div>
    </header>
    <div class="grid">
$CardsHtml
    </div>
  </div>
  <script>
    function copyText(id) {
      var el = document.getElementById(id);
      if (!el) return;
      el.select();
      if (navigator.clipboard) { navigator.clipboard.writeText(el.value).catch(function(){ document.execCommand('copy'); }); }
      else { document.execCommand('copy'); }
    }
  </script>
</body>
</html>
"@
}

# 将本次构建的各平台产物原子发布至内网主机（或本地演练目录），同时刷新聚合首页与单轨清单。
function Publish-LanPackages {
    param(
        [object[]]$BuiltItems,
        $DeployCfg,
        [string]$ClientVersion,
        [int]$BuildNumber,
        [string]$ReleaseNote,
        [string]$LocalStageDir,
        $AppMeta
    )

    foreach ($Item in $BuiltItems) {
        if ($Item.Unsigned) {
            throw "$($Item.Track) APK 未签名，拒绝推送到内网更新站；请先配置 mobile/android/key.properties。"
        }
    }

    $Cfg = if ($LocalStageDir) {
        [pscustomobject]@{
            Configured  = $true
            RemoteDir   = $LocalStageDir
            PublicUrl   = if ($DeployCfg -and $DeployCfg.PublicUrl) { $DeployCfg.PublicUrl } else { 'http://127.0.0.1:8090/luma' }
            KeepHistory = 10
        }
    } else {
        $DeployCfg
    }

    $Git = Get-GitInfo
    $EffectiveNote = if (-not [string]::IsNullOrWhiteSpace($ReleaseNote)) {
        $ReleaseNote.Trim()
    } elseif ($Git.Subject) {
        $Git.Subject
    } else {
        '内网增量构建'
    }
    $BuiltAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')

    # 先拉取全量三条轨道的现有清单，保证仅推单平台时聚合首页仍完整展示另外两端的最新版本。
    $AllTrackManifests = @{}
    foreach ($Track in @('android', 'tv', 'win')) {
        $AllTrackManifests[$Track] = Get-ExistingTrackManifest -Cfg $Cfg -Track $Track -LocalStageDir $LocalStageDir
    }

    $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('luma-ota-pub-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null
    try {
        $TrackPayloads = New-Object System.Collections.Generic.List[object]
        foreach ($Item in $BuiltItems) {
            $Track = [string]$Item.Track
            $Meta = Get-TrackMeta -Track $Track
            $RemoteFileName = switch ($Track) {
                'android' { "$($AppMeta.projectName)-$ClientVersion-b$BuildNumber-android-arm64-v8a.apk" }
                'tv'      { "$($AppMeta.projectName)-$ClientVersion-b$BuildNumber-android-tv-armv7-arm64.apk" }
                'win'     { "$($AppMeta.projectName)-$ClientVersion-b$BuildNumber-windows-x64-setup.exe" }
            }
            $RelPath = "releases/$RemoteFileName"
            $SizeBytes = (Get-Item -LiteralPath $Item.Path).Length
            $Sha256 = (Get-FileHash -LiteralPath $Item.Path -Algorithm SHA256).Hash.ToLowerInvariant()
            $TrackUrl = "$($Cfg.PublicUrl)/$Track"

            $ReleaseEntry = [ordered]@{
                versionName = $ClientVersion
                versionCode = $BuildNumber
                appId       = $AppMeta.androidApplicationId
                platform    = $Track
                fileName    = $RemoteFileName
                filePath    = $RelPath
                sizeBytes   = $SizeBytes
                sha256      = $Sha256
                gitCommit   = $Git.Commit
                note        = $EffectiveNote
                builtAt     = $BuiltAt
            }

            $PrevManifest = $AllTrackManifests[$Track]
            $HistoryList = New-Object System.Collections.Generic.List[object]
            $HistoryList.Add([pscustomobject]$ReleaseEntry)
            if ($PrevManifest -and $PrevManifest.PSObject.Properties['history'] -and $PrevManifest.history) {
                foreach ($Old in @($PrevManifest.history)) {
                    if (-not $Old) { continue }
                    $OldName = if ($Old.PSObject.Properties['fileName']) { [string]$Old.fileName } else { '' }
                    if ($OldName -eq $RemoteFileName) { continue }
                    $HistoryList.Add($Old)
                    if ($HistoryList.Count -ge $Cfg.KeepHistory) { break }
                }
            }
            $HistoryArray = @($HistoryList.ToArray())

            $ManifestObj = [ordered]@{
                appId       = $AppMeta.androidApplicationId
                platform    = $Track
                versionName = $ClientVersion
                versionCode = $BuildNumber
                fileName    = $RemoteFileName
                filePath    = $RelPath
                downloadUrl = "$TrackUrl/$RelPath"
                latestUrl   = "$TrackUrl/$($Meta.LatestFile)"
                sizeBytes   = $SizeBytes
                sha256      = $Sha256
                gitCommit   = $Git.Commit
                note        = $EffectiveNote
                builtAt     = $BuiltAt
                history     = $HistoryArray
            }
            if ($Meta.SupportsObt) {
                $ManifestObj['apkFile'] = $RemoteFileName
                $ManifestObj['apkPath'] = $RelPath
                $ManifestObj['apkUrl'] = "$TrackUrl/$RelPath"
                $ManifestObj['obtainiumUrl'] = "$TrackUrl/obtainium.html"
            }

            $ManifestJson = ($ManifestObj | ConvertTo-Json -Depth 6) + "`n"
            $AllTrackManifests[$Track] = Try-ParseJson -JsonText $ManifestJson
            $KeepSet = @($HistoryArray | ForEach-Object { [string]$_.fileName } | Where-Object { $_ })

            $TrackTempDir = Join-Path $TempDir $Track
            New-Item -ItemType Directory -Force -Path $TrackTempDir | Out-Null
            Write-Utf8NoBom -Path (Join-Path $TrackTempDir 'version.json') -Text $ManifestJson
            if ($Meta.SupportsObt) {
                $ObtHtml = Build-ObtainiumHtml -Release ([pscustomobject]$ReleaseEntry) -TrackTitle $Meta.Title
                Write-Utf8NoBom -Path (Join-Path $TrackTempDir 'obtainium.html') -Text $ObtHtml
            }

            $TrackPayloads.Add([pscustomobject]@{
                Track          = $Track
                Meta           = $Meta
                SourcePath     = $Item.Path
                RemoteFileName = $RemoteFileName
                RelPath        = $RelPath
                TempDir        = $TrackTempDir
                KeepSet        = $KeepSet
                TrackUrl       = $TrackUrl
            })
        }

        $RootSummary = [ordered]@{
            appId     = $AppMeta.androidApplicationId
            updatedAt = $BuiltAt
            tracks    = [ordered]@{
                android = $AllTrackManifests['android']
                tv      = $AllTrackManifests['tv']
                win     = $AllTrackManifests['win']
            }
        }
        $RootManifestJson = ($RootSummary | ConvertTo-Json -Depth 7) + "`n"
        $IndexHtml = Build-UnifiedIndexHtml -TrackManifests $AllTrackManifests -PublicUrl $Cfg.PublicUrl -ProductName $AppMeta.productName
        $RootTempManifest = Join-Path $TempDir 'manifest.json'
        $RootTempIndex = Join-Path $TempDir 'index.html'
        Write-Utf8NoBom -Path $RootTempManifest -Text $RootManifestJson
        Write-Utf8NoBom -Path $RootTempIndex -Text $IndexHtml

        if ($LocalStageDir) {
            New-Item -ItemType Directory -Force -Path $LocalStageDir | Out-Null
            foreach ($Payload in $TrackPayloads) {
                $TrackDir = Join-Path $LocalStageDir $Payload.Track
                $RelDir = Join-Path $TrackDir 'releases'
                New-Item -ItemType Directory -Force -Path $RelDir | Out-Null
                Copy-Item -LiteralPath $Payload.SourcePath -Destination (Join-Path $RelDir $Payload.RemoteFileName) -Force
                Copy-Item -LiteralPath $Payload.SourcePath -Destination (Join-Path $TrackDir $Payload.Meta.LatestFile) -Force
                Copy-Item -LiteralPath (Join-Path $Payload.TempDir 'version.json') -Destination (Join-Path $TrackDir 'version.json') -Force
                if ($Payload.Meta.SupportsObt) {
                    Copy-Item -LiteralPath (Join-Path $Payload.TempDir 'obtainium.html') -Destination (Join-Path $TrackDir 'obtainium.html') -Force
                }
                Get-ChildItem -LiteralPath $RelDir -Filter $Payload.Meta.FilePattern -File | Where-Object {
                    $Payload.KeepSet -notcontains $_.Name
                } | Remove-Item -Force
            }
            Copy-Item -LiteralPath $RootTempManifest -Destination (Join-Path $LocalStageDir 'manifest.json') -Force
            Copy-Item -LiteralPath $RootTempIndex -Destination (Join-Path $LocalStageDir 'index.html') -Force
            Write-Host "[OK] 已完成本地演练发布：$LocalStageDir" -ForegroundColor Green
            return
        }

        $SshExe = (Get-Command 'ssh' -ErrorAction Stop).Source
        $ScpExe = (Get-Command 'scp' -ErrorAction Stop).Source
        $Target = "$($Cfg.SshUser)@$($Cfg.SshHost)"
        $RootRemote = $Cfg.RemoteDir
        $RootStageRemote = "$RootRemote/.staging"

        $Mkdirs = New-Object System.Collections.Generic.List[string]
        $Mkdirs.Add((Escape-PosixSingle $RootStageRemote))
        foreach ($Payload in $TrackPayloads) {
            $Mkdirs.Add((Escape-PosixSingle "$RootRemote/$($Payload.Track)/releases"))
            $Mkdirs.Add((Escape-PosixSingle "$RootRemote/$($Payload.Track)/.staging"))
        }

        Write-Host "--> 正在推送至内网主机 ${Target}:$RootRemote ..." -ForegroundColor Cyan
        $PrepArgs = @(Get-SshCommonArgs -Cfg $Cfg) + @($Target, "mkdir -p $($Mkdirs -join ' ')")
        & $SshExe @PrepArgs
        if ($LASTEXITCODE -ne 0) { throw "SSH 创建远端目录失败 (exit=$LASTEXITCODE)。" }

        $SwitchCommands = New-Object System.Collections.Generic.List[string]
        $SwitchCommands.Add('set -e')
        $SwitchCommands.Add("chmod 755 $(Escape-PosixSingle $RootRemote)")

        foreach ($Payload in $TrackPayloads) {
            $TrackRemote = "$RootRemote/$($Payload.Track)"
            $RelRemote = "$TrackRemote/releases"
            $StageRemote = "$TrackRemote/.staging"
            $PkgTmpRemote = "$RelRemote/$($Payload.RemoteFileName).tmp"
            $PkgFinalRemote = "$RelRemote/$($Payload.RemoteFileName)"
            $LatestRemote = "$TrackRemote/$($Payload.Meta.LatestFile)"

            $ScpPkgArgs = @(Get-SshCommonArgs -Cfg $Cfg -ForScp) + @($Payload.SourcePath, "${Target}:$PkgTmpRemote")
            & $ScpExe @ScpPkgArgs
            if ($LASTEXITCODE -ne 0) { throw "SCP 上传 $($Payload.Track) 安装包失败 (exit=$LASTEXITCODE)。" }

            $MetaFiles = @((Join-Path $Payload.TempDir 'version.json'))
            if ($Payload.Meta.SupportsObt) {
                $MetaFiles += (Join-Path $Payload.TempDir 'obtainium.html')
            }
            $ScpMetaArgs = @(Get-SshCommonArgs -Cfg $Cfg -ForScp) + $MetaFiles + @("${Target}:$StageRemote/")
            & $ScpExe @ScpMetaArgs
            if ($LASTEXITCODE -ne 0) { throw "SCP 上传 $($Payload.Track) 清单失败 (exit=$LASTEXITCODE)。" }

            $SwitchCommands.Add("chmod 755 $(Escape-PosixSingle $TrackRemote) $(Escape-PosixSingle $RelRemote)")
            $SwitchCommands.Add("chmod 644 $(Escape-PosixSingle $PkgTmpRemote) $(Escape-PosixSingle "$StageRemote/version.json")")
            if ($Payload.Meta.SupportsObt) {
                $SwitchCommands.Add("chmod 644 $(Escape-PosixSingle "$StageRemote/obtainium.html")")
            }
            $SwitchCommands.Add("mv -f $(Escape-PosixSingle $PkgTmpRemote) $(Escape-PosixSingle $PkgFinalRemote)")
            $SwitchCommands.Add("mv -f $(Escape-PosixSingle "$StageRemote/version.json") $(Escape-PosixSingle "$TrackRemote/version.json")")
            if ($Payload.Meta.SupportsObt) {
                $SwitchCommands.Add("mv -f $(Escape-PosixSingle "$StageRemote/obtainium.html") $(Escape-PosixSingle "$TrackRemote/obtainium.html")")
            }
            $SwitchCommands.Add("(ln -sfn $(Escape-PosixSingle $Payload.RelPath) $(Escape-PosixSingle "$LatestRemote.tmp") && mv -f $(Escape-PosixSingle "$LatestRemote.tmp") $(Escape-PosixSingle $LatestRemote)) 2>/dev/null || (cp -f $(Escape-PosixSingle $PkgFinalRemote) $(Escape-PosixSingle "$LatestRemote.tmp") && mv -f $(Escape-PosixSingle "$LatestRemote.tmp") $(Escape-PosixSingle $LatestRemote))")

            $PruneChecks = ($Payload.KeepSet | ForEach-Object { "[ `"`$name`" = $(Escape-PosixSingle $_) ]" }) -join ' || '
            $SwitchCommands.Add("for f in $(Escape-PosixSingle $RelRemote)/$($Payload.Meta.FilePattern); do [ -f `"`$f`" ] || continue; name=`$(basename `"`$f`"); if ! ($PruneChecks); then rm -f `"`$f`"; fi; done")
        }

        $ScpRootArgs = @(Get-SshCommonArgs -Cfg $Cfg -ForScp) + @($RootTempManifest, $RootTempIndex, "${Target}:$RootStageRemote/")
        & $ScpExe @ScpRootArgs
        if ($LASTEXITCODE -ne 0) { throw "SCP 上传聚合首页失败 (exit=$LASTEXITCODE)。" }

        $SwitchCommands.Add("chmod 644 $(Escape-PosixSingle "$RootStageRemote/manifest.json") $(Escape-PosixSingle "$RootStageRemote/index.html")")
        $SwitchCommands.Add("mv -f $(Escape-PosixSingle "$RootStageRemote/manifest.json") $(Escape-PosixSingle "$RootRemote/manifest.json")")
        $SwitchCommands.Add("mv -f $(Escape-PosixSingle "$RootStageRemote/index.html") $(Escape-PosixSingle "$RootRemote/index.html")")

        $CommitArgs = @(Get-SshCommonArgs -Cfg $Cfg) + @($Target, ($SwitchCommands -join '; '))
        & $SshExe @CommitArgs
        if ($LASTEXITCODE -ne 0) { throw "远端原子切换发布失败 (exit=$LASTEXITCODE)。" }

        $LocalState = ([ordered]@{
            versionCode = $BuildNumber
            versionName = $ClientVersion
            publishedAt = $BuiltAt
        } | ConvertTo-Json -Compress) + "`n"
        Write-Utf8NoBom -Path (Get-LocalStatePath) -Text $LocalState

        Write-Host ''
        Write-Host "[OK] 内网发布完成 | v$ClientVersion (buildNumber=$BuildNumber)" -ForegroundColor Green
        Write-Host ("  聚合下载页 : {0}/" -f $Cfg.PublicUrl) -ForegroundColor White
        foreach ($Payload in $TrackPayloads) {
            Write-Host ("  [{0}] 清单 : {1}/version.json" -f $Payload.Track, $Payload.TrackUrl) -ForegroundColor Cyan
            if ($Payload.Meta.SupportsObt) {
                Write-Host ("  [{0}] Obt  : {1}/obtainium.html" -f $Payload.Track, $Payload.TrackUrl) -ForegroundColor DarkGray
            }
        }
    } finally {
        if (Test-Path -LiteralPath $TempDir) {
            Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# 执行 Flutter 并保留日志；失败时停止后续平台，避免收集上一次构建的产物。
function Invoke-Flutter {
    param([string[]]$Arguments)

    & flutter @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter 执行失败（退出码 $LASTEXITCODE）：flutter $($Arguments -join ' ')"
    }
}

# 校验 APK 的准确 ABI 集合及每个架构必需的原生库，拒绝缺库或混入模拟器架构的发行包。
function Assert-ApkLibraries {
    param([string]$Path, [string[]]$ExpectedAbis)

    # Windows PowerShell 5.1 不会自动加载 ZIP API 所在的程序集。
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $Archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $Libraries = @{}
        foreach ($Entry in $Archive.Entries) {
            if ($Entry.FullName -match '^lib/([^/]+)/([^/]+)$') {
                if (-not $Libraries.ContainsKey($Matches[1])) {
                    $Libraries[$Matches[1]] = [System.Collections.Generic.HashSet[string]]::new()
                }
                [void]$Libraries[$Matches[1]].Add($Matches[2])
            }
        }
        $ActualAbis = @($Libraries.Keys | Sort-Object)
        if (($ActualAbis -join ',') -ne (($ExpectedAbis | Sort-Object) -join ',')) {
            throw "APK 架构不匹配：期望 $($ExpectedAbis -join ', ')，实际 $($ActualAbis -join ', ')。"
        }
        foreach ($Abi in $ExpectedAbis) {
            foreach ($Library in @('libflutter.so', 'libapp.so', 'libmpv.so', 'libgojni.so')) {
                if (-not $Libraries[$Abi].Contains($Library)) {
                    throw "APK 缺少 lib/$Abi/$Library。"
                }
            }
        }
    }
    finally {
        $Archive.Dispose()
    }
}

# 构建指定 Android 形态；按本次 Gradle 输出收集 APK，未签名包保留明确后缀。
function New-AndroidPackage {
    param(
        [ValidateSet('tv', 'android')][string]$Target,
        [int]$BuildNumber,
        [string]$BakedLanUrl
    )

    $ReleaseDir = Join-Path $MobileDir 'build/app/outputs/apk/release'
    if (Test-Path -LiteralPath $ReleaseDir) {
        Get-ChildItem -LiteralPath $ReleaseDir -File -Filter '*.apk' | Remove-Item -Force
    }
    $IsTv = $Target -eq 'tv'
    $TargetPlatform = if ($IsTv) { 'android-arm,android-arm64' } else { 'android-arm64' }
    $AbiSelection = if ($IsTv) { 'arm' } else { 'arm64' }
    $TvDefine = if ($IsTv) { 'true' } else { 'false' }
    $FlutterArgs = @(
        'build', 'apk', '--release', '--target-platform', $TargetPlatform,
        "--build-name=$ClientVersion",
        "--build-number=$BuildNumber",
        "--dart-define=LUMA_TV=$TvDefine",
        "--dart-define=LUMA_VERSION_NAME=$ClientVersion",
        "--dart-define=LUMA_BUILD_NUMBER=$BuildNumber",
        "--android-project-arg=lumaTvAbis=$AbiSelection"
    )
    if (-not [string]::IsNullOrWhiteSpace($BakedLanUrl)) {
        $FlutterArgs += "--dart-define=LUMA_LAN_UPDATE_URL=$BakedLanUrl"
    }
    Invoke-Flutter -Arguments $FlutterArgs

    $Apks = @(Get-ChildItem -LiteralPath $ReleaseDir -File -Filter '*.apk')
    if ($Apks.Count -ne 1) {
        throw "本次 $Target 构建应生成一个 APK，实际为 $($Apks.Count) 个。"
    }
    $ExpectedAbis = if ($IsTv) { @('armeabi-v7a', 'arm64-v8a') } else { @('arm64-v8a') }
    Assert-ApkLibraries -Path $Apks[0].FullName -ExpectedAbis $ExpectedAbis
    $Unsigned = $Apks[0].BaseName.EndsWith('-unsigned')
    $Suffix = if ($Unsigned) { '-unsigned' } else { '' }
    $PackagePlatform = if ($IsTv) { 'android-tv-armv7-arm64' } else { 'android-arm64-v8a' }
    $PackagePath = Join-Path $OutputDir "$($Metadata.projectName)-$ClientVersion-$PackagePlatform$Suffix.apk"
    Copy-Item -LiteralPath $Apks[0].FullName -Destination $PackagePath -Force
    if ($Unsigned) {
        Write-Warning "$Target APK 未签名，不能作为可安装发行包；请配置 android/key.properties 后重新打包。"
    }
    return [pscustomobject]@{
        Track    = $Target
        Path     = $PackagePath
        Unsigned = $Unsigned
    }
}

# 优先从 PATH 解析 NSIS，再查找标准安装目录；缺失时不开始 Windows 构建。
function Get-MakensisPath {
    $Command = Get-Command makensis -ErrorAction SilentlyContinue
    if ($null -ne $Command) { return $Command.Source }
    foreach ($Root in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
        if (-not $Root) { continue }
        $Candidate = Join-Path $Root 'NSIS/makensis.exe'
        if (Test-Path -LiteralPath $Candidate -PathType Leaf) { return $Candidate }
    }
    throw '找不到 makensis，请安装 NSIS 3 并加入 PATH。'
}

# 定位 Visual Studio 的最新 x64 CRT，安装包采用应用目录内运行库，无需另装 VC++ 安装程序。
function Get-VisualCppRuntime {
    $Vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path -LiteralPath $Vswhere -PathType Leaf)) {
        throw '找不到 vswhere，请安装 Visual Studio C++ 桌面开发工具链。'
    }
    $Installation = & $Vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($Installation)) {
        throw '找不到包含 C++ 工具链的 Visual Studio。'
    }
    $RedistRoot = Join-Path $Installation.Trim() 'VC/Redist/MSVC'
    $Version = Get-ChildItem -LiteralPath $RedistRoot -Directory |
        Where-Object { $_.Name -match '^\d+(\.\d+)+$' } |
        Sort-Object { [version]$_.Name } -Descending |
        Select-Object -First 1
    if ($null -eq $Version) { throw '找不到 Visual C++ 运行库版本目录。' }
    $Runtime = Get-ChildItem -LiteralPath (Join-Path $Version.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' |
        Select-Object -First 1
    if ($null -eq $Runtime) { throw '找不到 x64 Visual C++ 运行库。' }
    return $Runtime.FullName
}

# 转义 NSIS 字符串，避免元数据或工作区路径中的美元符号被当成安装器变量。
function ConvertTo-NsisLiteral {
    param([string]$Value)

    return $Value.Replace('$', '$$').Replace('"', '$\"')
}

# 构建并组装 Windows x64 安装包；临时目录始终清理，成功后才替换 dist 中的同版本安装包。
function New-WindowsPackage {
    param([int]$BuildNumber, [string]$BakedLanUrl)

    $FlutterArgs = @(
        'build', 'windows', '--release',
        "--build-name=$ClientVersion",
        "--build-number=$BuildNumber",
        "--dart-define=LUMA_VERSION_NAME=$ClientVersion",
        "--dart-define=LUMA_BUILD_NUMBER=$BuildNumber"
    )
    if (-not [string]::IsNullOrWhiteSpace($BakedLanUrl)) {
        $FlutterArgs += "--dart-define=LUMA_LAN_UPDATE_URL=$BakedLanUrl"
    }
    Invoke-Flutter -Arguments $FlutterArgs
    $BuildDir = Join-Path $MobileDir 'build/windows/x64/runner/Release'
    $WorkDir = Join-Path $OutputDir ('.package-windows-' + [Guid]::NewGuid().ToString('N'))
    $StageDirLocal = Join-Path $WorkDir 'stage'
    New-Item -ItemType Directory -Path $StageDirLocal -Force | Out-Null
    try {
        Copy-Item -Path (Join-Path $BuildDir '*') -Destination $StageDirLocal -Recurse
        Copy-Item -LiteralPath (Join-Path $MobileDir 'windows/WINDOWS-README.txt') -Destination $StageDirLocal
        Copy-Item -LiteralPath (Join-Path $MobileDir 'assets/fonts/MiSans-LICENSE.pdf') -Destination $StageDirLocal
        $AppIcon = Join-Path $MobileDir 'windows/runner/resources/app_icon.ico'
        Copy-Item -LiteralPath $AppIcon -Destination (Join-Path $StageDirLocal 'luma.ico')
        Copy-Item -Path (Join-Path $VisualCppRuntime '*.dll') -Destination $StageDirLocal

        $ExeName = "$($Metadata.windowsExecutableName).exe"
        foreach ($RequiredFile in @(
            $ExeName, 'flutter_windows.dll', 'libmpv-2.dll', 'libXray.dll',
            'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll',
            'data/app.so', 'data/icudtl.dat', 'data/flutter_assets/NOTICES.Z',
            'data/flutter_assets/assets/licenses/libXray-MIT.txt',
            'data/flutter_assets/assets/licenses/Xray-core-MPL-2.0.txt',
            'WINDOWS-README.txt', 'MiSans-LICENSE.pdf', 'luma.ico'
        )) {
            if (-not (Test-Path -LiteralPath (Join-Path $StageDirLocal $RequiredFile) -PathType Leaf)) {
                throw "Windows 发行目录缺少 $RequiredFile。"
            }
        }

        $InstallerName = "$($Metadata.projectName)-$ClientVersion-windows-x64-setup.exe"
        $TemporaryInstaller = Join-Path $WorkDir $InstallerName
        $VersionMatch = [regex]::Match($ClientVersion, '^(\d+)\.(\d+)\.(\d+)')
        $QuadLast = [Math]::Min([Math]::Max($BuildNumber, 0), 65535)
        $VersionQuad = "$($VersionMatch.Groups[1].Value).$($VersionMatch.Groups[2].Value).$($VersionMatch.Groups[3].Value).$QuadLast"
        $Definitions = [ordered]@{
            PRODUCT_NAME        = $Metadata.productName
            PRODUCT_VERSION     = $ClientVersion
            PRODUCT_VERSION_QUAD = $VersionQuad
            COMPANY_NAME        = $Metadata.companyName
            COPYRIGHT           = $Metadata.copyright
            INSTALL_DIR_NAME    = $Metadata.productName
            PRODUCT_REG_KEY     = $Metadata.projectName
            EXE_NAME            = $ExeName
            INSTALLER_FILE_NAME = $InstallerName
            STAGE_DIR           = $StageDirLocal.Replace('\', '/')
            OUT_FILE            = $TemporaryInstaller.Replace('\', '/')
            APP_ICON            = $AppIcon.Replace('\', '/')
        }
        $Defines = foreach ($Entry in $Definitions.GetEnumerator()) {
            '!define {0} "{1}"' -f $Entry.Key, (ConvertTo-NsisLiteral -Value $Entry.Value)
        }
        $Utf8Bom = [System.Text.UTF8Encoding]::new($true)
        $NsiFile = Join-Path $WorkDir 'luma.nsi'
        [System.IO.File]::WriteAllText(
            $NsiFile, [System.IO.File]::ReadAllText((Join-Path $MobileDir 'windows/installer/luma.nsi')), $Utf8Bom
        )
        [System.IO.File]::WriteAllText((Join-Path $WorkDir 'installer-defines.nsh'), ($Defines -join "`r`n") + "`r`n", $Utf8Bom)
        & $Makensis /V2 $NsiFile | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "NSIS 编译失败，退出码：$LASTEXITCODE" }
        if (-not (Test-Path -LiteralPath $TemporaryInstaller -PathType Leaf)) {
            throw 'NSIS 未生成安装包。'
        }
        $PackagePath = Join-Path $OutputDir $InstallerName
        Move-Item -LiteralPath $TemporaryInstaller -Destination $PackagePath -Force
        return [pscustomobject]@{
            Track    = 'win'
            Path     = $PackagePath
            Unsigned = $false
        }
    }
    finally {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force
    }
}

if ($InitDeploy) {
    Invoke-InitDeploy
    exit 0
}

$ShouldPublish = [bool]$Push -or (-not [string]::IsNullOrWhiteSpace($StageDir))
$DeployCfg = if ($ShouldPublish -and [string]::IsNullOrWhiteSpace($StageDir)) {
    Get-DeployConfig -CustomPath $DeployProps
} else {
    Get-DeployConfig -CustomPath $DeployProps -Optional
}

$EffectiveLanUrl = if (-not [string]::IsNullOrWhiteSpace($LanUpdateUrl)) {
    $LanUpdateUrl.Trim().TrimEnd('/')
} elseif (-not [string]::IsNullOrWhiteSpace($env:LUMA_LAN_UPDATE_URL)) {
    $env:LUMA_LAN_UPDATE_URL.Trim().TrimEnd('/')
} elseif ($DeployCfg -and -not [string]::IsNullOrWhiteSpace($DeployCfg.PublicUrl)) {
    $DeployCfg.PublicUrl.Trim().TrimEnd('/')
} else {
    ''
}

if ('win' -in $Platforms -and [Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'Windows 安装包必须在 Windows 主机构建；当前主机请使用 -p tv 或 -p android。'
}
Get-Command flutter -ErrorAction Stop | Out-Null
Get-Command dart -ErrorAction Stop | Out-Null
if ('win' -in $Platforms) {
    $Makensis = Get-MakensisPath
    $VisualCppRuntime = Get-VisualCppRuntime
}

Push-Location $MobileDir
try {
    & dart run tool/sync_app_metadata.dart --check | Out-Host
    if ($LASTEXITCODE -ne 0) { throw '应用元数据未同步，请执行 dart run tool/sync_app_metadata.dart。' }
    $Metadata = Get-Content -LiteralPath (Join-Path $MobileDir 'app_metadata.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $VersionParts = $Metadata.version.Split('+')
    $ClientVersion = $VersionParts[0]
    $BaseBuildNumber = [int]$VersionParts[1]

    $EffectiveBuildNumber = if ($VersionCode -gt 0) {
        $VersionCode
    } elseif ($ShouldPublish) {
        $RemoteMax = 0
        foreach ($Target in $Platforms) {
            $Existing = Get-ExistingTrackManifest -Cfg $DeployCfg -Track $Target -LocalStageDir $StageDir
            if ($Existing -and $Existing.PSObject.Properties['versionCode']) {
                $RemoteMax = [Math]::Max($RemoteMax, [int]$Existing.versionCode)
            }
        }
        $LocalMax = if ($StageDir) { 0 } else { Read-LocalLastBuildNumber }
        $PrevMax = [Math]::Max($RemoteMax, $LocalMax)
        if ($NoAutoBump -or $BaseBuildNumber -gt $PrevMax) {
            $BaseBuildNumber
        } elseif ($PrevMax -gt 0) {
            $PrevMax + 1
        } else {
            $BaseBuildNumber
        }
    } else {
        $BaseBuildNumber
    }

    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    $BuiltItems = foreach ($Target in $Platforms) {
        $LanHint = if ($EffectiveLanUrl) { " | OTA=$EffectiveLanUrl" } else { '' }
        Write-Host "正在打包 $Target（$ClientVersion+$EffectiveBuildNumber$LanHint）……"
        if ($Target -eq 'win') {
            New-WindowsPackage -BuildNumber $EffectiveBuildNumber -BakedLanUrl $EffectiveLanUrl
        } else {
            New-AndroidPackage -Target $Target -BuildNumber $EffectiveBuildNumber -BakedLanUrl $EffectiveLanUrl
        }
    }

    Write-Host '打包完成，产物：'
    $BuiltItems | ForEach-Object { $_.Path } | Write-Output

    if ($ShouldPublish) {
        Publish-LanPackages `
            -BuiltItems @($BuiltItems) `
            -DeployCfg $DeployCfg `
            -ClientVersion $ClientVersion `
            -BuildNumber $EffectiveBuildNumber `
            -ReleaseNote $Note `
            -LocalStageDir $StageDir `
            -AppMeta $Metadata
    }
}
finally {
    Pop-Location
}
