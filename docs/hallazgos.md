# Hallazgos del Observatorio de Perfiles Territoriales

Cifras extraídas el 5/12/2026 de las vistas `mart` después de una carga completa (21 de 21 controles OK, mismos valores en Mac y en Windows). Cada hallazgo indica de qué vista sale y en qué tablero se muestra, para poder rehacer la cuenta en la defensa.

Salvo que se diga otra cosa, el ranking usa el perfil **Equilibrado** (vivienda, educación y trabajo pesan un tercio cada una).

## 0. El gancho: dos departamentos en los extremos

Comuna 14 (CABA) es la primera de 527 y Ramón Lista (Formosa) la última. Fuente: `mart.v_ficha_departamento` y `mart.v_puntaje_indicador`. Tableros 1 y 5.

| Indicador | Comuna 14 (CABA) | Ramón Lista (Formosa) |
| --- | ---: | ---: |
| Hogares sin cloaca | 0,5 % | 80,4 % |
| Hogares con hacinamiento | 1,6 % | 42,5 % |
| Adultos con secundario completo | 90,0 % | 26,9 % |
| Hogares con computadora | 89,2 % | 14,8 % |
| Población sin cobertura de salud | 7,4 % | 84,0 % |
| Tasa de empleo | 65,1 % | 33,4 % |
| Hogares con NBI | 2,3 % | 39,8 % |
| **Tasa de desocupación** | **6,0 %** | **7,1 %** |
| Crecimiento anual 2010-2025 | 0,03 % | 1,62 % |

Dos cosas para remarcar: la desocupación es casi igual en los dos extremos (ver hallazgo 7), y el departamento con peores condiciones crece mucho más rápido que el mejor (1,62 % contra 0,03 % anual) (ver hallazgo 4).

## 1. El país está partido en norte y centro-sur

De los 106 departamentos del quinto más bajo, **91** están en el Noreste o el Noroeste: caen ahí el **64 %** de los departamentos del Noreste y el **36 %** de los del Noroeste. En el otro extremo, el **93 %** de las comunas de CABA y el **41 %** de los departamentos patagónicos están en el quinto más alto. El patrón se mantiene con los cuatro perfiles. Fuente: `mart.v_indice_perfil`. Tablero 1.

## 2. Pregunta 1: cómo se pondera cambia la foto, pero no para todos

- **120** departamentos se mueven más de 50 puestos entre el perfil Social (foco en vivienda) y el Laboral (foco en trabajo).
- Considerando los cuatro perfiles, **149** se mueven más de 50 puestos y **15** más de 100.
- El caso extremo es **Tordillo (Buenos Aires)**: puesto 64 con el perfil Laboral y 248 con el Social, 184 puestos de diferencia.

Fuente: `mart.v_cambio_ranking`. Tablero 2.

## 3. Pregunta 2: perfiles desparejos

**42** departamentos tienen una dimensión a más de 1,5 desvíos de otra. En **25** de ellos la que queda atrás es la **vivienda**, en 12 la educación y en 5 el trabajo. De esos 25, **14** son partidos de Buenos Aires (por ejemplo, Malvinas Argentinas, José C. Paz y Escobar): buena educación o empleo, pero muchos hogares sin agua de red o sin cloaca. Fuente: `mart.v_q2_perfiles_desparejos`. Tablero 2.

## 4. Pregunta 3: los que menos carencias tienen son los que menos crecen

Separando los 527 departamentos en cinco grupos iguales según su % de NBI:

| Grupo de NBI | NBI promedio | Crecimiento anual promedio 2010-2025 |
| --- | ---: | ---: |
| Menos NBI | 3,0 % | 0,46 % |
| 2.º grupo | 5,0 % | 0,94 % |
| 3.º grupo | 7,2 % | 1,06 % |
| 4.º grupo | 9,7 % | 1,04 % |
| Más NBI | 15,4 % | 1,02 % |

