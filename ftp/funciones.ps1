function Initialize-FtpInfrastructure {
    Write-Host '[*] Configurando Grupos Locales y Estructura...' -ForegroundColor Cyan
    foreach ($grupo in $global:gruposValidos) {
        if (-not (Get-LocalGroup -Name $grupo -ErrorAction SilentlyContinue)) {
            New-LocalGroup -Name $grupo -Description "Grupo FTP: $grupo" | Out-Null
        }
    }

    # Se agregan las carpetas del repositorio web a la infraestructura base
    $carpetas = @(
        'general', 'reprobados', 'recursadores', 'repoweb',
        'repoweb\IIS', 'repoweb\Tomcat', 'repoweb\Nginx', 'repoweb\Apache',
        'LocalUser', 'LocalUser\Public', 'LocalUser\Public\general'
    )
    foreach ($carpeta in $carpetas) {
        $ruta = "$global:ftpRoot\$carpeta"
        if (-not (Test-Path $ruta)) { New-Item -Path $ruta -ItemType Directory -Force | Out-Null }
    }

    icacls "$global:localUserPath\Public" /inheritance:r /Q | Out-Null
    icacls "$global:localUserPath\Public" /grant "Todos:(OI)(CI)(RX)" /Q | Out-Null
    New-WebVirtualDirectory -Site $global:siteName -Name "LocalUser/Public/general" -PhysicalPath "$global:ftpRoot\general" -Force -ErrorAction SilentlyContinue | Out-Null
}

function Crear-Usuarios {
    $n = Read-Host "`n¿Cuántos usuarios deseas crear?"
    for ($i=1; $i -le $n; $i++) {
        Write-Host "`n--- Usuario $i de $n ---" -ForegroundColor Cyan
        $user = Read-Host 'Nombre de usuario'
        $pass = Read-Host 'Contraseña'
        $grupoOp = Read-Host 'Grupo (1 = reprobados, 2 = recursadores, 3 = repoweb)'
        
        $grupoNombre = switch ($grupoOp) { '1'{'reprobados'}; '2'{'recursadores'}; '3'{'repoweb'}; default{'reprobados'} }

        if (-not (Get-LocalUser -Name $user -ErrorAction SilentlyContinue)) {
            $securePass = ConvertTo-SecureString $pass -AsPlainText -Force
            New-LocalUser -Name $user -Password $securePass -PasswordNeverExpires | Out-Null
        }
        
        Add-LocalGroupMember -Group $grupoNombre -Member $user -ErrorAction SilentlyContinue

        Set-CarpetaPersonal -userName $user
        Set-DashboardVirtual -userName $user

        Write-Host "[+] Usuario $user creado y asignado al grupo $grupoNombre." -ForegroundColor Green
    }
}

function Cambiar-Grupo {
    $user = Read-Host "`nNombre del usuario a modificar"
    $nuevoGrupoOp = Read-Host 'Nuevo Grupo (1 = reprobados, 2 = recursadores, 3 = repoweb)'
    
    $nuevoGrupo = switch ($nuevoGrupoOp) { '1'{'reprobados'}; '2'{'recursadores'}; '3'{'repoweb'}; default{'reprobados'} }

    # Lo eliminamos de cualquier otro grupo que no sea el nuevo para evitar solapamientos
    foreach ($g in $global:gruposValidos) {
        if ($g -ne $nuevoGrupo) { Remove-LocalGroupMember -Group $g -Member $user -ErrorAction SilentlyContinue }
    }
    Add-LocalGroupMember -Group $nuevoGrupo -Member $user -ErrorAction SilentlyContinue
    
    Set-DashboardVirtual -userName $user

    Write-Host "[+] Usuario $user movido a $nuevoGrupo y actualizado." -ForegroundColor Green
}