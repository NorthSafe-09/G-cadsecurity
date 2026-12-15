#!/usr/bin/env bash
# Proton VPN : VPN GRATUIT de base (sans limite de données, sans pub, sans
# journal de connexion, basé en Suisse). Installé depuis le dépôt OFFICIEL de
# Proton AG, paquets signés : rien n'est téléchargé sur le PC du client.
# (La version Flathub de Proton n'est pas vérifiée : on ne l'utilise pas.)
# Le client crée un compte gratuit à la première ouverture ; l'app s'ouvre
# toute seule à la première connexion (voir /usr/libexec/gcad/vpn-premiere-connexion).
set -euo pipefail

VERSION_FEDORA="$(rpm -E %fedora)"
PAQUET_DEPOT="protonvpn-stable-release-1.0.5-1.noarch.rpm"
URL="https://repo.protonvpn.com/fedora-${VERSION_FEDORA}-stable/protonvpn-stable-release/${PAQUET_DEPOT}"
# Empreinte de la clé de signature publiée par Proton pour Fedora 45
EMPREINTE_F45="D3AA11B3B1BFB96DF3CA26A2D59CE240EB3EE0B0"

echo "==> Proton VPN : dépôt officiel (Fedora ${VERSION_FEDORA})"
dnf install -y "$URL"

# Le paquet du dépôt ne contient qu'un fichier .repo : la clé de signature est
# téléchargée ici, son empreinte vérifiée, puis importée AVANT l'installation.
depot=$(rpm -ql protonvpn-stable-release | grep '\.repo$' | head -n1)
[[ -n "$depot" ]] || { echo "ERREUR : fichier .repo de Proton introuvable" >&2; exit 1; }
echo "    Dépôt : $depot"
tmp=$(mktemp -d)
empreintes=""
for url in $(sed -n 's/^gpgkey *= *//p' "$depot" | tr ',' ' '); do
    url="${url//\$releasever/$VERSION_FEDORA}"; url="${url//\$basearch/x86_64}"
    case "$url" in
        https://*) curl -fsSL --proto '=https' --retry 3 -o "$tmp/cle" "$url" ;;
        file://*)  cp "${url#file://}" "$tmp/cle" ;;
        *) continue ;;
    esac
    fp=$(gpg --show-keys --with-colons "$tmp/cle" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
    echo "    Clé $url : $fp"
    empreintes+=" $fp"
    if [[ "$VERSION_FEDORA" != 45 || "$fp" == "$EMPREINTE_F45" ]]; then
        rpm --import "$tmp/cle"
    fi
done
rm -rf "$tmp"
if [[ "$VERSION_FEDORA" == 45 && "$empreintes" != *"$EMPREINTE_F45"* ]]; then
    echo "ERREUR : la clé du dépôt Proton ne correspond pas à l'empreinte officielle" >&2
    exit 1
fi

echo "==> Proton VPN : application (paquets signés vérifiés par dnf)"
# Le script d'après-installation du démon essaie de (re)démarrer son service :
# impossible pendant la construction (pas de systemd). Les paquets, eux, sont bien
# installés : on le vérifie, puis on active le service pour le démarrage du PC.
if ! dnf install -y proton-vpn-gnome-desktop; then
    rpm -q proton-vpn-gnome-desktop proton-vpn-gtk-app proton-vpn-daemon \
        || { echo "ERREUR : installation de Proton VPN incomplète" >&2; exit 1; }
    echo "    (avertissement du démon ignoré : pas de systemd pendant la construction)"
fi
for svc in $(rpm -ql proton-vpn-daemon | grep -E '/systemd/system/[^/]+\.service$' | xargs -n1 basename); do
    systemctl enable "$svc" 2>/dev/null || true
done

chmod 755 /usr/libexec/gcad/vpn-premiere-connexion
echo "  + Proton VPN installé"
