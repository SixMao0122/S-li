<#
.SYNOPSIS
    S-li (Shell Line Interface) 樣式與配置管理工具
.DESCRIPTION
    管理 S-li 終端提示符的主題、圖示、表情符號、字型、開關與跨 Shell 同步設定。
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Command = "help",

    [Parameter(Position = 1)]
    [string]$SubCommand = "",

    [Parameter(Position = 2)]
    [string]$Value = "",

    [Parameter(Position = 3)]
    [string]$Extra = ""
)

$SliRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ConfigFile = Join-Path $SliRoot "core\config.json"
$LocalConfigFile = Join-Path $SliRoot "core\config.local.json"
$ActiveEnvFile = Join-Path $SliRoot "core\active-theme.env"
$ThemesDir = Join-Path $SliRoot "themes"

$script:UserEditableKeys = @(
    'activeTheme', 'symbolStyle', 'customUserName', 'privacyMode',
    'showVenv', 'showGit', 'showTime', 'showExitStatus', 'showDuration', 'durationThresholdMs',
    'timeIcon', 'pythonIcon', 'gitIcon'
)

$imgModule = Join-Path $SliRoot "core\powershell\sli-img.ps1"
if (Test-Path $imgModule) { . $imgModule }

function Convert-HexToRgbStr {
    param([string]$Hex)
    if ([string]::IsNullOrWhiteSpace($Hex)) { return "255;255;255" }
    $clean = $Hex.Trim().TrimStart('#')
    if ($clean.Length -eq 6) {
        $r = [Convert]::ToInt32($clean.Substring(0, 2), 16)
        $g = [Convert]::ToInt32($clean.Substring(2, 2), 16)
        $b = [Convert]::ToInt32($clean.Substring(4, 2), 16)
        return "$r;$g;$b"
    }
    return "255;255;255"
}

function Format-EnvValue {
    param([string]$Val)
    if ($null -eq $Val) { return "''" }
    $escaped = $Val -replace "'", "'\''"
    return "'$escaped'"
}