El grupo con menos carencias crece a **la mitad de velocidad** que el resto. Fuente: `mart.v_q3_crecimiento_por_quintil_nbi`. Tablero 3.

## 5. Pregunta 4: la desigualdad dentro de cada provincia

- **Salta** tiene la mayor brecha: entre Rivadavia (39,9 % de hogares con NBI) y Capital (9,1 %) hay **30,8 puntos**.
- **Formosa** le sigue muy cerca: Ramón Lista (39,8 %) contra Pilagás (9,2 %), **30,6 puntos**.
- La provincia más pareja es **Chubut**: 2,5 puntos entre Biedma (5,9 %) y Gastre (3,3 %).

Fuente: `mart.v_q4_desigualdad_provincial`. Tablero 3.

## 6. Preguntas 5 y 6: envejecimiento y crecimiento

- **Envejecimiento:** la Comuna 2 de CABA tiene el mayor porcentaje de población de 70 años y más (15,4 %). De los 50 departamentos más envejecidos, **47** están en CABA (12) o en la región pampeana (35). El más joven es Ramón Lista (1,8 %). Fuente: `mart.v_q5_envejecimiento`. Tablero 4.
- **Tendencia 2010-2025:** **379** departamentos crecen (más de 0,5 % anual), **106** se mantienen y **42** pierden población. Los que más crecen son Lago Argentino (4,45 % anual) y Añelo (3,98 %, Vaca Muerta); los que más pierden, Lihuel Calel (−3,17 %) y Ñorquinco (−2,11 %). Fuente: `mart.v_q6_tendencia_poblacional`. Tablero 4.

## 7. Hallazgo: la desocupación no sigue a las carencias

- La correlación entre la tasa de desocupación y las tres dimensiones del índice es baja: **0,06** con vivienda, **0,18** con educación y **−0,23** con trabajo. Con el NBI es **0,14**. En comparación, el NBI y el índice tienen una correlación de **−0,72**.
- **Verificado:** la desocupación es más alta en los departamentos más poblados (urbanos). Separando los 527 en cinco grupos por población 2025, la tasa promedio sube de **5,7 %** en los más chicos (menos de 10.500 habitantes) a **8,6 %** en los más grandes (más de 120.000).
- Por eso la desocupación quedó fuera del índice (decisión D2): mide más el tamaño del mercado de trabajo urbano que las condiciones de vida. El trabajo se mide con la tasa de empleo y la cobertura de salud.

Fuente: `mart.v_hallazgo_desocupacion` y `mart.v_ficha_departamento`. Tablero 6.

## 8. Extensión: las proyecciones del Censo 2010 se equivocaron en uno de cada cinco departamentos

En **103** de los 527 departamentos, la población que contó el Censo 2022 difiere en más de 10 % de la que proyectaba el INDEC con base en el Censo 2010. En **47** el censo encontró menos gente de la proyectada y en **56**, más. El caso extremo es Valcheta (Río Negro): se proyectaban 8.824 habitantes y el censo contó 4.300. Fuente: `mart.v_ext_proyeccion_vs_censo`. Tablero 4.

## Limitaciones (para el cierre)

- **Un solo censo:** el índice es una foto de 2022; no mide evolución de las condiciones de vida.
- **Proyecciones con base 2010:** el crecimiento 2010-2025 viene de proyecciones que, como muestra el hallazgo 8, fallaron en uno de cada cinco departamentos.
- **Departamentos creados después de 2010:** 4 departamentos no existían en las proyecciones; heredan el crecimiento del departamento del que se separaron.
- **Promedios por departamento:** un departamento grande y uno chico pesan lo mismo; dentro de cada departamento puede haber mucha desigualdad que el índice no ve.
- **Pesos de los perfiles:** son una decisión del grupo, no un estándar. Por eso se muestran cuatro perfiles y cuánto cambia el ranking entre ellos.
