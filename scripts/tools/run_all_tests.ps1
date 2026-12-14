param(
	[string]$GodotPath = "C:\Users\USUARIO\Downloads\Godot_v4.6.2-stable_win64.exe\Godot_v4.6.2-stable_win64_console.exe",
	[int]$TimeoutSeconds = 120,
	[string]$Filter = "*"
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $GodotPath)) {
	Write-Error "Godot executable not found at '$GodotPath'."
	exit 1
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

$testFiles = @()
$rootTests = Get-ChildItem -Path $repoRoot -Filter "test_*_runtime.gd" -File
if ($rootTests) { $testFiles += $rootTests }

$unitDir = Join-Path $repoRoot "test\unit"
if (Test-Path $unitDir) {
	$unitTests = Get-ChildItem -Path $unitDir -Filter "test_*.gd" -File
	if ($unitTests) { $testFiles += $unitTests }
}

$selectedTests = $testFiles |
	Where-Object {
		$rel = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
		($_.Name -like $Filter) -or ($rel -like $Filter)
	} |
	Sort-Object { $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/') }

$totalCount = $selectedTests.Count
if ($totalCount -eq 0) {
	Write-Warning "No tests matched filter '$Filter'."
	exit 0
}

Write-Host "Running $totalCount tests (Timeout=${TimeoutSeconds}s)..."

$passCount = 0
$failCount = 0
$timeoutCount = 0
$failures = @()
$errorPattern = "SCRIPT ERROR:|Parse Error:|Compile Error:|Error calling deferred method:"

foreach ($file in $selectedTests) {
	$relPath = $file.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
	$sw = [System.Diagnostics.Stopwatch]::StartNew()

	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $GodotPath
	$psi.Arguments = "--headless -s `"res://$relPath`""
	$psi.WorkingDirectory = $repoRoot
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.CreateNoWindow = $true

	$proc = [System.Diagnostics.Process]::Start($psi)
	$outTask = $proc.StandardOutput.ReadToEndAsync()
	$errTask = $proc.StandardError.ReadToEndAsync()

	$timedOut = -not $proc.WaitForExit($TimeoutSeconds * 1000)
	if ($timedOut) {
		try { $proc.Kill() } catch {}
		$exitCode = -1
	} else {
		$proc.WaitForExit()
		$exitCode = $proc.ExitCode
	}
	$sw.Stop()
	$elapsedSec = [Math]::Round($sw.Elapsed.TotalSeconds, 2)

	$stdout = ""
	$stderr = ""
	try { $stdout = $outTask.Result } catch {}
	try { $stderr = $errTask.Result } catch {}
	$combined = ($stdout + "`n" + $stderr).Trim()
	$lines = @()
	if (-not [string]::IsNullOrEmpty($combined)) {
		$lines = $combined -split "`r?`n"
	}

	$scriptErrorLines = @($lines | Where-Object { $_ -match $errorPattern })

	if ($timedOut) {
		$timeoutCount++
		Write-Host ("TIMEOUT [{0,6:N2}s] {1}" -f $elapsedSec, $relPath) -ForegroundColor Yellow
		$tail = ($lines | Select-Object -Last 6) -join " | "
		$failures += [PSCustomObject]@{
			Test   = $relPath
			Status = "TIMEOUT"
			Exit   = $exitCode
			Detail = $tail
		}
	} elseif ($exitCode -ne 0 -or $scriptErrorLines.Count -gt 0) {
		$failCount++
		Write-Host ("FAIL    [{0,6:N2}s] {1} (exit={2})" -f $elapsedSec, $relPath, $exitCode) -ForegroundColor Red
		$errSnippets = @($lines | Where-Object { $_ -match "ERROR:|SCRIPT ERROR:|Parse Error:|Compile Error:|Error calling deferred method:|CrashHandler|FAIL" } | Select-Object -First 8)
		if ($errSnippets.Count -eq 0) {
			$errSnippets = @($lines | Select-Object -Last 6)
		}
		$failures += [PSCustomObject]@{
			Test   = $relPath
			Status = "FAIL"
			Exit   = $exitCode
			Detail = ($errSnippets -join " | ")
		}
	} else {
		$passCount++
		Write-Host ("PASS    [{0,6:N2}s] {1}" -f $elapsedSec, $relPath) -ForegroundColor Green
	}
}

Write-Host ""
Write-Host ("SUMMARY: TOTAL={0} PASS={1} FAIL={2} TIMEOUT={3}" -f $totalCount, $passCount, $failCount, $timeoutCount)

if ($failures.Count -gt 0) {
	Write-Host ""
	Write-Host "--- FAILURE DETAILS ---" -ForegroundColor Red
	foreach ($f in $failures) {
		Write-Host ("[{0}] {1} (exit={2}): {3}" -f $f.Status, $f.Test, $f.Exit, $f.Detail)
	}
	exit 1
}

exit 0
