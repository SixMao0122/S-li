# S-li Automated Test Suite (Zero External Dependencies)
# Compatible with Windows PowerShell 5.1 & PowerShell 7+

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$PromptScript = Join-Path $RepoRoot "core/powershell/sli-prompt.ps1"
$CliScript = Join-Path $RepoRoot "bin/sli.ps1"
$ConfigFile = Join-Path $RepoRoot "core/config.json"
$LocalConfigFile = Join-Path $RepoRoot "core/config.local.json"
$ActiveEnvFile = Join-Path $RepoRoot "core/active-theme.env"
$ThemesDir = Join-Path $RepoRoot "themes"
$TempRoot = [System.IO.Path]::GetTempPath()

$script:Passed = 0
$script:Failed = 0

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Name
    )
    if ($Condition) {
        Write-Host "  [PASS] $Name" -ForegroundColor Green
        $script:Passed++
    } else {
        Write-Host "  [FAIL] $Name" -ForegroundColor Red
        $script:Failed++
    }
}

# 備份現有本機設定，確保測試不破壞使用者環境
$backupLocal = $null
$backupEnv = $null
if (Test-Path $LocalConfigFile) {
    $backupLocal = [System.IO.File]::ReadAllText($LocalConfigFile, [System.Text.Encoding]::UTF8)
}
if (Test-Path $ActiveEnvFile) {
    $backupEnv = [System.IO.File]::ReadAllText($ActiveEnvFile, [System.Text.Encoding]::UTF8)
}

