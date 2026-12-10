#!/usr/bin/env bash
# G-CAD : Ollama sans ROCm.
# Le paquet Fedora « ollama » tire ollama-rocm et rocblas/rocm-* (environ 2 Go,
# seulement utiles aux cartes graphiques AMD). L'IA de G-CAD tourne sur le
# processeur : on les retire pour garder l'image et l'ISO légères.
# Lancé APRÈS tous les modules dnf de la recette (rpm -e --nodeps ne doit pas
# gêner une installation suivante).
set -euo pipefail

if ! rpm -q ollama >/dev/null 2>&1; then
    echo "ollama non installé : rien à alléger"
    exit 0
fi

mapfile -t ROCM < <(rpm -qa --qf '%{NAME}\n' 'ollama-rocm*' 'rocblas*' 'rocm-*' 'hipblas*' 'rocsolver*' 'rocsparse*' 'hipblaslt*' | sort -u)
if (( ${#ROCM[@]} )); then
    avant=$(rpm -q --qf '%{SIZE}\n' "${ROCM[@]}" | awk '{s+=$1} END {printf "%.0f", s/1048576}')
    echo "Retrait de ROCm (${avant} Mo) : ${ROCM[*]}"
    rpm -e --nodeps "${ROCM[@]}"
fi

# L'IA doit toujours démarrer, en mode processeur : aucune bibliothèque manquante.
BIN="$(command -v ollama)"
if ldd "$BIN" | grep -q 'not found'; then
    echo "ERREUR : ollama ne peut plus démarrer après le retrait de ROCm :" >&2
    ldd "$BIN" | grep 'not found' >&2
    exit 1
fi
if ! find /usr/lib64/ollama /usr/lib/ollama -name 'libggml-cpu*' 2>/dev/null | grep -q .; then
    echo "AVERTISSEMENT : aucun module processeur libggml-cpu* trouvé (moteur intégré au binaire ?)" >&2
fi
"$BIN" --version 2>&1 | head -n 2 || true
echo "Ollama en mode processeur : OK"
