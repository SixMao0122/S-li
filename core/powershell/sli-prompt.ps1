# S-li Prompt Engine for PowerShell (5.1 & 7+)
# Designed for Shell Line Interface

# 確保主控台輸出為 UTF-8 編碼以支援特殊符號與 Emoji
try {
    if ([Console]::OutputEncoding.CodePage -ne 65001) {
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    }
} catch {}

$script:SliRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:ConfigFile = Join-Path $script:SliRoot "core/config.json"
$script:LocalConfigFile = Join-Path $script:SliRoot "core/config.local.json"
$script:ThemesDir = Join-Path $script:SliRoot "themes"

# 記憶體快取變數，大幅減少磁碟 I/O
$script:ConfigCache = $null
$script:ConfigLastWrite = [DateTime]::MinValue
$script:LocalConfigLastWrite = [DateTime]::MinValue
$script:ThemeCache = @{}
$script:ThemeLastWrite = @{}
$script:LastHistoryId = -1

function Convert-HexToRgb {
    param([string]$Hex)
    if ([string]::IsNullOrWhiteSpace($Hex)) {
        return @{ R = 255; G = 255; B = 255 }
    }
    $cleanHex = $Hex.Trim().TrimStart('#')
    if ($cleanHex.Length -eq 6) {
        $r = [Convert]::ToInt32($cleanHex.Substring(0, 2), 16)
        $g = [Convert]::ToInt32($cleanHex.Substring(2, 2), 16)
        $b = [Convert]::ToInt32($cleanHex.Substring(4, 2), 16)
        return @{ R = $r; G = $g; B = $b }
    }
    return @{ R = 255; G = 255; B = 255 }
}

