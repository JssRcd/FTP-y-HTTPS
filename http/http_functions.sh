#!/bin/bash
# ============================================================================
# ARCHIVO: http_functions.sh (TAREA 7 - VERSIÓN FINAL AUTOMATIZADA CON HTML)
# ============================================================================

VERDE="\e[32m"
ROJO="\e[31m"
AMARILLO="\e[33m"
CIAN="\e[36m"
RESET="\e[0m"

# --- 1. GENERACIÓN DE CERTIFICADO SSL (PKI) ---
generar_ssl() {
    local cert_dir="/etc/ssl/reprobados"
    sudo mkdir -p "$cert_dir"
    
    if [ ! -f "$cert_dir/server.crt" ]; then
        echo -e "${CIAN}[*] Generando Certificado SSL Autofirmado para www.reprobados.com...${RESET}" >&2
        sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
            -keyout "$cert_dir/server.key" \
            -out "$cert_dir/server.crt" \
            -subj "/C=MX/ST=Sinaloa/L=LosMochis/O=Universidad/OU=Sistemas/CN=www.reprobados.com" >/dev/null 2>&1
        echo -e "${VERDE}[+] Certificado generado exitosamente.${RESET}" >&2
    fi
}

# --- 2. NAVEGADOR Y DESCARGADOR FTP HÍBRIDO (AUTENTICADO Y CIFRADO) ---
descargar_desde_ftp() {
    local servicio=$1
    read -p "Introduce la IP de tu servidor FTP: " ip_ftp </dev/tty
    read -p "Usuario FTP (ej. ftp_repo): " usr_ftp </dev/tty
    read -s -p "Contrasena FTP: " pass_ftp </dev/tty
    echo "" >&2

    local url_base="ftp://$ip_ftp/repoweb/http/Linux/$servicio"

    echo -e "\n${AMARILLO}[*] Conectando a canal seguro FTPS como '$usr_ftp': $url_base/${RESET}" >&2
    
    local archivos=$(curl -k --ssl-reqd -u "$usr_ftp:$pass_ftp" -s -l "$url_base/" | grep -v "\.sha256")

    if [ -z "$archivos" ]; then
        echo -e "${ROJO}[!] No se encontraron instaladores o la conexion fue rechazada.${RESET}" >&2
        return 1
    fi

    echo -e "${CIAN}--- INSTALADORES EN FTP ---${RESET}" >&2
    mapfile -t arr_archivos <<< "$archivos"
    for i in "${!arr_archivos[@]}"; do
        echo "  $((i + 1))) ${arr_archivos[$i]}" >&2
    done

    read -p "Digita el numero del archivo a descargar: " sel_arch </dev/tty
    local archivo_elegido="${arr_archivos[$((sel_arch - 1))]}"

    echo -e "${AMARILLO}[*] Descargando de forma segura $archivo_elegido...${RESET}" >&2
    curl -k --ssl-reqd -u "$usr_ftp:$pass_ftp" -s -O "$url_base/$archivo_elegido"

    local hash_file=$(curl -k --ssl-reqd -u "$usr_ftp:$pass_ftp" -s -l "$url_base/" | grep "\.sha256" | head -n 1)
    if [ -n "$hash_file" ]; then
        curl -k --ssl-reqd -u "$usr_ftp:$pass_ftp" -s -O "$url_base/$hash_file"
        echo -e "${CIAN}[*] Validando integridad (SHA256)...${RESET}" >&2
        if sha256sum -c "$hash_file" --status; then
            echo -e "${VERDE}[+] INTEGRIDAD VERIFICADA.${RESET}" >&2
        else
            echo -e "${ROJO}[!] ARCHIVO CORRUPTO. Abortando instalación.${RESET}" >&2
            rm -f "$archivo_elegido" "$hash_file"
            return 1
        fi
    fi
    
    echo "$archivo_elegido" 
}

