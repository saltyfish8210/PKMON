# =====================================================================
# PKMon 瓦片预拉脚本（胡豪，第二次迭代 12-06 交付）
# 用法（瓦片源常量到位后）：
#   powershell -File scripts/prefetch_tiles.ps1 -SourceUrl "https://<瓦片源>/{z}/{x}/{y}.png" `
#       -CenterLat 39.9930 -CenterLng 116.3060 -RadiusKm 1.5
# 行为：按 Web Mercator 计算 zoom 15-18 覆盖的 {z}/{x}/{y}，下载到 tiles/；
#       已存在的文件跳过（断点续拉）；结束打印统计（总数/成功/失败/跳过）。
# 说明：校园范围与瓦片源地址以闫昕的 features/map/tile_source.dart、campus_points.dart
#       为准；常量合入前本脚本不带默认值，避免拉错范围。
# =====================================================================
param(
    [string]$SourceUrl = '',
    [double]$CenterLat = [double]::NaN,
    [double]$CenterLng = [double]::NaN,
    [double]$RadiusKm  = 1.5,
    [int]$MinZoom = 15,
    [int]$MaxZoom = 18,
    [string]$OutDir = 'tiles'
)

$ErrorActionPreference = 'Stop'

# ---- 第 1 步：校园范围（等闫昕常量；未传参则明确失败，不猜范围）----
if ([double]::IsNaN($CenterLat) -or [double]::IsNaN($CenterLng) -or $SourceUrl -eq '') {
    Write-Host "[预拉失败] 还没有瓦片源或校园范围参数。" -ForegroundColor Red
    Write-Host "  等闫昕合入 features/map/tile_source.dart（瓦片地址）与 campus_points.dart（坐标+半径）后，"
    Write-Host "  用参数传入：-SourceUrl -CenterLat -CenterLng -RadiusKm（或把常量填进本脚本的默认值）。"
    exit 1
}

function LonToTileX([double]$lon, [int]$z) {
    [math]::Floor(($lon + 180.0) / 360.0 * [math]::Pow(2, $z))
}
function LatToTileY([double]$lat, [int]$z) {
    $rad = $lat * [math]::PI / 180.0
    [math]::Floor((1.0 - [math]::Log([math]::Tan($rad) + 1.0 / [math]::Cos($rad)) / [math]::PI) / 2.0 * [math]::Pow(2, $z))
}

$latDelta = $RadiusKm / 111.32
$lngDelta = $RadiusKm / (111.32 * [math]::Cos($CenterLat * [math]::PI / 180.0))
$minLat = $CenterLat - $latDelta; $maxLat = $CenterLat + $latDelta
$minLng = $CenterLng - $lngDelta; $maxLng = $CenterLng + $lngDelta
Write-Host ("范围：lat {0:F5}~{1:F5}, lng {2:F5}~{3:F5}, 半径 {4} km" -f $minLat, $maxLat, $minLng, $maxLng, $RadiusKm)

# ---- 第 2、3 步：计算瓦片编号并逐个下载（第 4 步：已存在跳过，断点续拉）----
$total = 0; $ok = 0; $failed = 0; $skipped = 0
$failedList = New-Object System.Collections.Generic.List[string]

for ($z = $MinZoom; $z -le $MaxZoom; $z++) {
    $x0 = [int](LonToTileX $minLng $z); $x1 = [int](LonToTileX $maxLng $z)
    $y0 = [int](LatToTileY $maxLat $z); $y1 = [int](LatToTileY $minLat $z)
    for ($x = $x0; $x -le $x1; $x++) {
        for ($y = $y0; $y -le $y1; $y++) {
            $total++
            $url = $SourceUrl.Replace('{z}', "$z").Replace('{x}', "$x").Replace('{y}', "$y")
            $tileDir = Join-Path $OutDir "$z/$x"
            $tilePath = Join-Path $tileDir "$y.png"
            if (Test-Path $tilePath) { $skipped++; continue }   # 断点续拉
            try {
                New-Item -ItemType Directory -Force -Path $tileDir | Out-Null
                Invoke-WebRequest -Uri $url -OutFile $tilePath -TimeoutSec 15 `
                    -Headers @{ 'User-Agent' = 'PKMon-prefetch/1.0 (campus demo)' }
                if ((Get-Item $tilePath).Length -le 0) { throw '下载内容为空' }
                $ok++
            } catch {
                $failed++
                $failedList.Add("$z/$x/$y : $($_.Exception.Message)")
                if (Test-Path $tilePath) { Remove-Item $tilePath -Force }   # 残片不留
            }
        }
    }
}

# ---- 第 5 步：统计 ----
Write-Host "== 预拉统计 =="
Write-Host "共 $total 张 | 成功 $ok | 失败 $failed | 已存在跳过 $skipped"
if ($failedList.Count -gt 0) {
    Write-Host "失败清单（重跑本脚本即断点续拉）：" -ForegroundColor Yellow
    $failedList | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "客户端读取方式：优先 FileTileProvider('tiles/{z}/{x}/{y}.png')，缺失时回落网络。"
