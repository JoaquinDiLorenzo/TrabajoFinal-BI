-- Fase 6: capa mart del índice de condiciones de vida.

CREATE OR REPLACE VIEW mart.v_indicador_depto AS
WITH _censo AS (
    SELECT *
    FROM dw.fact_censo_depto
    WHERE departamento_key <> 0
),
_largo AS (
    SELECT c.departamento_key, x.codigo, x.valor
    FROM _censo c
    CROSS JOIN LATERAL (VALUES
        ('VIV_HACINAMIENTO', c.hogares_hacinamiento::numeric / NULLIF(c.hogares_total, 0)),
        ('VIV_SIN_AGUA_RED', c.hogares_sin_agua_red::numeric / NULLIF(c.hogares_total, 0)),
        ('VIV_SIN_CLOACA', c.hogares_sin_cloaca::numeric / NULLIF(c.hogares_total, 0)),
        ('VIV_SIN_AGUA_VIVIENDA', c.hogares_sin_agua_vivienda::numeric / NULLIF(c.hogares_total, 0)),
        ('VIV_SIN_DESCARGA', c.hogares_sin_descarga::numeric / NULLIF(c.hogares_total, 0)),
        ('EDU_SECUNDARIO', c.pob18_secundario_completo::numeric / NULLIF(c.poblacion_18_mas, 0)),
        ('EDU_UNIVERSITARIO', c.pob18_universitario_completo::numeric / NULLIF(c.poblacion_18_mas, 0)),
        ('EDU_SIN_INSTRUCCION', c.pob18_sin_instruccion::numeric / NULLIF(c.poblacion_18_mas, 0)),
        ('EDU_ASISTENCIA_13_17', c.pob13_17_asiste::numeric / NULLIF(c.poblacion_13_17, 0)),
        ('EDU_COMPUTADORA', c.hogares_con_computadora::numeric / NULLIF(c.hogares_total, 0)),
        ('TRA_EMPLEO', c.ocupados::numeric / NULLIF(c.pob_14_mas, 0)),
        ('TRA_SIN_COBERTURA', c.pob_sin_cobertura::numeric / NULLIF(c.poblacion_total, 0)),
        ('TRA_DESOCUPACION', c.desocupados::numeric / NULLIF(c.activos, 0)),
        ('CTX_NBI', c.hogares_nbi::numeric / NULLIF(c.hogares_total, 0)),
        ('CTX_70_MAS', c.poblacion_70_mas::numeric / NULLIF(c.poblacion_total, 0))
    ) AS x(codigo, valor)
)
SELECT
    l.departamento_key,
    l.codigo,
    i.nombre,
    i.dimension,
    i.sentido,
    i.en_indice,
    l.valor,
    i.numerador,
    i.denominador,
    i.descripcion
FROM _largo l
JOIN dw.dim_indicador i
  ON i.codigo = l.codigo
 AND i.fecha_hasta >= TIMESTAMP '9999-12-31';

CREATE OR REPLACE VIEW mart.v_puntaje_indicador AS
WITH _estadisticas AS (
    SELECT
        v.*,
        AVG(v.valor) OVER (PARTITION BY v.codigo) AS media,
        STDDEV_SAMP(v.valor) OVER (PARTITION BY v.codigo) AS desvio
    FROM mart.v_indicador_depto v
)
SELECT
    departamento_key,
    codigo,
    nombre,
    dimension,
    sentido,
    en_indice,
    valor,
    sentido * (valor - media) / NULLIF(desvio, 0) AS puntaje_indicador
FROM _estadisticas;

CREATE OR REPLACE VIEW mart.v_puntaje_dimension AS
WITH _promedios AS (
    SELECT
        departamento_key,
        dimension,
        AVG(puntaje_indicador) AS promedio_dimension
    FROM mart.v_puntaje_indicador
    WHERE en_indice = 'Sí'
      AND dimension IN ('Vivienda', 'Educación', 'Trabajo')
    GROUP BY departamento_key, dimension
),
_estandarizados AS (
    SELECT
        p.*,
        (p.promedio_dimension - AVG(p.promedio_dimension) OVER (PARTITION BY p.dimension))
            / NULLIF(STDDEV_SAMP(p.promedio_dimension) OVER (PARTITION BY p.dimension), 0)
            AS puntaje_dimension
    FROM _promedios p
)
SELECT
    departamento_key,
    MAX(puntaje_dimension) FILTER (WHERE dimension = 'Vivienda') AS puntaje_vivienda,
    MAX(puntaje_dimension) FILTER (WHERE dimension = 'Educación') AS puntaje_educacion,
    MAX(puntaje_dimension) FILTER (WHERE dimension = 'Trabajo') AS puntaje_trabajo
FROM _estandarizados
GROUP BY departamento_key;

CREATE OR REPLACE VIEW mart.v_indice_perfil AS
WITH _puntajes AS (
    SELECT
        p.departamento_key,
        d.departamento,
        d.provincia,
        d.region,
        d.latitud,
        d.longitud,
        p.puntaje_vivienda,
        p.puntaje_educacion,
        p.puntaje_trabajo,
        f.perfil_key,
        f.perfil,
        f.orden,
        f.peso_vivienda,
        f.peso_educacion,
        f.peso_trabajo,
        f.peso_vivienda * p.puntaje_vivienda
          + f.peso_educacion * p.puntaje_educacion
          + f.peso_trabajo * p.puntaje_trabajo AS indice
    FROM mart.v_puntaje_dimension p
    JOIN dw.dim_departamento d ON d.departamento_key = p.departamento_key
    CROSS JOIN dw.dim_perfil_ponderacion f
    WHERE f.perfil_key <> 0
      AND f.fecha_hasta >= TIMESTAMP '9999-12-31'
),
_rankings AS (
    SELECT
        p.*,
        RANK() OVER (PARTITION BY p.perfil ORDER BY p.indice DESC) AS ranking,
        RANK() OVER (PARTITION BY p.perfil, p.provincia ORDER BY p.indice DESC) AS ranking_provincial,
        NTILE(5) OVER (PARTITION BY p.perfil ORDER BY p.indice) AS quintil
    FROM _puntajes p
)
SELECT *
FROM _rankings;

CREATE OR REPLACE VIEW mart.v_cambio_ranking AS
WITH _pivot AS (
    SELECT
        departamento_key,
        departamento,
        provincia,
        MAX(ranking) FILTER (WHERE perfil = 'Equilibrado') AS ranking_equilibrado,
        MAX(ranking) FILTER (WHERE perfil = 'Social') AS ranking_social,
        MAX(ranking) FILTER (WHERE perfil = 'Laboral') AS ranking_laboral,
        MAX(ranking) FILTER (WHERE perfil = 'Capital humano') AS ranking_capital_humano
    FROM mart.v_indice_perfil
    GROUP BY departamento_key, departamento, provincia
)
SELECT
    p.*,
    LEAST(p.ranking_equilibrado, p.ranking_social, p.ranking_laboral, p.ranking_capital_humano) AS mejor_ranking,
    GREATEST(p.ranking_equilibrado, p.ranking_social, p.ranking_laboral, p.ranking_capital_humano) AS peor_ranking,
    GREATEST(p.ranking_equilibrado, p.ranking_social, p.ranking_laboral, p.ranking_capital_humano)
      - LEAST(p.ranking_equilibrado, p.ranking_social, p.ranking_laboral, p.ranking_capital_humano) AS cambio_puestos
FROM _pivot p;
