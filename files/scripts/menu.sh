#!/usr/bin/env bash
# Interface : barre des tâches en bas (Dash to Panel) + menu Applications par
# catégories (apps-menu, style Parrot). Extensions installées par paquet système.
# ArcMenu n'est plus activé : il n'existe pas dans les dépôts Fedora 45 et
# l'activer sans l'installer laissait une extension fantôme.
set -euo pipefail
cat > /etc/dconf/db/local.d/60-gcad-menu <<'FIN'
[org/gnome/shell]
enabled-extensions=['dash-to-panel@jderose9.github.com', 'apps-menu@gnome-shell-extensions.gcampax.github.com', 'places-menu@gnome-shell-extensions.gcampax.github.com']
# Favoris : seulement des applis présentes dans l'image (Boxes, Bazaar… sont
# dans le menu G-CAD Security une fois installées).
favorite-apps=['gcad-centre.desktop', 'gcad-bac-a-sable.desktop', 'gcad-anonyme.desktop', 'gcad-claude.desktop', 'trivalent.desktop', 'org.gnome.Nautilus.desktop', 'org.gnome.Ptyxis.desktop', 'org.gnome.Settings.desktop']

[org/gnome/desktop/interface]
enable-animations=false

[org/gnome/desktop/search-providers]
disable-external=true

[org/gnome/shell/extensions/dash-to-panel]
panel-positions='{"0":"BOTTOM"}'
panel-element-positions='{"0":[{"element":"showAppsButton","visible":false,"position":"stackedTL"},{"element":"activitiesButton","visible":false,"position":"stackedTL"},{"element":"leftBox","visible":true,"position":"stackedTL"},{"element":"taskbar","visible":true,"position":"stackedTL"},{"element":"centerBox","visible":true,"position":"centerMonitor"},{"element":"rightBox","visible":true,"position":"stackedBR"},{"element":"dateMenu","visible":true,"position":"stackedBR"},{"element":"systemMenu","visible":true,"position":"stackedBR"},{"element":"desktopButton","visible":true,"position":"stackedBR"}]}'
appicon-margin=0
dot-position='BOTTOM'
FIN
dconf update || true

# Ollama tourne en service local (aucune donnée ne quitte le PC)
systemctl enable ollama.service 2>/dev/null || true
# Un modèle d'IA (llama3.2) se télécharge tout seul au premier démarrage
systemctl enable gcad-ia-modele.service 2>/dev/null || true
# Boxes (VM Windows), Alpaca, Tor Browser et OnionShare : Flatpak installés à la
# première connexion de chaque utilisateur (jamais dans la session d'essai)
systemctl --global enable gcad-flatpaks.service

# Le mode anonyme (Tor global) démarre à la demande depuis l'app ; on crée juste l'utilisateur système
systemd-sysusers /usr/lib/sysusers.d/gcad-tor.conf || true