function Get-SliConfig {
    $baseExists = Test-Path $script:ConfigFile
    $localExists = Test-Path $script:LocalConfigFile

    $baseTime = if ($baseExists) { (Get-Item $script:ConfigFile).LastWriteTimeUtc } else { [DateTime]::MinValue }
    $localTime = if ($localExists) { (Get-Item $script:LocalConfigFile).LastWriteTimeUtc } else { [DateTime]::MinValue }

    if ($null -ne $script:ConfigCache -and $baseTime -eq $script:ConfigLastWrite -and $localTime -eq $script:LocalConfigLastWrite) {
        return $script:ConfigCache
    }

    $cfg = $null
    if ($baseExists) {
        try {
            $raw = [System.IO.File]::ReadAllText($script:ConfigFile, [System.Text.Encoding]::UTF8)
            $cfg = $raw | ConvertFrom-Json
        } catch {
            $cfg = $null
        }
    }

    if ($null -eq $cfg) {
        $cfg = [PSCustomObject]@{
            activeTheme         = "sunset"
            symbolStyle         = "nerd_arrow"
            customUserName      = ""
            privacyMode         = $false
            showVenv            = $true
            showGit             = $true
            showTime            = $true
            showExitStatus      = $true
            showDuration        = $true
            durationThresholdMs = 2000
            timeIcon            = [char]0x2661
            pythonIcon          = [char]::ConvertFromUtf32(0x1F40D)
            gitIcon             = [char]0x2192
        }
    }

    if ($localExists) {
        try {
            $localRaw = [System.IO.File]::ReadAllText($script:LocalConfigFile, [System.Text.Encoding]::UTF8)
            $localCfg = $localRaw | ConvertFrom-Json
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

    $script:ConfigCache = $cfg
    $script:ConfigLastWrite = $baseTime
    $script:LocalConfigLastWrite = $localTime
    return $script:ConfigCache
}

function Get-SliTheme {
    param([string]$ThemeName)
    $themeFile = Join-Path $script:ThemesDir "$ThemeName.json"
    if (Test-Path $themeFile) {
        try {
            $fileItem = Get-Item $themeFile
            if ($script:ThemeCache.ContainsKey($ThemeName) -and $script:ThemeLastWrite[$ThemeName] -eq $fileItem.LastWriteTimeUtc) {
                return $script:ThemeCache[$ThemeName]
            }
            $raw = [System.IO.File]::ReadAllText($themeFile, [System.Text.Encoding]::UTF8)
            $parsedTheme = $raw | ConvertFrom-Json
            $script:ThemeCache[$ThemeName] = $parsedTheme
            $script:ThemeLastWrite[$ThemeName] = $fileItem.LastWriteTimeUtc
            return $parsedTheme
        } catch {}
    }
    return [PSCustomObject]@{
        segments = [PSCustomObject]@{
            user = [PSCustomObject]@{ bg = "#7b2cbf"; fg = "#ffffff"; bold = $true }
            path = [PSCustomObject]@{ bg = "#d94676"; fg = "#ffffff"; bold = $false }
            git  = [PSCustomObject]@{ bg = "#f08a5d"; cleanBg = "#f08a5d"; dirtyBg = "#e26d5c"; fg = "#ffffff"; bold = $false }
            time = [PSCustomObject]@{ bg = "#4385be"; fg = "#ffffff"; bold = $false }
        }
    }
}

function Get-FastGitStatus {
    try {
        # 先以極速原生路徑檢查當前或上層目錄是否存在 .git，非 Git 目錄直接返回，避免啟動外部 git.exe 進程
        $dir = $ExecutionContext.SessionState.Path.CurrentLocation.Path
        $hasGitMarker = $false
        while ($dir) {
            if (Test-Path (Join-Path $dir ".git")) {
                $hasGitMarker = $true
                break
            }
            $parent = Split-Path -Parent $dir
            if ($parent -eq $dir -or [string]::IsNullOrEmpty($parent)) { break }
            $dir = $parent
        }
        if (-not $hasGitMarker) {
            return $null
        }

        # 單次呼叫 git status --porcelain=v2 --branch 同時取得分支、變更與領先/落後數量
        $lines = git status --porcelain=v2 --branch 2>$null
        if ($LASTEXITCODE -ne 0 -or $null -eq $lines) {
            return $null
        }

        $branch = ""
        $oid = ""
        $ahead = 0
        $behind = 0
        $isDirty = $false

        foreach ($line in @($lines)) {
            if ([string]::IsNullOrEmpty($line)) { continue }
            if ($line.StartsWith("# branch.head ")) {
                $branch = $line.Substring(14).Trim()
            } elseif ($line.StartsWith("# branch.oid ")) {
                $oid = $line.Substring(13).Trim()
            } elseif ($line.StartsWith("# branch.ab ")) {
                if ($line -match '\+(\d+)\s+-(\d+)') {
                    $ahead = [int]$Matches[1]
                    $behind = [int]$Matches[2]
                }
            } elseif (-not $line.StartsWith("#")) {
                $isDirty = $true
            }
        }

        if ($branch -eq "(detached)") {
            if ($oid.Length -ge 7) {
                $branch = $oid.Substring(0, 7)
            } else {
                $branch = "HEAD"
            }
        } elseif ($branch -eq "(initial)" -or [string]::IsNullOrEmpty($branch)) {
            $initBranch = git config init.defaultBranch 2>$null
            $branch = if ($initBranch) { $initBranch.Trim() } else { "main" }
        }

        return @{
            Branch  = $branch
            IsDirty = $isDirty
            Ahead   = $ahead
            Behind  = $behind
        }
    } catch {
        return $null
    }
}

function global:prompt {
    $lastSuccess = $?
    $esc = [char]27
    $reset = "$esc[0m"

    $config = Get-SliConfig
    $themeName = if ($config.activeTheme) { $config.activeTheme } else { "sunset" }
    $theme = Get-SliTheme -ThemeName $themeName

    # 符號與圖示設定
    $styleKey = if ($config.symbolStyle) { $config.symbolStyle } else { "nerd_arrow" }
    $sep = [char]0xe0b0
    $branchIcon = if ($config.gitIcon) { $config.gitIcon } else { [char]0x2192 }
    $dirtyIcon = "*"
    $venvIcon = if ($config.pythonIcon) { $config.pythonIcon } else { [char]::ConvertFromUtf32(0x1F40D) }

    if ($config.symbols -and $config.symbols.$styleKey) {
        $curSym = $config.symbols.$styleKey
        if ($null -ne $curSym.separator) { $sep = $curSym.separator }
        if (-not $config.gitIcon -and $curSym.branch) { $branchIcon = $curSym.branch }
        if ($curSym.dirty) { $dirtyIcon = $curSym.dirty }
        if (-not $config.pythonIcon -and $curSym.venv) { $venvIcon = $curSym.venv }
    }

    # 計算慢指令耗時
    $durationText = ""
    if ($config.showDuration -ne $false) {
        $lastHist = Get-History -Count 1 -ErrorAction SilentlyContinue
        if ($lastHist -and $lastHist.Id -ne $script:LastHistoryId) {
            $script:LastHistoryId = $lastHist.Id
            $threshold = if ($null -ne $config.durationThresholdMs) { [double]$config.durationThresholdMs } else { 2000 }
            $elapsedMs = ($lastHist.EndExecutionTime - $lastHist.StartExecutionTime).TotalMilliseconds
            if ($elapsedMs -ge $threshold) {
                $totalSec = $elapsedMs / 1000.0
                if ($totalSec -ge 60) {
                    $mins = [int][Math]::Floor($totalSec / 60)
                    $secs = [int][Math]::Round($totalSec % 60)
                    $durationText = "${mins}m ${secs}s"
                } else {
                    $durationText = ("{0:0.1}s" -f $totalSec)
                }
            }
        }
    }

    $segments = [System.Collections.Generic.List[hashtable]]::new()

    # 1. Segment: User / Identity
    $userText = if ($config.privacyMode) {
        "user"
    } elseif ($config.customUserName) {
        $config.customUserName
    } elseif ($env:USERNAME) {
        $env:USERNAME
    } elseif ($env:USER) {
        $env:USER
    } else {
        "user"
    }
    $segments.Add(@{
        Text = $userText
        Bg   = Convert-HexToRgb $theme.segments.user.bg
        Fg   = Convert-HexToRgb $theme.segments.user.fg
        Bold = [bool]$theme.segments.user.bold
    })

    # 2. Segment: Path & Python Venv
    $currentPath = $ExecutionContext.SessionState.Path.CurrentLocation.Path
    $homeDir = [Environment]::GetFolderPath("UserProfile")
    if ($config.privacyMode) {
        $leaf = "~"
    } elseif ($currentPath.TrimEnd('\', '/') -ieq $homeDir.TrimEnd('\', '/')) {
        $leaf = "~"
    } else {
        $leaf = Split-Path -Leaf $currentPath
        if ([string]::IsNullOrEmpty($leaf)) { $leaf = $currentPath }
    }

    $venvText = ""
    if ($config.showVenv -ne $false) {
        if ($env:VIRTUAL_ENV) {
            $venvName = Split-Path -Leaf $env:VIRTUAL_ENV
            $venvText = "$venvIcon ($venvName) "
        } elseif ($env:CONDA_DEFAULT_ENV) {
            $venvText = "$venvIcon ($($env:CONDA_DEFAULT_ENV)) "
        }
    }
    $segments.Add(@{
        Text = "$venvText$leaf"
        Bg   = Convert-HexToRgb $theme.segments.path.bg
        Fg   = Convert-HexToRgb $theme.segments.path.fg
        Bold = [bool]$theme.segments.path.bold
    })

    # 3. Segment: Git Status
    $gitInfo = if ($config.showGit -ne $false) { Get-FastGitStatus } else { $null }
    if ($gitInfo) {
        $abParts = @()
        if ($gitInfo.Ahead -gt 0) { $abParts += "$([char]0x2191)$($gitInfo.Ahead)" }
        if ($gitInfo.Behind -gt 0) { $abParts += "$([char]0x2193)$($gitInfo.Behind)" }
        $abSuffix = if ($abParts.Count -gt 0) { " " + ($abParts -join " ") } else { "" }

        if ($gitInfo.IsDirty) {
            $gitText = "$dirtyIcon $branchIcon ($($gitInfo.Branch))$abSuffix"
            $gitBgHex = if ($theme.segments.git.dirtyBg) { $theme.segments.git.dirtyBg } else { $theme.segments.git.cleanBg }
        } else {
            $gitText = "$branchIcon ($($gitInfo.Branch))$abSuffix"
            $gitBgHex = $theme.segments.git.cleanBg
        }
        $segments.Add(@{
            Text = $gitText
            Bg   = Convert-HexToRgb $gitBgHex
            Fg   = Convert-HexToRgb $theme.segments.git.fg
            Bold = [bool]$theme.segments.git.bold
        })
    }

    # 4. Segment: Time & Optional Slow Command Duration
    $showTime = ($config.showTime -ne $false)
    if ($showTime -or -not [string]::IsNullOrEmpty($durationText)) {
        $timeParts = @()
        if (-not [string]::IsNullOrEmpty($durationText)) {
            $timeParts += $durationText
        }
        if ($showTime) {
            $tIcon = if ($config.timeIcon) { "$($config.timeIcon) " } else { "" }
            $timeParts += "$tIcon$(Get-Date -Format 'HH:mm')"
        }
        $segments.Add(@{
            Text = ($timeParts -join " | ")
            Bg   = Convert-HexToRgb $theme.segments.time.bg
            Fg   = Convert-HexToRgb $theme.segments.time.fg
            Bold = [bool]$theme.segments.time.bold
        })
    }

    # 組合 ANSI 代碼
    $sb = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $segments.Count; $i++) {
        $seg = $segments[$i]
        [void]$sb.Append(("{0}[48;2;{1};{2};{3}m" -f $esc, $seg.Bg.R, $seg.Bg.G, $seg.Bg.B))
        [void]$sb.Append(("{0}[38;2;{1};{2};{3}m" -f $esc, $seg.Fg.R, $seg.Fg.G, $seg.Fg.B))
        if ($seg.Bold) { [void]$sb.Append("$esc[1m") }
        [void]$sb.Append(" $($seg.Text) ")
        if ($seg.Bold) { [void]$sb.Append("$esc[22m") }

        if ($i -lt ($segments.Count - 1)) {
            $nextSeg = $segments[$i + 1]
            [void]$sb.Append(("{0}[48;2;{1};{2};{3}m" -f $esc, $nextSeg.Bg.R, $nextSeg.Bg.G, $nextSeg.Bg.B))
            [void]$sb.Append(("{0}[38;2;{1};{2};{3}m" -f $esc, $seg.Bg.R, $seg.Bg.G, $seg.Bg.B))
            [void]$sb.Append($sep)
        }
    }

    # 結尾收尾與失敗狀態警示
    $lastSeg = $segments[$segments.Count - 1]
    $isFail = ($config.showExitStatus -ne $false -and -not $lastSuccess)
    [void]$sb.Append($reset)
    if (-not [string]::IsNullOrWhiteSpace($sep)) {
        if ($isFail) {
            [void]$sb.Append("$esc[38;2;239;68;68m")
        } else {
            [void]$sb.Append(("{0}[38;2;{1};{2};{3}m" -f $esc, $lastSeg.Bg.R, $lastSeg.Bg.G, $lastSeg.Bg.B))
        }
        [void]$sb.Append($sep)
        [void]$sb.Append($reset)
    } elseif ($isFail) {
        [void]$sb.Append("$esc[38;2;239;68;68m$([char]0x2717)$reset")
    }
    [void]$sb.Append(" ")

    return $sb.ToString()
}

# 原生註冊 sli 管理指令，免除依賴 PATH 環境變數或重啟終端
function global:sli {
    $cliScript = Join-Path $script:SliRoot "bin/sli.ps1"
    if (Test-Path $cliScript) {
        & $cliScript @args
    } else {
        Write-Error "找不到 S-li 管理指令碼: $cliScript"
    }
}

# 註冊 sli 指令 Tab 自動補全
if (Get-Command Register-ArgumentCompleter -ErrorAction SilentlyContinue) {
    Register-ArgumentCompleter -CommandName sli -ScriptBlock {
        param($wordToComplete, $commandAst, $cursorPosition)
        $tokens = $commandAst.CommandElements | ForEach-Object { $_.ToString() }
        $argCount = $tokens.Count
        $endsWithSpace = $commandAst.ToString().Substring(0, [Math]::Min($cursorPosition, $commandAst.ToString().Length)) -match '\s$'
        $pos = if ($endsWithSpace) { $argCount } else { $argCount - 1 }

        $candidates = @()
        if ($pos -le 1) {
            $candidates = @('theme', 'style', 'icon', 'user', 'privacy', 'toggle', 'img', 'sync', 'font', 'preview', 'doctor', 'reset', 'install', 'uninstall', 'help')
        } elseif ($pos -eq 2) {
            $sub = $tokens[1].ToLower()
            switch ($sub) {
                'theme' {
                    $tDir = Join-Path $script:SliRoot "themes"
                    if (Test-Path $tDir) {
                        $candidates = Get-ChildItem -Path $tDir -Filter *.json | ForEach-Object { $_.BaseName }
                    }
                }
                'style'   { $candidates = @('nerd_arrow', 'nerd_rounded', 'slanted', 'slant_down', 'flame', 'pixel', 'wave', 'flat', 'ascii') }
                'icon'    { $candidates = @('py', 'git', 'heart', 'love', 'fire', 'star', 'sparkle', 'rocket', 'coffee', 'cat', 'sakura', 'skull', 'bolt', 'music') }
                'privacy' { $candidates = @('on', 'off') }
                'toggle'  { $candidates = @('git', 'venv', 'time', 'exit', 'duration') }
                'img'     { $candidates = @('status', 'off', 'clear', 'reset', 'fit', '15%', '20%', '30%') }
                'font'    { $candidates = @('install') }
            }
        } elseif ($pos -eq 3) {
            $sub1 = $tokens[1].ToLower()
            $sub2 = $tokens[2].ToLower()
            if ($sub1 -eq 'toggle') {
                $candidates = @('on', 'off')
            } elseif ($sub1 -eq 'img' -and $sub2 -eq 'fit') {
                $candidates = @('fill', 'uniform', 'uniformToFill', 'none')
            }
        } elseif ($pos -eq 4 -and $tokens[1].ToLower() -eq 'img') {
            $candidates = @('fill', 'uniform', 'uniformToFill', 'none')
        }

        $candidates | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
    }
}
