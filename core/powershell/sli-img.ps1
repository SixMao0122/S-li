# S-li Terminal Background Image CLI for Windows Terminal
# Designed for Shell Line Interface

function Get-WindowsTerminalSettingsPath {
    if (-not [string]::IsNullOrWhiteSpace($env:SLI_WT_SETTINGS)) {
        return $env:SLI_WT_SETTINGS
    }

    $candidates = @()
    $storePkg = Get-ChildItem "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_*\LocalState\settings.json" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($storePkg) { $candidates += $storePkg.FullName }

    $previewPkg = Get-ChildItem "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_*\LocalState\settings.json" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($previewPkg) { $candidates += $previewPkg.FullName }

    $unpackaged = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\settings.json"
    if (Test-Path $unpackaged) { $candidates += $unpackaged }

    foreach ($p in $candidates) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $null
}

function Remove-JsonComments {
    param([string]$RawText)
    if ([string]::IsNullOrEmpty($RawText)) { return "{}" }

    $sb = [System.Text.StringBuilder]::new($RawText.Length)
    $inString = $false
    $escape = $false
    $len = $RawText.Length
    $i = 0

    while ($i -lt $len) {
        $ch = $RawText[$i]
        if ($inString) {
            [void]$sb.Append($ch)
            if ($escape) {
                $escape = $false
            } elseif ($ch -eq '\') {
                $escape = $true
            } elseif ($ch -eq '"') {
                $inString = $false
            }
            $i++
            continue
        }

        if ($ch -eq '"') {
            $inString = $true
            [void]$sb.Append($ch)
            $i++
            continue
        }

        if ($ch -eq '/' -and ($i + 1) -lt $len) {
            $next = $RawText[$i + 1]
            if ($next -eq '/') {
                $i += 2
                while ($i -lt $len -and $RawText[$i] -ne "`n") { $i++ }
                continue
            } elseif ($next -eq '*') {
                $i += 2
                while (($i + 1) -lt $len -and -not ($RawText[$i] -eq '*' -and $RawText[$i + 1] -eq '/')) { $i++ }
                $i += 2
                continue
            }
        }

        [void]$sb.Append($ch)
        $i++
    }

    return $sb.ToString()
}

function Read-WtSettingsJson {
    param([string]$Path)
    $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    $clean = Remove-JsonComments -RawText $raw
    return ($clean | ConvertFrom-Json)
}

function Ensure-WtDefaultsNode {
    param($SettingsObj)
    if (-not $SettingsObj.PSObject.Properties['profiles']) {
        $SettingsObj | Add-Member -MemberType NoteProperty -Name 'profiles' -Value ([PSCustomObject]@{}) -Force
    }
    if (-not $SettingsObj.profiles.PSObject.Properties['defaults']) {
        $SettingsObj.profiles | Add-Member -MemberType NoteProperty -Name 'defaults' -Value ([PSCustomObject]@{}) -Force
    }
    return $SettingsObj.profiles.defaults
}

function Set-ObjProperty {
    param($Obj, [string]$Name, $Value)
    if ($Obj.PSObject.Properties[$Name]) {
        $Obj.$Name = $Value
    } else {
        $Obj | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
    }
}

function Remove-ObjProperty {
    param($Obj, [string]$Name)
    if ($Obj.PSObject.Properties[$Name]) {
        $Obj.PSObject.Properties.Remove($Name)
    }
}

function Write-WtSettingsJson {
    param([string]$Path, $SettingsObj)
    $dir = Split-Path -Parent $Path
    $bakPath = Join-Path $dir "settings.sli.bak.json"
    if (-not (Test-Path $bakPath)) {
        Copy-Item -Path $Path -Destination $bakPath -Force
    }
    $json = $SettingsObj | ConvertTo-Json -Depth 12
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $json + "`n", $utf8NoBom)
}

function Parse-SliOpacityPercent {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $clean = $Text.Trim().TrimEnd('%').Trim()
    $num = 0
    if ([int]::TryParse($clean, [ref]$num) -and $num -ge 0 -and $num -le 100) {
        return $num
    }
    return $null
}

