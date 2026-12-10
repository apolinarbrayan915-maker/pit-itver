#!/usr/bin/env bash
# Arma el paquete para instalar la plataforma en una PC sin nada (Windows).
#
#   PG_ADMIN_PASSWORD=<clave de postgres> bash scripts/empaquetar-local.sh [carpeta_salida]
#
# Requiere: git, Node.js 20+, npm, zip, y un PostgreSQL local (para exportar el .sql).
# Resultado: <salida>/pit-itver-local.zip con
#   - el código del último commit + node_modules (no hace falta internet para instalar)
#   - estilos, íconos y fuentes copiados en public/vendor (funciona sin internet)
#   - database/sql-manual/ (scripts .sql para cargar la BD a mano con pgAdmin/psql)
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
SALIDA="$(mkdir -p "${1:-$RAIZ/dist}" && cd "${1:-$RAIZ/dist}" && pwd)"
TMP="$(mktemp -d)"
ETAPA="$TMP/pit-itver"
HERR="$TMP/herramientas"
trap 'rm -rf "$TMP"' EXIT

echo "[1/6] Copiando el código (último commit)…"
mkdir -p "$ETAPA" "$HERR"
git -C "$RAIZ" archive HEAD | tar -x -C "$ETAPA"
rm -rf "$ETAPA/dist"

echo "[2/6] Dependencias de Node (node_modules)…"
(cd "$ETAPA" && npm ci --omit=dev --no-audit --no-fund --loglevel=error)

echo "[3/6] Estilos, íconos y fuentes locales…"
(cd "$HERR" && npm init -y >/dev/null && npm i --no-audit --no-fund --loglevel=error \
  tailwindcss@3 @fortawesome/fontawesome-free@6.4.0 @fontsource/montserrat@5 @fontsource/barlow@5)
VENDOR="$ETAPA/public/vendor"
mkdir -p "$VENDOR/tailwind" "$VENDOR/fontawesome" "$VENDOR/fuentes"

# Tailwind: reutiliza la paleta de public/js/tailwind.config.js (archivo del navegador).
cat > "$HERR/tailwind.config.cjs" <<EOF
const fs = require('fs');
global.window = { tailwind: {} };
global.tailwind = window.tailwind;
eval(fs.readFileSync('$ETAPA/public/js/tailwind.config.js', 'utf8'));
module.exports = {
  ...tailwind.config,
  content: ['$ETAPA/public/**/*.html', '$ETAPA/public/js/**/*.js'],
};
EOF
printf '@tailwind base;\n@tailwind components;\n@tailwind utilities;\n' > "$HERR/entrada.css"
(cd "$HERR" && npx tailwindcss -c tailwind.config.cjs -i entrada.css -o "$VENDOR/tailwind/tailwind.css" --minify 2>&1 | tail -1)

FA="$HERR/node_modules/@fortawesome/fontawesome-free"
cp -r "$FA/css" "$FA/webfonts" "$FA/LICENSE.txt" "$VENDOR/fontawesome/"

: > "$VENDOR/fuentes/fuentes.css"
mkdir -p "$VENDOR/fuentes/files"
for f in montserrat/300 montserrat/400 montserrat/500 montserrat/600 montserrat/700 montserrat/800 \
         montserrat/300-italic barlow/300 barlow/400 barlow/500; do
  cat "$HERR/node_modules/@fontsource/$f.css" >> "$VENDOR/fuentes/fuentes.css"
done
# Solo se dejan los alfabetos latino y latino extendido (español), en formato woff2.
node -e '
const fs = require("fs"); const p = process.argv[1];
const bloques = fs.readFileSync(p, "utf8").match(/\/\*[^*]*\*\/\s*@font-face\s*\{[^}]*\}/g) || [];
const latinos = bloques.filter((b) => /-latin-(ext-)?\d/.test(b))
  .map((b) => b.replace(/,\s*url\([^)]*\.woff\)\s*format\([^)]*\)/g, ""));
