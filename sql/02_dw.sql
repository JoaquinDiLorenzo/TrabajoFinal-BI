-- =====================================================================
-- 02_dw.sql — Data Warehouse (esquema dw) y capa de presentación (mart)
-- Observatorio de Perfiles Territoriales · TABI 2026 · Grupo 10
--
-- Estrategia de carga (corrección de la Práctica 4):
--   * Las tablas de dw se crean UNA vez y NO se borran entre corridas.
--     Este script es idempotente: solo crea lo que falta.
--   * Las dimensiones son SCD Tipo 2 y las carga el paso de PDI
--     "Dimension lookup/update" (Búsqueda/Actualización en dimensión):
--     columnas version, fecha_desde y fecha_hasta. Si un atributo cambia,
--     PDI cierra la versión vigente y agrega una nueva; si no cambia, no
--     inserta nada. Las claves subrogadas no se renumeran nunca.
--     Excepción: dim_tiempo es generada y estática (Insert/Update, clave = año).
--   * Cada dimensión tiene su miembro "Desconocido" en la clave 0, que se
--     inserta acá (PDI lo detecta y no lo vuelve a crear).
--   * Los hechos se vacían en cada corrida (sql/02b_vaciar_hechos.sql) y se
--     recargan buscando las claves con "Dimension lookup/update" en modo
--     solo lectura, por clave natural y fecha del hecho (vigencia).
--   * El esquema mart (solo vistas) sí se recrea en cada corrida:
--     las vistas no tienen datos propios.
--
-- Para borrar TODO y empezar de cero (por ejemplo, si cambia este DDL),
-- correr antes sql/90_reset_dw.sql.
-- En PDI: entrada SQL con "Send SQL as single statement" tildado.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS dw;
COMMENT ON SCHEMA dw IS 'Data Warehouse: dimensiones (SCD Tipo 2) y hechos (modelo dimensional de Kimball).';

DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;
COMMENT ON SCHEMA mart IS 'Capa de presentación: vistas del índice y de las preguntas. Es lo único que lee Grafana.';

-- =====================================================================
-- DIMENSIONES
-- Columnas SCD Tipo 2 que administra PDI (Dimension lookup/update):
--   version      1, 2, 3… por clave natural
--   fecha_desde  inicio de vigencia (la primera versión arranca en 1900-01-01)
--   fecha_hasta  fin de vigencia (9999-12-31 = versión vigente)
-- La clave subrogada es SERIAL: PDI la genera con "Use auto increment field".
-- =====================================================================

-- Dimensión conformada: la comparten las tres tablas de hechos.
CREATE TABLE IF NOT EXISTS dw.dim_departamento (
    departamento_key     serial PRIMARY KEY,
    cod_depto            varchar(5)  NOT NULL,          -- clave natural, código INDEC 2022
    departamento         text        NOT NULL,
    cod_provincia        varchar(2)  NOT NULL,
    provincia            text        NOT NULL,
    region               text        NOT NULL,
    cod_depto_2010       varchar(5)  NOT NULL,          -- para cruzar con las proyecciones
    tipo_cambio_codigo   text        NOT NULL,          -- Sin cambio, Recodificación CABA, División, Recodificación
    crecimiento_heredado text        NOT NULL,          -- Sí / No
    latitud              numeric(11,7),                 -- ponderada por población
    longitud             numeric(11,7),
    superficie_km2       numeric(16,6),
    cantidad_radios      integer,
    rango_poblacion      text        NOT NULL,          -- Menos de 10 mil, 10 a 50 mil, 50 a 200 mil, Más de 200 mil
    version              integer     NOT NULL DEFAULT 1,
    fecha_desde          timestamp   NOT NULL DEFAULT '1900-01-01',
    fecha_hasta          timestamp   NOT NULL DEFAULT '9999-12-31',
    CONSTRAINT uq_dim_departamento_version UNIQUE (cod_depto, fecha_desde),
    CONSTRAINT ck_dim_depto_heredado CHECK (crecimiento_heredado IN ('Sí', 'No'))
);
COMMENT ON TABLE  dw.dim_departamento IS 'Un departamento (o comuna de CABA) según la codificación del Censo 2022. Dimensión conformada, SCD Tipo 2.';
COMMENT ON COLUMN dw.dim_departamento.cod_depto_2010 IS 'Código 2010 equivalente (tabla data/ref/equivalencias_codigos.csv).';
COMMENT ON COLUMN dw.dim_departamento.crecimiento_heredado IS 'Sí cuando el departamento surgió de una división y su crecimiento proyectado es el del departamento 2010 completo.';
CREATE INDEX IF NOT EXISTS ix_dim_departamento_vigencia ON dw.dim_departamento (cod_depto, fecha_desde, fecha_hasta);

