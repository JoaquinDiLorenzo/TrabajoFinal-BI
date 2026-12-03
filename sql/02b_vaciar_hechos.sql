-- =====================================================================
-- 02b_vaciar_hechos.sql — Vacía SOLO las tablas de hechos
-- Observatorio de Perfiles Territoriales · TABI 2026 · Grupo 10
--
-- Lo ejecuta etl/main.kjb antes de cargar staging, dimensiones y hechos.
-- Las dimensiones NO se vacían: son SCD Tipo 2 y conservan su historia
-- y sus claves subrogadas entre corridas (corrección de la Práctica 4).
-- Los hechos se recargan completos en cada corrida.
-- =====================================================================

TRUNCATE TABLE dw.fact_censo_depto,
               dw.fact_poblacion_depto,
               dw.fact_estructura_poblacion;