function Invoke-SliImgCommand {
    param(
        [string]$Arg1 = "",
        [string]$Arg2 = "",
        [string]$Arg3 = ""
    )

    $wtPath = Get-WindowsTerminalSettingsPath
    if (-not $wtPath -or -not (Test-Path $wtPath)) {
        Write-Host "錯誤: 找不到 Windows Terminal 設定檔 (settings.json)。" -ForegroundColor Red
        return
    }

    $a1 = if ($null -eq $Arg1) { "" } else { $Arg1.Trim() }
    $a2 = if ($null -eq $Arg2) { "" } else { $Arg2.Trim() }
    $a3 = if ($null -eq $Arg3) { "" } else { $Arg3.Trim() }
    $cmd = $a1.ToLower()

    if ($cmd -eq "reset") {
        $bakPath = Join-Path (Split-Path -Parent $wtPath) "settings.sli.bak.json"
        if (Test-Path $bakPath) {
            Copy-Item -Path $bakPath -Destination $wtPath -Force
            Write-Host "✓ 已從備份還原 Windows Terminal 設定: $wtPath" -ForegroundColor Green
        } else {
            Write-Host "提示: 找不到 S-li 備份檔 ($bakPath)，無需還原。" -ForegroundColor Yellow
        }
        return
    }

    $settings = Read-WtSettingsJson -Path $wtPath
    $defaults = Ensure-WtDefaultsNode -SettingsObj $settings

    if ([string]::IsNullOrWhiteSpace($a1) -or $cmd -eq "status") {
        $bgImg = if ($defaults.PSObject.Properties['backgroundImage']) { $defaults.backgroundImage } else { "(未設定)" }
        $bgOp = if ($defaults.PSObject.Properties['backgroundImageOpacity']) { "$([math]::Round([double]$defaults.backgroundImageOpacity * 100))%" } else { "(預設)" }
        $fit = if ($defaults.PSObject.Properties['backgroundImageStretchMode']) { $defaults.backgroundImageStretchMode } else { "fill" }

        Write-Host "`n=== S-li 終端背景圖片狀態 ===" -ForegroundColor Cyan
        Write-Host "  設定檔路徑   : $wtPath" -ForegroundColor Gray
        Write-Host "  目前背景圖片 : $bgImg" -ForegroundColor Green
        Write-Host "  圖片不透明度 : $bgOp" -ForegroundColor Green
        Write-Host "  圖片縮放模式 : $fit" -ForegroundColor Green
        Write-Host "`n用法:" -ForegroundColor Cyan
        Write-Host "  sli img <圖片路徑> [透明度%] [縮放選項]"
        Write-Host "  sli img <透明度%> | sli img fit <模式> | sli img off | sli img reset"
        Write-Host "縮放選項 (fit): fill (延展填滿, 預設) | uniform (等比例完整) | uniformToFill (等比例鋪滿) | none (原始尺寸)`n" -ForegroundColor Gray
        return
    }

    if ($cmd -eq "off" -or $cmd -eq "clear") {
        Remove-ObjProperty -Obj $defaults -Name "backgroundImage"
        Remove-ObjProperty -Obj $defaults -Name "backgroundImageOpacity"
        Remove-ObjProperty -Obj $defaults -Name "backgroundImageStretchMode"
        Write-WtSettingsJson -Path $wtPath -SettingsObj $settings
        Write-Host "✓ 已移除終端背景圖片" -ForegroundColor Green
        return
    }

    if ($cmd -eq "fit") {
        $validFits = @("fill", "uniform", "uniformToFill", "none")
        $matchFit = $validFits | Where-Object { $_ -ieq $a2 } | Select-Object -First 1
        if (-not $matchFit) {
            Write-Host "用法: sli img fit <fill|uniform|uniformToFill|none>" -ForegroundColor Yellow
            return
        }
        Set-ObjProperty -Obj $defaults -Name "backgroundImageStretchMode" -Value $matchFit
        Write-WtSettingsJson -Path $wtPath -SettingsObj $settings
        Write-Host "✓ 已將背景圖片縮放模式設為: $matchFit" -ForegroundColor Green
        return
    }

    # 若第 1 參數為百分比 (例如 sli img 15% 或 sli img 20)，直接調整目前圖片透明度
    $pctOnly = Parse-SliOpacityPercent -Text $a1
    if ($null -ne $pctOnly) {
        $ratio = [math]::Round($pctOnly / 100.0, 2)
        Set-ObjProperty -Obj $defaults -Name "backgroundImageOpacity" -Value $ratio
        Write-WtSettingsJson -Path $wtPath -SettingsObj $settings
        Write-Host "✓ 已將背景圖片不透明度調整為: $pctOnly%" -ForegroundColor Green
        if ($pctOnly -gt 45) {
            Write-Host "⚠ 提醒: 圖片不透明度超過 45% 可能影響終端文字閱讀清晰度。" -ForegroundColor Yellow
        }
        return
    }

    # 視為圖片路徑
    $cleanPath = $a1.Trim('"', "'")
    $resolved = Resolve-Path -Path $cleanPath -ErrorAction SilentlyContinue
    if (-not $resolved) {
        Write-Host "錯誤: 找不到圖片檔案 '$cleanPath'。" -ForegroundColor Red
        return
    }

    $fullImgPath = $resolved.Path
    $ext = [System.IO.Path]::GetExtension($fullImgPath).ToLower()
    if ($ext -notin @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp')) {
        Write-Host "錯誤: 不支援的圖片格式 '$ext'（支援 .png, .jpg, .jpeg, .webp, .gif, .bmp）。" -ForegroundColor Red
        return
    }

    $validFits = @("fill", "uniform", "uniformToFill", "none")
    $pct = $null
    $fitMode = $null

    if (-not [string]::IsNullOrWhiteSpace($a2)) {
        $matchFit2 = $validFits | Where-Object { $_ -ieq $a2 } | Select-Object -First 1
        if ($matchFit2) {
            $fitMode = $matchFit2
        } else {
            $pct = Parse-SliOpacityPercent -Text $a2
            if ($null -eq $pct) {
                Write-Host "錯誤: 無效的參數 '$a2'，請輸入透明度 (如 20%) 或縮放模式 (fill|uniform|uniformToFill|none)。" -ForegroundColor Red
                return
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($a3)) {
        $matchFit3 = $validFits | Where-Object { $_ -ieq $a3 } | Select-Object -First 1
        if ($matchFit3) {
            $fitMode = $matchFit3
        } else {
            Write-Host "錯誤: 無效的縮放模式 '$a3'（可用: fill, uniform, uniformToFill, none）。" -ForegroundColor Red
            return
        }
    }

    Set-ObjProperty -Obj $defaults -Name "backgroundImage" -Value $fullImgPath
    if ($null -ne $pct) {
        Set-ObjProperty -Obj $defaults -Name "backgroundImageOpacity" -Value ([math]::Round($pct / 100.0, 2))
    } elseif (-not $defaults.PSObject.Properties['backgroundImageOpacity']) {
        Set-ObjProperty -Obj $defaults -Name "backgroundImageOpacity" -Value 0.2
    }
    if ($null -ne $fitMode) {
        Set-ObjProperty -Obj $defaults -Name "backgroundImageStretchMode" -Value $fitMode
    } elseif (-not $defaults.PSObject.Properties['backgroundImageStretchMode']) {
        Set-ObjProperty -Obj $defaults -Name "backgroundImageStretchMode" -Value "fill"
    }

    Write-WtSettingsJson -Path $wtPath -SettingsObj $settings
    $finalPct = [int][math]::Round([double]$defaults.backgroundImageOpacity * 100)
    $finalFit = $defaults.backgroundImageStretchMode
    Write-Host "✓ 已套用終端背景圖片: $fullImgPath (不透明度: $finalPct%, 縮放: $finalFit)" -ForegroundColor Green
    if ($finalPct -gt 45) {
        Write-Host "⚠ 提醒: 圖片不透明度超過 45% 可能影響終端文字閱讀清晰度。" -ForegroundColor Yellow
    }
}
