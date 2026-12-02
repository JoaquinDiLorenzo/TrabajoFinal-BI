# Diccionario de datos — Observatorio de Perfiles Territoriales

Grupo 10 · TABI 2026 · Fuente: shapefiles INDEC (carpeta `indec/`), leídos desde el `.dbf` con el paso **XBase input** de PDI (codificación UTF-8).

**Cómo leer la columna "Confianza"**
- **Verificado**: el significado se comprobó con la aritmética de los datos (sumas que cierran en los 66.422 radios) o contra tasas oficiales conocidas.
- **Documentado**: sale del archivo de modelos del trabajo anterior (`demo.py`) y no hay nada en los datos que lo contradiga.
- **Deducido**: el nombre está truncado; el significado se infiere de magnitudes y relaciones entre columnas. Usar con nota al pie.
- **Corregido**: el comentario de `demo.py` está mal; acá va el significado que muestran los datos.

## Tablas que usamos

| Archivo | Nivel | Filas | Uso en el proyecto |
|---|---|---|---|
| `IndicadoresPersonas_2022` | radio censal (códigos 2022) | 66.422 | Estructura por sexo y edad, educación, cobertura de salud |
| `IndicadoresHogares_2022` | radio censal (códigos 2022) | 66.422 | Condiciones de la vivienda y del hogar, NBI |
| `Censo2022` | radio censal (códigos 2022) | 66.422 | Trabajo: actividad, empleo, desocupación |
| `ProyeccionesDepartamento_2010-2025` | departamento (códigos 2010) | 525 | Población anual 2010-2025 (reemplaza a la API) |

Las tres tablas del Censo 2022 se unen por `REDCODE` (código de radio, 9 dígitos), pero **no vienen en el mismo orden de filas**: siempre unir por clave. Las tres cubren 527 departamentos y 24 provincias, sin nulos ni negativos.

## Tablas que NO usamos

| Archivo | Motivo |
|---|---|
| `UsoTransporte_2022`, `EntornoUrbano_2022` | Fuera del alcance mínimo. Posible extensión (servicios del entorno: pavimento, alumbrado, transporte) |
| `EstratificacionRadios_2022` | Usa códigos de departamento 2010 y 52.374 radios: no es comparable 1 a 1 con las tablas 2022 |
| `Censo2010_AmpliadaPorRadio` | Reemplazado por las proyecciones (decisión del grupo) |
| `Departamentos_2010`, `Provincias_2010`, `Localidades_2010`, `BarriosCaba_2025` | Geometrías con códigos 2010. Las coordenadas de cada departamento se calculan desde los radios 2022 |

## Campos geográficos comunes (las tres tablas 2022)

| Campo | Significado | Confianza |
|---|---|---|
| `REDCODE` | Código de radio censal: provincia (2) + departamento (3) + fracción (2) + radio (2) | Verificado |
| `CODPROV` / `PROV` | Código y nombre de la provincia | Verificado |
| `CODDPTO` / `DPTO` | Código INDEC de 5 dígitos y nombre del departamento (**codificación 2022**) | Verificado |
| `RADIOS_POB`, `RADIOS_HOG` | Población y hogares del radio. Coinciden con `P_TOTAL`/`H_TOTAL` salvo en 3 radios: **usar `P_TOTAL` y `H_TOTAL`** | Verificado |
| `RADIOS_LAT`, `RADIOS_LON` | Coordenadas del radio (WGS84). Para el departamento: promedio ponderado por población | Verificado |
| `RADIOS_SUP` | Superficie del radio en km² (1 nulo) | Documentado |
| `RADIO` | Vacío. No usar | Verificado |

## IndicadoresPersonas_2022

### Población por sexo y edad
Prefijo `P_` = total, `M_` = mujeres, `V_` = varones. Se cumple `M_x + V_x = P_x` en todas las filas.

| Campo | Significado | Confianza |
|---|---|---|
| `P_TOTAL` | Población total | Verificado |
| `P_A17` | 0 a 17 años (`P_A17 + P_18A = P_TOTAL`) | Verificado |
| `P_0A3`, `P_4A5`, `P_6A12`, `P_13A17` | Grupos de edad dentro de 0-17 | Documentado |
| `P_18A` | 18 años y más | Verificado |
| `P_18A29`, `P_30A54`, `P_55A69`, `P_70A` | Grupos de edad dentro de 18+ (suman `P_18A`) | Verificado |

`M_*` y `V_*` repiten la misma apertura por sexo. Son la base de la tabla de hechos de estructura poblacional (decisión D3).

