# =====================================================================
# PKMon 一键打包脚本（胡豪，第二次迭代 12-04 交付）
# 用法：powershell -File scripts/demo_pack.ps1 -Version v20
# 产物：dist/pkmon-demo-v20/（含 pkmon-demo.jar、runtime、启动演示.cmd）
# 注意：先关掉正在运行的演示服务，否则冒烟阶段会因端口 4180 被占用而失败
# =====================================================================
param(
    [Parameter(Mandatory = $true)]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

function Abort([string]$message) {
    Write-Host "[打包失败] $message" -ForegroundColor Red
    exit 1
}

$staticDir   = Join-Path $repoRoot 'server/src/main/resources/static'
$jarSource   = Join-Path $repoRoot 'server/target/pkmon-server-0.1.0.jar'
$packageDir  = Join-Path $repoRoot "dist/pkmon-demo-$Version"
$smokePort   = 4180

Write-Host "== PKMon 打包 $Version =="

# ---- 第 0 步：预检端口（手册要求先关正在运行的演示服务）----
$portBusy = Get-NetTCPConnection -LocalPort $smokePort -State Listen -ErrorAction SilentlyContinue
if ($portBusy) { Abort "端口 $smokePort 已被占用：先关掉正在运行的演示服务再打包" }

# ---- 第 1 步：前端构建 ----
Write-Host "[1/6] flutter build web --release"
Push-Location (Join-Path $repoRoot 'client')
try {
    flutter build web --release --no-web-resources-cdn --no-pub
    if ($LASTEXITCODE -ne 0) { Abort "前端构建失败，看上面日志" }
} finally { Pop-Location }

# ---- 第 2 步：清空旧静态资源并复制前端产物 ----
Write-Host "[2/6] 复制 client/build/web → server/src/main/resources/static"
if (Test-Path $staticDir) {
    Get-ChildItem $staticDir -Force | Remove-Item -Recurse -Force
}
try {
    Copy-Item (Join-Path $repoRoot 'client/build/web/*') $staticDir -Recurse -Force
} catch {
    Abort "复制失败：目录被占用（$($_.Exception.Message)）"
}

# ---- 第 3 步：后端构建 ----
Write-Host "[3/6] mvn -B -o -DskipTests package"
Push-Location (Join-Path $repoRoot 'server')
try {
    mvn -B -o -DskipTests package
    if ($LASTEXITCODE -ne 0) { Abort "后端构建失败" }
} finally { Pop-Location }
if (-not (Test-Path $jarSource)) { Abort "后端构建失败：未找到 $jarSource" }

# ---- 第 4 步：组装交付包 ----
Write-Host "[4/6] 组装 $packageDir"
New-Item -ItemType Directory -Force -Path $packageDir | Out-Null
Copy-Item $jarSource (Join-Path $packageDir 'pkmon-demo.jar') -Force
# runtime：能拿到本机 JAVA_HOME 就随包带上（解压即可启动，不要求装 Java）
$javaHome = $env:JAVA_HOME
if ($javaHome -and (Test-Path (Join-Path $javaHome 'bin/java.exe'))) {
    Write-Host "      随包复制运行时：$javaHome → runtime/"
    robocopy $javaHome (Join-Path $packageDir 'runtime') /E /NFL /NDL /NJH /NJS `
        /XD "$javaHome\jmods" /XF src.zip | Out-Null
    if ($LASTEXITCODE -ge 8) { Abort "复制运行时失败（robocopy exit=$LASTEXITCODE）" }
} else {
    Write-Warning "未找到 JAVA_HOME，交付包不含 runtime；目标机器需已安装 Java 或后续用 jlink 裁剪运行时"
}
$launcher = @'
@echo off
cd /d %~dp0
if exist runtime\bin\java.exe (
    set "JAVA_EXE=runtime\bin\java.exe"
) else (
    set "JAVA_EXE=java"
)
echo PKMon 演示服务启动中：http://127.0.0.1:4180
%JAVA_EXE% -jar pkmon-demo.jar
'@
Set-Content -Path (Join-Path $packageDir '启动演示.cmd') -Value $launcher -Encoding UTF8

# ---- 第 5 步：SHA256 ----
Write-Host "[5/6] 计算 SHA256"
$hash = (Get-FileHash (Join-Path $packageDir 'pkmon-demo.jar') -Algorithm SHA256).Hash
Write-Host "pkmon-demo.jar SHA256 = $hash"

# ---- 第 6 步：冒烟 ----
Write-Host "[6/6] 冒烟：启动一次，验证 / 与缺参登录"
$javaExe = Join-Path $packageDir 'runtime/bin/java.exe'
if (-not (Test-Path $javaExe)) { $javaExe = 'java' }
$proc = Start-Process -FilePath $javaExe -ArgumentList '-jar', 'pkmon-demo.jar' `
    -WorkingDirectory $packageDir -WindowStyle Hidden -PassThru
try {
    $ready = $false
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Seconds 1
        if ($proc.HasExited) { Abort "冒烟失败：服务没起来或路由没生效（进程提前退出，退出码 $($proc.ExitCode)）" }
        try {
            $resp = Invoke-WebRequest -Uri "http://127.0.0.1:$smokePort/" -UseBasicParsing -TimeoutSec 2
            if ($resp.StatusCode -eq 200) { $ready = $true; break }
        } catch { }
    }
    if (-not $ready) { Abort "冒烟失败：服务没起来或路由没生效（60 秒内 / 未返回 200）" }

    # 兼容 Windows PowerShell 5.1（无 -SkipHttpErrorCheck）：4xx 也照常读响应体
    try {
        $login = Invoke-WebRequest -Uri "http://127.0.0.1:$smokePort/api/v1/auth/login" `
            -Method Post -ContentType 'application/json' -Body '{}' `
            -UseBasicParsing -TimeoutSec 5
        $loginContent = $login.Content
    } catch {
        $resp = $_.Exception.Response
        if ($null -eq $resp) { Abort "冒烟失败：登录接口无响应（$($_.Exception.Message)）" }
        $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
        $loginContent = $reader.ReadToEnd()
    }
    $body = $loginContent | ConvertFrom-Json
    if ($body.code -ne 40001) { Abort "冒烟失败：缺参登录应返回 40001，实际 $($body.code)" }
    Write-Host "冒烟通过：/ 返回 200，缺参登录返回 40001"
} finally {
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
}

Write-Host "== 完成：$packageDir（jar SHA256 = $hash）=="
