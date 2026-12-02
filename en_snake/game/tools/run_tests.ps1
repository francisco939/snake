<#
一键运行双分辨率自测（桌面 1440x900 + 手机 390x844）。
用法：
  powershell -ExecutionPolicy Bypass -File .\tools\run_tests.ps1
  powershell -ExecutionPolicy Bypass -File .\tools\run_tests.ps1 -Godot "D:\Apps\godot\Godot_v4.7.2-stable_win64.exe"
#>
param(
	[string]$Godot = "D:\Apps\godot\Godot_v4.7.2-stable_win64.exe",
	[string[]]$Sizes = @("1440x900", "390x844")
)

$ErrorActionPreference = "Continue"
$gameDir = Split-Path $PSScriptRoot -Parent
$enDir = Split-Path $gameDir -Parent
$logDir = Join-Path $enDir "game_shots\ci_logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

if (-not (Test-Path $Godot)) {
	Write-Error "找不到 Godot 可执行文件：$Godot"
	exit 2
}

$failed = 0
foreach ($size in $Sizes) {
	Write-Host ""
	Write-Host "===== TEST $size ====="
	$outLog = Join-Path $logDir "test_$size.out.log"
	$errLog = Join-Path $logDir "test_$size.err.log"
	$proc = Start-Process -FilePath $Godot `
		-ArgumentList @("--path", $gameDir, "res://test_main.tscn", "--", "--test", "--size=$size") `
		-NoNewWindow -Wait -PassThru `
		-RedirectStandardOutput $outLog -RedirectStandardError $errLog
	$code = $proc.ExitCode
	$output = Get-Content -Path $outLog -Encoding UTF8
	$output | ForEach-Object { Write-Host $_ }
	$errOutput = Get-Content -Path $errLog -Encoding UTF8
	if ($errOutput) { $errOutput | ForEach-Object { Write-Host $_ } }
	$result = $output | Where-Object { $_ -match '^RESULT ' } | Select-Object -Last 1
	if ($result) { Write-Host $result }
	if ($code -ne 0 -or -not ($result -and $result -match 'failures=0')) {
		$failed++
		Write-Host "----- $size FAILED (exit=$code) -----"
	}
}

if ($failed -gt 0) {
	Write-Host ""
	Write-Host "TEST FAILED: $failed size(s)"
	exit 1
}
Write-Host ""
Write-Host "TEST PASS: all sizes with 0 failures"
exit 0
