# Registro de decisiones

Decisiones tomadas después de la propuesta aprobada. Cada una figura con su motivo, para poder defenderla en la presentación.

## Datos y alcance

| Fecha | Tema | Decisión | Motivo |
| --- | --- | --- | --- |
| 1/12 | API del INDEC | Se descarta. La reemplaza `ProyeccionesDepartamento_2010-2025` | El token nunca llegó |
| 1/12 | Formato de entrada | Shapefiles: se lee el `.dbf` con el paso XBase input de PDI | Así vienen los datos; las coordenadas ya están como columnas |
| 1/12 | Infraestructura | Todo local: Docker (PostgreSQL 16 + Grafana 11) y PDI instalado | Dos Mac y una Windows; Docker iguala los entornos |
| 1/12 | Códigos de departamento | Tabla de equivalencias 2022 → 2010 (20 filas) | CABA, Chascomús/Lezama y Tierra del Fuego cambiaron de código |
| 1/12 | D1: NBI | Fuera del índice; se usa como contexto (P3, P4 y ficha) | Ya contiene hacinamiento y asistencia escolar: se contaría dos veces |
| 1/12 | D2: Desocupación | Fuera del índice; se documenta como hallazgo | Se correlaciona poco con el resto y es más alta en zonas urbanas educadas |
| 1/12 | D3: Sexo | Tabla de hechos de estructura poblacional (departamento × sexo × grupo de edad) | Permite pirámides por departamento |
| 1/12 | D4: Normalización | Puntaje z sin ponderar por población: cada departamento cuenta igual | Si no, el conurbano domina la media |
| 1/12 | Pregunta 3 | Reformulada: tasa de crecimiento anual 2010-2025 (proyecciones) por quintil de NBI | Sin API no hay proyección 2035 |
| 1/12 | Pregunta 6 | Recuperada con las proyecciones 2010-2025 | Los datos lo permiten |
| 2/12 | D5: Carga de dimensiones | SCD Tipo 2 con el paso *Dimension lookup/update* (Búsqueda/Actualización en dimensión). Ver la sección de abajo | Corrección de la cátedra en la Práctica 4 |

## Fase 0 — confirmada el 2/12

**Indicadores** (signo +1 = un valor alto es bueno; −1 = un valor alto es malo):

| Código | Indicador | Dimensión | Signo | En el índice |
| --- | --- | --- | --- | --- |
| VIV_HACINAMIENTO | % hogares con hacinamiento | Vivienda | −1 | Sí |
| VIV_SIN_AGUA_RED | % hogares sin agua de red | Vivienda | −1 | Sí |
| VIV_SIN_CLOACA | % hogares sin cloaca | Vivienda | −1 | Sí |
| VIV_SIN_AGUA_VIVIENDA | % hogares sin agua dentro de la vivienda | Vivienda | −1 | No (opcional) |
| VIV_SIN_DESCARGA | % hogares con inodoro sin descarga | Vivienda | −1 | No (opcional) |
| EDU_SECUNDARIO | % de 18+ con secundario completo o más | Educación | +1 | Sí |
| EDU_UNIVERSITARIO | % de 18+ con universitario completo | Educación | +1 | Sí |
| EDU_SIN_INSTRUCCION | % de 18+ sin instrucción | Educación | −1 | Sí |
| EDU_ASISTENCIA_13_17 | % de 13 a 17 que asiste a la escuela | Educación | +1 | Sí |
| EDU_COMPUTADORA | % hogares con computadora | Educación | +1 | Sí |
| TRA_EMPLEO | Tasa de empleo (ocupados / población de 14+) | Trabajo | +1 | Sí |
| TRA_SIN_COBERTURA | % población sin cobertura de salud | Trabajo | −1 | Sí |
| TRA_DESOCUPACION | Tasa de desocupación | Trabajo | −1 | No (hallazgo, D2) |
| CTX_NBI | % hogares con NBI | Contexto | −1 | No (contexto, D1) |
| CTX_70_MAS | % población de 70 años y más | Contexto | — | No (P5) |