INSERT INTO dw.dim_departamento
    (departamento_key, cod_depto, departamento, cod_provincia, provincia, region,
     cod_depto_2010, tipo_cambio_codigo, crecimiento_heredado, cantidad_radios, rango_poblacion)
VALUES
    (0, '00000', 'Desconocido', '00', 'Desconocido', 'Desconocido',
     '00000', 'Desconocido', 'No', 0, 'Desconocido')
ON CONFLICT DO NOTHING;

-- Dimensión conformada, generada y estática: no es SCD. La clave es el año
-- (sin clave subrogada, como recomienda Kimball para fechas). Se carga con Insert/Update.
CREATE TABLE IF NOT EXISTS dw.dim_tiempo (
    tiempo_key      integer PRIMARY KEY,                -- = anio; 0 = Desconocido
    anio            integer,
    es_anio_censal  text NOT NULL,                      -- Sí / No
    quinquenio      text NOT NULL                       -- 2010-2014, 2015-2019, 2020-2024, 2025-2029
);
COMMENT ON TABLE dw.dim_tiempo IS 'Un año entre 2010 y 2025. La clave es el propio año. Generada: no lleva historia.';
INSERT INTO dw.dim_tiempo VALUES (0, NULL, 'Desconocido', 'Desconocido')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS dw.dim_sexo (
    sexo_key     serial PRIMARY KEY,
    codigo       varchar(1) NOT NULL,                   -- M / V
    sexo         text       NOT NULL,
    version      integer    NOT NULL DEFAULT 1,
    fecha_desde  timestamp  NOT NULL DEFAULT '1900-01-01',
    fecha_hasta  timestamp  NOT NULL DEFAULT '9999-12-31',
    CONSTRAINT uq_dim_sexo_version UNIQUE (codigo, fecha_desde)
);
INSERT INTO dw.dim_sexo (sexo_key, codigo, sexo) VALUES (0, '?', 'Desconocido')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS dw.dim_grupo_edad (
    grupo_edad_key  serial PRIMARY KEY,
    codigo          varchar(5) NOT NULL,                -- 0A3, 4A5, … 70A (sufijo de las columnas M_/V_ del .dbf)
    grupo           text       NOT NULL,
    edad_min        integer,
    edad_max        integer,                            -- vacío en 70 años y más
    gran_grupo      text       NOT NULL,
    orden           integer    NOT NULL,
    version         integer    NOT NULL DEFAULT 1,
    fecha_desde     timestamp  NOT NULL DEFAULT '1900-01-01',
    fecha_hasta     timestamp  NOT NULL DEFAULT '9999-12-31',
    CONSTRAINT uq_dim_grupo_edad_version UNIQUE (codigo, fecha_desde)
);
INSERT INTO dw.dim_grupo_edad (grupo_edad_key, codigo, grupo, gran_grupo, orden)
VALUES (0, '?', 'Desconocido', 'Desconocido', 0)
ON CONFLICT DO NOTHING;

