#!/usr/bin/env bash
# Édition G-CAD Fantôme : anonymat par défaut (style Parrot / Tails / Whonix).
# Lancé APRÈS les scripts de GCAD OS : on garde tout (agents IA, VM Windows,
# forteresse, pentest) et on ajoute la couche Tor-par-défaut.
set -euo pipefail

OS_NAME="GCAD OS Fantôme"
OS_RELEASE=/usr/lib/os-release
sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"${OS_NAME}\"/;s/^NAME=.*/NAME=\"${OS_NAME}\"/;s/^VARIANT=.*/VARIANT=\"${OS_NAME}\"/" "$OS_RELEASE"
sed -i "s/^  GCAD OS$/  ${OS_NAME}/" /etc/motd

install -d -m 755 /etc/gcad
echo fantome > /etc/gcad/edition

# 1. Tor partout, dès le démarrage : le verrou bloque tout avant le réseau,
#    puis lance Tor lui-même (anonyme verrou).
#    Les VM Windows (GNOME Boxes, réseau en mode utilisateur) et les agents IA
#    sortent par le PC : ils passent donc eux aussi par Tor.
systemctl enable gcad-fantome-verrou.service

# 2. Horloge en UTC : l'heure ne trahit pas la ville
ln -sf /usr/share/zoneinfo/UTC /etc/localtime

# 3. Nom d'ordinateur générique
echo localhost > /etc/hostname

# 4. Programmes exécutables
chmod 0755 /usr/libexec/gcad/fantome-ponts /usr/libexec/gcad/fantome-onion \
    /usr/bin/gcad-ponts /usr/bin/gcad-site-onion

# 5. Claude passe par un service en ligne avec compte : pas anonyme.
#    On le retire du menu et de la barre (il reste lançable par « gcad-claude »).
if [[ -f /usr/share/applications/gcad-claude.desktop ]]; then
    echo "NoDisplay=true" >> /usr/share/applications/gcad-claude.desktop
fi

# 6. Barre des tâches : outils d'anonymat et Académie en avant
cat > /etc/dconf/db/local.d/61-gcad-fantome <<'FIN'
[org/gnome/shell]
favorite-apps=['gcad-anonyme.desktop', 'torbrowser.desktop', 'gcad-ponts.desktop', 'gcad-site-onion.desktop', 'gcad-academie.desktop', 'gcad-centre.desktop', 'org.gnome.Boxes.desktop', 'org.gnome.Nautilus.desktop', 'org.gnome.Ptyxis.desktop', 'org.gnome.Settings.desktop']

[org/gnome/desktop/datetime]
automatic-timezone=false

[org/gnome/system/location]
enabled=false
FIN
dconf update || true
