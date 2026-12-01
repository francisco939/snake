<#
把当前测试截图与视觉基线做容差比对，输出差异图和报告。
用法：
  powershell -ExecutionPolicy Bypass -File .\tools\compare_visual_baseline.ps1
  powershell -ExecutionPolicy Bypass -File .\tools\compare_visual_baseline.ps1 -ChannelTolerance 24 -MaxDiffRatio 0.03
基线目录：en_snake/visual_baseline/<size>/，当前截图：en_snake/game_shots/<size>/
差异图：en_snake/game_shots/<size>/diffs/<name>.diff.png
#>
param(
	[string[]]$Sizes = @("1440x900", "390x844"),
	[int]$ChannelTolerance = 24,
	[double]$MaxDiffRatio = 0.05
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$cs = @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class VisualDiff
{
    public static string Compare(string basePath, string shotPath, string diffPath, int tolerance, double maxRatio)
    {
        using (var a = new Bitmap(basePath))
        using (var b = new Bitmap(shotPath))
        {
            if (a.Width != b.Width || a.Height != b.Height)
                return "FAIL|SIZE|" + a.Width + "x" + a.Height + "|" + b.Width + "x" + b.Height + "|1.0000";

            int w = a.Width, h = a.Height;
            var ad = a.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var bd = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            int stride = Math.Abs(ad.Stride);
            long bytes = (long)stride * h;
            byte[] ab = new byte[bytes];
            byte[] bb = new byte[bytes];
            Marshal.Copy(ad.Scan0, ab, 0, (int)bytes);
            Marshal.Copy(bd.Scan0, bb, 0, (int)bytes);
            a.UnlockBits(ad);
            b.UnlockBits(bd);

            long diffPixels = 0;
            using (var diffBmp = new Bitmap(w, h, PixelFormat.Format32bppArgb))
            {
                var dd = diffBmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
                byte[] db = new byte[bytes];
                for (int y = 0; y < h; y++)
                {
                    int row = y * stride;
                    for (int x = 0; x < w; x++)
                    {
                        int i = row + x * 4;
                        int d0 = Math.Abs(ab[i] - bb[i]);
                        int d1 = Math.Abs(ab[i + 1] - bb[i + 1]);
                        int d2 = Math.Abs(ab[i + 2] - bb[i + 2]);
                        int m = Math.Max(d0, Math.Max(d1, d2));
                        if (m > tolerance)
                        {
                            diffPixels++;
                            db[i] = 40; db[i + 1] = 40; db[i + 2] = 230; db[i + 3] = 255;
                        }
                        else
                        {
                            byte g = (byte)((ab[i] + ab[i + 1] + ab[i + 2]) / 9);
                            db[i] = g; db[i + 1] = g; db[i + 2] = g; db[i + 3] = 255;
                        }
                    }
                }
                Marshal.Copy(db, 0, dd.Scan0, (int)bytes);
                diffBmp.UnlockBits(dd);
                diffBmp.Save(diffPath, ImageFormat.Png);
            }

            double ratio = (double)diffPixels / ((double)w * (double)h);
            string verdict = ratio <= maxRatio ? "PASS" : "FAIL";
            return verdict + "|" + diffPixels + "|" + ratio.ToString("0.0000") + "|" + w + "x" + h;
        }
    }
}
'@

if (-not ("VisualDiff" -as [type])) {
	Add-Type -TypeDefinition $cs -ReferencedAssemblies @("System.Drawing")
}

$gameDir = Split-Path $PSScriptRoot -Parent
$enDir = Split-Path $gameDir -Parent
$shotRoot = Join-Path $enDir "game_shots"
$baseRoot = Join-Path $enDir "visual_baseline"
$report = Join-Path $shotRoot "visual_diff_report.txt"
$lines = @()
$fail = 0
$total = 0

foreach ($size in $Sizes) {
	$baseDir = Join-Path $baseRoot $size
	$shotDir = Join-Path $shotRoot $size
	$diffDir = Join-Path $shotDir "diffs"
	New-Item -ItemType Directory -Force -Path $diffDir | Out-Null
	if (-not (Test-Path $baseDir)) {
		$lines += "MISSING_BASELINE $size $baseDir"
		Write-Host "MISSING_BASELINE $size：请先运行 tools\update_visual_baseline.ps1"
		$fail++
		continue
	}
	$baselines = Get-ChildItem -Path $baseDir -Filter "*.png" -File
	foreach ($img in $baselines) {
		$total++
		$shot = Join-Path $shotDir $img.Name
		$diff = Join-Path $diffDir ($img.BaseName + ".diff.png")
		if (-not (Test-Path $shot)) {
			$lines += "MISSING_SHOT $size/$($img.Name)"
			Write-Host "MISSING_SHOT $size/$($img.Name)"
			$fail++
			continue
		}
		$r = [VisualDiff]::Compare($img.FullName, $shot, $diff, $ChannelTolerance, $MaxDiffRatio)
		$parts = $r.Split('|')
		$verdict = $parts[0]
		$line = "{0} {1}/{2} pixels={3} ratio={4}" -f $verdict, $size, $img.Name, $parts[1], $parts[2]
		$lines += $line
		Write-Host $line
		if ($verdict -ne "PASS") {
			$fail++
			Write-Host ("  diff: {0}" -f $diff)
		}
	}
}

$summary = "VISUAL_DIFF total=$total failed=$fail tolerance=$ChannelTolerance max_ratio=$MaxDiffRatio"
$lines += $summary
Set-Content -Path $report -Value $lines -Encoding UTF8
Write-Host $summary
Write-Host "report: $report"
if ($fail -gt 0) { exit 1 }
exit 0
