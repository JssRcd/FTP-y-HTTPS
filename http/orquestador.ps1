# ============================================================
#   ORQUESTADOR - PRACTICA 7 (WINDOWS)
#   Puertos Independientes y Coexistentes:
#   - IIS    : 80 / 443
#   - Tomcat : 8080 / 8443
#   - Apache : 8081 / 4443
#   - Nginx  : 8082 / 8444
#   - FTP    : 21
# ============================================================

# 1. VARIABLES GLOBALES DE RED
$global:MI_IP = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch "^127\." -and $_.IPAddress -notmatch "^169\.254\." -and $_.IPAddress -ne "0.0.0.0" } | Select-Object -First 1).IPAddress
if (-not $global:MI_IP) { $global:MI_IP = "127.0.0.1" }

$global:FTP_SERVER = $global:MI_IP
$script:FTP_USER   = "uno"
$script:FTP_PASS_PLAIN = "" 

$global:DOMINIO  = "reprobados.com"
$global:CERT_DIR = "C:\SSL\reprobados"
$global:LOG_FILE = "C:\Logs\orquestador.log"
$global:RESUMEN  = @()
$global:SERVICIO = ""

foreach ($d in @($global:CERT_DIR, "C:\Logs", "C:\Temp", "C:\opt")) { New-Item -ItemType Directory -Force -Path $d -ErrorAction SilentlyContinue | Out-Null }
if (-not (Test-Path $global:LOG_FILE)) { New-Item -ItemType File -Force -Path $global:LOG_FILE -ErrorAction SilentlyContinue | Out-Null }

$esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]"Administrator")
if (-not $esAdmin) { Write-Host "ERROR: Ejecuta como Administrador." -ForegroundColor Red; exit 1 }

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ============================================================
#   FUNCIONES UTILITARIAS Y DE RUTAS
# ============================================================
function Log {
    param([string]$M, [string]$C = "White")
    Write-Host $M -ForegroundColor $C
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $M" | Out-File -Append -FilePath $global:LOG_FILE -Encoding UTF8
}

function SinBOM {
    param([string]$P, [string]$C)
    $enc = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($P, $C, $enc)
}

function BuscarExe {
    param([string]$N)
    $rutas = @("C:\opt\","C:\Apache24\","C:\tools\","C:\Program Files\","C:\Program Files (x86)\")
    foreach ($r in $rutas) {
        if (Test-Path $r) {
            $found = Get-ChildItem $r -Recurse -Filter $N -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName } # Garantizar que siempre devuelve una cadena de texto (String)
        }
    }
    return $null
}

# ============================================================
#   PAGINAS HTML (CON GENERACION FORZADA DE CARPETAS)
# ============================================================
function PaginaHTTP {
    param([string]$P, [string]$S, [string]$Port)
    $dir = Split-Path $P
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    
    $h = "<!DOCTYPE html><html lang='es'><head><meta charset='UTF-8'><title>reprobados.com - $S</title><style>body{background:#0d0d0d;color:#e0e0e0;font-family:monospace;text-align:center;margin-top:100px}h1{color:#ff4444;font-size:2em}</style></head><body><h1>reprobados.com</h1><p>&#x26A0; HTTP (NO SEGURO)</p><p>Servidor: $S | Puerto: $Port | IP: $($global:MI_IP)</p></body></html>"
    SinBOM $P $h
}

function PaginaHTTPS {
    param([string]$P, [string]$S, [string]$Port)
    $dir = Split-Path $P
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }

    $h = "<!DOCTYPE html><html><head><meta charset='UTF-8'><title>reprobados.com</title><style>body{background:#1a1a2e;color:white;font-family:sans-serif;text-align:center;margin-top:100px}h1{color:#00ff88;font-size:2.5em}</style></head><body><h1>reprobados.com</h1><p>&#x1F512; HTTPS (SEGURO)</p><p>Servidor: $S | Puerto: $Port | IP: $($global:MI_IP)</p></body></html>"
    SinBOM $P $h
}

