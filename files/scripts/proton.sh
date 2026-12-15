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

# Vérifie que la clé ajoutée est bien celle de Proton
cles=$(rpm -ql protonvpn-stable-release | grep -iE '\.(asc|gpg|key)$|rpm-gpg' || true)
empreintes=""
for c in $cles; do
    [[ -f "$c" ]] || continue
    empreintes+=" $(gpg --show-keys --with-colons "$c" 2>/dev/null | awk -F: '/^fpr/{print $10}' | tr '\n' ' ')"
done
echo "    Clé(s) du dépôt :${empreintes:- aucune trouvée}"
if [[ "$VERSION_FEDORA" == 45 && "$empreintes" != *"$EMPREINTE_F45"* ]]; then
    echo "ERREUR : la clé du dépôt Proton ne correspond pas à l'empreinte officielle" >&2
    exit 1
fi

echo "==> Proton VPN : application (paquets signés vérifiés par dnf)"
dnf install -y proton-vpn-gnome-desktop

chmod 755 /usr/libexec/gcad/vpn-premiere-connexion
echo "  + Proton VPN installé"