function Get-Config {
    $cfg = $null
    if (Test-Path $ConfigFile) {
        $cfg = [System.IO.File]::ReadAllText($ConfigFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    }
    if ($null -eq $cfg) { return $null }

    if (Test-Path $LocalConfigFile) {
        try {
            $localCfg = [System.IO.File]::ReadAllText($LocalConfigFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($prop in $localCfg.PSObject.Properties) {
                if ($prop.Name -in @('$schema', 'symbols')) { continue }
                if ($cfg.PSObject.Properties[$prop.Name]) {
                    $cfg.$($prop.Name) = $prop.Value
                } else {
                    $cfg | Add-Member -MemberType NoteProperty -Name $prop.Name -Value $prop.Value -Force
                }
            }
        } catch {}
    }
    return $cfg
}

function Export-ActiveThemeEnv {
    param($Config)
    if ($null -eq $Config) { return }

    $themeName = if ($Config.activeTheme) { $Config.activeTheme } else { "sunset" }
    $themeFile = Join-Path $ThemesDir "$themeName.json"
    $theme = $null
    if (Test-Path $themeFile) {
        try {
            $theme = [System.IO.File]::ReadAllText($themeFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        } catch {}
    }

    $userBg = if ($theme) { Convert-HexToRgbStr $theme.segments.user.bg } else { "123;44;191" }
    $userFg = if ($theme) { Convert-HexToRgbStr $theme.segments.user.fg } else { "255;255;255" }
    $userBold = if ($theme -and $theme.segments.user.bold) { "1" } else { "0" }

    $pathBg = if ($theme) { Convert-HexToRgbStr $theme.segments.path.bg } else { "217;70;118" }
    $pathFg = if ($theme) { Convert-HexToRgbStr $theme.segments.path.fg } else { "255;255;255" }
    $pathBold = if ($theme -and $theme.segments.path.bold) { "1" } else { "0" }

    $gitCleanBg = if ($theme) {
        $gHex = if ($theme.segments.git.cleanBg) { $theme.segments.git.cleanBg } else { $theme.segments.git.bg }
        Convert-HexToRgbStr $gHex
    } else { "240;138;93" }
    $gitDirtyBg = if ($theme) {
        $gdHex = if ($theme.segments.git.dirtyBg) { $theme.segments.git.dirtyBg } elseif ($theme.segments.git.cleanBg) { $theme.segments.git.cleanBg } else { $theme.segments.git.bg }
        Convert-HexToRgbStr $gdHex
    } else { "226;109;92" }
    $gitFg = if ($theme) { Convert-HexToRgbStr $theme.segments.git.fg } else { "255;255;255" }
    $gitBold = if ($theme -and $theme.segments.git.bold) { "1" } else { "0" }

    $timeBg = if ($theme) { Convert-HexToRgbStr $theme.segments.time.bg } else { "67;133;190" }
    $timeFg = if ($theme) { Convert-HexToRgbStr $theme.segments.time.fg } else { "255;255;255" }
    $timeBold = if ($theme -and $theme.segments.time.bold) { "1" } else { "0" }

    $styleKey = if ($Config.symbolStyle) { $Config.symbolStyle } else { "nerd_arrow" }
    $sep = [char]0xe0b0
    $branchIcon = if ($Config.gitIcon) { $Config.gitIcon } else { [char]0x2192 }
    $dirtyIcon = "*"
    $venvIcon = if ($Config.pythonIcon) { $Config.pythonIcon } else { [char]::ConvertFromUtf32(0x1F40D) }

    if ($Config.symbols -and $Config.symbols.$styleKey) {
        $curSym = $Config.symbols.$styleKey
        if ($null -ne $curSym.separator) { $sep = $curSym.separator }
        if (-not $Config.gitIcon -and $curSym.branch) { $branchIcon = $curSym.branch }
        if ($curSym.dirty) { $dirtyIcon = $curSym.dirty }
        if (-not $Config.pythonIcon -and $curSym.venv) { $venvIcon = $curSym.venv }
    }

    $timeIcon = if ($Config.timeIcon) { $Config.timeIcon } else { [char]0x2661 }

    $lines = @(
        "# Auto-generated by S-li CLI. Do not edit manually."
        "SLI_THEME=$(Format-EnvValue $themeName)"
        "SLI_STYLE=$(Format-EnvValue $styleKey)"
        "SLI_USER_BG=$(Format-EnvValue $userBg)"
        "SLI_USER_FG=$(Format-EnvValue $userFg)"
        "SLI_USER_BOLD=$(Format-EnvValue $userBold)"
        "SLI_PATH_BG=$(Format-EnvValue $pathBg)"
        "SLI_PATH_FG=$(Format-EnvValue $pathFg)"
        "SLI_PATH_BOLD=$(Format-EnvValue $pathBold)"
        "SLI_GIT_CLEAN_BG=$(Format-EnvValue $gitCleanBg)"
        "SLI_GIT_DIRTY_BG=$(Format-EnvValue $gitDirtyBg)"
        "SLI_GIT_FG=$(Format-EnvValue $gitFg)"
        "SLI_GIT_BOLD=$(Format-EnvValue $gitBold)"
        "SLI_TIME_BG=$(Format-EnvValue $timeBg)"
        "SLI_TIME_FG=$(Format-EnvValue $timeFg)"
        "SLI_TIME_BOLD=$(Format-EnvValue $timeBold)"
        "SLI_SEP=$(Format-EnvValue $sep)"
        "SLI_BRANCH_ICON=$(Format-EnvValue $branchIcon)"
        "SLI_DIRTY_ICON=$(Format-EnvValue $dirtyIcon)"
        "SLI_VENV_ICON=$(Format-EnvValue $venvIcon)"
        "SLI_TIME_ICON=$(Format-EnvValue $timeIcon)"
        "SLI_CUSTOM_USER=$(Format-EnvValue ([string]$Config.customUserName))"
        "SLI_PRIVACY=$(Format-EnvValue $(if ($Config.privacyMode) { '1' } else { '0' }))"
        "SLI_SHOW_VENV=$(Format-EnvValue $(if ($Config.showVenv -ne $false) { '1' } else { '0' }))"
        "SLI_SHOW_GIT=$(Format-EnvValue $(if ($Config.showGit -ne $false) { '1' } else { '0' }))"
        "SLI_SHOW_TIME=$(Format-EnvValue $(if ($Config.showTime -ne $false) { '1' } else { '0' }))"
        "SLI_SHOW_EXIT=$(Format-EnvValue $(if ($Config.showExitStatus -ne $false) { '1' } else { '0' }))"
    )

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($ActiveEnvFile, ($lines -join "`n") + "`n", $utf8NoBom)
}

function Save-Config {
    param($Config)
    $localObj = [ordered]@{}
    foreach ($key in $script:UserEditableKeys) {
        if ($Config.PSObject.Properties[$key]) {
            $localObj[$key] = $Config.$key
        }
    }
    $json = ([PSCustomObject]$localObj) | ConvertTo-Json -Depth 5
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($LocalConfigFile, $json, $utf8NoBom)
    Export-ActiveThemeEnv -Config $Config
}

function Show-Help {
    $e = [char]27
    Write-Host ""
    Write-Host "$e[1;35mS-li$e[0m - 現代終端提示符樣式管理工具" -ForegroundColor Magenta
    Write-Host "平時直接原生覆蓋終端提示符，`sli` 指令專職負責外觀切換與自訂。" -ForegroundColor Gray
    Write-Host ""
    Write-Host "常用指令:" -ForegroundColor Cyan
    Write-Host "  sli theme                  - 檢視所有可用主題與當前主題"
    Write-Host "  sli theme <name>           - 切換主題 (sunset, cyberpunk, nord, tokyo-night, sakura, dracula, matrix)"
    Write-Host "  sli style                  - 檢視所有可用分隔符風格清單與當前樣式"
    Write-Host "  sli style <name>           - 切換提示符分隔樣式 (arrow, rounded, slanted, flame, pixel, wave, flat, ascii)"
    Write-Host "  sli icon                   - 檢視當前表情符號與熱門清單"
    Write-Host "  sli icon <emoji|name>      - 自訂時間區段表情 (例如: 🔥, 🚀, ✨, ☕, 🐱, 🌸, skull, heart)"
    Write-Host "  sli icon py <symbol>       - 自訂 Python 虛擬環境符號 (例如: 🐍, ⚡, λ, [py])"
    Write-Host "  sli icon git <symbol>      - 自訂 Git 分支圖示 (例如: →, , ⌥)"
    Write-Host "  sli toggle [item] [on|off] - 開關區段顯示 (git, venv, time, exit, duration)"
    Write-Host "  sli img <path> [op%] [fit] - 更換終端背景圖 (op%: 預設 20%; fit: fill|uniform|uniformToFill|none，預設 fill)"
    Write-Host "  sli user <name>            - 設定第一段自訂使用者識別名稱 (例如 SxiMao)"
    Write-Host "  sli privacy <on|off>       - 開啟或關閉隱私遮蔽模式"
    Write-Host "  sli font install           - 一鍵自動下載並安裝 JetBrainsMono Nerd Font"
    Write-Host "  sli preview                - 即時展示當前提示符樣式"
    Write-Host "  sli doctor                 - 檢查終端環境、字型、設定檔與各 Shell 整合狀態"
    Write-Host "  sli reset                  - 清除本機覆寫並還原為預設設定"
    Write-Host "  sli sync                   - 立即同步並輸出跨 Shell 設定檔 (active-theme.env)"
    Write-Host "  sli install                - 一鍵將 S-li 整合至當前終端設定檔"
    Write-Host "  sli uninstall              - 乾淨移除 Profile、Clink 與 PATH 整合"
    Write-Host ""
}

$cfg = Get-Config
if (-not $cfg) {
    Write-Error "無法載入 S-li 設定檔: $ConfigFile"
    exit 1
}

switch ($Command.ToLower()) {
    "theme" {
        if ([string]::IsNullOrWhiteSpace($SubCommand)) {
            Write-Host "`n當前主題: $($cfg.activeTheme)`n" -ForegroundColor Green
            Write-Host "可用主題庫:" -ForegroundColor Cyan
            Get-ChildItem -Path $ThemesDir -Filter *.json | ForEach-Object {
                $tName = $_.BaseName
                $isCurrent = ($tName -eq $cfg.activeTheme)
                $prefix = if ($isCurrent) { "* " } else { "  " }
                $fgColor = if ($isCurrent) { "Green" } else { "White" }
                Write-Host "$prefix$tName" -ForegroundColor $fgColor
            }
            Write-Host "`n使用指令切換: sli theme <主題名稱>`n" -ForegroundColor Gray
        } else {
            $targetTheme = $SubCommand.ToLower()
            $themeFile = Join-Path $ThemesDir "$targetTheme.json"
            if (Test-Path $themeFile) {
                $cfg.activeTheme = $targetTheme
                Save-Config $cfg
                Write-Host "✓ 已成功切換主題為: $targetTheme" -ForegroundColor Green
                Write-Host "請在終端機按下 Enter 即可查看即時變更！" -ForegroundColor Gray
            } else {
                Write-Host "錯誤: 找不到主題 '$targetTheme'。可輸入 'sli theme' 查看完整清單。" -ForegroundColor Red
            }
        }
    }

    "icon" {
        $presetIcons = @{
            "heart"   = "♡"
            "love"    = "♥"
            "fire"    = "🔥"
            "star"    = "✨"
            "sparkle" = "⭐"
            "rocket"  = "🚀"
            "coffee"  = "☕"
            "cat"     = "🐱"
            "sakura"  = "🌸"
            "skull"   = "💀"
            "bolt"    = "⚡"
            "music"   = "🎵"
        }

        if ([string]::IsNullOrWhiteSpace($SubCommand)) {
            Write-Host "`n當前圖示設定:" -ForegroundColor Cyan
            Write-Host "  時間段表情: $($cfg.timeIcon)" -ForegroundColor Green
            Write-Host "  Python 符號: $($cfg.pythonIcon)" -ForegroundColor Green
            Write-Host "  Git 分支符號: $($cfg.gitIcon)" -ForegroundColor Green
            Write-Host "`n熱門推薦表情捷徑:" -ForegroundColor Yellow
            $presetIcons.GetEnumerator() | ForEach-Object {
                Write-Host "  sli icon $($_.Key.PadRight(8)) ➜ $($_.Value)"
            }
            Write-Host "`n您也可以傳入任意 Emoji 或字元，例如: sli icon 🦄 或 sli icon 🔥`n" -ForegroundColor Gray
        } elseif ($SubCommand.ToLower() -eq "py") {
            if (-not [string]::IsNullOrWhiteSpace($Value)) {
                $cfg.pythonIcon = $Value
                Save-Config $cfg
                Write-Host "✓ 已設定 Python 虛擬環境符號為: $Value" -ForegroundColor Green
            } else {
                Write-Host "當前 Python 符號: $($cfg.pythonIcon) (用法: sli icon py <符號>)" -ForegroundColor Cyan
            }
        } elseif ($SubCommand.ToLower() -eq "git") {
            if (-not [string]::IsNullOrWhiteSpace($Value)) {
                $cfg.gitIcon = $Value
                Save-Config $cfg
                Write-Host "✓ 已設定 Git 分支符號為: $Value" -ForegroundColor Green
            } else {
                Write-Host "當前 Git 符號: $($cfg.gitIcon) (用法: sli icon git <符號>)" -ForegroundColor Cyan
            }
        } else {
            $newIcon = $SubCommand
            if ($presetIcons.ContainsKey($SubCommand.ToLower())) {
                $newIcon = $presetIcons[$SubCommand.ToLower()]
            }
            $cfg.timeIcon = $newIcon
            Save-Config $cfg
            Write-Host "✓ 已成功將時間段表情切換為: $newIcon" -ForegroundColor Green
            Write-Host "請在終端機按下 Enter 即可查看即時變更！" -ForegroundColor Gray
        }
    }

    "font" {
        if ($SubCommand.ToLower() -eq "install") {
            $fontScript = Join-Path $SliRoot "scripts\install-nerd-font.ps1"
            if (Test-Path $fontScript) {
                & $fontScript
            } else {
                Write-Error "找不到字型安裝腳本: $fontScript"
            }
        } else {
            Write-Host "`n字型管理指令:" -ForegroundColor Cyan
            Write-Host "  sli font install   - 自動下載並安裝 JetBrainsMono Nerd Font 字型" -ForegroundColor Green
            Write-Host "手動下載官方連結: https://www.nerdfonts.com/font-downloads`n" -ForegroundColor Gray
        }
    }

    "style" {
        $stylePresets = [ordered]@{
            "nerd_arrow"   = @{ glyph = ""; desc = "Powerline 經典尖角箭頭 (預設)" }
            "nerd_rounded" = @{ glyph = ""; desc = "圓角膠囊風格 (Rounded Pills)" }
            "slanted"      = @{ glyph = ""; desc = "上斜切幾何風 (Right Slanted)" }
            "slant_down"   = @{ glyph = ""; desc = "下斜切導流風 (Slant Downward)" }
            "flame"        = @{ glyph = ""; desc = "動感火焰波浪 (Powerline Flame)" }
            "pixel"        = @{ glyph = ""; desc = "8-bit 像素積木 (Pixel Squares)" }
            "wave"         = @{ glyph = ""; desc = "海浪波紋造型 (Wave Ripple)" }
            "flat"         = @{ glyph = " "; desc = "極簡純色色塊 (Flat Colorblocks)" }
            "ascii"        = @{ glyph = ">"; desc = "免字型相容文字模式 (Universal ASCII)" }
        }

        $aliases = @{
            "arrow"     = "nerd_arrow"
            "round"     = "nerd_rounded"
            "rounded"   = "nerd_rounded"
            "pill"      = "nerd_rounded"
            "pills"     = "nerd_rounded"
            "fire"      = "flame"
            "block"     = "pixel"
            "ripple"    = "wave"
            "none"      = "flat"
            "simple"    = "flat"
        }

        if ([string]::IsNullOrWhiteSpace($SubCommand) -or $SubCommand.ToLower() -eq "list") {
            Write-Host "`n當前分隔風格: $($cfg.symbolStyle)`n" -ForegroundColor Green
            Write-Host "可用分隔風格庫 (Separator Styles):" -ForegroundColor Cyan
            foreach ($k in $stylePresets.Keys) {
                $isCurrent = ($k -eq $cfg.symbolStyle)
                $prefix = if ($isCurrent) { "* " } else { "  " }
                $fgColor = if ($isCurrent) { "Green" } else { "White" }
                $item = $stylePresets[$k]
                $glyphDisplay = if ($item.glyph -eq " ") { "[無]" } else { $item.glyph }
                Write-Host "$prefix$($k.PadRight(14)) ➜ $($glyphDisplay.PadRight(4)) $($item.desc)" -ForegroundColor $fgColor
            }
            Write-Host "`n使用指令切換: sli style <風格名稱>" -ForegroundColor Yellow
            Write-Host "範例: sli style slanted 或 sli style flame 或 sli style rounded`n" -ForegroundColor Gray
        } else {
            $targetStyle = $SubCommand.ToLower()
            if ($aliases.ContainsKey($targetStyle)) {
                $targetStyle = $aliases[$targetStyle]
            }

            if ($cfg.symbols -and $cfg.symbols.PSObject.Properties[$targetStyle]) {
                $cfg.symbolStyle = $targetStyle
                Save-Config $cfg
                Write-Host "✓ 已成功切換提示符分隔風格為: $targetStyle" -ForegroundColor Green
                Write-Host "請在終端機按下 Enter 即可查看即時變更，或輸入 'sli preview' 預覽！" -ForegroundColor Gray
            } else {
                Write-Host "錯誤: 找不到風格 '$SubCommand'。可輸入 'sli style' 檢視完整風格庫。" -ForegroundColor Red
            }
        }
    }

    "toggle" {
        $toggleMap = [ordered]@{
            "git"      = @{ prop = "showGit";        label = "Git 分支與狀態" }
            "venv"     = @{ prop = "showVenv";       label = "Python 虛擬環境" }
            "time"     = @{ prop = "showTime";       label = "時間區段" }
            "exit"     = @{ prop = "showExitStatus"; label = "指令失敗紅色警示" }
            "duration" = @{ prop = "showDuration";   label = "慢指令耗時顯示" }
        }

        if ([string]::IsNullOrWhiteSpace($SubCommand)) {
            Write-Host "`n當前功能開關狀態:" -ForegroundColor Cyan
            foreach ($k in $toggleMap.Keys) {
                $propName = $toggleMap[$k].prop
                $isOn = ($cfg.$propName -ne $false)
                $stateText = if ($isOn) { "ON " } else { "OFF" }
                $color = if ($isOn) { "Green" } else { "DarkGray" }
                Write-Host ("  {0,-10} [{1}]  {2}" -f $k, $stateText, $toggleMap[$k].label) -ForegroundColor $color
            }
            Write-Host "`n切換用法: sli toggle <git|venv|time|exit|duration> [on|off]`n" -ForegroundColor Gray
        } else {
            $key = $SubCommand.ToLower()
            if (-not $toggleMap.Contains($key)) {
                Write-Host "錯誤: 未知開關 '$SubCommand'。可用項目: git, venv, time, exit, duration" -ForegroundColor Red
            } else {
                $propName = $toggleMap[$key].prop
                $currentVal = ($cfg.$propName -ne $false)
                $newVal = if ($Value.ToLower() -eq "on") {
                    $true
                } elseif ($Value.ToLower() -eq "off") {
                    $false
                } else {
                    -not $currentVal
                }

                if ($cfg.PSObject.Properties[$propName]) {
                    $cfg.$propName = $newVal
                } else {
                    $cfg | Add-Member -MemberType NoteProperty -Name $propName -Value $newVal -Force
                }
                Save-Config $cfg
                $stateStr = if ($newVal) { "開啟 (ON)" } else { "關閉 (OFF)" }
                Write-Host "✓ 已將 [$($toggleMap[$key].label)] 切換為: $stateStr" -ForegroundColor Green
            }
        }
    }

    "img" {
        if (Get-Command Invoke-SliImgCommand -ErrorAction SilentlyContinue) {
            Invoke-SliImgCommand -Arg1 $SubCommand -Arg2 $Value -Arg3 $Extra
        } else {
            Write-Error "找不到終端換圖模組: $imgModule"
        }
    }

    "user" {
        if (-not [string]::IsNullOrWhiteSpace($SubCommand)) {
            $cfg.customUserName = $SubCommand
            Save-Config $cfg
            Write-Host "✓ 已設定使用者顯示名稱為: $SubCommand" -ForegroundColor Green
        } else {
            $displayName = if ($cfg.customUserName) { $cfg.customUserName } else { "(預設系統帳號: " + $env:USERNAME + ")" }
            Write-Host "當前使用者顯示名稱: $displayName" -ForegroundColor Cyan
        }
    }

    "privacy" {
        if ($SubCommand.ToLower() -eq "on") {
            $cfg.privacyMode = $true
            Save-Config $cfg
            Write-Host "✓ 隱私模式已開啟 (真實使用者名稱與路徑已被遮蔽)" -ForegroundColor Yellow
        } elseif ($SubCommand.ToLower() -eq "off") {
            $cfg.privacyMode = $false
            Save-Config $cfg
            Write-Host "✓ 隱私模式已關閉" -ForegroundColor Green
        } else {
            $pStatus = if ($cfg.privacyMode) { "開啟 (ON)" } else { "關閉 (OFF)" }
            Write-Host "隱私模式狀態: $pStatus" -ForegroundColor Cyan
            Write-Host "切換指令: sli privacy on 或 sli privacy off" -ForegroundColor Gray
        }
    }

    "preview" {
        Write-Host "`n=== S-li 提示符效果預覽 ===`n" -ForegroundColor Cyan
        . (Join-Path $SliRoot "core\powershell\sli-prompt.ps1")
        $p = prompt
        Write-Host -NoNewline $p
        Write-Host "git status`n"
    }

    "doctor" {
        Write-Host "`n=== S-li 環境健康檢查 (Doctor) ===`n" -ForegroundColor Cyan
        Write-Host ("[OK]   PowerShell 版本: {0}" -f $PSVersionTable.PSVersion) -ForegroundColor Green

        $cp = [Console]::OutputEncoding.CodePage
        if ($cp -eq 65001) {
            Write-Host "[OK]   主控台輸出編碼: UTF-8 (65001)" -ForegroundColor Green
        } else {
            Write-Host "[WARN] 主控台輸出編碼為 $cp (建議載入 sli-prompt.ps1 自動切換為 UTF-8)" -ForegroundColor Yellow
        }

        if (Get-Command git -ErrorAction SilentlyContinue) {
            Write-Host "[OK]   Git 指令可用" -ForegroundColor Green
        } else {
            Write-Host "[WARN] 找不到 git 指令，將無法顯示 Git 分支狀態" -ForegroundColor Yellow
        }

        Write-Host "[OK]   預設設定檔: $ConfigFile" -ForegroundColor Green
        if (Test-Path $LocalConfigFile) {
            Write-Host "[OK]   本機覆寫設定: $LocalConfigFile" -ForegroundColor Green
        } else {
            Write-Host "[INFO] 尚未建立本機覆寫設定 (使用預設值)" -ForegroundColor Gray
        }

        if (Test-Path $ActiveEnvFile) {
            Write-Host "[OK]   跨 Shell 同步檔: $ActiveEnvFile" -ForegroundColor Green
        } else {
            Write-Host "[WARN] 尚未產生跨 Shell 同步檔，可執行 'sli sync' 自動建立" -ForegroundColor Yellow
        }

        if ((Test-Path $PROFILE) -and ((Get-Content $PROFILE -Raw) -match [regex]::Escape($SliRoot))) {
            Write-Host "[OK]   PowerShell Profile 已正確註冊" -ForegroundColor Green
        } else {
            Write-Host "[WARN] PowerShell Profile 尚未指向目前路徑，可執行 'sli install'" -ForegroundColor Yellow
        }

        $clinkLua = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "clink\sli.lua"
        if (Test-Path $clinkLua) {
            Write-Host "[OK]   CMD Clink 腳本已安裝: $clinkLua" -ForegroundColor Green
        } else {
            Write-Host "[INFO] 未偵測到 Clink 整合 ($clinkLua)" -ForegroundColor Gray
        }

        if ($env:SLI_HOME -eq $SliRoot) {
            Write-Host "[OK]   SLI_HOME 環境變數正確: $env:SLI_HOME" -ForegroundColor Green
        } else {
            Write-Host "[INFO] SLI_HOME 尚未指向目前目錄 (可執行 .\install.ps1 自動設定)" -ForegroundColor Gray
        }

        $fontsDir = Join-Path $env:WINDIR "Fonts"
        $userFontsDir = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "Microsoft\Windows\Fonts"
        $nfFound = @(
            @(Get-ChildItem -Path $fontsDir -Filter "*Nerd*" -ErrorAction SilentlyContinue)
            @(Get-ChildItem -Path $userFontsDir -Filter "*Nerd*" -ErrorAction SilentlyContinue)
        ).Count -gt 0
        if ($nfFound) {
            Write-Host "[OK]   已偵測到 Nerd Font 字型" -ForegroundColor Green
        } else {
            Write-Host "[WARN] 未偵測到 Nerd Font，建議執行 'sli font install' 或使用 'sli style ascii'" -ForegroundColor Yellow
        }

        if (Get-Command Get-WindowsTerminalSettingsPath -ErrorAction SilentlyContinue) {
            $wtPath = Get-WindowsTerminalSettingsPath
            if ($wtPath) {
                Write-Host "[OK]   Windows Terminal 設定檔: $wtPath" -ForegroundColor Green
            } else {
                Write-Host "[INFO] 未偵測到 Windows Terminal settings.json" -ForegroundColor Gray
            }
        }
        Write-Host ""
    }

    "sync" {
        Export-ActiveThemeEnv -Config $cfg
        Write-Host "✓ 已同步跨 Shell 主題設定檔: $ActiveEnvFile" -ForegroundColor Green
    }

    "reset" {
        if (Test-Path $LocalConfigFile) {
            Remove-Item -Path $LocalConfigFile -Force
        }
        $defaultCfg = Get-Config
        Export-ActiveThemeEnv -Config $defaultCfg
        Write-Host "✓ 已清除本機自訂覆寫並還原為預設設定 (sunset / nerd_arrow)！" -ForegroundColor Green
    }

    "install" {
        Write-Host "正在為 PowerShell 註冊 S-li..." -ForegroundColor Cyan
        $profilePath = $PROFILE
        $profileDir = Split-Path -Parent $profilePath
        if (-not (Test-Path $profileDir)) {
            New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
        }
        $targetScript = Join-Path $SliRoot "core\powershell\sli-prompt.ps1"
        $importCmd = ". `"$targetScript`""

        if (Test-Path $profilePath) {
            $content = Get-Content -Path $profilePath -Raw
            if ($content -match "\.\s+[\`"'].*sli-prompt\.ps1[\`"']") {
                if ($content -match [regex]::Escape($importCmd)) {
                    Write-Host "✓ S-li 已是最新配置，無需重複寫入: $profilePath" -ForegroundColor Yellow
                } else {
                    $newContent = [regex]::Replace($content, "\.\s+[\`"'].*?sli-prompt\.ps1[\`"']", $importCmd)
                    [System.IO.File]::WriteAllText($profilePath, $newContent, [System.Text.Encoding]::UTF8)
                    Write-Host "✓ 已成功將 S-li 路徑更新為當前位置: $targetScript" -ForegroundColor Green
                }
            } else {
                Add-Content -Path $profilePath -Value "`n# S-li Terminal Prompt`n$importCmd`n" -Encoding UTF8
                Write-Host "✓ 已成功將 S-li 寫入您的 PowerShell Profile: $profilePath" -ForegroundColor Green
            }
        } else {
            Set-Content -Path $profilePath -Value "# S-li Terminal Prompt`n$importCmd`n" -Encoding UTF8
            Write-Host "✓ 已成功建立並寫入您的 PowerShell Profile: $profilePath" -ForegroundColor Green
        }
        Export-ActiveThemeEnv -Config $cfg
        Write-Host "重新開啟 PowerShell 或輸入 . `$PROFILE 即可立即生效！" -ForegroundColor Gray
    }

    "uninstall" {
        Write-Host "正在移除 S-li 系統整合..." -ForegroundColor Yellow
        if (Test-Path $PROFILE) {
            $lines = Get-Content -Path $PROFILE -Encoding UTF8
            $filtered = $lines | Where-Object { $_ -notmatch "sli-prompt\.ps1" -and $_ -notmatch "# S-li Terminal Prompt" }
            [System.IO.File]::WriteAllText($PROFILE, ($filtered -join "`r`n") + "`r`n", [System.Text.Encoding]::UTF8)
            Write-Host "✓ 已從 PowerShell Profile 移除 S-li" -ForegroundColor Green
        }

        $bashrcPath = Join-Path ([Environment]::GetFolderPath("UserProfile")) ".bashrc"
        if (Test-Path $bashrcPath) {
            $bLines = Get-Content -Path $bashrcPath -Encoding UTF8
            $bFiltered = $bLines | Where-Object { $_ -notmatch "sli-prompt\.sh" -and $_ -notmatch "# S-li Terminal Prompt" }
            [System.IO.File]::WriteAllText($bashrcPath, ($bFiltered -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
            Write-Host "✓ 已從 ~/.bashrc 移除 S-li" -ForegroundColor Green
        }

        $clinkLua = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "clink\sli.lua"
        if (Test-Path $clinkLua) {
            Remove-Item -Path $clinkLua -Force
            Write-Host "✓ 已移除 Clink Lua 腳本: $clinkLua" -ForegroundColor Green
        }

        $binPath = Join-Path $SliRoot "bin"
        $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
        if ($userPath -and $userPath -like "*$binPath*") {
            $newPath = (($userPath -split ';') | Where-Object { $_ -and $_ -ne $binPath }) -join ';'
            [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
            Write-Host "✓ 已從使用者 PATH 移除: $binPath" -ForegroundColor Green
        }
        [Environment]::SetEnvironmentVariable("SLI_HOME", $null, "User")
        Write-Host "✓ S-li 解除安裝完成。" -ForegroundColor Green
    }

    default {
        Show-Help
    }
}
