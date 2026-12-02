-- =====================================================================
-- 01_staging.sql — Tablas de staging (esquema stg)
-- Observatorio de Perfiles Territoriales · TABI 2026 · Grupo 10
--
-- Borra y vuelve a crear las tablas: la carga es completa en cada corrida.
-- Los nombres de columna son los del .dbf en minúscula, salvo los campos
-- geográficos, que se renombran. El significado de cada columna está en
-- docs/diccionario_datos.md: varios nombres dicen lo contrario de lo que
-- miden (h_agua_red, h_agua_viv, h_cloaca y h_cadena son CARENCIAS).
-- La interpretación se aplica recién al cargar los hechos (Fase 5).
-- =====================================================================

DROP TABLE IF EXISTS stg.personas_radio;
DROP TABLE IF EXISTS stg.hogares_radio;
DROP TABLE IF EXISTS stg.empleo_radio;
DROP TABLE IF EXISTS stg.proyeccion_depto_anio;
DROP TABLE IF EXISTS stg.ref_equivalencias;
DROP TABLE IF EXISTS stg.ref_regiones;

-- ---------------------------------------------------------------------
-- IndicadoresPersonas_2022.dbf — una fila por radio censal (66.422)
-- ---------------------------------------------------------------------
CREATE TABLE stg.personas_radio (
    redcode         varchar(9)  PRIMARY KEY,   -- REDCODE: provincia(2)+depto(3)+fracción(2)+radio(2)
    cod_provincia   varchar(2)  NOT NULL,      -- CODPROV
    provincia       text        NOT NULL,      -- PROV
    cod_depto       varchar(5)  NOT NULL,      -- CODDPTO (codificación 2022)
    departamento    text        NOT NULL,      -- DPTO
    latitud         numeric(11,7),             -- RADIOS_LAT
    longitud        numeric(11,7),             -- RADIOS_LON
    superficie_km2  numeric(16,6),             -- RADIOS_SUP
    p_total         integer,
    m_total         integer,
    v_total         integer,
    p_a17           integer,                   -- 0 a 17 años
    p_18a           integer,                   -- 18 años y más
    p_13a17         integer,
    p_70a           integer,
    m_0a3 integer, m_4a5 integer, m_6a12 integer, m_13a17 integer,
    m_18a29 integer, m_30a54 integer, m_55a69 integer, m_70a integer,
    v_0a3 integer, v_4a5 integer, v_6a12 integer, v_13a17 integer,
    v_18a29 integer, v_30a54 integer, v_55a69 integer, v_70a integer,
    p18a_sin_i      integer,                   -- 18+ sin instrucción
    p18a_secun      integer,                   -- 18+ secundario completo o más
    p18a_unive      integer,                   -- 18+ universitario completo
    p1317_asis      integer,                   -- 13 a 17 que asisten
    p_cobertur      integer,                   -- con obra social o prepaga
    p_cobert_1      integer,                   -- solo programas estatales
    p_cobert_2      integer                    -- sin cobertura de salud
);
CREATE INDEX ix_stg_personas_depto ON stg.personas_radio (cod_depto);

-- ---------------------------------------------------------------------
-- IndicadoresHogares_2022.dbf — una fila por radio censal (66.422)
-- ---------------------------------------------------------------------
CREATE TABLE stg.hogares_radio (
    redcode         varchar(9)  PRIMARY KEY,
    cod_depto       varchar(5)  NOT NULL,
    h_total         integer,
    h_nbi           integer,                   -- con NBI
    h_hacinami      integer,                   -- con hacinamiento
    h_agua_red      integer,                   -- SIN agua de red (carencia)
    h_agua_viv      integer,                   -- SIN agua dentro de la vivienda (carencia)
    h_cloaca        integer,                   -- SIN cloaca (carencia)
    h_cadena        integer,                   -- inodoro SIN descarga (carencia)
    h_computad      integer                    -- con computadora
);
CREATE INDEX ix_stg_hogares_depto ON stg.hogares_radio (cod_depto);

-- ---------------------------------------------------------------------
-- Censo2022.dbf (empleo, población de 14 años y más) — 66.422 filas
-- Usar CODDPTO y REDCODE (texto); DPTO y PROV de este archivo son números sin ceros.
-- ---------------------------------------------------------------------
CREATE TABLE stg.empleo_radio (
    redcode         varchar(9)  PRIMARY KEY,
    cod_depto       varchar(5)  NOT NULL,
    total_pobl      integer,                   -- población de 14 años y más
    activos         integer,
    ocupados        integer,
    desocupado      integer,
    inactivos       integer
);
CREATE INDEX ix_stg_empleo_depto ON stg.empleo_radio (cod_depto);

-- ---------------------------------------------------------------------
-- ProyeccionesDepartamento_2010-2025.dbf, en formato largo
-- (525 departamentos × 16 años = 8.400 filas; Row Normaliser en PDI)
-- ---------------------------------------------------------------------
CREATE TABLE stg.proyeccion_depto_anio (
    cod_depto_2010  varchar(5)  NOT NULL,      -- CODDPTO (codificación 2010)
    departamento    text,                      -- DEPARTAMEN
    provincia       text,                      -- PROVINCIA
    anio            integer     NOT NULL,
    poblacion       integer,
    PRIMARY KEY (cod_depto_2010, anio)
);

-- ---------------------------------------------------------------------
-- Copias de los CSV de data/ref/ para usarlos en joins SQL
-- ---------------------------------------------------------------------
CREATE TABLE stg.ref_equivalencias (
    cod_depto_2022  varchar(5)  PRIMARY KEY,
    cod_depto_2010  varchar(5)  NOT NULL,
    tipo_cambio     text        NOT NULL      -- Recodificación CABA, División, Recodificación
);

CREATE TABLE stg.ref_regiones (
    cod_provincia   varchar(2)  PRIMARY KEY,
    provincia       text        NOT NULL,
    region          text        NOT NULL
);
