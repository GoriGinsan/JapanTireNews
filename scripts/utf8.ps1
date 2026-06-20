function Set-Utf8ProcessEncoding {
    $utf8NoBom = New-Object System.Text.UTF8Encoding -ArgumentList $false

    $env:PYTHONIOENCODING = "utf-8:replace"
    $env:PYTHONUTF8 = "1"

    try {
        & cmd.exe /d /c "chcp 65001 >nul" 2>$null
    } catch {
        Write-Verbose "Could not change the active code page: $($_.Exception.Message)"
    }

    try {
        [Console]::InputEncoding = $utf8NoBom
    } catch {
        Write-Verbose "Could not configure console input encoding: $($_.Exception.Message)"
    }

    try {
        [Console]::OutputEncoding = $utf8NoBom
    } catch {
        Write-Verbose "Could not configure console output encoding: $($_.Exception.Message)"
    }

    $script:Utf8NoBom = $utf8NoBom
    $global:OutputEncoding = $utf8NoBom
    $PSDefaultParameterValues["Out-File:Encoding"] = "utf8"
    $PSDefaultParameterValues["Set-Content:Encoding"] = "utf8"
    $PSDefaultParameterValues["Add-Content:Encoding"] = "utf8"

    return $utf8NoBom
}
