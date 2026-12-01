<#
把当前测试截图更新为视觉回归基线。
用法：
  powershell -ExecutionPolicy Bypass -File .\tools\update_visual_baseline.ps1
基线目录：en_snake/visual_baseline/<size>/
#>
param(
	[string[]]$Sizes = @("1440x900", "390x844")
)

$ErrorActionPreference = "Stop"
$gameDir = Split-Path $PSScriptRoot -Parent
$enDir = Split-Path $gameDir -Parent
$shotRoot = Join-Path $enDir "game_shots"
$baseRoot = Join-Path $enDir "visual_baseline"

$total = 0
foreach ($size in $Sizes) {
	$src = Join-Path $shotRoot $size
	$dst = Join-Path $baseRoot $size
	if (-not (Test-Path $src)) {
		Write-Error "缺少截图目录：$src，请先运行 tools\run_tests.ps1"
		exit 2
	}
	New-Item -ItemType Directory -Force -Path $dst | Out-Null
	$files = Get-ChildItem -Path $src -Filter "*.png" -File
	foreach ($f in $files) {
		Copy-Item -Path $f.FullName -Destination (Join-Path $dst $f.Name) -Force
	}
	Write-Host ("baseline {0}: {1} images -> {2}" -f $size, $files.Count, $dst)
	$total += $files.Count
}
Write-Host "DONE: $total baseline images updated"
exit 0
