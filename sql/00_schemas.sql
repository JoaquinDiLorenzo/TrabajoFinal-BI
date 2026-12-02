-- =====================================================================
-- 00_schemas.sql — Esquema de staging y usuario de Grafana
-- Observatorio de Perfiles Territoriales · TABI 2026 · Grupo 10
--
-- Idempotente: se puede correr las veces que haga falta.
-- Lo ejecuta etl/main.kjb al inicio de cada carga (Fase 5).
-- En PDI, la entrada SQL debe tener tildada la opción
-- "Send SQL as single statement" (el bloque DO contiene ";").
-- =====================================================================

-- Esquema de trabajo del ETL: datos crudos por radio censal y copias de los CSV de referencia.
CREATE SCHEMA IF NOT EXISTS stg;
COMMENT ON SCHEMA stg IS 'Staging: datos crudos del INDEC por radio censal y referencias. Zona de trabajo del ETL; Grafana no la ve.';

-- Usuario de solo lectura para Grafana. Normalmente lo crea docker/initdb/01_roles.sql;
-- esto cubre una base creada por otro camino.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'grafana_ro') THEN
    CREATE ROLE grafana_ro LOGIN PASSWORD 'grafana_ro';
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO grafana_ro', current_database());
  END IF;
END
$$;