**Perfiles de ponderación:**

| Perfil | Vivienda | Educación | Trabajo |
| --- | --- | --- | --- |
| Equilibrado | 0,3333 | 0,3333 | 0,3334 |
| Social | 0,50 | 0,30 | 0,20 |
| Laboral | 0,20 | 0,30 | 0,50 |
| Capital humano | 0,20 | 0,50 | 0,30 |

**Umbrales de la pregunta 6** (tasa anual 2010-2025): decrece menos de 0%; estable de 0 a 0,5%; crece más de 0,5%.

## D5 — Carga de dimensiones con SCD Tipo 2 (2/12)

En la Práctica 4 la cátedra observó que cargar las dimensiones con Table output sobre una clave autoincremental las renumera en cada corrida, duplica la clave de origen y no permite manejar SCD; que los hechos deben buscar las claves por vigencia; y que hace falta un miembro "Desconocido" con valor por defecto en los lookups. El plan original de este trabajo repetía el primer punto (`DROP SCHEMA dw` en cada corrida y Table output en las dimensiones), así que se corrige con el mismo criterio que la Práctica 4 aprobada:

- **DDL:** `sql/02_dw.sql` ya no borra `dw`; crea solo lo que falta. Las dimensiones (salvo `dim_tiempo`) tienen `version`, `fecha_desde` y `fecha_hasta`, clave subrogada `serial` y unicidad por clave natural + `fecha_desde`. La fila 0 "Desconocido" la inserta el script.
- **Dimensiones:** se cargan con *Dimension lookup/update* en modo Tipo 2 (campos con *Insert*), con `fecha_carga` tomada de *Get System Info*. `dim_tiempo` es generada y estática: *Insert/Update*.
- **Hechos:** se vacían en cada corrida (`sql/02b_vaciar_hechos.sql`) y buscan las claves con *Dimension lookup/update* en modo solo lectura, por clave natural y fecha del hecho (Censo: 18/05/2022; proyecciones: 1/7 de cada año). Si no encuentran versión vigente, devuelven 0.
- **Vistas:** cuando leen una dimensión sola (perfiles, indicadores, listas de Grafana), filtran la versión vigente (`fecha_hasta >= '9999-12-31'`).
- **Reinicio manual:** `sql/90_reset_dw.sql` borra `dw` y `mart` para empezar de cero; no forma parte del job.

## Forma de trabajo

| Fecha | Decisión |
| --- | --- |
| 2/12 | El agente de IA escribe los archivos; una persona revisa y hace los commits y el push al cerrar cada fase. |
| 2/12 | Al terminar cada fase, el agente entrega una guía de pruebas paso a paso. La fase se cierra y se hace el push solo cuando todas las pruebas pasan. |

## Fase 7 — control a ojo (5/12)

Se contrastaron los resultados de `dw.fact_censo_depto` con los cuadros del Censo 2022 del INDEC para tres unidades geográficas. La población coincide exactamente; el porcentaje de hogares con NBI coincide en orden de magnitud y redondeo con la publicación consultada.

| Unidad | Población PDI | Hogares | Hogares con NBI | NBI PDI |
| --- | ---: | ---: | ---: | ---: |
| La Plata | 756.074 | 298.336 | 20.882 | 7,00% |
| Comuna 13 (CABA) | 262.330 | 127.241 | 1.982 | 1,56% |
| General Pueyrredón | 660.569 | 259.623 | 9.099 | 3,50% |

Fuente de contraste: [Censo 2022 — condiciones habitacionales, INDEC](https://biblioteca.indec.gob.ar/bases/minde/1c2022_4.pdf), [cuadros de NBI 2022 de la Dirección Provincial de Estadística](https://anuario2024.estadistica.ec.gba.gov.ar/wp-content/uploads/2025/12/NBI-5.pdf) y [REDATAM Censo 2022](https://redatam.indec.gob.ar/binarg/RpWebStats.exe/CmdSet?BASE=CPV2022&ITEM=PROGVIVPART&lang=ESP).
