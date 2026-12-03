-- =====================================================================
-- 90_reset_dw.sql — Borra el Data Warehouse completo (dw y mart)
-- Observatorio de Perfiles Territoriales · TABI 2026 · Grupo 10
--
-- NO forma parte de main.kjb. Usarlo a mano solo cuando cambia el DDL
-- (sql/02_dw.sql) o para empezar de cero: se pierde la historia de las
-- dimensiones (todas sus versiones) y se reinician las claves subrogadas.
-- Después correr 00, 01 y 02 (o main.kjb completo).
--
--   docker compose exec -T postgres psql -U tabi -d tabi -v ON_ERROR_STOP=1 -f - < sql/90_reset_dw.sql
-- =====================================================================

DROP SCHEMA IF EXISTS mart CASCADE;
DROP SCHEMA IF EXISTS dw CASCADE;