-- Auxiliar: la usan las vistas del índice (mart), no las tablas de hechos.
CREATE TABLE IF NOT EXISTS dw.dim_indicador (
    indicador_key   serial PRIMARY KEY,
    codigo          text     NOT NULL,
    nombre          text     NOT NULL,
    dimension       text     NOT NULL,                  -- Vivienda, Educación, Trabajo, Contexto
    sentido         smallint NOT NULL,                  -- 1: alto es bueno; -1: alto es malo; 0: neutro
    en_indice       text     NOT NULL,                  -- Sí / No
    numerador       text,                               -- columna de dw.fact_censo_depto
    denominador     text,
    descripcion     text,
    version         integer   NOT NULL DEFAULT 1,
    fecha_desde     timestamp NOT NULL DEFAULT '1900-01-01',
    fecha_hasta     timestamp NOT NULL DEFAULT '9999-12-31',
    CONSTRAINT uq_dim_indicador_version UNIQUE (codigo, fecha_desde),
    CONSTRAINT ck_dim_indicador_sentido   CHECK (sentido IN (-1, 0, 1)),
    CONSTRAINT ck_dim_indicador_en_indice CHECK (en_indice IN ('Sí', 'No'))
);
INSERT INTO dw.dim_indicador (indicador_key, codigo, nombre, dimension, sentido, en_indice)
VALUES (0, '?', 'Desconocido', 'Desconocido', 0, 'No')
ON CONFLICT DO NOTHING;

-- Auxiliar: un perfil de ponderación por fila (selector de Grafana).
-- Con SCD Tipo 2, si se cambia un peso en data/ref/perfiles.csv queda la versión anterior.
CREATE TABLE IF NOT EXISTS dw.dim_perfil_ponderacion (
    perfil_key      serial PRIMARY KEY,
    perfil          text NOT NULL,
    descripcion     text,
    peso_vivienda   numeric(5,4),
    peso_educacion  numeric(5,4),
    peso_trabajo    numeric(5,4),
    orden           integer   NOT NULL,
    version         integer   NOT NULL DEFAULT 1,
    fecha_desde     timestamp NOT NULL DEFAULT '1900-01-01',
    fecha_hasta     timestamp NOT NULL DEFAULT '9999-12-31',
    CONSTRAINT uq_dim_perfil_version UNIQUE (perfil, fecha_desde),
    CONSTRAINT ck_perfil_pesos_suman_1 CHECK (
        perfil_key = 0
        OR abs(peso_vivienda + peso_educacion + peso_trabajo - 1) <= 0.001
    )
);
INSERT INTO dw.dim_perfil_ponderacion (perfil_key, perfil, descripcion, orden)
VALUES (0, 'Desconocido', 'Fila técnica', 0)
ON CONFLICT DO NOTHING;

-- La fila 0 se insertó con su clave explícita: se acomodan las secuencias
-- para que el próximo valor que entregue la base no choque con ella.
SELECT setval(pg_get_serial_sequence('dw.dim_departamento', 'departamento_key'), GREATEST(MAX(departamento_key), 1), MAX(departamento_key) >= 1) FROM dw.dim_departamento;
SELECT setval(pg_get_serial_sequence('dw.dim_sexo', 'sexo_key'), GREATEST(MAX(sexo_key), 1), MAX(sexo_key) >= 1) FROM dw.dim_sexo;
SELECT setval(pg_get_serial_sequence('dw.dim_grupo_edad', 'grupo_edad_key'), GREATEST(MAX(grupo_edad_key), 1), MAX(grupo_edad_key) >= 1) FROM dw.dim_grupo_edad;
SELECT setval(pg_get_serial_sequence('dw.dim_indicador', 'indicador_key'), GREATEST(MAX(indicador_key), 1), MAX(indicador_key) >= 1) FROM dw.dim_indicador;
SELECT setval(pg_get_serial_sequence('dw.dim_perfil_ponderacion', 'perfil_key'), GREATEST(MAX(perfil_key), 1), MAX(perfil_key) >= 1) FROM dw.dim_perfil_ponderacion;

-- =====================================================================
-- HECHOS (solo conteos aditivos; los porcentajes se calculan en mart)
-- Se vacían en cada corrida con sql/02b_vaciar_hechos.sql.
-- =====================================================================