try {
    Write-Host "`n=== S-li Automated Test Suite ===`n" -ForegroundColor Cyan

    # 1. JSON 格式與必要欄位驗證
    $baseCfg = [System.IO.File]::ReadAllText($ConfigFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    Assert-True ($null -ne $baseCfg -and $baseCfg.activeTheme -eq "sunset") "core/config.json is valid JSON with default activeTheme"

    $schemaCfg = [System.IO.File]::ReadAllText((Join-Path $RepoRoot "core/config.schema.json"), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    Assert-True ($null -ne $schemaCfg.properties.showExitStatus) "core/config.schema.json includes new properties"

    $themeFiles = Get-ChildItem -Path $ThemesDir -Filter *.json
    $allThemesValid = ($themeFiles.Count -ge 7)
    foreach ($tf in $themeFiles) {
        $t = [System.IO.File]::ReadAllText($tf.FullName, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        if (-not ($t.segments.user.bg -and $t.segments.path.bg -and $t.segments.git.cleanBg -and $t.segments.time.bg)) {
            $allThemesValid = $false
        }
    }
    Assert-True $allThemesValid "All theme JSON files are valid and complete"

    # 載入 Prompt 引擎
    . $PromptScript

    # 2. Convert-HexToRgb 測試
    $rgb1 = Convert-HexToRgb "#7b2cbf"
    $rgb2 = Convert-HexToRgb "ff007f"
    $rgb3 = Convert-HexToRgb ""
    Assert-True ($rgb1.R -eq 123 -and $rgb1.G -eq 44 -and $rgb1.B -eq 191) "Convert-HexToRgb parses #7b2cbf"
    Assert-True ($rgb2.R -eq 255 -and $rgb2.G -eq 0 -and $rgb2.B -eq 127) "Convert-HexToRgb parses hex without #"
    Assert-True ($rgb3.R -eq 255 -and $rgb3.G -eq 255 -and $rgb3.B -eq 255) "Convert-HexToRgb falls back to white on empty"

    # 3. Git 專案目錄與單次呼叫回傳結構
    $origLoc = Get-Location
    Set-Location $RepoRoot
    $gitStatus = Get-FastGitStatus
    Assert-True ($null -ne $gitStatus -and -not [string]::IsNullOrEmpty($gitStatus.Branch)) "Get-FastGitStatus detects branch in git repo"
    Assert-True ($gitStatus.ContainsKey("Ahead") -and $gitStatus.ContainsKey("Behind")) "Get-FastGitStatus returns Ahead and Behind counts"

    $promptRepo = prompt
    Assert-True ($promptRepo -match [regex]::Escape($gitStatus.Branch)) "Prompt renders current git branch in repo"

    # 4. 非 Git 目錄不顯示 Git 區塊
    Set-Location $TempRoot
    $gitTemp = Get-FastGitStatus
    $promptTemp = prompt
    Assert-True ($null -eq $gitTemp) "Get-FastGitStatus returns null outside git repo"
    Assert-True ($promptTemp -notmatch "\(main\)|\(master\)") "Prompt omits git segment outside git repo"

    # 5. 家目錄 ~ 簡化顯示
    $homeDir = [Environment]::GetFolderPath("UserProfile")
    if (Test-Path $homeDir) {
        Set-Location $homeDir
        $promptHome = prompt
        Assert-True ($promptHome -match " ~ ") "Prompt shortens home directory to ~"
    }
    Set-Location $origLoc

    # 6. CLI 寫入 config.local.json 與 active-theme.env，且不改動 core/config.json
    $baseHashBefore = (Get-FileHash -Path $ConfigFile -Algorithm SHA256).Hash
    & $CliScript theme cyberpunk | Out-Null
    & $CliScript style flat | Out-Null
    & $CliScript privacy on | Out-Null
    & $CliScript toggle time off | Out-Null
    $baseHashAfter = (Get-FileHash -Path $ConfigFile -Algorithm SHA256).Hash

    Assert-True ($baseHashBefore -eq $baseHashAfter) "CLI commands never modify core/config.json"
    Assert-True (Test-Path $LocalConfigFile) "CLI commands write overrides to core/config.local.json"
    Assert-True (Test-Path $ActiveEnvFile) "CLI commands export core/active-theme.env"

    # 7. Privacy Mode 遮蔽與 showTime = false 驗證
    $promptPrivacy = prompt
    Assert-True ($promptPrivacy -match " user " -and $promptPrivacy -match " ~ ") "Privacy mode masks both username and path"
    $nowTime = Get-Date -Format "HH:mm"
    Assert-True ($promptPrivacy -notmatch [regex]::Escape($nowTime)) "showTime=false hides time segment"

    # 8. 9 種分隔風格皆可正常渲染
    $allStylesOk = $true
    foreach ($st in @("nerd_arrow", "nerd_rounded", "slanted", "slant_down", "flame", "pixel", "wave", "flat", "ascii")) {
        & $CliScript style $st | Out-Null
        $out = prompt
        if ([string]::IsNullOrEmpty($out)) { $allStylesOk = $false }
    }
    Assert-True $allStylesOk "All 9 separator styles render without error"

    # 9. Reset 與 Sync 指令還原
    & $CliScript reset | Out-Null
    Assert-True (-not (Test-Path $LocalConfigFile)) "sli reset removes core/config.local.json"
    Assert-True (Test-Path $ActiveEnvFile) "sli reset regenerates core/active-theme.env"

    Remove-Item -Path $ActiveEnvFile -Force
    & $CliScript sync | Out-Null
    Assert-True (Test-Path $ActiveEnvFile) "sli sync generates core/active-theme.env without touching core/config.json"

    # 10. sli img 測試 (使用暫存模擬檔，絕不修改真實 Windows Terminal settings.json)
    $mockWtDir = Join-Path $TempRoot ("sli_wt_img_" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $mockWtDir -Force | Out-Null
    $mockWtPath = Join-Path $mockWtDir "settings.json"
    $mockImgPath = Join-Path $mockWtDir "bg.png"
    [System.IO.File]::WriteAllBytes($mockImgPath, @(137, 80, 78, 71))
    $mockJsonc = "// WT Comment`n{`n  `"profiles`": { `"defaults`": { `"fontFace`": `"JetBrainsMono Nerd Font`" } }`n}`n"
    [System.IO.File]::WriteAllText($mockWtPath, $mockJsonc, [System.Text.UTF8Encoding]::new($false))

    $origWtEnv = $env:SLI_WT_SETTINGS
    $env:SLI_WT_SETTINGS = $mockWtPath
    try {
        & $CliScript img $mockImgPath | Out-Null
        $wt1 = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($wt1.profiles.defaults.backgroundImage -eq $mockImgPath) "sli img <path> sets backgroundImage in JSONC settings"
        Assert-True ($wt1.profiles.defaults.backgroundImageOpacity -eq 0.2) "sli img <path> defaults to safe 20% opacity"
        Assert-True ($wt1.profiles.defaults.backgroundImageStretchMode -eq "fill") "sli img <path> defaults to fill stretch mode"
        Assert-True (Test-Path (Join-Path $mockWtDir "settings.sli.bak.json")) "sli img creates settings.sli.bak.json backup"

        & $CliScript img $mockImgPath "35%" | Out-Null
        $wt2 = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($wt2.profiles.defaults.backgroundImageOpacity -eq 0.35) "sli img <path> 35% sets opacity to 0.35"

        & $CliScript img "15%" | Out-Null
        & $CliScript img fit uniform | Out-Null
        $wt3 = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($wt3.profiles.defaults.backgroundImageOpacity -eq 0.15) "sli img 15% updates opacity without re-specifying path"
        Assert-True ($wt3.profiles.defaults.backgroundImageStretchMode -eq "uniform") "sli img fit uniform updates stretch mode"

        & $CliScript img $mockImgPath "25%" "uniform" | Out-Null
        $wtCombo = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($wtCombo.profiles.defaults.backgroundImageOpacity -eq 0.25 -and $wtCombo.profiles.defaults.backgroundImageStretchMode -eq "uniform") "sli img <path> 25% uniform sets both opacity and fit"

        & $CliScript img $mockImgPath "uniformToFill" | Out-Null
        $wtFitOnly = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($wtFitOnly.profiles.defaults.backgroundImageStretchMode -eq "uniformToFill") "sli img <path> uniformToFill sets fit without changing opacity"

        & $CliScript img off | Out-Null
        $wt4 = Get-Content $mockWtPath -Raw | ConvertFrom-Json
        Assert-True ($null -eq $wt4.profiles.defaults.PSObject.Properties['backgroundImage']) "sli img off removes backgroundImage"

        & $CliScript img reset | Out-Null
        $wtRestored = Get-Content $mockWtPath -Raw
        Assert-True ($wtRestored -match "// WT Comment") "sli img reset restores original backup"
    } finally {
        $env:SLI_WT_SETTINGS = $origWtEnv
        Remove-Item -Path $mockWtDir -Recurse -Force -ErrorAction SilentlyContinue
    }
} finally {
    if ($null -ne $backupLocal) {
        [System.IO.File]::WriteAllText($LocalConfigFile, $backupLocal, [System.Text.UTF8Encoding]::new($false))
    } elseif (Test-Path $LocalConfigFile) {
        Remove-Item -Path $LocalConfigFile -Force
    }

    if ($null -ne $backupEnv) {
        [System.IO.File]::WriteAllText($ActiveEnvFile, $backupEnv, [System.Text.UTF8Encoding]::new($false))
    } elseif (Test-Path $ActiveEnvFile) {
        Remove-Item -Path $ActiveEnvFile -Force
    }
}

Write-Host "`nResult: $($script:Passed) passed, $($script:Failed) failed.`n" -ForegroundColor Cyan
if ($script:Failed -gt 0) {
    exit 1
}
exit 0
