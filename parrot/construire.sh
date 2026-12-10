#!/usr/bin/env bash
# Construit la clé USB de GCAD OS Fantôme, basé sur Parrot OS 7 « Echo » (Debian 13).
# Lancé par GitHub (voir .github/workflows/build.yml), en root, dans le conteneur
# officiel de Parrot (parrotsec/core), qui a déjà la clé de signature de Parrot.
#   Résultat : parrot/sortie/gcad-fantome.iso
set -euo pipefail

ICI="$(cd "$(dirname "$0")" && pwd)"
DEPOT="$(dirname "$ICI")"
TRAVAIL=/tmp/gcad-fantome
SORTIE="$ICI/sortie"
MIROIR=https://deb.parrot.sh/direct/parrot
MIROIR_PUBLIC=https://deb.parrot.sh/parrot
DIST="echo"   # nom de code de Parrot 7

echo "==> Outils de construction"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends live-build debootstrap rsync wget ca-certificates \
    xorriso squashfs-tools mtools dosfstools grub-pc-bin grub-efi-amd64-bin
# Démarrage sécurisé (Secure Boot) : GRUB et shim signés. Plus d'échec avalé
# en silence : sans eux, la clé ne démarre pas sur un PC avec Secure Boot actif.
secureboot() { apt-get install -y --no-install-recommends grub-efi-amd64-signed shim-signed; }
if ! secureboot; then
    echo "!! GRUB/shim signés non installables. Versions disponibles :" >&2
    apt-cache policy grub-efi-amd64-signed shim-signed grub-efi-amd64-bin grub-common grub2-common >&2 || true
    # Cause habituelle : grub-common du conteneur plus récent que celui exigé par
    # le paquet signé. On aligne grub-efi-amd64-bin/grub-common sur cette version.
    VERSION_BIN="$(apt-cache show grub-efi-amd64-signed 2>/dev/null \
        | sed -n 's/.*grub-efi-amd64-bin (= \([^)]*\)).*/\1/p' | head -n1)"
    if [[ -n "$VERSION_BIN" ]]; then
        echo "==> Alignement de GRUB sur la version $VERSION_BIN (exigée par le paquet signé)"
        apt-get install -y --no-install-recommends --allow-downgrades \
            "grub-efi-amd64-bin=$VERSION_BIN" "grub-common=$VERSION_BIN" "grub2-common=$VERSION_BIN" || true
    fi
    if ! secureboot; then
        if [[ "${GCAD_SANS_SECUREBOOT:-0}" == 1 ]]; then
            echo "!! AVERTISSEMENT : construction SANS Secure Boot (GCAD_SANS_SECUREBOOT=1)." >&2
            echo "!! La clé ne démarrera pas sur un PC dont le Secure Boot est actif." >&2
        else
            echo "ERREUR : GRUB/shim signés impossibles à installer (voir versions ci-dessus)." >&2
            echo "Pour construire quand même une clé sans Secure Boot : GCAD_SANS_SECUREBOOT=1." >&2
            exit 1
        fi
    fi
fi
[[ -f /usr/share/keyrings/parrot-archive-keyring.gpg ]] || apt-get install -y parrot-archive-keyring
[[ -f /usr/share/keyrings/parrot-archive-keyring.gpg ]] || { echo "Clé de signature de Parrot introuvable." >&2; exit 1; }

# debootstrap et live-build doivent connaître « echo » (même règles que Debian 13)
[[ -e /usr/share/debootstrap/scripts/$DIST ]] || ln -s trixie /usr/share/debootstrap/scripts/$DIST
if [[ -d /usr/share/live/build/data/debian-cd && ! -e /usr/share/live/build/data/debian-cd/$DIST ]]; then
    ln -s sid /usr/share/live/build/data/debian-cd/$DIST
fi

echo "==> Configuration"
rm -rf "$TRAVAIL" && mkdir -p "$TRAVAIL" && cd "$TRAVAIL"
lb config noauto \
    --architecture amd64 \
    --distribution "$DIST" \
    --archive-areas "main contrib non-free non-free-firmware" \
    --debootstrap-options "--keyring=/usr/share/keyrings/parrot-archive-keyring.gpg --include=gnupg2,base-files,ca-certificates" \
    --keyring-packages parrot-archive-keyring \
    --updates false --backports false --security false --source false \
    --firmware-binary false --firmware-chroot false \
    --mirror-bootstrap "$MIROIR" \
    --mirror-chroot "$MIROIR" \
    --mirror-binary "$MIROIR_PUBLIC" \
    --linux-packages linux-image \
    --bootloaders "grub-pc,grub-efi" \
    --memtest none \
    --iso-application "GCAD OS Fantome" \
    --iso-publisher "G-CAD Security" \
    --iso-volume "GCAD-Fantome" \
    --bootappend-live "boot=live components quiet splash noeject hostname=localhost i915.enable_psr=0" \
    --bootappend-live-failsafe "boot=live components noeject hostname=localhost nomodeset nosplash systemd.show_status=1"

# Nos listes de paquets et nos scripts de préparation
rsync -a "$ICI/config/" config/

# Menu de démarrage de la clé à la marque G-CAD (au lieu de « Live system »)
for chargeur in grub-pc grub-efi; do
    modele=/usr/share/live/build/bootloaders/$chargeur
    [[ -d "$modele" ]] || continue
    mkdir -p "config/bootloaders/$chargeur"
    cp -a "$modele/." "config/bootloaders/$chargeur/"
    fichiers=$(grep -rlI -e "Live system" -e "Debian GNU/Linux" "config/bootloaders/$chargeur" 2>/dev/null || true)
    for f in $fichiers; do
        sed -i -e "s/Live system/G-CAD Security - Phantom/g" -e "s#Debian GNU/Linux#G-CAD Security - Phantom#g" "$f"
    done
    # Fond violet de l'édition Phantom (remplace l'image Debian du menu)
    cp "$ICI/demarrage/splash.png" "config/bootloaders/$chargeur/splash.png"
done

echo "==> Fichiers G-CAD"
INC=config/includes.chroot
# 1. Ce que Fantôme partage avec GCAD OS : agents IA, Académie, mode anonyme, métadonnées
cd "$DEPOT/files/system"
while read -r chemin; do
    [[ -z "$chemin" || "$chemin" == \#* ]] && continue
    for f in $chemin; do
        [[ -e "$f" ]] || { echo "Fichier partagé manquant : $f" >&2; exit 1; }
        mkdir -p "$TRAVAIL/$INC/$(dirname "$f")"
        cp -a "$f" "$TRAVAIL/$INC/$f"
    done
done < "$ICI/fichiers-partages.txt"
# 2. Ce qui est propre à Fantôme (Tor dès le démarrage, ponts, site .onion…)
rsync -a "$ICI/fichiers/" "$TRAVAIL/$INC/"
cd "$TRAVAIL"

echo "==> Construction (long : 30 à 90 minutes)"
mkdir -p "$SORTIE"
lb build 2>&1 | tee build.log || true
cp build.log "$SORTIE/gcad-fantome-build.log"   # gardé même en cas d'échec, pour comprendre
ISO=$(ls -1 ./*.iso 2>/dev/null | head -n1)
[[ -n "$ISO" ]] || { echo "Aucune ISO produite, voir gcad-fantome-build.log" >&2; tail -n 80 build.log >&2; exit 1; }
mv "$ISO" "$SORTIE/gcad-fantome.iso"
cd "$SORTIE" && sha256sum gcad-fantome.iso | tee gcad-fantome.iso.sha256
