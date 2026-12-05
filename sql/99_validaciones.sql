-- Fase 7: controles de calidad del Data Warehouse y de la capa mart.
-- Una fila con ok = false detiene el job principal antes de publicar datos.

-- Se consulta staging mediante SQL dinámico para que la vista no cree una
-- dependencia DDL sobre las tablas que 01_staging.sql recrea en cada corrida.
-- SECURITY DEFINER: la función corre con los permisos de su dueño (tabi), así
-- Grafana (grafana_ro, que no ve stg) puede mostrar v_control_calidad.
-- Solo cuenta filas de las tablas fijas que nombra la vista.
CREATE OR REPLACE FUNCTION mart.fn_count_rows(p_table text)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    cantidad bigint;
BEGIN
    EXECUTE format('SELECT count(*) FROM %s', p_table) INTO cantidad;
    RETURN cantidad;
END;
$$;

CREATE OR REPLACE VIEW mart.v_control_calidad AS
WITH
_duplicadas AS (
    SELECT COUNT(*) AS cantidad
    FROM (
        SELECT cod_depto AS clave
        FROM dw.dim_departamento
        WHERE departamento_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
        GROUP BY cod_depto
        HAVING COUNT(*) > 1
        UNION ALL
        SELECT codigo
        FROM dw.dim_sexo
        WHERE sexo_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
        GROUP BY codigo
        HAVING COUNT(*) > 1
        UNION ALL
        SELECT codigo
        FROM dw.dim_grupo_edad
        WHERE grupo_edad_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
        GROUP BY codigo
        HAVING COUNT(*) > 1
        UNION ALL
        SELECT codigo
        FROM dw.dim_indicador
        WHERE indicador_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
        GROUP BY codigo
        HAVING COUNT(*) > 1
        UNION ALL
        SELECT perfil
        FROM dw.dim_perfil_ponderacion
        WHERE perfil_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
        GROUP BY perfil
        HAVING COUNT(*) > 1
    ) d
),
_proyecciones AS (
    SELECT
        SUM(f.poblacion_proyectada) FILTER (WHERE t.anio = 2010) AS poblacion_2010,
        SUM(f.poblacion_proyectada) FILTER (WHERE t.anio = 2022) AS poblacion_2022,
        SUM(f.poblacion_proyectada) FILTER (WHERE t.anio = 2025) AS poblacion_2025
    FROM dw.fact_poblacion_depto f
    JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
    WHERE f.departamento_key <> 0
),
_promedios AS (
    SELECT
        AVG(puntaje_vivienda) AS vivienda,
        AVG(puntaje_educacion) AS educacion,
        AVG(puntaje_trabajo) AS trabajo
    FROM mart.v_puntaje_dimension
),
_checks AS (
    SELECT 'radios_personas' AS control, '66422' AS esperado,
           mart.fn_count_rows('stg.personas_radio')::text AS obtenido,
           mart.fn_count_rows('stg.personas_radio') = 66422 AS ok
    UNION ALL
    SELECT 'radios_hogares', '66422',
           mart.fn_count_rows('stg.hogares_radio')::text,
           mart.fn_count_rows('stg.hogares_radio') = 66422
    UNION ALL
    SELECT 'radios_empleo', '66422',
           mart.fn_count_rows('stg.empleo_radio')::text,
           mart.fn_count_rows('stg.empleo_radio') = 66422
    UNION ALL
    SELECT 'departamentos_reales_vigentes', '527', COUNT(*)::text, COUNT(*) = 527
    FROM dw.dim_departamento
    WHERE departamento_key <> 0 AND fecha_hasta >= TIMESTAMP '9999-12-31'
    UNION ALL
    SELECT 'claves_naturales_duplicadas_vigentes', '0', cantidad::text, cantidad = 0
    FROM _duplicadas
    UNION ALL
    SELECT 'poblacion_total_censo', '45618787', SUM(poblacion_total)::text,
           SUM(poblacion_total) = 45618787
    FROM dw.fact_censo_depto
    WHERE departamento_key <> 0
    UNION ALL
    SELECT 'hogares_total_censo', '15932302', SUM(hogares_total)::text,
           SUM(hogares_total) = 15932302
    FROM dw.fact_censo_depto
    WHERE departamento_key <> 0
    UNION ALL
    SELECT 'departamentos_activos_consistentes', '527', COUNT(*)::text, COUNT(*) = 527
    FROM dw.fact_censo_depto
    WHERE departamento_key <> 0
      AND activos = ocupados + desocupados
    UNION ALL
    SELECT 'filas_hechos_con_clave_0', '0', COUNT(*)::text, COUNT(*) = 0
    FROM (
        SELECT 1
        FROM dw.fact_censo_depto
        WHERE departamento_key = 0 OR tiempo_key = 0
        UNION ALL
        SELECT 1
        FROM dw.fact_estructura_poblacion
        WHERE departamento_key = 0 OR tiempo_key = 0 OR sexo_key = 0 OR grupo_edad_key = 0
        UNION ALL
        SELECT 1
        FROM dw.fact_poblacion_depto
        WHERE departamento_key = 0 OR tiempo_key = 0
    ) z
    UNION ALL
    SELECT 'factores_2010_que_suman_1', '525', COUNT(*)::text, COUNT(*) = 525
    FROM (
        SELECT d.cod_depto_2010
        FROM dw.fact_poblacion_depto f
        JOIN dw.dim_departamento d ON d.departamento_key = f.departamento_key
        JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
        WHERE t.anio = 2010 AND f.departamento_key <> 0
        GROUP BY d.cod_depto_2010
        HAVING ABS(SUM(f.factor_asignacion) - 1) <= 0.000001
    ) factores
    UNION ALL
    SELECT 'poblacion_proyectada_2010', '40788239', poblacion_2010::numeric(20,0)::text,
           ABS(poblacion_2010 - 40788239) <= 1
    FROM _proyecciones
    UNION ALL
    SELECT 'poblacion_proyectada_2022', '46234532', poblacion_2022::numeric(20,0)::text,
           ABS(poblacion_2022 - 46234532) <= 1
    FROM _proyecciones
    UNION ALL
    SELECT 'poblacion_proyectada_2025', '47473440', poblacion_2025::numeric(20,0)::text,
           ABS(poblacion_2025 - 47473440) <= 1
    FROM _proyecciones
    UNION ALL
    SELECT 'estructura_igual_poblacion_censo', '45618787', SUM(poblacion)::text,
           SUM(poblacion) = 45618787
    FROM dw.fact_estructura_poblacion
    WHERE departamento_key <> 0
    UNION ALL
    SELECT 'indicadores_fuera_de_0_1', '0', COUNT(*)::text, COUNT(*) = 0
    FROM mart.v_indicador_depto
    WHERE valor IS NULL OR valor < 0 OR valor > 1
    UNION ALL
    SELECT 'perfiles_con_pesos_incorrectos', '0', COUNT(*)::text, COUNT(*) = 0
    FROM dw.dim_perfil_ponderacion
    WHERE perfil_key <> 0
      AND fecha_hasta >= TIMESTAMP '9999-12-31'
      AND (peso_vivienda IS NULL OR peso_educacion IS NULL OR peso_trabajo IS NULL
           OR ABS(peso_vivienda + peso_educacion + peso_trabajo - 1) > 0.001)
    UNION ALL
    SELECT 'promedio_puntaje_vivienda', '0 +/- 0.001', vivienda::text, ABS(vivienda) <= 0.001
    FROM _promedios
    UNION ALL
    SELECT 'promedio_puntaje_educacion', '0 +/- 0.001', educacion::text, ABS(educacion) <= 0.001
    FROM _promedios
    UNION ALL
    SELECT 'promedio_puntaje_trabajo', '0 +/- 0.001', trabajo::text, ABS(trabajo) <= 0.001
    FROM _promedios
    UNION ALL
    SELECT 'rankings_fuera_de_1_527', '0', COUNT(*)::text, COUNT(*) = 0
    FROM (
        SELECT perfil
        FROM mart.v_indice_perfil
        GROUP BY perfil
        HAVING COUNT(*) <> 527
            OR MIN(ranking) <> 1
            OR MAX(ranking) <> 527
            OR COUNT(DISTINCT ranking) <> 527
    ) r
    UNION ALL
    SELECT 'departamentos_sin_latitud_o_fuera_de_rango', '0', COUNT(*)::text, COUNT(*) = 0
    FROM dw.dim_departamento
    WHERE departamento_key <> 0
      AND (latitud IS NULL OR latitud < -56 OR latitud > -21)
)
SELECT control, esperado, obtenido, ok
FROM _checks
ORDER BY control;
