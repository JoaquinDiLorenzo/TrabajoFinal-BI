-- Usuario de solo lectura para Grafana.
-- Se ejecuta una sola vez, cuando el contenedor arranca con el volumen vacío.
-- Los permisos sobre los esquemas dw y mart se dan en sql/02_dw.sql (Fase 2).
-- Contraseña fija: el entorno es solo local.
CREATE ROLE grafana_ro LOGIN PASSWORD 'grafana_ro';

DO $$
BEGIN
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO grafana_ro', current_database());
END
$$;
