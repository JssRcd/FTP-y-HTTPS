#!/bin/bash
source ./config.sh

function Set-CarpetaPersonal {
    local userName=$1
    local userJail="$LOCAL_USER_PATH/$userName"
    local userPersonal="$userJail/$userName"

    mkdir -p "$userPersonal"
    chown -R $userName:$userName "$userJail"
    chmod 550 "$userJail"
    chmod 700 "$userPersonal"
}

function Set-PermisosCompartidos {
    echo -e "\e[36m[*] Aplicando ACLs maestras...\e[0m"
    local rutaGen="$FTP_ROOT/general"
    
    setfacl -b -R "$rutaGen"
    chown root:root "$rutaGen"
    chmod 755 "$rutaGen"
    
    setfacl -m u:ftp:r-x "$rutaGen"
    setfacl -d -m u:ftp:r-x "$rutaGen"
    
    for grupo in "${GRUPOS_VALIDOS[@]}"; do
        local rutaGrupo="$FTP_ROOT/$grupo"
        setfacl -m g:$grupo:rwx "$rutaGen"
        setfacl -d -m g:$grupo:rwx "$rutaGen"
        
        chown root:$grupo "$rutaGrupo"
        chmod 770 "$rutaGrupo"
    done

    # --- PERMISO DE LECTURA PARA DESPLIEGUE HTTP ---
    # Garantizar que el anónimo (ftp) pueda leer y navegar el repositorio
    setfacl -R -m u:ftp:r-x "$FTP_ROOT/repoweb"
    setfacl -d -R -m u:ftp:r-x "$FTP_ROOT/repoweb"
    
    semanage fcontext -a -t public_content_rw_t "$FTP_ROOT(/.*)?" 2>/dev/null
    restorecon -R "$FTP_ROOT"
}
