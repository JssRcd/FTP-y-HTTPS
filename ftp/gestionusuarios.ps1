function Set-CarpetaPersonal {
    param($userName)
    $userJail = "$global:localUserPath\$userName"
    $userPersonal = "$userJail\$userName"

    if (-not (Test-Path $userJail)) { New-Item $userJail -ItemType Directory -Force | Out-Null }
    if (-not (Test-Path $userPersonal)) { New-Item $userPersonal -ItemType Directory -Force | Out-Null }

    icacls $userJail /inheritance:r /Q | Out-Null
    icacls $userJail /grant "${userName}:(OI)(CI)(RX)" /Q | Out-Null
    icacls $userJail /grant "Administradores:(OI)(CI)F" /Q | Out-Null
    icacls $userJail /grant "SYSTEM:(OI)(CI)F" /Q | Out-Null

    icacls $userPersonal /inheritance:r /Q | Out-Null
    icacls $userPersonal /grant "${userName}:(OI)(CI)M" /Q | Out-Null
    icacls $userPersonal /grant "Administradores:(OI)(CI)F" /Q | Out-Null
    icacls $userPersonal /grant "SYSTEM:(OI)(CI)F" /Q | Out-Null
}

function Set-PermisosCompartidos {
    Write-Host "[*] Aplicando NTFS con SIDs y Herencia Corregida..." -ForegroundColor Cyan

    $rutaGen = "$global:ftpRoot\general"
    icacls $rutaGen /inheritance:r /Q | Out-Null
    icacls $rutaGen /grant "*S-1-1-0:(OI)(CI)(RX)" /Q | Out-Null
    icacls $rutaGen /grant "*S-1-5-11:(OI)(CI)M" /Q | Out-Null
    icacls $rutaGen /grant "Administradores:(OI)(CI)F" /Q | Out-Null
    icacls $rutaGen /grant "SYSTEM:(OI)(CI)F" /Q | Out-Null

    foreach ($grupo in $global:gruposValidos) {
        $rutaGrupo = "$global:ftpRoot\$grupo"
        icacls $rutaGrupo /inheritance:r /Q | Out-Null
        icacls $rutaGrupo /grant "Administradores:(OI)(CI)F" /Q | Out-Null
        icacls $rutaGrupo /grant "SYSTEM:(OI)(CI)F" /Q | Out-Null
        icacls $rutaGrupo /grant "${grupo}:(OI)(CI)M" /Q | Out-Null
        
        # Regla especial: Repoweb es de solo lectura para el resto de usuarios
        if ($grupo -eq 'repoweb') {
            icacls $rutaGrupo /grant "*S-1-5-11:(OI)(CI)(RX)" /Q | Out-Null
        }
    }
}