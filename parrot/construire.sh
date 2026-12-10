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
DIST=echo

echo "==> Outils de construction"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends live-build debootstrap rsync wget ca-certificates \
    xorriso squashfs-tools mtools dosfstools grub-pc-bin grub-efi-amd64-bin
# Démarrage sécurisé (Secure Boot) : pris s'ils sont offerts
apt-get install -y --no-install-recommends grub-efi-amd64-signed shim-signed || true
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
    --bootappend-live "boot=live components quiet splash noeject hostname=localhost i915.enable_psr=0"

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
        sed -i -e "s/Live system/GCAD OS Fantôme/g" -e "s#Debian GNU/Linux#GCAD OS Fantôme#g" "$f"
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