-- Grano: departamento × año censal (2022).
CREATE TABLE IF NOT EXISTS dw.fact_censo_depto (
    departamento_key              integer NOT NULL REFERENCES dw.dim_departamento,
    tiempo_key                    integer NOT NULL REFERENCES dw.dim_tiempo,
    -- Personas
    poblacion_total               integer NOT NULL,
    poblacion_mujeres             integer NOT NULL,
    poblacion_varones             integer NOT NULL,
    poblacion_0_17                integer NOT NULL,
    poblacion_18_mas              integer NOT NULL,
    poblacion_13_17               integer NOT NULL,
    poblacion_70_mas              integer NOT NULL,
    pob18_sin_instruccion         integer NOT NULL,
    pob18_secundario_completo     integer NOT NULL,
    pob18_universitario_completo  integer NOT NULL,
    pob13_17_asiste               integer NOT NULL,
    pob_con_obra_social           integer NOT NULL,
    pob_solo_cobertura_estatal    integer NOT NULL,
    pob_sin_cobertura             integer NOT NULL,
    -- Hogares
    hogares_total                 integer NOT NULL,
    hogares_nbi                   integer NOT NULL,
    hogares_hacinamiento          integer NOT NULL,
    hogares_sin_agua_red          integer NOT NULL,
    hogares_sin_agua_vivienda     integer NOT NULL,
    hogares_sin_cloaca            integer NOT NULL,
    hogares_sin_descarga          integer NOT NULL,
    hogares_con_computadora       integer NOT NULL,
    -- Trabajo (población de 14 años y más)
    pob_14_mas                    integer NOT NULL,
    activos                       integer NOT NULL,
    ocupados                      integer NOT NULL,
    desocupados                   integer NOT NULL,
    inactivos                     integer NOT NULL,
    PRIMARY KEY (departamento_key, tiempo_key)
);
COMMENT ON TABLE dw.fact_censo_depto IS 'Grano: departamento × año censal. Conteos del Censo 2022 agregados desde los radios.';
CREATE INDEX IF NOT EXISTS ix_fact_censo_tiempo ON dw.fact_censo_depto (tiempo_key);

-- Grano: departamento × año (2010 a 2025). Hechos asignados en los departamentos divididos.
CREATE TABLE IF NOT EXISTS dw.fact_poblacion_depto (
    departamento_key      integer NOT NULL REFERENCES dw.dim_departamento,
    tiempo_key            integer NOT NULL REFERENCES dw.dim_tiempo,
    poblacion_proyectada  numeric(14,4) NOT NULL,
    factor_asignacion     numeric(10,8) NOT NULL,       -- 1 salvo en departamentos divididos
    PRIMARY KEY (departamento_key, tiempo_key)
);
COMMENT ON TABLE dw.fact_poblacion_depto IS 'Grano: departamento × año. Proyección INDEC 2010-2025 repartida entre departamentos 2022 según su población censal.';
CREATE INDEX IF NOT EXISTS ix_fact_poblacion_tiempo ON dw.fact_poblacion_depto (tiempo_key);

-- Grano: departamento × año censal × sexo × grupo de edad.
CREATE TABLE IF NOT EXISTS dw.fact_estructura_poblacion (
    departamento_key  integer NOT NULL REFERENCES dw.dim_departamento,
    tiempo_key        integer NOT NULL REFERENCES dw.dim_tiempo,
    sexo_key          integer NOT NULL REFERENCES dw.dim_sexo,
    grupo_edad_key    integer NOT NULL REFERENCES dw.dim_grupo_edad,
    poblacion         integer NOT NULL,
    PRIMARY KEY (departamento_key, tiempo_key, sexo_key, grupo_edad_key)
);
COMMENT ON TABLE dw.fact_estructura_poblacion IS 'Grano: departamento × año censal × sexo × grupo de edad. Base de las pirámides de población.';
CREATE INDEX IF NOT EXISTS ix_fact_estructura_sexo  ON dw.fact_estructura_poblacion (sexo_key);
CREATE INDEX IF NOT EXISTS ix_fact_estructura_grupo ON dw.fact_estructura_poblacion (grupo_edad_key);

-- =====================================================================
-- PERMISOS: Grafana lee dw y mart, nunca escribe
-- =====================================================================
GRANT USAGE  ON SCHEMA dw, mart TO grafana_ro;
GRANT SELECT ON ALL TABLES IN SCHEMA dw, mart TO grafana_ro;
-- Para las vistas y tablas que se creen después en estos esquemas (Fase 6)
ALTER DEFAULT PRIVILEGES IN SCHEMA dw, mart GRANT SELECT ON TABLES TO grafana_ro;
