-- Fase 6: vistas de preguntas, extensiones y paneles de Grafana.

CREATE OR REPLACE VIEW mart.v_q2_perfiles_desparejos AS
SELECT
    p.departamento_key,
    d.departamento,
    d.provincia,
    p.puntaje_vivienda,
    p.puntaje_educacion,
    p.puntaje_trabajo,
    p.puntaje_educacion - p.puntaje_trabajo AS brecha_educacion_trabajo,
    p.puntaje_vivienda - p.puntaje_educacion AS brecha_vivienda_educacion,
    p.puntaje_vivienda - p.puntaje_trabajo AS brecha_vivienda_trabajo,
    GREATEST(
        ABS(p.puntaje_educacion - p.puntaje_trabajo),
        ABS(p.puntaje_vivienda - p.puntaje_educacion),
        ABS(p.puntaje_vivienda - p.puntaje_trabajo)
    ) AS mayor_brecha,
    CASE WHEN GREATEST(
        ABS(p.puntaje_educacion - p.puntaje_trabajo),
        ABS(p.puntaje_vivienda - p.puntaje_educacion),
        ABS(p.puntaje_vivienda - p.puntaje_trabajo)
    ) > 1.5 THEN 'Desparejo' ELSE 'Equilibrado' END AS clasificacion
FROM mart.v_puntaje_dimension p
JOIN dw.dim_departamento d ON d.departamento_key = p.departamento_key
WHERE p.departamento_key <> 0;

CREATE OR REPLACE VIEW mart.v_q3_crecimiento_por_quintil_nbi AS
WITH _nbi AS (
    SELECT
        c.departamento_key,
        100 * c.hogares_nbi::numeric / NULLIF(c.hogares_total, 0) AS nbi_pct
    FROM dw.fact_censo_depto c
    WHERE c.departamento_key <> 0
),
_nbi_quintil AS (
    SELECT n.*, NTILE(5) OVER (ORDER BY n.nbi_pct) AS quintil_nbi
    FROM _nbi n
),
_poblacion AS (
    SELECT
        f.departamento_key,
        MAX(f.poblacion_proyectada) FILTER (WHERE t.anio = 2010) AS poblacion_2010,
        MAX(f.poblacion_proyectada) FILTER (WHERE t.anio = 2025) AS poblacion_2025
    FROM dw.fact_poblacion_depto f
    JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
    WHERE f.departamento_key <> 0
    GROUP BY f.departamento_key
),
_unido AS (
    SELECT
        n.quintil_nbi,
        n.nbi_pct,
        100 * (POWER(p.poblacion_2025 / NULLIF(p.poblacion_2010, 0), 1.0 / 15) - 1) AS tasa_anual_pct
    FROM _nbi_quintil n
    JOIN _poblacion p ON p.departamento_key = n.departamento_key
)
SELECT
    quintil_nbi,
    COUNT(*) AS departamentos,
    AVG(nbi_pct) AS nbi_pct_promedio,
    AVG(tasa_anual_pct) AS tasa_anual_pct_promedio
FROM _unido
GROUP BY quintil_nbi;

CREATE OR REPLACE VIEW mart.v_q4_desigualdad_provincial AS
WITH _nbi AS (
    SELECT
        d.provincia,
        d.departamento,
        100 * c.hogares_nbi::numeric / NULLIF(c.hogares_total, 0) AS nbi_pct
    FROM dw.fact_censo_depto c
    JOIN dw.dim_departamento d ON d.departamento_key = c.departamento_key
    WHERE c.departamento_key <> 0
),
_ventanas AS (
    SELECT
        n.*,
        MAX(nbi_pct) OVER (PARTITION BY provincia) AS nbi_max_pct,
        MIN(nbi_pct) OVER (PARTITION BY provincia) AS nbi_min_pct,
        FIRST_VALUE(departamento) OVER (PARTITION BY provincia ORDER BY nbi_pct DESC, departamento) AS departamento_max_nbi,
        FIRST_VALUE(departamento) OVER (PARTITION BY provincia ORDER BY nbi_pct, departamento) AS departamento_min_nbi
    FROM _nbi n
),
_distintas AS (
    SELECT DISTINCT
        provincia,
        nbi_max_pct,
        nbi_min_pct,
        departamento_max_nbi,
        departamento_min_nbi
    FROM _ventanas
)
SELECT
    provincia,
    nbi_max_pct,
    nbi_min_pct,
    nbi_max_pct - nbi_min_pct AS brecha_puntos,
    departamento_max_nbi,
    departamento_min_nbi,
    RANK() OVER (ORDER BY nbi_max_pct - nbi_min_pct DESC) AS ranking_desigualdad