fs.writeFileSync(p, latinos.join("\n") + "\n");
' "$VENDOR/fuentes/fuentes.css"
for f in $(grep -o 'files/[^)]*\.woff2' "$VENDOR/fuentes/fuentes.css"); do
  cp "$HERR"/node_modules/@fontsource/*/"$f" "$VENDOR/fuentes/files/"
done

for html in "$ETAPA"/public/*.html; do
  sed -i \
    -e 's#<script src="https://cdn.tailwindcss.com"></script>#<link rel="stylesheet" href="vendor/tailwind/tailwind.css">#' \
    -e 's#<link href="https://fonts.googleapis.com/css2[^"]*" rel="stylesheet">#<link rel="stylesheet" href="vendor/fuentes/fuentes.css">#' \
    -e 's#https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/css/all.min.css#vendor/fontawesome/css/all.min.css#' \
    "$html"
done
if grep -l 'cdn.tailwindcss.com\|fonts.googleapis.com\|cdnjs.cloudflare.com' "$ETAPA"/public/*.html; then
  echo "✖ Quedó algún enlace a internet en el HTML (ver arriba)."; exit 1
fi

echo "[4/6] Exportando la base de datos a .sql…"
BDTMP="pit_itver_empaque_$$"
export PGHOST="${PGHOST:-localhost}" PGPORT="${PGPORT:-5432}"
export PGUSER="${PG_ADMIN_USER:-postgres}" PGPASSWORD="${PG_ADMIN_PASSWORD:?Define PG_ADMIN_PASSWORD}"
psql -qX -d postgres -c "DROP DATABASE IF EXISTS $BDTMP" -c "CREATE DATABASE $BDTMP ENCODING 'UTF8' TEMPLATE template0"
psql -qX -d "$BDTMP" -c "CREATE SCHEMA pit" -c "ALTER DATABASE $BDTMP SET search_path = pit" \
  -c "ALTER DATABASE $BDTMP SET timezone = 'America/Mexico_City'"
(cd "$ETAPA" && DATABASE_URL="postgresql://$PGUSER:$PGPASSWORD@$PGHOST:$PGPORT/$BDTMP" DATABASE_SSL=false node scripts/migrar.js | tail -1)
SQLDIR="$ETAPA/database/sql-manual"
mkdir -p "$SQLDIR"
cp "$RAIZ/database/sql-manual/1_crear_usuario_y_base.sql" "$SQLDIR/"
{
  echo "-- Plataforma PIT ITVER · esquema completo + datos de demostración (datos ficticios)."
  echo "-- Ejecútalo CONECTADO A LA BASE pit_itver (no a la base postgres), después de 1_crear_usuario_y_base.sql."
  echo "-- Generado el $(date +%Y-%m-%d) desde el commit $(git -C "$RAIZ" rev-parse --short HEAD)."
  echo
  # INSERT en lugar de COPY y sin metacomandos (\\restrict): así corre igual en psql y en pgAdmin.
  pg_dump -d "$BDTMP" --schema=pit --no-owner --no-privileges --encoding=UTF8 --inserts --rows-per-insert=200 \
    | grep -v -e '^SET transaction_timeout' -e '^\\restrict' -e '^\\unrestrict' \
    | sed -e 's/^CREATE SCHEMA pit;/CREATE SCHEMA IF NOT EXISTS pit;/'
  echo
  echo "-- Permisos para el usuario de la aplicación"
  echo "ALTER SCHEMA pit OWNER TO pit_app;"
  echo "GRANT ALL ON ALL TABLES IN SCHEMA pit TO pit_app;"
  echo "GRANT ALL ON ALL SEQUENCES IN SCHEMA pit TO pit_app;"
  echo "GRANT ALL ON ALL FUNCTIONS IN SCHEMA pit TO pit_app;"
} > "$SQLDIR/2_esquema_y_datos_demo.sql"
psql -qX -d postgres -c "DROP DATABASE $BDTMP"

echo "[5/6] Archivos de Windows con fin de línea CRLF…"
for f in "$ETAPA"/*.bat; do sed -i 's/\r$//; s/$/\r/' "$f"; done

echo "[6/6] Comprimiendo…"
rm -f "$SALIDA/pit-itver-local.zip"
(cd "$TMP" && zip -qr "$SALIDA/pit-itver-local.zip" pit-itver)
echo "✔ $SALIDA/pit-itver-local.zip ($(du -h "$SALIDA/pit-itver-local.zip" | cut -f1))"
