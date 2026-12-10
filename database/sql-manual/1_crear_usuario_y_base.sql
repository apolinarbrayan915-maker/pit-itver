-- Plataforma PIT ITVER · Paso 1 de la carga manual de la base de datos.
-- Úsalo SOLO si no puedes usar INSTALAR.bat (que hace todo esto solo).
--
-- Cómo ejecutarlo:
--   pgAdmin: conéctate al servidor, abre la base "postgres", Query Tool,
--            pega este archivo y ejecuta (F5).
--   psql:    psql -U postgres -d postgres -f 1_crear_usuario_y_base.sql
--
-- Después ejecuta 2_esquema_y_datos_demo.sql CONECTADO A LA BASE pit_itver.

-- Usuario con el que se conecta la plataforma (la misma clave va en el archivo .env)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pit_app') THEN
    CREATE ROLE pit_app WITH LOGIN PASSWORD 'pit_app_2026';
  ELSE
    ALTER ROLE pit_app WITH LOGIN PASSWORD 'pit_app_2026';
  END IF;
END $$;

-- Base de datos (si ya existe, este paso marca error: bórrala antes o sáltalo)
CREATE DATABASE pit_itver OWNER pit_app ENCODING 'UTF8' TEMPLATE template0;

-- La plataforma guarda sus tablas en el esquema "pit" y usa la hora del centro de México
ALTER ROLE pit_app IN DATABASE pit_itver SET search_path = pit;
ALTER DATABASE pit_itver SET timezone = 'America/Mexico_City';