FROM _distintas;

CREATE OR REPLACE VIEW mart.v_q5_envejecimiento AS
WITH _base AS (
    SELECT
        c.departamento_key,
        d.departamento,
        d.provincia,
        d.region,
        d.latitud,
        d.longitud,
        100 * c.poblacion_70_mas::numeric / NULLIF(c.poblacion_total, 0) AS pct_70_mas
    FROM dw.fact_censo_depto c
    JOIN dw.dim_departamento d ON d.departamento_key = c.departamento_key
    WHERE c.departamento_key <> 0
)
SELECT
    b.*,
    RANK() OVER (ORDER BY b.pct_70_mas DESC) AS ranking_nacional,
    RANK() OVER (PARTITION BY b.provincia ORDER BY b.pct_70_mas DESC) AS ranking_provincial
FROM _base b;

CREATE OR REPLACE VIEW mart.v_q6_tendencia_poblacional AS
WITH _base AS (
    SELECT
        f.departamento_key,
        MAX(f.poblacion_proyectada) FILTER (WHERE t.anio = 2010) AS poblacion_2010,
        MAX(f.poblacion_proyectada) FILTER (WHERE t.anio = 2025) AS poblacion_2025
    FROM dw.fact_poblacion_depto f
    JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
    WHERE f.departamento_key <> 0
    GROUP BY f.departamento_key
),
_calculada AS (
    SELECT
        b.*,
        d.departamento,
        d.provincia,
        d.region,
        d.latitud,
        d.longitud,
        d.crecimiento_heredado,
        100 * (b.poblacion_2025 / NULLIF(b.poblacion_2010, 0) - 1) AS variacion_pct,
        100 * (POWER(b.poblacion_2025 / NULLIF(b.poblacion_2010, 0), 1.0 / 15) - 1) AS tasa_anual_pct
    FROM _base b
    JOIN dw.dim_departamento d ON d.departamento_key = b.departamento_key
)
SELECT
    c.*,
    CASE
        WHEN c.tasa_anual_pct < 0 THEN 'Decrece'
        WHEN c.tasa_anual_pct <= 0.5 THEN 'Estable'
        ELSE 'Crece'
    END AS clasificacion
FROM _calculada c;

CREATE OR REPLACE VIEW mart.v_ext_proyeccion_vs_censo AS
WITH _proyeccion AS (
    SELECT
        f.departamento_key,
        f.poblacion_proyectada AS poblacion_proyectada_2022
    FROM dw.fact_poblacion_depto f
    JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
    WHERE t.anio = 2022
      AND f.departamento_key <> 0
),
_censo AS (
    SELECT departamento_key, poblacion_total::numeric AS poblacion_censo_2022
    FROM dw.fact_censo_depto
    WHERE departamento_key <> 0
)
SELECT
    d.departamento_key,
    d.departamento,
    d.provincia,
    p.poblacion_proyectada_2022,
    c.poblacion_censo_2022,
    100 * (p.poblacion_proyectada_2022 / NULLIF(c.poblacion_censo_2022, 0) - 1) AS diferencia_pct,
    ABS(100 * (p.poblacion_proyectada_2022 / NULLIF(c.poblacion_censo_2022, 0) - 1)) > 10 AS diferencia_mayor_10
FROM _proyeccion p
JOIN _censo c ON c.departamento_key = p.departamento_key
JOIN dw.dim_departamento d ON d.departamento_key = p.departamento_key;

CREATE OR REPLACE VIEW mart.v_hallazgo_desocupacion AS
WITH _base AS (
    SELECT
        c.departamento_key,
        d.departamento,
        d.provincia,
        c.desocupados::numeric / NULLIF(c.activos, 0) AS tasa_desocupacion,
        p.puntaje_vivienda,
        p.puntaje_educacion,
        p.puntaje_trabajo
    FROM dw.fact_censo_depto c
    JOIN dw.dim_departamento d ON d.departamento_key = c.departamento_key
    JOIN mart.v_puntaje_dimension p ON p.departamento_key = c.departamento_key
    WHERE c.departamento_key <> 0
),
_ranking AS (
    SELECT b.*, RANK() OVER (ORDER BY b.tasa_desocupacion DESC) AS ranking_desocupacion
    FROM _base b
),
_correlaciones AS (
    SELECT
        CORR(tasa_desocupacion, puntaje_vivienda) AS correlacion_vivienda,
        CORR(tasa_desocupacion, puntaje_educacion) AS correlacion_educacion,
        CORR(tasa_desocupacion, puntaje_trabajo) AS correlacion_trabajo
    FROM _base
)
SELECT r.*, c.correlacion_vivienda, c.correlacion_educacion, c.correlacion_trabajo
FROM _ranking r
CROSS JOIN _correlaciones c;

