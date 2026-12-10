#!/usr/bin/env bash
# G-CAD Security : préparation de la session d'essai et de l'installateur.
# Inspiré des ISO officielles de secureblue (prep_rootfs.sh).
set -euo pipefail

IMAGE_REF="ghcr.io/northsafe-09/gcad"
IMAGE_TAG="latest"
source /etc/os-release

# Construction depuis une branche de test : l'image embarquée porte l'étiquette
# de la branche (br-...). L'installateur attend ${IMAGE_REF}:${IMAGE_TAG} :
# on ajoute cette étiquette localement si elle manque.
if ! podman image exists "${IMAGE_REF}:${IMAGE_TAG}"; then
    EMBARQUEE="$(podman images --format '{{.Repository}}:{{.Tag}}' | grep -m1 "^${IMAGE_REF}:" || true)"
    if [[ -n "$EMBARQUEE" ]]; then
        podman tag "$EMBARQUEE" "${IMAGE_REF}:${IMAGE_TAG}"
        echo "Image embarquée ${EMBARQUEE} étiquetée ${IMAGE_REF}:${IMAGE_TAG}"
    else
        echo "Image ${IMAGE_REF} introuvable dans le stockage de la clé" >&2
        exit 1
    fi
fi

dnf reinstall -y polkit                       # secureblue retire pkexec
# firefox : l'installateur (Anaconda Web UI) s'affiche dedans ; on l'installe
# explicitement comme les ISO de secureblue.
dnf install -y --allowerasing anaconda-live firefox libblockdev-btrfs libblockdev-lvm libblockdev-dm jq
mkdir -p /var/lib/rpm-state
if [[ -L /mnt ]]; then rm -f /mnt && mkdir -m 0755 /mnt; fi
sed -i '/^UMASK[[:blank:]]/s/027/022/' /etc/login.defs

# Pas d'installations ni de mises à jour en arrière-plan dans la session d'essai
for u in secureblue-flatpak-setup.service secureblue-flatpak-setup.timer secureblue-bazaar-setup.timer podman-auto-update.timer gcad-flatpaks.service; do
    systemctl disable --global "$u" 2>/dev/null || :
done
# Pas d'IA téléchargée (2 Go en mémoire vive sur la clé), pas de serveur Ollama
for u in rpm-ostreed-automatic.timer rpm-ostree-countme.service rpm-ostree-countme.timer bootloader-update.service ollama.service gcad-ia-modele.service; do
    systemctl disable "$u" 2>/dev/null || :
done
# Alléger la session d'essai : pas d'indexation ni de mise à jour antivirus au démarrage
systemctl --global mask tracker-miner-fs-3.service tracker-miner-fs-control-3.service tracker-extract-3.service 2>/dev/null || :
systemctl disable clamav-freshclam.service clamav-freshclam.timer 2>/dev/null || :

# Session d'essai seulement : l'installateur Anaconda s'affiche dans Firefox,
# et Firefox plante avec hardened_malloc (« Segmentation fault », « invalid free »).
# Comme les ISO de secureblue : SEUL Firefox démarre avec l'allocateur standard ;
# tout le reste de la session garde hardened_malloc.
if [[ -x /usr/bin/with-standard-malloc && -x /usr/bin/firefox ]]; then
    mv /usr/bin/firefox /usr/bin/firefox.bin
    cat > /usr/bin/firefox <<'FIN'
#!/usr/bin/bash
exec /usr/bin/with-standard-malloc /usr/bin/firefox.bin "$@"
FIN
    chmod 0755 /usr/bin/firefox
