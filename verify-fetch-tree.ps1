# 分发仓自检：根 manifest.json 与它声称的取件树是否一致。
#
# 为什么需要：这份清单是 `更新器 --fetch` 的唯一依据，path 同时是"下载 URL 的相对路径"
# 和"安装根里的落点"（UpdateSource.DownloadSubset 直接 ResolveWithin(targetDir, path)）。
# 所以它错了不会报错，只会静默装错文件或校验失败。历史上踩过的坑见 R4。
#
# 唯一解释器：pwsh 7。禁网、只读、幂等。

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
Set-Location $repo

$fail = @()
function Bad([string]$msg) { $script:fail += $msg }

$manifestPath = Join-Path $repo 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) { Write-Host 'FAIL: manifest.json 不存在'; exit 1 }
$m = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json

# R1 非空 + fileCount 自洽（空集合会让后面所有检查真空通过）
if (-not $m.files -or $m.files.Count -eq 0) { Bad 'R1 manifest.files 为空' }
if ($m.fileCount -ne $m.files.Count) { Bad "R1 fileCount=$($m.fileCount) 实际 $($m.files.Count)" }

$required = Get-Content -LiteralPath (Join-Path $repo 'required-files.json') -Raw | ConvertFrom-Json
$modules = @($required.files | Where-Object { $_.stage -eq 'modules' } | ForEach-Object { $_.path })

foreach ($f in $m.files) {
    $local = Join-Path $repo ($f.path -replace '/', '\')

    # R2 清单里的每条都必须真的在树里
    if (-not (Test-Path -LiteralPath $local)) { Bad "R2 缺文件：$($f.path)"; continue }

    # R3 大小与哈希必须对得上磁盘
    $len = (Get-Item -LiteralPath $local).Length
    if ($len -ne $f.size) { Bad "R3 大小不符：$($f.path) 清单 $($f.size) 磁盘 $len" }
    $sha = (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash.ToLower()
    if ($sha -ne $f.sha256) { Bad "R3 哈希不符：$($f.path)" }

    # R4 文本类清单大小必须是 blob（LF）字节，不能是 Windows 工作区字节。
    #    raw.githubusercontent 服务的是 blob；core.autocrlf=true 时提交会把 CRLF 归一成 LF，
    #    于是"工作区 93,672 B / blob 74,960 B"这种差值会让下载端 SHA256 必然对不上。
    #    2026-12-07 就是把这个差值误判成"上游截断"的，所以这条要钉死在门禁里。
    if ($f.path -match '\.(txt|json|md|yml|yaml|ps1|csv)$') {
        $bytes = [IO.File]::ReadAllBytes($local)
        $crlf = 0
        for ($i = 0; $i -lt $bytes.Length - 1; $i++) { if ($bytes[$i] -eq 13 -and $bytes[$i + 1] -eq 10) { $crlf++ } }
        $normalizes = (& git config core.autocrlf) 2>$null
        $blobSize = if ($normalizes -match 'true|input') { $bytes.Length - $crlf } else { $bytes.Length }
        if ($blobSize -ne $f.size) {
            Bad "R4 清单大小不是 blob 字节：$($f.path) 清单 $($f.size) blob 应为 $blobSize（工作区 $($bytes.Length) 含 $crlf 个 CRLF）"
        }
    }
}

# R5 平铺在根的模块 exe 必须被 required-files 的 modules 面认领，否则"发出去没人装"
foreach ($f in $m.files) {
    if ($f.path -like '*/*') { continue }
    if ($modules -notcontains $f.path) { Bad "R5 根文件不在 required-files(stage=modules)：$($f.path)" }
}

# R6 engines/ocr 资产树与清单条目双向相等（防树里有清单没提的文件）
$ocrRoot = Join-Path $repo 'engines\ocr'
$inTree = @(Get-ChildItem -LiteralPath $ocrRoot -Recurse -File | ForEach-Object {
    'engines/ocr/' + $_.FullName.Substring($ocrRoot.Length + 1).Replace('\', '/')
})
$inManifest = @($m.files | Where-Object { $_.path -like 'engines/ocr/*' } | ForEach-Object { $_.path })
$missing = $inTree | Where-Object { $inManifest -notcontains $_ }
$extra = $inManifest | Where-Object { $inTree -notcontains $_ }
foreach ($x in $missing) { Bad "R6 树里有、清单没提：$x" }
foreach ($x in $extra) { Bad "R6 清单提了、树里没有：$x" }

if ($fail.Count) {
    Write-Host "FAIL: $($fail.Count) 处不一致"
    $fail | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "PASS: $($m.files.Count) 条取件条目（$($inManifest.Count) 条资产 + $($modules.Count) 个模块面）"
exit 0