### Educación (población de 18 años y más)
| Campo | Significado | Confianza |
|---|---|---|
| `P18A_SIN_I` | Sin instrucción | Documentado |
| `P18A_PRIMA` | Primario completo **o más** | Verificado (`PRIMA − SECUN = SOLOP`) |
| `P18A_SECUN` | Secundario completo **o más** | Verificado (`SECUN − TERCI − UNIVE = SOLOS`) |
| `P18A_SOLOP` | Hasta primario completo (sin secundario completo) | **Corregido**: `demo.py` dice "primario incompleto" |
| `P18A_SOLOS` | Hasta secundario completo (sin terciario ni universitario completo) | **Corregido**: `demo.py` dice "secundario incompleto" |
| `P18A_TERCI` | Terciario completo | Verificado |
| `P18A_UNIVE` | Universitario completo | Verificado |

### Asistencia escolar
| Campo | Significado | Confianza |
|---|---|---|
| `P1317_ASIS` | De 13 a 17 años que asisten a un establecimiento educativo (≈ 90% de `P_13A17`) | Verificado por magnitud |
| `P1317_SIN_` | De 13 a 17 años **sin secundario completo** (97% de `P_13A17`) | **Corregido**: `demo.py` dice "no asisten", pero eso daría 97% de no asistencia |
| `P1829_SIN_`, `P1425_SIN_` | De 18 a 29 y de 14 a 25 años sin secundario completo (33% y 55%) | Deducido |
| `P1829_ASIS`, `P1425_ASIS` | Asistencia en esos grupos. La magnitud (10% en 18-29) sugiere que es asistencia de quienes no tienen secundario completo | Dudoso: no usar |
| `P0A3_ASIST`, `P4A5_ASIST`, `P6A12_ASIS` | Asistencia en 0-3, 4-5 y 6-12 años | Documentado |

### Cobertura de salud y previsión
| Campo | Significado | Confianza |
|---|---|---|
| `P_COBERTUR` | Con obra social o prepaga (incluye PAMI): 60,9% | Verificado (los tres campos suman `P_TOTAL`) |
| `P_COBERT_1` | Solo programas o planes estatales de salud: 3,3% | Deducido por magnitud |
| `P_COBERT_2` | **Sin cobertura de salud**: 35,8% | Deducido por magnitud. `demo.py` solo dice "tipo 2" |
| `P65_TOTAL` | Población de 65 años y más | Verificado (= `TOTAL_PO_5` de la tabla de empleo) |
| `P65_JUBILA`, `P65_PENSIO`, `P65_JUBI_1` | 65+ con jubilación, con pensión, con jubilación o pensión | Documentado |
| `P_PENSION_` | Población con pensión (todas las edades) | Documentado |

## IndicadoresHogares_2022

**Atención**: varios campos con nombre de "tenencia" son en realidad **carencias**. Los porcentajes son nacionales (sobre `H_TOTAL` = 15,9 millones de hogares).

| Campo | Significado | % nac. | Confianza |
|---|---|---|---|
| `H_TOTAL` | Total de hogares | — | Verificado |
| `H_NBI` | Hogares con NBI | 6,7% | Documentado |
| `H_HACINAMI` | Hogares con hacinamiento | 7,8% | Documentado |
| `H_HACINA_1` | Hacinamiento crítico (subconjunto de `H_HACINAMI` en todas las filas) | 2,6% | Deducido |
| `H_AGUA_RED` | **Sin** agua de red pública | 15,0% | Verificado (`demo.py` ya corregido) |
| `H_AGUA_VIV` | **Sin** agua dentro de la vivienda | 10,7% | **Corregido**: `demo.py` dice "con agua en la vivienda" |
| `H_CLOACA` | **Sin** desagüe a red cloacal | 37,9% | Verificado (`demo.py` ya corregido) |
| `H_HOYO` | Desagüe solo a hoyo o excavación (se superpone con `H_CLOACA`) | 16,4% | Deducido |
| `H_CADENA` | Inodoro **sin** descarga de agua | 10,7% | **Corregido**: `demo.py` dice "con descarga" |
| `H_TECHO`, `H_CIELORRA`, `H_PISO` | Indicadores de materiales (47,2%, 30,9% y 14,7%). No queda claro si miden carencia o tenencia | — | Dudoso: no usar |
| `H_COMBUSTI` | Probablemente **sin** gas de red para cocinar | 40,3% | Deducido: no usar en el mínimo |
| `H_COMPUTAD` | Con computadora | 57,2% | Documentado |
| `H_CELULAR` | Con teléfono celular | 89,2% | Documentado |
| `H_PROPIETA`, `H_INQUILIN`, `H_NI_PROPI` | Propietario, inquilino, otra situación (suman `H_TOTAL`) | 65,7 / 21,0 / 13,4% | Verificado |
| `H_JEFE_MUJ` | Jefa de hogar mujer | 49,1% | Documentado |
| `H_JEFE_SEC`, `H_JEFE_TER`, `H_JEFE_UNI` | Jefe/a con secundario completo o más, terciario, universitario | — | Verificado (`SEC ≥ TER + UNI`) |
| `H_TAMANIO_` … `H_TAMANI_4` | Hogares por tamaño, 5 categorías (suman `H_TOTAL`) | — | Verificado |
| `H_ESTRUCTU` … `H_ESTRUC_6` | Hogares por tipo de estructura familiar | — | Documentado |
| `H_DOMESTIC` | 0,1%: significado poco claro | — | Dudoso: no usar |

