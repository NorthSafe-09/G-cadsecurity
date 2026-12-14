#!/usr/bin/env bash
# OsintHunter 2.0 (menu Enquête numérique) : version fixe et vérifiée,
# installée dans l'image. Détails : /usr/libexec/gcad/osinthunter-installer
set -euo pipefail
chmod 755 /usr/libexec/gcad/osinthunter-installer /usr/bin/gcad-osinthunter
/usr/libexec/gcad/osinthunter-installer
