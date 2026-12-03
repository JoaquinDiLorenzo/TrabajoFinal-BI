# Observatorio de Perfiles Territoriales

Trabajo final de **Tecnologías Aplicadas para Business Intelligence** (UNLP, Facultad de Informática, 2026) — Grupo 10: Federico Kesselman, Mayerly Sinion y Joaquín Di Lorenzo.

Data Warehouse en PostgreSQL, cargado con Pentaho Data Integration (PDI), que integra el Censo 2022 y las proyecciones de población 2010-2025 del INDEC para calcular un índice de condiciones de vida de los 527 departamentos de Argentina. El resultado se muestra en Grafana, donde el usuario elige cuánto pesa cada dimensión (vivienda, educación, trabajo) y ve cómo cambian el ranking y el mapa.

> **Estado (3/12):** fases 0 a 3 cerradas (entorno, DDL con SCD Tipo 2 y carga de staging con PDI). Fase 4 en curso: `dim_tiempo` y `dim_referencia` listas; faltan `dim_departamento` y el job `carga_dimensiones` (detalle en el roadmap). El plan completo, fase por fase, está en [`docs/roadmap.md`](docs/roadmap.md).

## Cómo levantar el proyecto

**Leé [`SETUP.md`](SETUP.md).** Tiene la guía paso a paso para dejar funcionando PostgreSQL, Grafana y Spoon (PDI) en tu máquina, con lo que hay que ver en cada paso y cómo resolver los problemas conocidos.

En resumen: Docker Desktop + `docker compose up -d` para la base y Grafana, los `.dbf` del INDEC copiados en `data/raw/`, y Spoon configurado con las variables de `kettle.properties` y la conexión `dw`.

## Estructura

```
├── docker-compose.yml        PostgreSQL 16 + Grafana 11
├── .env.example              puertos y contraseñas locales
├── docker/initdb/            usuario de solo lectura para Grafana
├── data/
│   ├── raw/                  los 4 .dbf del INDEC (no se versionan)
│   └── ref/                  CSV de referencia (Fase 2)
├── sql/                      DDL, vistas del índice y validaciones (fases 2, 6 y 7)
├── etl/
│   ├── main.kjb              job principal (Fase 5)
│   ├── jobs/                 carga_staging, carga_dimensiones, carga_hechos
│   └── transformations/      stg/ y dw/
├── grafana/
│   ├── provisioning/         fuente de datos y carga de tableros
│   └── dashboards/           tableros en JSON (Fase 8)
├── scripts/                  run_etl.sh y run_etl.bat (Fase 5)
└── docs/                     propuesta, roadmap, diccionario, decisiones
```

## Documentación

- [`docs/propuesta_trabajo_final.pdf`](docs/propuesta_trabajo_final.pdf): propuesta aprobada.
- [`docs/roadmap.md`](docs/roadmap.md): plan de implementación con los pasos manuales y de agente, y los criterios de "Hecho cuando".
- [`docs/diccionario_datos.md`](docs/diccionario_datos.md): significado verificado de cada columna. **Varios nombres dicen lo contrario de lo que miden** (por ejemplo, `H_AGUA_RED` cuenta hogares *sin* agua de red).
- [`docs/decisiones.md`](docs/decisiones.md): decisiones tomadas después de la propuesta.

## Fuentes

Instituto Nacional de Estadística y Censos (INDEC): Censo Nacional de Población, Hogares y Viviendas 2022 (indicadores por radio censal) y proyecciones de población por departamento 2010-2025.
