Import-Module WebAdministration

# --- VALIDACION DE ADMINISTRADOR ---
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[!] Ejecuta el script como Administrador." -ForegroundColor Red
    exit
}

# --- IMPORTAR TODAS LAS DEPENDENCIAS DE FORMA SEGURA ---
$archivos = @("config.ps1", "instalacion.ps1", "funciones.ps1", "gestionusuarios.ps1", "gestioniis.ps1")
foreach ($archivo in $archivos) {
    $ruta = "$PSScriptRoot\$archivo"
    if (Test-Path $ruta) {
        . $ruta
    } else {
        Write-Host "[!] ERROR: No se encontro el archivo $archivo en $PSScriptRoot" -ForegroundColor Red
        Write-Host "Asegurate de que los 6 archivos esten juntos en la misma carpeta." -ForegroundColor Yellow
        exit
    }
}

Write-Host '========================================' -ForegroundColor Cyan
Write-Host '   INICIALIZANDO SERVIDOR FTPS SEGURO' -ForegroundColor Yellow
Write-Host '========================================' -ForegroundColor Cyan

Install-FtpEnvironment
Initialize-FtpInfrastructure

# Sellar permisos base e inyectar el Aislamiento en IIS al arrancar
Set-PermisosCompartidos
C:\Windows\System32\inetsrv\appcmd.exe set site $global:siteName /ftpServer.userIsolation.mode:IsolateAllDirectories | Out-Null
Restart-Service ftpsvc -Force

Write-Host '[+] Entorno FTP Seguro y RBAC completado.' -ForegroundColor Green

do {
    Write-Host "`n=== GESTION AUTOMATIZADA DE USUARIOS FTPS ===" -ForegroundColor Yellow
    Write-Host '1. Crear nuevos usuarios'
    Write-Host '2. Cambiar a un usuario de grupo'
    Write-Host '3. Salir'
    $opcion = Read-Host 'Elige una opcion'

    switch ($opcion) {
        '1' { Crear-Usuarios }
        '2' { Cambiar-Grupo }
        '3' { Write-Host 'Saliendo del sistema...'; break }
    }
} while ($opcion -ne '3')