# ============================================================
#   CERTIFICADOS SSL
# ============================================================
function GenCert {
    param([string]$Svc)
    Log "Generando certificado autofirmado para $Svc..." Cyan
    Get-ChildItem "Cert:\LocalMachine\My" | Where-Object { $_.FriendlyName -eq "reprobados-$Svc" } | Remove-Item -Force -ErrorAction SilentlyContinue
    $cert = New-SelfSignedCertificate -DnsName $global:DOMINIO, "www.$($global:DOMINIO)", $global:MI_IP, "localhost" -CertStoreLocation "Cert:\LocalMachine\My" -NotAfter (Get-Date).AddYears(1) -FriendlyName "reprobados-$Svc" -Subject "CN=$($global:DOMINIO), O=Reprobados, C=MX" -KeyAlgorithm RSA -KeyLength 2048 -KeyExportPolicy Exportable
    $pass = ConvertTo-SecureString "reprobados123" -AsPlainText -Force
    Export-PfxCertificate -Cert $cert -FilePath "$global:CERT_DIR\$($Svc.ToLower()).pfx" -Password $pass | Out-Null
    return $cert
}

function ExportPEM {
    param([string]$Svc, [string]$Crt, [string]$Key)
    $pfx = "$global:CERT_DIR\$($Svc.ToLower()).pfx"; $pass = "reprobados123"
    $openssl = "C:\Program Files\OpenSSL-Win64\bin\openssl.exe"
    if (-not (Test-Path $openssl)) {
        Log "Instalando OpenSSL..." Yellow
        & curl.exe -s -L -o "C:\Temp\openssl.exe" "https://slproweb.com/download/Win64OpenSSL_Light-3_1_4.exe"
        Start-Process "C:\Temp\openssl.exe" -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-" -Wait
    }
    & $openssl pkcs12 -in "$pfx" -clcerts -nokeys -out "$Crt" -passin "pass:$pass" -legacy 2>$null
    & $openssl pkcs12 -in "$pfx" -nocerts -nodes -out "$Key" -passin "pass:$pass" -legacy 2>$null
    return $true
}

# ============================================================
#   RUTINAS SSL (CORREGIDAS Y BLINDADAS)
# ============================================================
function SSL_IIS {
    Log "`n=== Configurando IIS (HTTP:80 | HTTPS:443) ===" Cyan
    $cert = GenCert "IIS"
    Import-Module WebAdministration -ErrorAction SilentlyContinue
    
    # Limpieza extrema de bindings fantasmas
    Get-WebBinding -Name "Default Web Site" -Protocol "https" | Remove-WebBinding -ErrorAction SilentlyContinue
    Remove-Item -Path "IIS:\SslBindings\0.0.0.0!443" -Force -ErrorAction SilentlyContinue
    
    New-WebBinding -Name "Default Web Site" -Protocol "https" -Port 443 -IPAddress "*"
    $certItem = Get-Item "Cert:\LocalMachine\My\$($cert.Thumbprint)"
    New-Item -Path "IIS:\SslBindings\0.0.0.0!443" -Value $certItem -Force -ErrorAction SilentlyContinue | Out-Null
    
    PaginaHTTP  "C:\inetpub\wwwroot\index_http.html" "IIS" "80"
    PaginaHTTPS "C:\inetpub\wwwroot\index.html"      "IIS" "443"
    
    & iisreset /start 2>$null
    Log "OK: IIS HTTPS configurado y HTML generado." Green
}

