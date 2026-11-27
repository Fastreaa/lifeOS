#!/usr/bin/env bash
# Crea LifeOS/Resources/Supabase.plist con la URL y la clave PÚBLICA del
# proyecto de Supabase. El archivo está ignorado por Git (ver D-025).
#
# Uso: bash scripts/configurar_supabase.sh
# La clave no se muestra mientras la escribes ni se guarda en el historial.

set -euo pipefail
cd "$(dirname "$0")/.."

TARGET="LifeOS/Resources/Supabase.plist"

echo "Configuración de Supabase para LifeOS"
echo "Necesitas, de Project Settings → API (o API Keys):"
echo "  · Project URL"
echo "  · Clave PÚBLICA: 'publishable' (sb_publishable_…) o 'anon'"
echo "NUNCA uses la clave secreta (sb_secret_…) ni la 'service_role'."
echo

read -r -p "Project URL (https://xxxx.supabase.co): " URL
read -r -s -p "Clave pública (no se verá al escribir): " KEY
echo

URL="${URL%/}"
KEY="$(printf '%s' "$KEY" | tr -d '[:space:]')"

if [[ ! "$URL" =~ ^https://[A-Za-z0-9.-]+$ ]]; then
  echo "Error: la URL debe ser del tipo https://xxxx.supabase.co, sin rutas."
  exit 1
fi

if [[ -z "$KEY" ]]; then
  echo "Error: la clave está vacía."
  exit 1
fi

if [[ "$KEY" == sb_secret_* ]]; then
  echo "Error: esa es una clave SECRETA. Usa la pública (publishable o anon)."
  echo "Si la copiaste en algún sitio, considera revocarla en el panel de Supabase."
  exit 1
fi

if [[ "$KEY" == eyJ* ]]; then
  PAYLOAD="$(printf '%s' "$KEY" | cut -d. -f2 | tr '_-' '/+')"
  while (( ${#PAYLOAD} % 4 != 0 )); do PAYLOAD="${PAYLOAD}="; done
  if printf '%s' "$PAYLOAD" | base64 -D 2>/dev/null | grep -q '"service_role"'; then
    echo "Error: esa es la clave 'service_role' (secreta). Usa la 'anon' o 'publishable'."
    exit 1
  fi
fi

mkdir -p "$(dirname "$TARGET")"
rm -f "$TARGET"
plutil -create xml1 "$TARGET"
plutil -insert SUPABASE_URL -string "$URL" "$TARGET"
plutil -insert SUPABASE_KEY -string "$KEY" "$TARGET"
chmod 600 "$TARGET"

echo
echo "Creado: $TARGET"
if git check-ignore -q "$TARGET"; then
  echo "Git lo ignora: no se subirá a GitHub."
else
  echo "AVISO: Git NO está ignorando $TARGET. No hagas commit hasta corregir .gitignore."
fi