## Censo2022 (empleo — población de 14 años y más)

| Campo | Significado | Confianza |
|---|---|---|
| `TOTAL_POBL` | Población de 14 años y más (= `ACTIVOS + INACTIVOS`) | Verificado |
| `ACTIVOS` | Población económicamente activa (= `OCUPADOS + DESOCUPADO`) | Verificado |
| `OCUPADOS` | Ocupados | Verificado |
| `DESOCUPADO` | Desocupados (tasa nacional: 8,5%) | Verificado |
| `INACTIVOS` | Inactivos | Verificado |
| Sufijos por edad | `_1`/`_14`: 14-17 · `_2`/`_18`: 18-29 · `_3`/`_30`: 30-49 · `_4`/`_50`: 50-64 · `_5`/`_65`: 65+ (en `OCUPADOS` faltan `_4` y aparece `_6`) | 18-29 y 65+ verificados contra Personas; 30-49 y 50-64 deducidos |
| `SEXO`, `ANO` | Constantes (1 y 2022) en todas las filas: **no usar** | Verificado. `demo.py` los trata como dimensión, pero no lo son |
| `P_TOTAL` | Población total del radio | Verificado |
| `____CODIGO`, `DPTO`, `PROV` | Códigos numéricos sin ceros a la izquierda. Usar `REDCODE` y `CODDPTO` | Verificado |

## ProyeccionesDepartamento_2010-2025

| Campo | Significado | Confianza |
|---|---|---|
| `CODDPTO` / `DEPARTAMEN` | Código y nombre del departamento (**codificación 2010**) | Verificado |
| `CODPROV` / `PROVINCIA` | Provincia (nombre abreviado, por ejemplo "CABA") | Verificado |
| `A_2010` … `A_2025` | Población proyectada al 1° de julio de cada año. Total, sin apertura por sexo | Documentado |
| `IDPROV`, `PROV`, `IDDPTO`, `DPTO` | Duplicados de la geometría | — |
| `DEPARTAM_1` … `DEPARTAM_5` | Población, hogares, latitud, longitud y superficie de la capa geográfica 2010 | Deducido: no usar |

## Tabla de equivalencias de códigos 2022 → 2010

Necesaria para cruzar Censo 2022 (maestro, 527 departamentos) con Proyecciones (525). Con estas 20 filas (15 comunas de CABA + 5 casos de Buenos Aires y Tierra del Fuego) matchean los 527 departamentos.

| Código 2022 | Departamento | Código 2010 | Caso |
|---|---|---|---|
| `02007`, `02014`, … `02105` | Comunas 1 a 15 | `02001` … `02015` | CABA: en 2022 el código es 7 × número de comuna. **Trampa**: `02014` es la Comuna 2 en 2022 y la Comuna 14 en 2010 |
| `06218` | Chascomús | `06217` | División: Chascomús y Lezama vienen del mismo departamento 2010 |
| `06466` | Lezama | `06217` | División |
| `94008` | Río Grande | `94007` | División: Río Grande y Tolhuin vienen del mismo departamento 2010 |
| `94011` | Tolhuin | `94007` | División |
| `94015` | Ushuaia | `94014` | Recodificación |

En los departamentos divididos, la proyección corresponde al departamento 2010 completo. Las tasas de crecimiento se calculan a ese nivel y se asignan a ambos hijos con una marca (`crecimiento_heredado = 'Sí'`).

Además hay 12 departamentos con el mismo código y el nombre escrito distinto (por ejemplo "Juan B. Alberdi" y "Juan Bautista Alberdi"). Siempre se usa el nombre de 2022.