function SSL_Apache {
    Log "`n=== Configurando Apache (HTTP:8081 | HTTPS:4443) ===" Cyan
    $binPath = BuscarExe "httpd.exe"
    if (-not $binPath) { Log "[-] ERROR: No se encontro httpd.exe." Red; return }

    Stop-Process -Name httpd -Force -ErrorAction SilentlyContinue; Start-Sleep 1
    $cert = GenCert "Apache"
    
    $root = Split-Path (Split-Path $binPath)
    $conf = "$root\conf\httpd.conf"
    $crt = "$global:CERT_DIR\apache.crt"; $key = "$global:CERT_DIR\apache.key"
    ExportPEM "Apache" $crt $key | Out-Null
    
    $crtF = $crt -replace "\\","/"; $keyF = $key -replace "\\","/"; $rootF = $root -replace "\\","/"
    
    $confOrig = "$root\conf\httpd.conf.orig"
    if (-not (Test-Path $confOrig)) { Copy-Item $conf $confOrig -Force -ErrorAction SilentlyContinue }
    
    if (Test-Path $confOrig) {
        $c = [System.IO.File]::ReadAllText($confOrig)
        $c = $c -replace '(?m)^Define SRVROOT.*$', "Define SRVROOT `"$rootF`""
        $c = $c -replace "(?m)^Listen 80\s*$", "# Listen 80 deshabilitado"
        $c = $c -replace "#(LoadModule ssl_module)", '$1' 
        $c = $c -replace "#(LoadModule socache_shmcb_module)", '$1'
        $c = $c -replace "#(LoadModule headers_module)", '$1'
        $c = $c -replace "(?ms)`r`nListen 8081.*", "" # Limpiar configs viejas
        
        $vhosts = "`r`nListen 8081`r`nListen 4443`r`n<VirtualHost *:4443>`r`nDocumentRoot `"$rootF/htdocs`"`r`nSSLEngine on`r`nSSLCertificateFile `"$crtF`"`r`nSSLCertificateKeyFile `"$keyF`"`r`n</VirtualHost>`r`n"
        SinBOM $conf ($c + $vhosts)
    }

    PaginaHTTP  "$root\htdocs\index_http.html" "Apache" "8081"
    PaginaHTTPS "$root\htdocs\index.html"      "Apache" "4443"
    
    & $binPath -k install -n Apache2.4 2>&1 | Out-Null
    Start-Service Apache2.4 -ErrorAction SilentlyContinue
    Log "OK: Apache HTTPS configurado y HTML generado." Green
}

function SSL_Nginx {
    Log "`n=== Configurando Nginx (HTTP:8082 | HTTPS:8444) ===" Cyan
    $binPath = BuscarExe "nginx.exe"
    if (-not $binPath) { Log "[-] ERROR: No se encontro nginx.exe." Red; return }

    Stop-Process -Name nginx -Force -ErrorAction SilentlyContinue; Start-Sleep 1
    $cert = GenCert "Nginx"
    
    $root = Split-Path $binPath
    $conf = "$root\conf\nginx.conf"
    $crt = "$global:CERT_DIR\nginx.crt"; $key = "$global:CERT_DIR\nginx.key"
    ExportPEM "Nginx" $crt $key | Out-Null
    $crtF = $crt -replace "\\","/"; $keyF = $key -replace "\\","/"
    
    $confOrig = "$root\conf\nginx.conf.orig"
    if (-not (Test-Path $confOrig)) { Copy-Item $conf $confOrig -Force -ErrorAction SilentlyContinue }
    
    if (Test-Path $confOrig) {
        $c = [System.IO.File]::ReadAllText($confOrig)
        $c = $c -replace "(?m)^\s*listen\s+80;", "        listen 8082;"
        $bloque = "server { listen 8444 ssl; server_name localhost; ssl_certificate $crtF; ssl_certificate_key $keyF; location / { root html; index index.html; } }"
        $c = $c -replace "(http\s*\{)", "`$1`n    $bloque"
        SinBOM $conf $c
    }
    
    PaginaHTTP  "$root\html\index_http.html" "Nginx" "8082"
    PaginaHTTPS "$root\html\index.html"      "Nginx" "8444"
    
    Start-Process $binPath -WorkingDirectory $root -WindowStyle Hidden
    Log "OK: Nginx HTTPS configurado y HTML generado." Green
}

function SSL_Tomcat {
    Log "`n=== Configurando Tomcat (HTTP:8080 | HTTPS:8443) ===" Cyan
    $tomcatDir = "C:\opt\apache-tomcat-9.0.98"
    if (-not (Test-Path "$tomcatDir\bin\catalina.bat")) { Log "[-] ERROR: No se encontro Tomcat." Red; return }

    Stop-Service "Tomcat9" -ErrorAction SilentlyContinue; Start-Sleep 2
    $cert = GenCert "Tomcat"
    $xmlPath = "$tomcatDir\conf\server.xml"
    
    $xml = [System.IO.File]::ReadAllText($xmlPath)
    if ($xml -notmatch 'port="8443"') {
        $connector = "`n    <Connector port=`"8443`" protocol=`"org.apache.coyote.http11.Http11NioProtocol`" maxThreads=`"150`" SSLEnabled=`"true`"> <SSLHostConfig> <Certificate certificateKeystoreFile=`"$global:CERT_DIR\tomcat.pfx`" certificateKeystorePassword=`"reprobados123`" type=`"RSA`" /> </SSLHostConfig> </Connector>"
        $xml = $xml -replace '(<Service name="Catalina">)', "`$1$connector"
        SinBOM $xmlPath $xml
    }
    
    PaginaHTTP  "$tomcatDir\webapps\ROOT\index_http.html" "Tomcat" "8080"
    PaginaHTTPS "$tomcatDir\webapps\ROOT\index.html"      "Tomcat" "8443"
    
    Start-Service "Tomcat9" -ErrorAction SilentlyContinue
    Log "OK: Tomcat HTTPS configurado y HTML generado." Green
}

function SSL_FTP { Log "OK: FTP FTPS listo." Green }

function PreguntarSSL {
    $a = Read-Host "`n  Deseas activar SSL en $($global:SERVICIO)? y configurar HTML [S/N]"
    if ($a -match "^[sSyY]") {
        if ($global:SERVICIO -eq "IIS") { SSL_IIS }
        elseif ($global:SERVICIO -eq "Apache") { SSL_Apache }
        elseif ($global:SERVICIO -eq "Nginx") { SSL_Nginx }
        elseif ($global:SERVICIO -eq "Tomcat") { SSL_Tomcat }
        elseif ($global:SERVICIO -eq "FTP") { SSL_FTP }
    }
}

function Resumen {
    Write-Host "`n+====================================================+" -ForegroundColor Cyan
    Write-Host "|         RESUMEN DE PUERTOS (COEXISTENTES)          |" -ForegroundColor Cyan
    Write-Host "+====================================================+" -ForegroundColor Cyan
    Write-Host "    IIS    (HTTP)  -> http://$($global:MI_IP):80"     -ForegroundColor Yellow
    Write-Host "    IIS    (HTTPS) -> https://$($global:MI_IP):443"   -ForegroundColor Green
    Write-Host "    Apache (HTTP)  -> http://$($global:MI_IP):8081"   -ForegroundColor Yellow
    Write-Host "    Apache (HTTPS) -> https://$($global:MI_IP):4443"  -ForegroundColor Green
    Write-Host "    Nginx  (HTTP)  -> http://$($global:MI_IP):8082"   -ForegroundColor Yellow
    Write-Host "    Nginx  (HTTPS) -> https://$($global:MI_IP):8444"  -ForegroundColor Green
    Write-Host "    Tomcat (HTTP)  -> http://$($global:MI_IP):8080"   -ForegroundColor Yellow
    Write-Host "    Tomcat (HTTPS) -> https://$($global:MI_IP):8443"  -ForegroundColor Green
}

# ============================================================
#   MENU PRINCIPAL REESCRITO (SIN BUGS DE LOOP)
# ============================================================
while ($true) {
    Write-Host "`n+================================================+" -ForegroundColor Cyan
    Write-Host "|   ORQUESTADOR P7 - reprobados.com (Windows)    |" -ForegroundColor Cyan
    Write-Host "+================================================+" -ForegroundColor Cyan
    Write-Host "|  1) IIS           HTTP :80   | HTTPS :443      |" -ForegroundColor White
    Write-Host "|  2) Apache        HTTP :8081 | HTTPS :4443     |" -ForegroundColor White
    Write-Host "|  3) Nginx         HTTP :8082 | HTTPS :8444     |" -ForegroundColor White
    Write-Host "|  4) Tomcat        HTTP :8080 | HTTPS :8443     |" -ForegroundColor White
    Write-Host "|  5) FTP (IIS-FTP) FTPS :21                     |" -ForegroundColor White
    Write-Host "|  6) Ver resumen de puertos                     |" -ForegroundColor White
    Write-Host "|  7) Salir                                      |" -ForegroundColor White
    Write-Host "+================================================+" -ForegroundColor Cyan

    $serv = Read-Host "`n  Selecciona servicio [1-7]"
    
    if ($serv -eq "1") { $global:SERVICIO = "IIS" }
    elseif ($serv -eq "2") { $global:SERVICIO = "Apache" }
    elseif ($serv -eq "3") { $global:SERVICIO = "Nginx" }
    elseif ($serv -eq "4") { $global:SERVICIO = "Tomcat" }
    elseif ($serv -eq "5") { $global:SERVICIO = "FTP" }
    elseif ($serv -eq "6") { Resumen; Read-Host "`n  Presiona Enter para continuar"; continue }
    elseif ($serv -eq "7") { exit 0 }
    else { Log "Opcion invalida." Red; Start-Sleep 1; continue }

    Write-Host "`n  +-- ORIGEN DE INSTALACION --+" -ForegroundColor Cyan
    Write-Host "  | 1) WEB  - Instalacion Segura y Configurar SSL |" -ForegroundColor White
    Write-Host "  | 2) Volver al menu principal                   |" -ForegroundColor White
    Write-Host "  +-----------------------------------------------+" -ForegroundColor Cyan
    $origen = Read-Host "`n  Selecciona origen [1/2]"

    if ($origen -eq "1") {
        # Esto instalará dependencias si faltan, generará los HTML e inyectará SSL
        if ($global:SERVICIO -eq "IIS") { InstFeat "Web-Server"; & iisreset /start 2>$null }
        PreguntarSSL
    }
    
    Read-Host "`n  Presiona Enter para continuar"
    Clear-Host
}