# --- 3. INSTALACIÓN NGINX (PUERTOS 80 Y 443) ---
instalar_nginx() {
    local origen=$1
    local ssl=$2
    local archivo_local=""

    if [ "$origen" == "FTP" ]; then
        archivo_local=$(descargar_desde_ftp "Nginx")
        [ $? -ne 0 ] && return
        echo -e "${AMARILLO}[*] Instalando Nginx desde paquete local FTP...${RESET}" >&2
        sudo dnf install "./$archivo_local" -y --nogpgcheck >/dev/null 2>&1
    else
        echo -e "${AMARILLO}[*] Instalando Nginx desde WEB...${RESET}" >&2
        sudo dnf install nginx -y >/dev/null 2>&1
    fi

    echo -e "${CIAN}[*] Creando pagina web HTML para Nginx...${RESET}" >&2
    sudo tee /usr/share/nginx/html/index.html > /dev/null <<EOF
<!DOCTYPE html><html><head><meta charset="UTF-8"><title>Nginx - Tarea 7</title><style>body{font-family:Arial,sans-serif;text-align:center;margin-top:50px;background-color:#e8f4f8;}h1{color:#2b7a78;}.box{background:#fff;padding:20px;border-radius:10px;box-shadow:0 4px 8px rgba(0,0,0,0.1);display:inline-block;}</style></head><body><div class="box"><h1>🚀 Servidor Nginx Activo</h1><p>Dominio: <b>www.reprobados.com</b></p><p>Puertos: 80 y 443 (SSL)</p><p>Práctica DevSecOps - Tarea 7</p></div></body></html>
EOF

    if [ "$ssl" == "S" ]; then
        generar_ssl
        echo -e "${CIAN}[*] Inyectando configuracion SSL y redirección HSTS...${RESET}" >&2
        sudo tee /etc/nginx/conf.d/reprobados.conf > /dev/null <<EOF
server {
    listen 80;
    server_name www.reprobados.com;
    return 301 https://\$host\$request_uri;
}
server {
    listen 443 ssl http2;
    server_name www.reprobados.com;
    ssl_certificate /etc/ssl/reprobados/server.crt;
    ssl_certificate_key /etc/ssl/reprobados/server.key;
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    root /usr/share/nginx/html;
    index index.html;
}
EOF
        sudo firewall-cmd --add-port=80/tcp --permanent >/dev/null 2>&1
        sudo firewall-cmd --add-port=443/tcp --permanent >/dev/null 2>&1
    else
        sudo firewall-cmd --add-port=80/tcp --permanent >/dev/null 2>&1
    fi

    sudo firewall-cmd --reload >/dev/null 2>&1
    sudo setenforce 0 2>/dev/null
    sudo systemctl enable --now nginx >/dev/null 2>&1
    sudo systemctl restart nginx
    [ -n "$archivo_local" ] && rm -f "$archivo_local" *.sha256
    echo -e "${VERDE}[+] Nginx instalado y corriendo en los puertos 80 y 443.${RESET}" >&2
}

# --- 4. INSTALACIÓN APACHE (PUERTOS 81 Y 444) ---
instalar_apache() {
    local origen=$1
    local ssl=$2
    local archivo_local=""

    if [ "$origen" == "FTP" ]; then
        archivo_local=$(descargar_desde_ftp "Apache")
        [ $? -ne 0 ] && return
        echo -e "${AMARILLO}[*] Instalando Apache desde paquete local FTP...${RESET}" >&2
        sudo dnf install "./$archivo_local" mod_ssl -y --nogpgcheck >/dev/null 2>&1
    else
        echo -e "${AMARILLO}[*] Instalando Apache desde WEB...${RESET}" >&2
        sudo dnf install httpd mod_ssl -y >/dev/null 2>&1
    fi

    echo -e "${CIAN}[*] Configurando puertos exclusivos para Apache (81 y 444)...${RESET}" >&2
    sudo sed -i 's/^Listen 80/Listen 81/' /etc/httpd/conf/httpd.conf
    [ -f /etc/httpd/conf.d/ssl.conf ] && sudo sed -i 's/^Listen 443 https/Listen 444 https/' /etc/httpd/conf.d/ssl.conf

    echo -e "${CIAN}[*] Creando pagina web HTML para Apache...${RESET}" >&2
    sudo tee /var/www/html/index.html > /dev/null <<EOF
<!DOCTYPE html><html><head><meta charset="UTF-8"><title>Apache - Tarea 7</title><style>body{font-family:Arial,sans-serif;text-align:center;margin-top:50px;background-color:#f8e8e8;}h1{color:#a72c2c;} .box{background:#fff;padding:20px;border-radius:10px;box-shadow:0 4px 8px rgba(0,0,0,0.1);display:inline-block;}</style></head><body><div class="box"><h1>🔥 Servidor Apache Activo</h1><p>Dominio: <b>www.reprobados.com</b></p><p>Puertos: 81 y 444 (SSL)</p><p>Práctica DevSecOps - Tarea 7</p></div></body></html>
EOF

    if [ "$ssl" == "S" ]; then
        generar_ssl
        echo -e "${CIAN}[*] Inyectando configuracion SSL y redirección...${RESET}" >&2
        sudo tee /etc/httpd/conf.d/reprobados.conf > /dev/null <<EOF
<VirtualHost *:81>
    ServerName www.reprobados.com
    Redirect permanent / https://www.reprobados.com:444/
</VirtualHost>
<VirtualHost *:444>
    ServerName www.reprobados.com
    DocumentRoot /var/www/html
    SSLEngine on
    SSLCertificateFile /etc/ssl/reprobados/server.crt
    SSLCertificateKeyFile /etc/ssl/reprobados/server.key
    Header always set Strict-Transport-Security "max-age=63072000; includeSubDomains"
</VirtualHost>
EOF
        sudo firewall-cmd --add-port=81/tcp --permanent >/dev/null 2>&1
        sudo firewall-cmd --add-port=444/tcp --permanent >/dev/null 2>&1
    else
        sudo firewall-cmd --add-port=81/tcp --permanent >/dev/null 2>&1
    fi

    sudo firewall-cmd --reload >/dev/null 2>&1
    sudo setenforce 0 2>/dev/null
    sudo systemctl enable --now httpd >/dev/null 2>&1
    sudo systemctl restart httpd
    [ -n "$archivo_local" ] && rm -f "$archivo_local" *.sha256
    echo -e "${VERDE}[+] Apache instalado y corriendo en los puertos 81 y 444.${RESET}" >&2
}

# --- 5. INSTALACIÓN TOMCAT (PUERTOS 8080 Y 8443) ---
instalar_tomcat() {
    local origen=$1
    local ssl=$2
    local version="9.0.87"
    local archivo_local=""

    if [ "$origen" == "FTP" ]; then
        archivo_local=$(descargar_desde_ftp "Tomcat")
        [ $? -ne 0 ] && return
        echo -e "${AMARILLO}[*] Configurando Tomcat desde paquete local FTP...${RESET}" >&2
    else
        echo -e "${AMARILLO}[*] Descargando Tomcat desde WEB...${RESET}" >&2
        wget --quiet --tries=3 "https://archive.apache.org/dist/tomcat/tomcat-9/v${version}/bin/apache-tomcat-${version}.tar.gz" -O apache-tomcat-${version}.tar.gz
        archivo_local="apache-tomcat-${version}.tar.gz"
    fi

    # Instalación Automática de Java Universal
    if ! command -v java &> /dev/null; then
        echo -e "${CIAN}[*] Instalando Máquina Virtual de Java (Automático)...${RESET}" >&2
        sudo dnf install java -y >/dev/null 2>&1
    fi

    sudo rm -rf /opt/tomcat
    sudo mkdir -p /opt/tomcat
    sudo tar -xzf "$archivo_local" -C /opt/tomcat --strip-components=1
    id -u tomcat &>/dev/null || sudo useradd -m -U -d /opt/tomcat -s /bin/false tomcat
    sudo chown -R tomcat:tomcat /opt/tomcat
    sudo chmod -R u+x /opt/tomcat/bin

    echo -e "${CIAN}[*] Creando pagina web HTML para Tomcat...${RESET}" >&2
    sudo tee /opt/tomcat/webapps/ROOT/index.html > /dev/null <<EOF
<!DOCTYPE html><html><head><meta charset="UTF-8"><title>Tomcat - Tarea 7</title><style>body{font-family:Arial,sans-serif;text-align:center;margin-top:50px;background-color:#f8f5e8;}h1{color:#b58900;} .box{background:#fff;padding:20px;border-radius:10px;box-shadow:0 4px 8px rgba(0,0,0,0.1);display:inline-block;}</style></head><body><div class="box"><h1>☕ Servidor Tomcat (Java) Activo</h1><p>Dominio: <b>www.reprobados.com</b></p><p>Puertos: 8080 y 8443 (SSL)</p><p>Práctica DevSecOps - Tarea 7</p></div></body></html>
EOF

    if [ "$ssl" == "S" ]; then
        generar_ssl
        
        # Automatización del arreglo de permisos para Tomcat
        echo -e "${CIAN}[*] Ajustando permisos criptográficos para Tomcat...${RESET}" >&2
        sudo chgrp -R tomcat /etc/ssl/reprobados
        sudo chmod 750 /etc/ssl/reprobados
        sudo chmod 640 /etc/ssl/reprobados/server.key
        sudo chmod 644 /etc/ssl/reprobados/server.crt

        echo -e "${CIAN}[*] Inyectando configuracion SSL en Tomcat (Puerto 8443)...${RESET}" >&2
        
        sudo sed -i '/<Service name="Catalina">/a \
        <Connector port="8443" protocol="org.apache.coyote.http11.Http11NioProtocol" \
                   maxThreads="150" SSLEnabled="true"> \
            <SSLHostConfig> \
                <Certificate certificateFile="/etc/ssl/reprobados/server.crt" \
                             certificateKeyFile="/etc/ssl/reprobados/server.key" /> \
            </SSLHostConfig> \
        </Connector>' /opt/tomcat/conf/server.xml

        sudo firewall-cmd --add-port=8443/tcp --permanent >/dev/null 2>&1
    else
        sudo firewall-cmd --add-port=8080/tcp --permanent >/dev/null 2>&1
    fi

    sudo tee /etc/systemd/system/tomcat.service > /dev/null <<EOF
[Unit]
Description=Tomcat 9 servlet container
After=network.target
[Service]
Type=forking
User=tomcat
Group=tomcat
ExecStart=/opt/tomcat/bin/startup.sh
ExecStop=/opt/tomcat/bin/shutdown.sh
[Install]
WantedBy=multi-user.target
EOF

    sudo systemctl daemon-reload
    sudo firewall-cmd --reload >/dev/null 2>&1
    sudo setenforce 0 2>/dev/null
    sudo systemctl enable --now tomcat >/dev/null 2>&1
    sudo systemctl restart tomcat
    
    [ -n "$archivo_local" ] && rm -f "$archivo_local" *.sha256
    echo -e "${VERDE}[+] Tomcat instalado y corriendo en los puertos 8080 (o 8443 para SSL).${RESET}" >&2
}

# --- 6. CIFRADO FTPS (vsftpd) ---
configurar_ftps() {
    echo -e "${AMARILLO}[*] Configurando canal cifrado SSL/TLS para vsftpd...${RESET}" >&2
    generar_ssl
    
    if ! grep -q "ssl_enable=YES" /etc/vsftpd/vsftpd.conf; then
        sudo tee -a /etc/vsftpd/vsftpd.conf > /dev/null <<EOF

# --- CONFIGURACION SSL/TLS (TAREA 7) ---
rsa_cert_file=/etc/ssl/reprobados/server.crt
rsa_private_key_file=/etc/ssl/reprobados/server.key
ssl_enable=YES
allow_anon_ssl=YES
force_local_data_ssl=YES
force_local_logins_ssl=YES
ssl_tlsv1=YES
ssl_sslv2=NO
ssl_sslv3=NO
require_ssl_reuse=NO
ssl_ciphers=HIGH
EOF
        sudo firewall-cmd --add-port=990/tcp --permanent >/dev/null 2>&1
        sudo firewall-cmd --reload >/dev/null 2>&1
        sudo systemctl restart vsftpd
        echo -e "${VERDE}[+] FTP cifrado correctamente. Ahora es FTPS explicito.${RESET}" >&2
    else
        echo -e "${CIAN}[*] vsftpd ya estaba configurado con SSL.${RESET}" >&2
    fi
}
