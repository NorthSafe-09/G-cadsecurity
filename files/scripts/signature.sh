#!/usr/bin/env bash
# Politique de signature de G-CAD : remplace le module « signing » de BlueBuild.
#
# Pourquoi : le module BlueBuild copiait son modèle de policy.json, qui accepte
# toute image « docker » non signée (« insecureAcceptAnything »), par-dessus la
# politique stricte de secureblue (tout refuser sauf les images signées connues).
# Il écrivait aussi l'entrée G-CAD avec des MAJUSCULES (ghcr.io/NorthSafe-09/gcad),
# qui ne correspond jamais au nom réel de l'image (toujours en minuscules) :
# la signature G-CAD n'était donc jamais exigée.
#
# Ici : on part de la politique de secureblue (refus par défaut + ses clés) et on
# ajoute seulement l'image G-CAD, en minuscules, avec notre clé publique.
set -euo pipefail

IMAGE="ghcr.io/northsafe-09/gcad"
CLE="/usr/share/pki/containers/northsafe-09-gcad.pub"
SOURCE="/usr/share/containers/policy.json"   # politique de secureblue
CIBLE="/etc/containers/policy.json"

[[ -s "$CLE" ]] || { echo "ERREUR : clé publique $CLE absente" >&2; exit 1; }
[[ -f "$SOURCE" ]] || { echo "ERREUR : politique secureblue $SOURCE absente" >&2; exit 1; }

# La base doit refuser par défaut, y compris toute image docker inconnue.
jq -e '.default[0].type == "reject"
       and ((.transports.docker[""] // [{"type":"reject"}])[0].type == "reject")' \
    "$SOURCE" >/dev/null || {
    echo "ERREUR : $SOURCE n'est pas une politique « tout refuser » (secureblue a changé ?)" >&2
    exit 1
}

mkdir -p /etc/containers/registries.d
jq --arg image "$IMAGE" --arg cle "$CLE" '
    # Retire toute ancienne entrée G-CAD mal écrite (ex. en majuscules)
    .transports.docker |= with_entries(select((.key | ascii_downcase) != $image))
    | .transports.docker[$image] = [{
        "type": "sigstoreSigned",
        "keyPath": $cle,
        "signedIdentity": {"type": "matchRepository"}
      }]' "$SOURCE" > "$CIBLE.tmp"
mv "$CIBLE.tmp" "$CIBLE"
chmod 0644 "$CIBLE"

# Ancien fichier du module BlueBuild (nom et registre en majuscules)
rm -f /etc/containers/registries.d/NorthSafe-09-gcad.yaml

# Vérifications finales
jq -e --arg image "$IMAGE" '.transports.docker[$image][0].type == "sigstoreSigned"
       and .default[0].type == "reject"' "$CIBLE" >/dev/null
[[ -f /etc/containers/registries.d/northsafe-09-gcad.yaml ]]
echo "Politique de signature G-CAD : OK ($IMAGE, refus par défaut)"
