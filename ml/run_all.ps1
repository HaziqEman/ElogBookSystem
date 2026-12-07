param(
    [string]$Seeds = "1 2 3",
    [int]$Epochs = 5
)

$ErrorActionPreference = "Stop"
$mlDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectDirectory = Split-Path -Parent $mlDirectory
Push-Location $mlDirectory

try {
    $resultsDirectory = Join-Path $mlDirectory "results"
    New-Item -ItemType Directory -Force -Path $resultsDirectory | Out-Null
    $logPath = Join-Path $resultsDirectory "run_all.log"

    $pythonCommand = Get-Command python -ErrorAction Stop
    $pythonPath = $pythonCommand.Source
    if ($env:VIRTUAL_ENV) {
        $activeVenvPython = Join-Path $env:VIRTUAL_ENV "Scripts\python.exe"
        if (Test-Path $activeVenvPython) {
            $pythonPath = $activeVenvPython
        }
    } else {
        $projectVenvPython = Join-Path $projectDirectory ".venv\Scripts\python.exe"
        if (Test-Path $projectVenvPython) {
            $pythonPath = $projectVenvPython
        }
    }

    $seedValues = @($Seeds -split '[,\s]+' | Where-Object { $_ -ne "" })
    if ($seedValues.Count -eq 0) {
        throw "At least one seed is required."
    }
    if ($Epochs -lt 1) {
        throw "Epochs must be at least 1."
    }

    "=== Run started $(Get-Date -Format o) ===" | Tee-Object -FilePath $logPath -Append
    "Python: $pythonPath" | Tee-Object -FilePath $logPath -Append

    function Invoke-LoggedPython {
        param(
            [string]$StepName,
            [string[]]$Arguments
        )

        "`n=== $StepName ===" | Tee-Object -FilePath $logPath -Append
        $previousErrorActionPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = "Continue"
            & $pythonPath -u @Arguments 2>&1 | Tee-Object -FilePath $logPath -Append
            $exitCode = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousErrorActionPreference
        }
        if ($exitCode -ne 0) {
            throw "$StepName failed with exit code $exitCode. See $logPath"
        }
    }

    Invoke-LoggedPython "Approach A grouped CV" @("baseline_group_cv.py")
    $cvArguments = @("finetune.py", "--cv", "--cv-mode", "group", "--seeds") + $seedValues + @("--epochs", [string]$Epochs)
    Invoke-LoggedPython "Approach B grouped CV" $cvArguments
    $compareArguments = @("compare_cv.py", "--seeds") + $seedValues + @("--epochs", [string]$Epochs)
    Invoke-LoggedPython "Compare CV results" $compareArguments

    $finalConfig = Join-Path $mlDirectory "checker_ft\config.json"
    $finalClassifier = Join-Path $mlDirectory "checker_ft\classifier.pt"
    $finalEncoderConfig = Join-Path $mlDirectory "checker_ft\encoder\config.json"
    $finalTokenizerConfig = Join-Path $mlDirectory "checker_ft\tokenizer_config.json"
    $finalWasComplete = (Test-Path $finalConfig) -and
        (Test-Path $finalClassifier) -and
        (Test-Path $finalEncoderConfig) -and
        (Test-Path $finalTokenizerConfig)
    Invoke-LoggedPython "Train final Approach B model" @("finetune.py", "--final", "--epochs", [string]$Epochs, "--seed", "1")

    $thresholdsPath = Join-Path $mlDirectory "checker_ft\thresholds.json"
    if (-not (Test-Path $thresholdsPath) -or -not $finalWasComplete) {
        Invoke-LoggedPython "Write final CV thresholds" $compareArguments
    }

    $lockedSummary = Join-Path $resultsDirectory "locked_summary.md"
    if (Test-Path $lockedSummary) {
        "`n=== Locked evaluation skipped: summary already exists ===" | Tee-Object -FilePath $logPath -Append
    } else {
        Invoke-LoggedPython "One-time locked evaluation" @("compare_locked.py")
    }

    "`n=== Run completed $(Get-Date -Format o) ===" | Tee-Object -FilePath $logPath -Append
}
catch {
    $detail = $_.Exception.Message
    if ([string]::IsNullOrWhiteSpace($detail)) {
        $detail = $_.ToString()
    }
    $errorMessage = "run_all.ps1 stopped: $detail"
    Write-Output $errorMessage
    if ($logPath) {
        "`nERROR: $errorMessage" | Tee-Object -FilePath $logPath -Append
    }
    exit 1
}
finally {
    Pop-Location
}
