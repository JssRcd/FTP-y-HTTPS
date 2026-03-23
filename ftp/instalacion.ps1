function Generar-CertificadoSSL_FTP {
    $dominio = "www.reprobados.com"
    $cert = Get-ChildItem -Path Cert:\LocalMachine\My | Where-Object { $_.Subject -match $dominio }
    if (-not $cert) {
        Write-Host "[*] Generando certificado SSL para FTP..." -ForegroundColor Yellow
        $cert = New-SelfSignedCertificate -DnsName $dominio -CertStoreLocation "cert:\LocalMachine\My" -FriendlyName "Certificado FTP Tarea 7" -NotAfter (Get-Date).AddYears(1)
    }
    return $cert
}

function Install-FtpEnvironment {
    Write-Host '[*] Verificando e Instalando IIS y FTP Server...' -ForegroundColor Cyan
    Install-WindowsFeature Web-FTP-Server, Web-FTP-Ext, Web-FTP-Service, Web-Server -IncludeManagementTools | Out-Null
    Start-Service ftpsvc
    Set-Service ftpsvc -StartupType Automatic

    $cert = Generar-CertificadoSSL_FTP

    if (-not (Test-Path $global:ftpRoot)) { New-Item -Path $global:ftpRoot -ItemType Directory -Force | Out-Null }

    if (Get-Website -Name $global:siteName -ErrorAction SilentlyContinue) {
        Remove-Website -Name $global:siteName
    }

    New-WebFtpSite -Name $global:siteName -Port 21 -PhysicalPath $global:ftpRoot -Force | Out-Null
    
    # === SOLUCIÓN ERROR 534: EXIGIR CIFRADO SSL ===
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.security.ssl.serverCertHash" -Value $cert.Thumbprint
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.security.ssl.controlChannelPolicy" -Value "SslRequire"
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.security.ssl.dataChannelPolicy" -Value "SslRequire"
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.security.authentication.basicAuthentication.enabled" -Value $true
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.security.authentication.anonymousAuthentication.enabled" -Value $false
    Set-ItemProperty "IIS:\Sites\$global:siteName" -Name "ftpServer.userIsolation.mode" -Value "None"

    # === PUERTOS PASIVOS PARA FILEZILLA ===
    Set-WebConfigurationProperty -Filter /system.ftpServer/firewallSupport -Name lowDataChannelPort -Value 50000 -PSPath "IIS:\"
    Set-WebConfigurationProperty -Filter /system.ftpServer/firewallSupport -Name highDataChannelPort -Value 51000 -PSPath "IIS:\"

    New-NetFirewallRule -DisplayName "FTPS-Control (21)" -LocalPort 21 -Protocol TCP -Action Allow -ErrorAction SilentlyContinue | Out-Null
    New-NetFirewallRule -DisplayName "FTPS-DatosPasivos (50000-51000)" -LocalPort 50000-51000 -Protocol TCP -Action Allow -ErrorAction SilentlyContinue | Out-Null

    Clear-WebConfiguration -Filter /system.ftpServer/security/authorization -PSPath "IIS:\" -Location $global:siteName
    Add-WebConfiguration -Filter /system.ftpServer/security/authorization -PSPath "IIS:\" -Location $global:siteName -Value @{accessType='Allow'; users='*'; permissions='Read, Write'}

    Restart-Service ftpsvc -Force
    Write-Host '[+] Entorno FTP base instalado y asegurado con FTPS (SSL).' -ForegroundColor Green
}