else
    # Repli (outil secureblue introuvable) : ancienne méthode, hardened_malloc
    # retiré de toute la session d'essai. Le système installé n'est pas touché.
    echo "AVERTISSEMENT : with-standard-malloc absent, hardened_malloc retiré de la session live" >&2
    shopt -s nullglob
    for f in /etc/ld.so.preload \
             /usr/lib/systemd/system.conf.d/*.conf /usr/lib/systemd/user.conf.d/*.conf \
             /etc/systemd/system.conf.d/*.conf /etc/systemd/user.conf.d/*.conf \
             /usr/lib/environment.d/*.conf /etc/environment.d/*.conf /etc/environment; do
        [[ -f "$f" ]] && grep -q hardened_malloc "$f" && sed -i '/hardened_malloc/d' "$f"
    done
    shopt -u nullglob
    if [[ -f /etc/ld.so.preload && ! -s /etc/ld.so.preload ]]; then rm -f /etc/ld.so.preload; fi
fi

# Comme les ISO de secureblue : XWayland permis dans la session d'essai.
rm -f /etc/systemd/user/org.gnome.Shell@user.service.d/override.conf

# Outils d'invité VM : coupés dans le système installé (forteresse.sh), mais
# utiles pour ESSAYER la clé dans VirtualBox/QEMU/VMware (écran, souris).
for u in vboxservice.service vmtoolsd.service vgauthd.service qemu-guest-agent.service spice-vdagentd.service; do
    systemctl enable "$u" 2>/dev/null || :
done

# Écran de connexion : connexion automatique de liveuser, avec une reconnexion
# automatique après 10 s si la première session échoue (sinon GDM reste bloqué
# sur l'écran de connexion). Exécuté par livesys après sa propre configuration.
mkdir -p /var/lib/livesys/livesys-session-extra.d
cat > /var/lib/livesys/livesys-session-extra.d/90-gcad-autologin.sh <<'FIN'
mkdir -p /etc/gdm
cat > /etc/gdm/custom.conf <<'EOF'
[daemon]
AutomaticLoginEnable=True
AutomaticLogin=liveuser
TimedLoginEnable=True
TimedLogin=liveuser
TimedLoginDelay=10
EOF
FIN

# Favori « Installer » : les favoris G-CAD (dconf) remplacent ceux de livesys,
# on ajoute donc l'installateur en tête, dans la session d'essai seulement.
if [[ -f /etc/dconf/db/local.d/60-gcad-menu ]]; then
    # livesys-gnome renomme liveinst.desktop en anaconda.desktop au démarrage :
    # on met les deux noms (GNOME ignore celui qui n'existe pas).
    sed -i "s/^favorite-apps=\['/favorite-apps=['anaconda.desktop', 'liveinst.desktop', '/" /etc/dconf/db/local.d/60-gcad-menu
    dconf update
fi

# L'installateur doit pouvoir lire l'image embarquée (session d'essai seulement).
# On part de la politique STRICTE de l'image G-CAD (secureblue : tout refuser +
# images signées), et non plus de celle de Fedora (tout accepter) : seul le
# stockage local de la clé (containers-storage) est ouvert, pour l'image
# embarquée, que le workflow a vérifiée avec cosign avant de fabriquer l'ISO.
# (Exiger aussi la signature ici, comme secureblue, demande que Titanoboa
# conserve les signatures dans la clé : à valider sur une vraie construction.)
mkdir -p /etc/containers
politique=/etc/containers/policy.json
[[ -f "$politique" ]] || politique=/usr/share/containers/policy.json
jq -e '.default[0].type == "reject"' "$politique" >/dev/null || {
    echo "ERREUR : la politique de l'image n'est pas « tout refuser »" >&2; exit 1; }
jq '.transports["containers-storage"][""]=[{"type":"insecureAcceptAnything"}]' \
    "$politique" > /tmp/policy.json
mv /tmp/policy.json /etc/containers/policy.json

# Pas de mise en veille pendant l'essai ou l'installation
cat > /usr/share/glib-2.0/schemas/zz3-gcad-live-power.gschema.override <<'FIN'
[org.gnome.settings-daemon.plugins.power]
sleep-inactive-ac-type='nothing'
sleep-inactive-battery-type='nothing'
sleep-inactive-ac-timeout=0
sleep-inactive-battery-timeout=0

[org.gnome.desktop.session]
idle-delay=uint32 0
FIN
glib-compile-schemas /usr/share/glib-2.0/schemas

# Profil Anaconda : partitionnement Btrfs, pas d'écran réseau ni mot de passe root
mkdir -p /etc/anaconda/profile.d
cat >/etc/anaconda/profile.d/gcad.conf <<EOF
[Profile]
profile_id = gcad

[Profile Detection]
os_id = ${ID}

[Network]
default_on_boot = FIRST_WIRED_WITH_LINK

[Bootloader]
efi_dir = fedora
menu_auto_hide = True

[Storage]
default_scheme = BTRFS
btrfs_compression = zstd:1

[User Interface]
hidden_spokes =
    NetworkSpoke
    PasswordSpoke

hidden_webui_pages =
    root-password
    network

[Localization]
use_geolocation = False
EOF

echo "GCAD OS" >/etc/system-release
# Nom du système partout (fenêtre d'accueil de l'installateur incluse)
for osr in /usr/lib/os-release /etc/os-release; do
    [[ -f "$osr" ]] || continue
    sed -i 's/^NAME=.*/NAME="GCAD OS"/;s/^PRETTY_NAME=.*/PRETTY_NAME="GCAD OS"/' "$osr"
