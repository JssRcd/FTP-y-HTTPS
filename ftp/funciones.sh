#!/bin/bash
source ./config.sh
source ./gestion_permisos.sh
source ./gestion_vdir.sh

function Initialize-FtpInfrastructure {
    echo -e "\e[36m[*] Configurando Grupos y Estructura...\e[0m"
    
    # 1. Crear grupos locales si no existen
    for grupo in "${GRUPOS_VALIDOS[@]}"; do
        getent group "$grupo" >/dev/null || groupadd "$grupo"
    done

    # 2. Crear carpetas base
    mkdir -p "$FTP_ROOT/general" "$FTP_ROOT/reprobados" "$FTP_ROOT/recursadores" "$FTP_ROOT/repoweb"
    mkdir -p "$LOCAL_USER_PATH/Public/general"
    
    # --- INICIO MAGIA TAREA 7: ESTRUCTURA DEL REPOSITORIO ---
    echo -e "\e[36m[*] Creando árbol de directorios para instaladores HTTP...\e[0m"
    mkdir -p "$FTP_ROOT/repoweb/http/Linux/"{Nginx,Apache,Tomcat}
    mkdir -p "$FTP_ROOT/repoweb/http/Windows/"{IIS,Nginx,Apache,Tomcat}
    
    # Montar el repositorio en la carpeta Pública para descargas anónimas desde el script
    mkdir -p "$LOCAL_USER_PATH/Public/http"
    if ! mountpoint -q "$LOCAL_USER_PATH/Public/http"; then
        mount --bind "$FTP_ROOT/repoweb/http" "$LOCAL_USER_PATH/Public/http"
        echo "$FTP_ROOT/repoweb/http $LOCAL_USER_PATH/Public/http none bind 0 0" >> /etc/fstab
    fi

    # Crear al administrador del repositorio silenciosamente si no existe
    if ! id "ftp_repo" &>/dev/null; then
        useradd -M -d "$LOCAL_USER_PATH/ftp_repo" -s /sbin/nologin -G repoweb ftp_repo
        echo "ftp_repo:reprobados" | chpasswd
        Set-CarpetaPersonal "ftp_repo"
        Set-DashboardVirtual "ftp_repo"
    fi
    # --- FIN MAGIA TAREA 7 ---

    # 3. Configuración estricta de la jaula del Anónimo
    chown root:root "$LOCAL_USER_PATH/Public"
    chmod 755 "$LOCAL_USER_PATH/Public"
    
    chown root:root "$FTP_ROOT/general"
    chmod 755 "$FTP_ROOT/general"

    # 4. Etiquetado de SELinux
    chcon -R -t public_content_t "$LOCAL_USER_PATH/Public" 2>/dev/null
    chcon -R -t public_content_t "$FTP_ROOT/general" 2>/dev/null
    chcon -R -t public_content_t "$FTP_ROOT/repoweb" 2>/dev/null
    
    # 5. Montar portal virtual "general"
    if ! mountpoint -q "$LOCAL_USER_PATH/Public/general"; then
        mount --bind "$FTP_ROOT/general" "$LOCAL_USER_PATH/Public/general"
        echo "$FTP_ROOT/general $LOCAL_USER_PATH/Public/general none bind 0 0" >> /etc/fstab
    fi
}

function Crear-Usuarios {
    read -p "¿Cuántos usuarios deseas crear? " n
    for ((i=1; i<=n; i++)); do
        echo -e "\e[36m\n--- Usuario $i de $n ---\e[0m"
        read -p "Nombre de usuario: " user
        read -s -p "Contraseña: " pass; echo ""
        read -p "Grupo (1=reprobados, 2=recursadores, 3=repoweb): " grupoOp
        
        if [ "$grupoOp" == "1" ]; then grupoNombre="reprobados"
        elif [ "$grupoOp" == "2" ]; then grupoNombre="recursadores"
        else grupoNombre="repoweb"; fi

        if ! id "$user" &>/dev/null; then
            useradd -M -d "$LOCAL_USER_PATH/$user" -s /sbin/nologin -G "$grupoNombre" "$user"
            echo "$user:$pass" | chpasswd
        else
            echo -e "\e[33m[!] El usuario $user ya existe. Actualizando estructura...\e[0m"
        fi

        Set-CarpetaPersonal "$user"
        Set-DashboardVirtual "$user"

        echo -e "\e[32m[+] Usuario $user creado, enjaulado y Dashboard listo.\e[0m"
    done
}

function Cambiar-Grupo {
    read -p "Nombre del usuario a modificar: " user
    
    if ! id "$user" &>/dev/null; then
        echo -e "\e[31m[!] El usuario no existe.\e[0m"
        return
    fi

    read -p "Nuevo Grupo (1=reprobados, 2=recursadores, 3=repoweb): " nuevoGrupoOp
    
    if [ "$nuevoGrupoOp" == "1" ]; then nuevoGrupo="reprobados"
    elif [ "$nuevoGrupoOp" == "2" ]; then nuevoGrupo="recursadores"
    else nuevoGrupo="repoweb"; fi

    # Remover de todos los grupos gestionados y agregar al nuevo
    for g in "${GRUPOS_VALIDOS[@]}"; do gpasswd -d "$user" "$g" 2>/dev/null; done
    usermod -aG "$nuevoGrupo" "$user"
    
    Set-DashboardVirtual "$user"
    
    echo -e "\e[32m[+] Usuario $user movido a $nuevoGrupo y su vista FTP actualizada.\e[0m"
}
