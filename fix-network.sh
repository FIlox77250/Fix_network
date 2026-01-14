#!/bin/bash

echo "=== Script de récupération réseau Ubuntu ==="
echo

# =========================
# Fonctions utilitaires
# =========================

ask_yes_no() {
    while true; do
        read -p "$1 (o/n) : " yn
        case $yn in
            [Oo]* ) return 0;;
            [Nn]* ) return 1;;
            * ) echo "Réponds par 'o' (oui) ou 'n' (non)";;
        esac
    done
}

ask_ip() {
    while true; do
        read -p "$1 : " ip
        if [[ $ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
            echo "$ip"
            return 0
        else
            echo "❌ Format IP invalide (ex: 192.168.1.1)"
        fi
    done
}

# =========================
# Détection interfaces
# =========================

echo "📡 Interfaces réseau disponibles :"
mapfile -t IFACES < <(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(en|eth)' | grep -v '@')

if [ ${#IFACES[@]} -eq 0 ]; then
    echo "❌ Aucune interface Ethernet détectée"
    exit 1
fi

for i in "${!IFACES[@]}"; do
    echo "  [$((i+1))] ${IFACES[$i]}"
done

if [ ${#IFACES[@]} -eq 1 ]; then
    IFACE="${IFACES[0]}"
    echo "✔ Interface sélectionnée automatiquement : $IFACE"
else
    while true; do
        read -p "Choisis le numéro de l'interface [1-${#IFACES[@]}] : " choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#IFACES[@]} )); then
            IFACE="${IFACES[$((choice-1))]}"
            break
        else
            echo "❌ Choix invalide"
        fi
    done
    echo "✔ Interface sélectionnée : $IFACE"
fi

echo

# =========================
# Paramètres réseau
# =========================

echo "🔧 Configuration réseau"
if ask_yes_no "Utiliser les paramètres par défaut (192.168.1.50 / 192.168.1.1) ?"; then
    LOCAL_IP="192.168.1.50"
    GATEWAY="192.168.1.1"
    SUBNET="24"
else
    LOCAL_IP=$(ask_ip "Adresse IP locale")
    GATEWAY=$(ask_ip "Passerelle / Box")
    read -p "Masque CIDR [24] : " SUBNET
    SUBNET="${SUBNET:-24}"
fi

DNS1="8.8.8.8"
DNS2="1.1.1.1"

if ! ask_yes_no "Utiliser les DNS Google/Cloudflare (8.8.8.8 / 1.1.1.1) ?"; then
    DNS1=$(ask_ip "DNS primaire")
    read -p "DNS secondaire (optionnel) : " DNS2
fi

echo
echo "📋 Récapitulatif"
echo "  Interface  : $IFACE"
echo "  IP         : $LOCAL_IP/$SUBNET"
echo "  Passerelle : $GATEWAY"
echo "  DNS        : $DNS1 ${DNS2:+, $DNS2}"
echo

ask_yes_no "Confirmer ?" || exit 0

# =========================
# Reset interface
# =========================

echo
echo "🔧 Reset de l'interface $IFACE"
sudo ip link set "$IFACE" down
sudo ip addr flush dev "$IFACE"
sudo ip link set "$IFACE" up
sleep 2

# =========================
# IP statique temporaire
# =========================

echo "🌐 Application IP statique"
sudo ip addr add "$LOCAL_IP/$SUBNET" dev "$IFACE"
sudo ip route replace default via "$GATEWAY"

# =========================
# Tests réseau
# =========================

echo "🧪 Test passerelle ($GATEWAY)"
if ! ping -c 3 -W 3 "$GATEWAY" >/dev/null; then
    echo "❌ Passerelle injoignable"
    ask_yes_no "Continuer quand même ?" || exit 1
else
    echo "✔ Passerelle OK"
fi

echo "🧪 Test Internet (8.8.8.8)"
ping -c 3 -W 3 8.8.8.8 >/dev/null && echo "✔ Internet OK" || echo "⚠️ Pas d'accès Internet"

# =========================
# DNS
# =========================

echo "🌍 Configuration DNS"
if command -v resolvectl >/dev/null; then
    sudo resolvectl dns "$IFACE" "$DNS1" ${DNS2:+$DNS2}
else
    echo "⚠️ resolvectl absent, écriture directe resolv.conf"
    echo -e "nameserver $DNS1\n${DNS2:+nameserver $DNS2}" | sudo tee /etc/resolv.conf >/dev/null
fi

echo "🧪 Test DNS"
(getent hosts google.com >/dev/null && echo "✔ DNS OK") || echo "⚠️ DNS KO"

# =========================
# DHCP
# =========================

echo
if ask_yes_no "Passer en DHCP automatique ?"; then
    if ! command -v dhclient >/dev/null; then
        echo "📦 Installation isc-dhcp-client"
        sudo apt update && sudo apt install -y isc-dhcp-client || {
            echo "❌ Installation DHCP impossible"
            exit 1
        }
    fi

    echo "🔄 Passage en DHCP"
    sudo ip addr flush dev "$IFACE"
    sudo dhclient "$IFACE"

    if systemctl is-active --quiet NetworkManager 2>/dev/null; then
        sudo systemctl restart NetworkManager
    fi

    echo "✔ DHCP actif"
else
    echo "ℹ️ IP statique conservée"
fi

# =========================
# Résumé final
# =========================

echo
echo "🎉 Configuration terminée"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
ip -brief addr show "$IFACE"
ip route show default
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
