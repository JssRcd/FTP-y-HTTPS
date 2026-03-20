#!/bin/bash

# Definicion de colores
VERDE="\e[32m"
ROJO="\e[31m"
AMARILLO="\e[33m"
CIAN="\e[36m"
RESET="\e[0m"

echo -e "${CIAN}==============================================${RESET}"
echo -e "${CIAN}  TEST DE CLIENTE FTP E INTEGRIDAD (TAREA 7)  ${RESET}"
echo -e "${CIAN}==============================================${RESET}"

read -p "Introduce la IP de tu servidor FTP (ej. 127.0.0.1 o tu IP local): " ip_ftp
echo "1) Nginx"
echo "2) Apache"
echo "3) Tomcat"
read -p "Selecciona el servicio que quieres buscar en el FTP: " sel_srv

case $sel_srv in
    1) servicio="Nginx" ;;
    2) servicio="Apache" ;;
    3) servicio="Tomcat" ;;
    *) echo "Opción inválida"; exit 1 ;;
esac

url_base="ftp://$ip_ftp/http/Linux/$servicio"

echo -e "\n${AMARILLO}[*] Conectando de forma anónima a: $url_base/${RESET}"

# 1. Listar archivos excluyendo los hashes (.sha256)
archivos=$(curl -s -l "$url_base/" | grep -v "\.sha256")

if [ -z "$archivos" ]; then
    echo -e "${ROJO}[!] No se encontraron instaladores o no hay conexión al FTP.${RESET}"
    exit 1
fi

# 2. Mostrar menú dinámico de archivos encontrados
echo -e "${CIAN}--- INSTALADORES DISPONIBLES EN FTP ---${RESET}"
mapfile -t arr_archivos <<< "$archivos"
for i in "${!arr_archivos[@]}"; do
    echo "  $((i + 1))) ${arr_archivos[$i]}"
done

read -p "Digita el numero del archivo a descargar: " sel_arch
archivo_elegido="${arr_archivos[$((sel_arch - 1))]}"

# 3. Descargar el instalador
echo -e "${AMARILLO}[*] Descargando instalador: $archivo_elegido...${RESET}"
curl -s -O "$url_base/$archivo_elegido"

# 4. Buscar y descargar el archivo de Hash
echo -e "${AMARILLO}[*] Buscando firma de integridad (.sha256)...${RESET}"
hash_file=$(curl -s -l "$url_base/" | grep "\.sha256" | head -n 1)

if [ -n "$hash_file" ]; then
    curl -s -O "$url_base/$hash_file"
    echo -e "${CIAN}[*] Validando integridad del archivo...${RESET}"
    
    # 5. Verificación matemática SHA256
    if sha256sum -c "$hash_file" --status; then
        echo -e "${VERDE}[+] INTEGRIDAD VERIFICADA: El hash coincide perfectamente. El archivo es seguro.${RESET}"
    else
        echo -e "${ROJO}[!] ERROR DE INTEGRIDAD: El archivo fue corrompido o alterado en la transferencia.${RESET}"
        # Borrar archivos corruptos por seguridad
        rm -f "$archivo_elegido" "$hash_file"
        exit 1
    fi
else
    echo -e "${ROJO}[!] Advertencia: No se encontró archivo .sha256 en el servidor.${RESET}"
fi

echo -e "\n${VERDE}[+] Prueba finalizada con éxito. Instalador listo en el directorio actual.${RESET}"