done

# Kickstart : installe l'image embarquée dans la clé (hors ligne),
# puis fait pointer les mises à jour vers l'image signée en ligne.
mkdir -p /usr/share/anaconda/post-scripts
cat >>/usr/share/anaconda/interactive-defaults.ks <<EOF

ostreecontainer --url=${IMAGE_REF}:${IMAGE_TAG} --transport=containers-storage --no-signature-verification
%include /usr/share/anaconda/post-scripts/chiffrement-obligatoire.ks
%include /usr/share/anaconda/post-scripts/tmp-sur-disque.ks
%include /usr/share/anaconda/post-scripts/mises-a-jour-signees.ks
EOF

# Chiffrement du disque obligatoire : si l'utilisateur n'a pas coché
# « Chiffrer mes données », l'installation s'arrête AVANT d'écrire le système
# et un message lui explique quoi faire.
dnf install -qy --setopt=install_weak_deps=0 yad
cat >/usr/share/anaconda/post-scripts/chiffrement-obligatoire.ks <<'EOF'
%pre-install --erroronfail --log=/tmp/gcad-chiffrement.log
set -x
racine=$(findmnt -no SOURCE --nofsroot /mnt/sysroot)
if [[ -z "$racine" ]] || ! lsblk -s -no TYPE "$racine" | grep -qx crypt; then
    run0 --user=liveuser --setenv=WAYLAND_DISPLAY=wayland-0 --setenv=XDG_RUNTIME_DIR=/run/user/1000 yad --on-top --timeout=0 --button="OK:0" \
        --title="Chiffrement obligatoire" \
        --text="<b>G-CAD Security doit être installé sur un disque chiffré.</b>\n\nL'installation a été arrêtée avant la copie du système. Ferme l'installateur, relance-le,\net à l'étape du disque coche « Chiffrer mes données »\navec une phrase de passe solide." || true
    exit 1
fi
%end
EOF

# Espace temporaire sur le disque cible : en session d'essai, /var/tmp est en
# mémoire vive. L'installateur y décompresse l'image (~12 Go) et échouait avec
# « no space left on device » sur un PC à 8 Go de RAM. On redirige /var/tmp
# vers le disque cible pendant l'installation, puis on nettoie.
cat >/usr/share/anaconda/post-scripts/tmp-sur-disque.ks <<'EOF'
%pre-install --erroronfail --log=/tmp/gcad-tmp-disque.log
set -euxo pipefail
mkdir -p /mnt/sysroot/.gcad-install-tmp
mount --bind /mnt/sysroot/.gcad-install-tmp /var/tmp
df -h /var/tmp
%end

%post --nochroot --log=/tmp/gcad-tmp-disque-fin.log
set -x
umount /var/tmp || umount -l /var/tmp || true
rm -rf /mnt/sysroot/.gcad-install-tmp || true
%end
EOF


# Après installation : mises à jour uniquement depuis l'image signée par G-CAD Security
cat >/usr/share/anaconda/post-scripts/mises-a-jour-signees.ks <<FIN
%post --erroronfail --log=/tmp/gcad-mises-a-jour.log
bootc switch --mutate-in-place --enforce-container-sigpolicy --transport registry ${IMAGE_REF}:${IMAGE_TAG}
%end
FIN
