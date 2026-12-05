# =====================================================================
# PKMon 瓦片预拉脚本（胡豪，第二次迭代 12-06 交付；12-05 回填闫昕常量）
# 用法：powershell -File scripts/prefetch_tiles.ps1
#       （默认值即校园全范围 zoom 15-18；可用参数覆盖：-SourceUrl -MinLat -MaxLat
#        -MinLng -MaxLng -MinZoom -MaxZoom -OutDir）
# 行为：按 Web Mercator 计算覆盖范围的 {z}/{x}/{y}，下载到 tiles/；
#       已存在的文件跳过（断点续拉）；结束打印统计（总数/成功/失败/跳过）。
# 常量来源（2026-12-05 已合入主线）：
#   - 瓦片源：client/lib/features/map/tile_source.dart（高德矢量 style=8，子域 1-4）
#   - 校园范围：client/lib/core/geo/campus_points.dart（5 个 GCJ-02 坐标点 + 半径）
#     取 5 点最小外接框，外扩「最大半径 150m + 余量 100m」。
# 坐标系注意：campus_points 与高德瓦片同为 GCJ-02，无需换算直接计算瓦片号。
# =====================================================================
param(
    # 闫昕 tile_source.dart 的矢量底图模板；{s} 在高光子域 1-4 间轮换
    [string]$SourceUrl = 'https://webrd0{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
    [double]$MinLat = 39.98962,   # campus_points 最小纬度 39.991863 - 250m
    [double]$MaxLat = 40.00531,   # campus_points 最大纬度 40.003065 + 250m
    [double]$MinLng = 116.30306,  # campus_points 最小经度 116.305994 - 250m（按纬度 40 换算）
    [double]$MaxLng = 116.31876,  # campus_points 最大经度 116.315830 + 250m
    [int]$MinZoom = 15,
    [int]$MaxZoom = 18,
    [string]$OutDir = 'tiles'
)

$ErrorActionPreference = 'Stop'

if ($SourceUrl -eq '' -or $MinLat -ge $MaxLat -or $MinLng -ge $MaxLng) {
    Write-Host "[预拉失败] 参数不合法：SourceUrl 为空或范围上下界颠倒。" -ForegroundColor Red
    exit 1
}

function LonToTileX([double]$lon, [int]$z) {
    [math]::Floor(($lon + 180.0) / 360.0 * [math]::Pow(2, $z))
}
function LatToTileY([double]$lat, [int]$z) {
    $rad = $lat * [math]::PI / 180.0
    [math]::Floor((1.0 - [math]::Log([math]::Tan($rad) + 1.0 / [math]::Cos($rad)) / [math]::PI) / 2.0 * [math]::Pow(2, $z))
}

Write-Host ("范围：lat {0:F5}~{1:F5}, lng {2:F5}~{3:F5}, zoom {4}-{5}" -f $MinLat, $MaxLat, $MinLng, $MaxLng, $MinZoom, $MaxZoom)

# ---- 第 2、3 步：计算瓦片编号并逐个下载（第 4 步：已存在跳过，断点续拉）----
$total = 0; $ok = 0; $failed = 0; $skipped = 0
$failedList = New-Object System.Collections.Generic.List[string]
$subdomain = 0   # 高光子域 1-4 轮换

for ($z = $MinZoom; $z -le $MaxZoom; $z++) {
    $x0 = [int](LonToTileX $MinLng $z); $x1 = [int](LonToTileX $MaxLng $z)
    $y0 = [int](LatToTileY $MaxLat $z); $y1 = [int](LatToTileY $MinLat $z)
    for ($x = $x0; $x -le $x1; $x++) {
        for ($y = $y0; $y -le $y1; $y++) {
            $total++
            $subdomain = ($subdomain % 4) + 1
            $url = $SourceUrl.Replace('{s}', "$subdomain").Replace('{z}', "$z").Replace('{x}', "$x").Replace('{y}', "$y")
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
