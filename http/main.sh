#!/bin/bash
# ============================================================================
# ARCHIVO: main.sh (TAREA 7 - Orquestador Híbrido)
# ============================================================================

source ./http_functions.sh

if [ "$EUID" -ne 0 ]; then
  echo -e "${ROJO}[!] Ejecuta el script con sudo: sudo ./main.sh${RESET}"
  exit
fi

while true; do
    clear
    echo -e "${VERDE}================================================${RESET}"
    echo -e "${VERDE} ORQUESTADOR DE DESPLIEGUE SEGURO (TAREA 7)     ${RESET}"
    echo -e "${VERDE}================================================${RESET}"
    echo "1. Desplegar Nginx"
    echo "2. Desplegar Apache (httpd)"
    echo "3. Desplegar Tomcat"
    echo "4. Cifrar Servidor FTP (FTPS)"
    echo "5. Salir"
    
    read -p "Selecciona una opcion: " sub_opcion

    if [[ "$sub_opcion" =~ ^[1-3]$ ]]; then
        echo -e "\n${CIAN}--- MODO DE INSTALACIÓN ---${RESET}"
        echo "1. Repositorios Oficiales (WEB)"
        echo "2. Repositorio Privado Híbrido (FTP)"
        read -p "Elige el origen de los archivos: " origen_op
        
        origen="WEB"
        [ "$origen_op" == "2" ] && origen="FTP"

        read -p "¿Desea activar cifrado SSL (HTTPS) en este servicio? [S/N]: " activar_ssl
        activar_ssl=${activar_ssl^^}

        if [ "$sub_opcion" == "1" ]; then
            instalar_nginx "$origen" "$activar_ssl"
        elif [ "$sub_opcion" == "2" ]; then
            instalar_apache "$origen" "$activar_ssl"
        elif [ "$sub_opcion" == "3" ]; then
            instalar_tomcat "$origen" "$activar_ssl"
        fi
        
        read -p "Presiona Enter para continuar..."
        
    elif [ "$sub_opcion" == "4" ]; then
        configurar_ftps
        read -p "Presiona Enter para continuar..."
        
    elif [ "$sub_opcion" == "5" ]; then
        exit
    fi
done