CREATE OR REPLACE VIEW mart.v_serie_poblacion AS
SELECT
    f.departamento_key,
    d.departamento,
    d.provincia,
    t.anio,
    f.poblacion_proyectada
FROM dw.fact_poblacion_depto f
JOIN dw.dim_departamento d ON d.departamento_key = f.departamento_key
JOIN dw.dim_tiempo t ON t.tiempo_key = f.tiempo_key
WHERE f.departamento_key <> 0;

CREATE OR REPLACE VIEW mart.v_piramide AS
SELECT
    f.departamento_key,
    d.departamento,
    d.provincia,
    s.codigo AS sexo_codigo,
    s.sexo,
    g.codigo AS grupo_codigo,
    g.grupo,
    g.orden,
    CASE WHEN s.codigo = 'V' THEN -f.poblacion ELSE f.poblacion END AS poblacion
FROM dw.fact_estructura_poblacion f
JOIN dw.dim_departamento d ON d.departamento_key = f.departamento_key
JOIN dw.dim_sexo s ON s.sexo_key = f.sexo_key
JOIN dw.dim_grupo_edad g ON g.grupo_edad_key = f.grupo_edad_key
WHERE f.departamento_key <> 0;

CREATE OR REPLACE VIEW mart.v_ficha_departamento AS
WITH _perfiles AS (
    SELECT
        departamento_key,
        MAX(puntaje_vivienda) AS puntaje_vivienda,
        MAX(puntaje_educacion) AS puntaje_educacion,
        MAX(puntaje_trabajo) AS puntaje_trabajo,
        MAX(indice) FILTER (WHERE perfil = 'Equilibrado') AS indice_equilibrado,
        MAX(ranking) FILTER (WHERE perfil = 'Equilibrado') AS ranking_equilibrado,
        MAX(ranking) FILTER (WHERE perfil = 'Social') AS ranking_social,
        MAX(ranking) FILTER (WHERE perfil = 'Laboral') AS ranking_laboral,
        MAX(ranking) FILTER (WHERE perfil = 'Capital humano') AS ranking_capital_humano
    FROM mart.v_indice_perfil
    GROUP BY departamento_key
),
_indicadores AS (
    SELECT
        departamento_key,
        MAX(valor) FILTER (WHERE codigo = 'CTX_NBI') AS nbi,
        MAX(valor) FILTER (WHERE codigo = 'CTX_70_MAS') AS pct_70_mas,
        MAX(valor) FILTER (WHERE codigo = 'TRA_DESOCUPACION') AS tasa_desocupacion
    FROM mart.v_indicador_depto
    GROUP BY departamento_key
)
SELECT
    d.departamento_key,
    d.departamento,
    d.provincia,
    d.region,
    d.latitud,
    d.longitud,
    p.puntaje_vivienda,
    p.puntaje_educacion,
    p.puntaje_trabajo,
    p.indice_equilibrado,
    p.ranking_equilibrado,
    p.ranking_social,
    p.ranking_laboral,
    p.ranking_capital_humano,
    100 * i.nbi AS nbi_pct,
    100 * i.pct_70_mas AS pct_70_mas,
    100 * i.tasa_desocupacion AS tasa_desocupacion_pct,
    q.poblacion_2010,
    q.poblacion_2025,
    q.variacion_pct,
    q.tasa_anual_pct,
    q.clasificacion AS tendencia_poblacional,
    q.crecimiento_heredado
FROM dw.dim_departamento d
JOIN _perfiles p ON p.departamento_key = d.departamento_key
JOIN _indicadores i ON i.departamento_key = d.departamento_key
JOIN mart.v_q6_tendencia_poblacional q ON q.departamento_key = d.departamento_key
WHERE d.departamento_key <> 0;
