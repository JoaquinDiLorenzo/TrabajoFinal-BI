"""Genera los tableros de Grafana del Observatorio (Fase 8).

Uso: python3 dashboards.py <carpeta_salida>
Cada tablero se escribe como JSON en la carpeta; Grafana los carga desde
grafana/dashboards/ (provisioning). Todas las consultas leen solo el esquema
mart o dimensiones vigentes de dw, con el usuario de solo lectura.
"""
import json, sys, os

DS = {"type": "grafana-postgresql-datasource", "uid": "tabi-dw"}
OUT = sys.argv[1]

# Escala divergente naranja → azul (se lee con daltonismo): 1 = peor, 5 = mejor
QUINTIL = ["#b35806", "#f1a340", "#bdbdbd", "#6baed6", "#2166ac"]
DIM_COLOR = {"Vivienda": "#e08214", "Educación": "#5e3c99", "Trabajo": "#1b7837"}

VIGENTE = "fecha_hasta >= TIMESTAMP '9999-12-31'"
PROV = "provincia IN (${provincia:sqlstring})"


def target(sql, fmt="table", ref="A"):
    return {"refId": ref, "datasource": DS, "editorMode": "code", "format": fmt,
            "rawQuery": True, "rawSql": sql.strip()}


class Board:
    def __init__(self):
        self.panels, self.y, self.next_id = [], 0, 1

    def add(self, panel, w, h, x=0, newline=True):
        panel["id"] = self.next_id; self.next_id += 1
        panel["gridPos"] = {"x": x, "y": self.y, "w": w, "h": h}
        panel.setdefault("datasource", DS)
        self.panels.append(panel)
        return h

    def row(self, items):
        """items: lista de (panel, ancho); todos con la misma altura h."""
        x, hmax = 0, 0
        for panel, w, h in items:
            panel["id"] = self.next_id; self.next_id += 1
            panel["gridPos"] = {"x": x, "y": self.y, "w": w, "h": h}
            panel.setdefault("datasource", DS)
            self.panels.append(panel)
            x += w; hmax = max(hmax, h)
        self.y += hmax

    def header(self, title):
        self.panels.append({"id": self.next_id, "type": "row", "title": title, "collapsed": False,
                            "gridPos": {"x": 0, "y": self.y, "w": 24, "h": 1}, "panels": []})
        self.next_id += 1; self.y += 1


def text(md, title=""):
    return {"type": "text", "title": title, "options": {"mode": "markdown", "content": md.strip()},
            "datasource": None}


def stat(title, sql, unit=None, decimals=None, text_mode="value", color_mode="none", desc="",
         fields="", mappings=None, thresholds=None, orientation="auto"):
    p = {"type": "stat", "title": title, "description": desc, "targets": [target(sql)],
         "options": {"reduceOptions": {"calcs": ["lastNotNull"], "fields": fields, "values": False},
                     "textMode": text_mode, "colorMode": color_mode, "graphMode": "none",
                     "justifyMode": "center", "orientation": orientation, "wideLayout": True,
                     "showPercentChange": False},
         "fieldConfig": {"defaults": {"color": {"mode": "thresholds"},
                                      "thresholds": thresholds or {"mode": "absolute", "steps": [{"color": "text", "value": None}]},
                                      "mappings": mappings or []}, "overrides": []}}
    if unit: p["fieldConfig"]["defaults"]["unit"] = unit
    if decimals is not None: p["fieldConfig"]["defaults"]["decimals"] = decimals
    return p


def table(title, sql, desc="", overrides=None, decimals=None, sort=None, height_cells="sm"):
    p = {"type": "table", "title": title, "description": desc, "targets": [target(sql)],
         "options": {"showHeader": True, "cellHeight": height_cells, "footer": {"show": False},
                     "sortBy": sort or []},
         "fieldConfig": {"defaults": {"custom": {"align": "auto", "cellOptions": {"type": "auto"},
                                                 "inspect": False, "filterable": False}},
                         "overrides": overrides or []}}
    if decimals is not None: p["fieldConfig"]["defaults"]["decimals"] = decimals
    return p


def ov(name, props):
    return {"matcher": {"id": "byName", "options": name},
            "properties": [{"id": k, "value": v} for k, v in props.items()]}


def color_bg(name, steps):
    return ov(name, {"custom.cellOptions": {"type": "color-background", "mode": "basic"},
                     "color": {"mode": "thresholds"}, "decimals": 2,
                     "thresholds": {"mode": "absolute", "steps": steps}})


ZSTEPS = [{"color": "#b35806", "value": None}, {"color": "#f1a340", "value": -1},
          {"color": "#f0f0f0", "value": -0.25}, {"color": "#92c5de", "value": 0.25},
          {"color": "#4393c3", "value": 1}]


def geomap(title, sql, color_field, color_cfg, desc="", size=5, tooltip_fields=None, legend=True):
    return {"type": "geomap", "title": title, "description": desc, "targets": [target(sql)],
            "options": {
                "view": {"id": "coords", "lat": -38.6, "lon": -63.5, "zoom": 3.6, "allLayers": True},
                "controls": {"showZoom": True, "mouseWheelZoom": True, "showAttribution": True,
                             "showScale": False, "showMeasure": False, "showDebug": False},
                "basemap": {"type": "osm-standard", "name": "Mapa base (OpenStreetMap)", "config": {}},
                "layers": [{"type": "markers", "name": "Departamentos", "tooltip": True,
                            "location": {"mode": "coords", "latitude": "latitud", "longitude": "longitud"},
                            "config": {"showLegend": legend,
                                       "style": {"size": {"fixed": size}, "opacity": 0.85,
                                                 "color": {"field": color_field, "fixed": "#808080"},
                                                 "symbol": {"mode": "fixed", "fixed": "img/icons/marker/circle.svg"},
                                                 "symbolAlign": {"horizontal": "center", "vertical": "center"},
                                                 "textConfig": {"fontSize": 12, "offsetX": 0, "offsetY": 0,
                                                                "textAlign": "center", "textBaseline": "middle"}}}}],
                "tooltip": {"mode": "details"}},
            "fieldConfig": {"defaults": color_cfg, "overrides": []}}


def barchart(title, sql, xfield, orientation="horizontal", stacking="none", desc="", overrides=None,
             unit=None, decimals=None, color="#4393c3", legend=False, show_values="auto"):
    d = {"color": {"mode": "fixed", "fixedColor": color},
         "custom": {"fillOpacity": 85, "lineWidth": 0, "gradientMode": "none", "axisPlacement": "auto",
                    "axisBorderShow": False, "hideFrom": {"legend": False, "tooltip": False, "viz": False}}}
    if unit: d["unit"] = unit
    if decimals is not None: d["decimals"] = decimals
    return {"type": "barchart", "title": title, "description": desc, "targets": [target(sql)],
            "options": {"orientation": orientation, "xField": xfield, "stacking": stacking,
                        "showValue": show_values, "groupWidth": 0.75, "barWidth": 0.85,
                        "barRadius": 0, "xTickLabelRotation": 0, "xTickLabelSpacing": 0,
                        "fullHighlight": False, "colorByField": None,
                        "legend": {"showLegend": legend, "displayMode": "list", "placement": "bottom"},
                        "tooltip": {"mode": "multi", "sort": "none"}},
            "fieldConfig": {"defaults": d, "overrides": overrides or []}}


def var_query(name, label, sql, multi=False, include_all=False, current=None):
    v = {"name": name, "label": label, "type": "query", "datasource": DS, "query": sql,
         "definition": sql, "refresh": 1, "sort": 0, "multi": multi, "includeAll": include_all,
         "hide": 0, "skipUrlSync": False, "options": [], "regex": ""}
    if current: v["current"] = current
    return v


VAR_PERFIL = var_query("perfil", "Perfil de ponderación",
                       f"SELECT perfil FROM dw.dim_perfil_ponderacion WHERE perfil_key <> 0 AND {VIGENTE} ORDER BY orden",
                       current={"selected": True, "text": "Equilibrado", "value": "Equilibrado"})
VAR_PROV = var_query("provincia", "Provincia",
                     f"SELECT DISTINCT provincia FROM dw.dim_departamento WHERE departamento_key <> 0 AND {VIGENTE} ORDER BY 1",
                     multi=True, include_all=True,
                     current={"selected": True, "text": ["All"], "value": ["$__all"]})
PROV_CORTA = ("CASE provincia WHEN 'Ciudad Autónoma de Buenos Aires' THEN 'CABA' "
              "WHEN 'Tierra del Fuego, Antártida e Islas del Atlántico Sur' THEN 'Tierra del Fuego' "
              "ELSE provincia END")
VAR_DEPTO = var_query("departamento", "Departamento",
                      f"SELECT departamento || ' (' || {PROV_CORTA} || ')' AS __text, departamento_key AS __value "
                      f"FROM dw.dim_departamento WHERE departamento_key <> 0 AND {VIGENTE} ORDER BY 1",
                      current={"selected": True, "text": "La Plata (Buenos Aires)", "value": "82"})


def dashboard(uid, title, board, variables, desc):
    return {"uid": uid, "title": title, "description": desc, "tags": ["observatorio"],
            "editable": True, "graphTooltip": 0, "timezone": "browser", "schemaVersion": 39,
            "time": {"from": "2009-07-01T00:00:00.000Z", "to": "2026-01-01T00:00:00.000Z"},
            "timepicker": {"hidden": True}, "refresh": "", "fiscalYearStartMonth": 0,
            "liveNow": False, "weekStart": "", "version": 1,
            "templating": {"list": variables},
            "links": [{"title": "Tableros", "type": "dashboards", "tags": ["observatorio"],
                       "asDropdown": False, "includeVars": True, "keepTime": False,
                       "targetBlank": False, "icon": "external link", "tooltip": "", "url": ""}],
            "annotations": {"list": []}, "panels": board.panels}



# =====================================================================
# Criterios de diseño (pedido del grupo, 5/12):
#  - un panel responde una sola pregunta y el título dice la respuesta;
#  - números solo cuando el número es el mensaje; los puntajes z se
#    traducen a palabras y colores;
#  - pocos paneles por tablero, ordenados de lo general al detalle.
# =====================================================================

TXT_Q = ["Quinto más bajo", "Segundo quinto", "Quinto del medio", "Cuarto quinto", "Quinto más alto"]
mappings_q = [{"type": "value", "options": {str(i + 1): {"text": t, "color": QUINTIL[i], "index": i}}}
              for i, t in enumerate(TXT_Q)]
color_q = {"color": {"mode": "thresholds"}, "mappings": mappings_q,
           "thresholds": {"mode": "absolute", "steps": [{"color": QUINTIL[0], "value": None}] +
                          [{"color": QUINTIL[i], "value": i + 1} for i in range(1, 5)]}}

# Puntaje z → palabras (se usa en la ficha)
Z_WORDS = [{"type": "range", "options": {"from": -99, "to": -1, "result": {"text": "Muy por debajo del promedio", "color": "#b35806", "index": 0}}},
           {"type": "range", "options": {"from": -1, "to": -0.25, "result": {"text": "Por debajo del promedio", "color": "#f1a340", "index": 1}}},
           {"type": "range", "options": {"from": -0.25, "to": 0.25, "result": {"text": "En el promedio", "color": "#8c8c8c", "index": 2}}},
           {"type": "range", "options": {"from": 0.25, "to": 1, "result": {"text": "Por encima del promedio", "color": "#6baed6", "index": 3}}},
           {"type": "range", "options": {"from": 1, "to": 99, "result": {"text": "Muy por encima del promedio", "color": "#2166ac", "index": 4}}}]

# =====================================================================
# Tablero 1 — Panorama: ¿dónde se vive mejor y peor?
# =====================================================================
b = Board()
b.row([(text("""
### ¿Dónde se vive mejor y peor en Argentina?
Ordenamos los **527 departamentos** del país según sus condiciones de **vivienda, educación y trabajo** (Censo 2022) y los dividimos en cinco grupos iguales.
**Azul** = el quinto con mejores condiciones · **naranja** = el quinto con peores. Con el selector *Perfil* podés darle más peso a una dimensión.
"""), 24, 3)])

b.row([
    (text("""
- **Vivienda**: hogares con agua de red, con cloaca y sin hacinamiento.
- **Educación**: chicos de 13 a 17 que van a la escuela, adultos con secundario y con universitario completo, adultos con alguna instrucción y hogares con computadora.
- **Trabajo**: personas con empleo y con cobertura de salud.

Cada departamento se compara con el resto del país en cada uno de estos 10 datos. Esas comparaciones se promedian dentro de cada dimensión y, al final, las tres dimensiones se suman según el peso que les da el perfil elegido.
""", "¿Cómo se arma el índice?"), 14, 7),
    (text("""
| Perfil | Vivienda | Educación | Trabajo | Pone el foco en… |
|---|:-:|:-:|:-:|---|
| **Equilibrado** | 1/3 | 1/3 | 1/3 | todo por igual |
| **Social** | 50 % | 30 % | 20 % | las carencias materiales |
| **Laboral** | 20 % | 30 % | 50 % | el mercado de trabajo |
| **Capital humano** | 20 % | 50 % | 30 % | la educación |
""", "¿Cuánto pesa cada dimensión según el perfil?"), 10, 7),
])

y0 = b.y
b.row([
    (geomap("Cada punto es un departamento: azul, mejores condiciones; naranja, peores",
            f"""SELECT departamento AS "Departamento", {PROV_CORTA} AS "Provincia", latitud, longitud,
       quintil AS "Grupo", ranking AS "Puesto"
FROM mart.v_indice_perfil WHERE perfil = '$perfil' ORDER BY quintil""",
            "Grupo", color_q, legend=False, size=6,
            desc="Cada punto está ubicado en el centro del departamento. Pasá el mouse para ver su nombre y su puesto."), 11, 21),
    (barchart("CABA y la Patagonia, arriba; en el Noreste, 2 de cada 3 en el quinto más bajo",
              f"""SELECT CASE region WHEN 'Metropolitana' THEN 'CABA' ELSE region END AS "Región",
       {', '.join(f"ROUND(100.0 * COUNT(*) FILTER (WHERE quintil = {q}) / COUNT(*)) AS \"{t}\"" for q, t in zip(range(1, 6), TXT_Q))}
FROM mart.v_indice_perfil WHERE perfil = '$perfil'
GROUP BY region ORDER BY AVG(quintil) DESC""",
              "Región", stacking="normal", legend=True, show_values="never", unit="percent", decimals=0,
              desc="Porcentaje de los departamentos de cada región que cae en cada quinto del ranking.",
              overrides=[ov(t, {"color": {"mode": "fixed", "fixedColor": QUINTIL[i]}}) for i, t in enumerate(TXT_Q)]), 13, 9),
])
# Las dos tablas van debajo del gráfico de regiones, a la derecha del mapa
top = table("Los 10 mejores",
            f"""SELECT ranking AS "Puesto", departamento || ' (' || {PROV_CORTA} || ')' AS "Departamento"
FROM mart.v_indice_perfil WHERE perfil = '$perfil' ORDER BY ranking LIMIT 10""",
            overrides=[ov("Puesto", {"custom.width": 70})])
bottom = table("Los 10 peores",
               f"""SELECT ranking AS "Puesto", departamento || ' (' || {PROV_CORTA} || ')' AS "Departamento"
FROM mart.v_indice_perfil WHERE perfil = '$perfil' ORDER BY ranking DESC LIMIT 10""",
               overrides=[ov("Puesto", {"custom.width": 70})])
for p, x in [(top, 11), (bottom, 17)]:
    p["id"] = b.next_id; b.next_id += 1
    p["gridPos"] = {"x": x, "y": y0 + 9, "w": 6 if x == 11 else 7, "h": 12}
    p["datasource"] = DS
    b.panels.append(p)
b.y = y0 + 21

D1 = dashboard("obs-indice", "1 · Panorama: dónde se vive mejor y peor", b, [VAR_PERFIL],
               "Mapa y ranking del índice de condiciones de vida de los 527 departamentos.")

# =====================================================================
# Tablero 5 — Ficha del departamento
# =====================================================================
b = Board()
FICHA = "FROM mart.v_ficha_departamento WHERE departamento_key = $departamento"
b.row([(text("""
### Ficha de ${departamento:text}
Elegí cualquier departamento en el selector de arriba (podés escribir para buscarlo). El puesto corresponde al perfil **Equilibrado**, en el que las tres dimensiones pesan lo mismo.
"""), 24, 3)])

b.row([
    (stat("Puesto en el país",
          f"SELECT ranking_equilibrado AS puesto {FICHA}",
          desc="1 = mejores condiciones de vida; 527 = peores.") | {"fieldConfig": {"defaults": {
              "unit": "suffix: de 527", "decimals": 0, "color": {"mode": "thresholds"},
              "thresholds": {"mode": "absolute", "steps": [{"color": "#2166ac", "value": None}, {"color": "#6baed6", "value": 106},
                                                            {"color": "#8c8c8c", "value": 211}, {"color": "#f1a340", "value": 317},
                                                            {"color": "#b35806", "value": 422}]}}, "overrides": []}}, 5, 6),
    (stat("¿Cómo le va en cada dimensión, comparado con el resto del país?",
          f"""SELECT puntaje_vivienda AS "Vivienda", puntaje_educacion AS "Educación", puntaje_trabajo AS "Trabajo" {FICHA}""",
          text_mode="value_and_name", color_mode="background", mappings=Z_WORDS,
          desc="Vivienda: agua de red, cloaca y hacinamiento. Educación: escolaridad, secundario y universitario, computadora. Trabajo: empleo y cobertura de salud."), 13, 6),
    (stat("¿Crece su población? (2010-2025)",
          f"""SELECT tendencia_poblacional AS "Tendencia" {FICHA}""",
          color_mode="background", fields="/^Tendencia$/",
          mappings=[{"type": "value", "options": {"Crece": {"text": "Crece", "color": "#2166ac", "index": 0},
                                                  "Estable": {"text": "Se mantiene estable", "color": "#8c8c8c", "index": 1},
                                                  "Decrece": {"text": "Decrece", "color": "#b35806", "index": 2}}}],
          desc="Según la proyección de población del INDEC: crece si aumenta más de 0,5 % por año; decrece si cae."), 6, 6),
])

b.row([
    (barchart("Sus indicadores frente al departamento típico del país (%)",
              """WITH med AS (
  SELECT nombre, percentile_cont(0.5) WITHIN GROUP (ORDER BY valor) AS mediana
  FROM mart.v_puntaje_indicador GROUP BY nombre)
SELECT CASE p.nombre WHEN '% hogares con hacinamiento' THEN 'Hogares con hacinamiento' WHEN '% hogares sin agua de red' THEN 'Hogares sin agua de red' WHEN '% hogares sin cloaca' THEN 'Hogares sin cloaca' WHEN '% de 13 a 17 que asiste a la escuela' THEN 'Asiste a la escuela (13 a 17)' WHEN '% de 18+ con secundario completo o más' THEN 'Secundario completo (18+)' WHEN '% de 18+ con universitario completo' THEN 'Universitario completo (18+)' WHEN '% de 18+ sin instrucción' THEN 'Sin instrucción (18+)' WHEN '% hogares con computadora' THEN 'Hogares con computadora' WHEN '% población sin cobertura de salud' THEN 'Sin cobertura de salud' WHEN 'Tasa de empleo' THEN 'Tasa de empleo' ELSE p.nombre END AS "Indicador", ROUND(100 * p.valor::numeric, 1) AS "Este departamento",
       ROUND(100 * m.mediana::numeric, 1) AS "Departamento típico"
FROM mart.v_puntaje_indicador p JOIN med m USING (nombre)
WHERE p.departamento_key = $departamento AND p.en_indice = 'Sí'
ORDER BY CASE p.dimension WHEN 'Vivienda' THEN 1 WHEN 'Educación' THEN 2 ELSE 3 END, p.nombre""",
              "Indicador", legend=True, show_values="always", unit="percent", decimals=0,
              desc="Departamento típico = la mediana de los 527 departamentos. Los 10 indicadores son los que forman el índice.",
              overrides=[ov("Este departamento", {"color": {"mode": "fixed", "fixedColor": "#2166ac"}}),
                         ov("Departamento típico", {"color": {"mode": "fixed", "fixedColor": "#8c8c8c"}})]), 12, 14),
    (barchart("¿Quiénes viven ahí? Edad y sexo (Censo 2022)",
              """SELECT grupo AS "Grupo de edad",
       SUM(poblacion) FILTER (WHERE sexo_codigo = 'V') AS "Varones",
       SUM(poblacion) FILTER (WHERE sexo_codigo = 'M') AS "Mujeres"
FROM mart.v_piramide WHERE departamento_key = $departamento
GROUP BY grupo, orden ORDER BY orden DESC""",
              "Grupo de edad", stacking="normal", legend=True, show_values="never",
              desc="Varones a la izquierda, mujeres a la derecha. Una base ancha indica población joven; una parte alta ancha, envejecida.",
              overrides=[ov("Varones", {"color": {"mode": "fixed", "fixedColor": "#4393c3"}}),
                         ov("Mujeres", {"color": {"mode": "fixed", "fixedColor": "#d6604d"}})], unit="short"), 6, 14),
    ({"type": "timeseries", "title": "Habitantes 2010-2025 (proyección INDEC)",
      "description": "Proyección INDEC con base en el Censo 2010.",
      "targets": [target("""SELECT make_date(anio, 7, 1)::timestamp AS time, ROUND(poblacion_proyectada) AS "Habitantes"
FROM mart.v_serie_poblacion WHERE departamento_key = $departamento ORDER BY 1""", fmt="time_series")],
      "options": {"legend": {"showLegend": False, "displayMode": "list", "placement": "bottom"},
                  "tooltip": {"mode": "single", "sort": "none"}},
      "fieldConfig": {"defaults": {"color": {"mode": "fixed", "fixedColor": "#2166ac"}, "decimals": 0, "unit": "short",
                                   "custom": {"drawStyle": "line", "lineWidth": 3, "fillOpacity": 15,
                                              "showPoints": "never", "spanNulls": False, "axisSoftMin": 0}},
                      "overrides": []}}, 6, 14),
])

D5 = dashboard("obs-ficha", "5 · Ficha del departamento", b, [VAR_DEPTO],
               "Un departamento en detalle: puesto, dimensiones, indicadores y población.")

os.makedirs(OUT, exist_ok=True)
for d, f in [(D1, "1_indice.json"), (D5, "5_ficha.json")]:
    with open(os.path.join(OUT, f), "w", encoding="utf-8") as fh:
        json.dump(d, fh, ensure_ascii=False, indent=2)
    print(f, len(d["panels"]), "paneles")

# Ajustes finos de presentación
for d in (D1, D5):
    for p in d["panels"]:
        if p.get("title", "").startswith("CABA y la Patagonia"):
            p["fieldConfig"]["defaults"].update({"min": 0, "max": 100})
        if p.get("title", "").startswith("¿Crece"):
            p["options"]["text"] = {"valueSize": 34}
        if p.get("title", "").startswith("¿Cómo le va"):
            p["options"]["text"] = {"titleSize": 14, "valueSize": 20}
        if p.get("title", "").startswith("Puesto en el país"):
            p["options"]["text"] = {"valueSize": 44}
for d, f in [(D1, "1_indice.json"), (D5, "5_ficha.json")]:
    with open(os.path.join(OUT, f), "w", encoding="utf-8") as fh:
        json.dump(d, fh, ensure_ascii=False, indent=2)


# ---------------------------------------------------------------------
# Ayudas comunes a los tableros 2, 3, 4 y 6
# ---------------------------------------------------------------------
TRANSPARENTE = {"color": {"mode": "fixed", "fixedColor": "rgba(0,0,0,0)"}, "custom.fillOpacity": 0,
                "custom.hideFrom": {"legend": True, "tooltip": False, "viz": False}}


def flotante(title, sql, xfield, base, rango, color, desc="", unit=None, decimals=0, xmax=None):
    """Barra que va de 'base' a 'base + rango' (la parte 'base' es transparente)."""
    p = barchart(title, sql, xfield, stacking="normal", legend=False, show_values="never", desc=desc,
                 unit=unit, decimals=decimals, color=color,
                 overrides=[ov(base, TRANSPARENTE)])
    if xmax is not None:
        p["fieldConfig"]["defaults"].update({"min": 0, "max": xmax})
    return p


DEPTO_PROV = f"departamento || ' (' || {PROV_CORTA} || ')'"


def umbrales(steps):
    return {"mode": "absolute", "steps": [{"color": c, "value": v} for v, c in steps]}


# =====================================================================
# Tablero 2 — ¿Importa cómo se pondera? (preguntas 1 y 2)
# =====================================================================
b = Board()
b.row([(text("""
### ¿Importa cómo se pondera?
Si le damos más peso a la vivienda, a la educación o al trabajo, ¿cambia quién está arriba y quién abajo?
Para la mayoría de los departamentos el cambio es chico, pero algunos **suben o bajan más de 100 puestos**: son los que tienen una dimensión muy distinta de las otras.
"""), 24, 3)])

b.row([
    (stat("Departamentos que se mueven más de 50 puestos entre el perfil Social y el Laboral",
          "SELECT COUNT(*) AS departamentos FROM mart.v_cambio_ranking WHERE ABS(ranking_social - ranking_laboral) > 50",
          desc="Pregunta 1. Social pone el foco en la vivienda; Laboral, en el trabajo.") | {"fieldConfig": {"defaults": {
              "unit": "suffix: de 527", "color": {"mode": "fixed", "fixedColor": "#4393c3"}}, "overrides": []}}, 12, 5),
    (stat("Departamentos con un perfil desparejo: muy buenos en una dimensión y muy flojos en otra",
          "SELECT COUNT(*) AS departamentos FROM mart.v_q2_perfiles_desparejos WHERE clasificacion = 'Desparejo'",
          desc="Pregunta 2. Desparejo: entre su mejor y su peor dimensión hay más de 1,5 desvíos.") | {"fieldConfig": {"defaults": {
              "unit": "suffix: de 527", "color": {"mode": "fixed", "fixedColor": "#e08214"}}, "overrides": []}}, 12, 5),
])

b.row([
    (flotante("15 departamentos cambian más de 100 puestos según el perfil: cada barra va de su mejor a su peor puesto",
              f"""SELECT {DEPTO_PROV} AS "Departamento", mejor_ranking AS "Mejor puesto",
       cambio_puestos AS "Puestos de diferencia"
FROM mart.v_cambio_ranking ORDER BY cambio_puestos DESC LIMIT 15""",
              "Departamento", "Mejor puesto", "Puestos de diferencia", "#4393c3", xmax=527,
              desc="La barra empieza en el mejor puesto que logra el departamento con alguno de los 4 perfiles y termina en el peor. Cuanto más larga, más depende su posición de cómo se pondere."), 14, 14),
    (table("¿Con qué perfil le va mejor y con cuál peor?",
           f"""WITH r AS (
  SELECT departamento_key, {DEPTO_PROV} AS depto, cambio_puestos,
         ranking_equilibrado, ranking_social, ranking_laboral, ranking_capital_humano, mejor_ranking, peor_ranking
  FROM mart.v_cambio_ranking ORDER BY cambio_puestos DESC LIMIT 15)
SELECT depto AS "Departamento",
       CASE mejor_ranking WHEN ranking_social THEN 'Social' WHEN ranking_laboral THEN 'Laboral'
            WHEN ranking_capital_humano THEN 'Capital humano' ELSE 'Equilibrado' END AS "Mejor con",
       CASE peor_ranking WHEN ranking_social THEN 'Social' WHEN ranking_laboral THEN 'Laboral'
            WHEN ranking_capital_humano THEN 'Capital humano' ELSE 'Equilibrado' END AS "Peor con"
FROM r ORDER BY cambio_puestos DESC""",
           desc="Los mismos 15 departamentos del gráfico.",
           overrides=[ov("Mejor con", {"custom.width": 120}), ov("Peor con", {"custom.width": 120})]), 10, 14),
])

b.row([
    (barchart("En 25 de los 42 departamentos desparejos, la dimensión que queda atrás es la vivienda",
              """SELECT debil AS "Dimensión más floja", COUNT(*) AS "Departamentos"
FROM (SELECT CASE WHEN puntaje_vivienda <= LEAST(puntaje_educacion, puntaje_trabajo) THEN 'Vivienda'
                  WHEN puntaje_educacion <= puntaje_trabajo THEN 'Educación' ELSE 'Trabajo' END AS debil
      FROM mart.v_q2_perfiles_desparejos WHERE clasificacion = 'Desparejo') x
GROUP BY debil ORDER BY 2 DESC""",
              "Dimensión más floja", show_values="always", color="#e08214",
              desc="Para cada departamento desparejo, cuál de sus tres dimensiones es la más baja."), 10, 12),
    (table("Los 42 departamentos desparejos: en qué se destacan y en qué quedan atrás",
           f"""SELECT {DEPTO_PROV} AS "Departamento",
       CASE WHEN puntaje_vivienda >= GREATEST(puntaje_educacion, puntaje_trabajo) THEN 'Vivienda'
            WHEN puntaje_educacion >= puntaje_trabajo THEN 'Educación' ELSE 'Trabajo' END AS "Se destaca en",
       CASE WHEN puntaje_vivienda <= LEAST(puntaje_educacion, puntaje_trabajo) THEN 'Vivienda'
            WHEN puntaje_educacion <= puntaje_trabajo THEN 'Educación' ELSE 'Trabajo' END AS "Queda atrás en"
FROM mart.v_q2_perfiles_desparejos WHERE clasificacion = 'Desparejo' ORDER BY mayor_brecha DESC""",
           desc="Ordenados de mayor a menor diferencia entre su mejor y su peor dimensión.",
           overrides=[ov("Se destaca en", {"custom.width": 130}), ov("Queda atrás en", {"custom.width": 130})]), 14, 12),
])

D2 = dashboard("obs-perfiles", "2 · ¿Importa cómo se pondera?", b, [],
               "Preguntas 1 y 2: cuánto cambia el ranking según el perfil y qué departamentos tienen dimensiones desparejas.")

# =====================================================================
# Tablero 3 — Desigualdad y crecimiento (preguntas 3 y 4)
# =====================================================================
b = Board()
b.row([(text("""
### Desigualdad y crecimiento
Usamos el porcentaje de **hogares con necesidades básicas insatisfechas (NBI)**, la medida clásica de pobreza estructural del INDEC.
¿Qué provincias tienen departamentos más distintos entre sí? ¿Crecen más los departamentos con más carencias o los que tienen menos?
"""), 24, 3)])

NBI_STEPS = umbrales([(None, "#2166ac"), (4, "#6baed6"), (7, "#bdbdbd"), (10, "#f1a340"), (15, "#b35806")])
y0 = b.y
b.row([
    (geomap("Hogares con NBI: el norte concentra los valores más altos",
            f"""SELECT f.departamento AS "Departamento", {PROV_CORTA.replace('provincia', 'f.provincia')} AS "Provincia",
       i.latitud, i.longitud, ROUND(f.nbi_pct::numeric, 1) AS "Hogares con NBI"
FROM mart.v_ficha_departamento f
JOIN mart.v_indice_perfil i ON i.departamento_key = f.departamento_key AND i.perfil = 'Equilibrado'
ORDER BY f.nbi_pct""",
            "Hogares con NBI", {"color": {"mode": "thresholds"}, "thresholds": NBI_STEPS, "unit": "percent", "decimals": 0},
            legend=True, size=6,
            desc="Porcentaje de hogares con al menos una necesidad básica insatisfecha (Censo 2022)."), 10, 22),
    (flotante("En Salta y Formosa, entre el departamento con más NBI y el de menos hay 30 puntos de diferencia",
              f"""SELECT {PROV_CORTA} AS "Provincia", ROUND(nbi_min_pct::numeric, 1) AS "NBI del departamento con menos carencias",
       ROUND(brecha_puntos::numeric, 1) AS "Puntos de diferencia"
FROM mart.v_q4_desigualdad_provincial ORDER BY brecha_puntos DESC""",
              "Provincia", "NBI del departamento con menos carencias", "Puntos de diferencia", "#e08214",
              unit="percent", decimals=0, xmax=45,
              desc="Pregunta 4. Cada barra va del departamento con menos hogares con NBI de la provincia al que tiene más. Cuanto más larga, más desigual es la provincia por dentro."), 14, 22),
])

b.row([
    (barchart("Los departamentos con menos pobreza crecen la mitad que el resto",
              """SELECT CASE quintil_nbi WHEN 1 THEN 'Menos NBI' WHEN 2 THEN '2.º grupo' WHEN 3 THEN '3.º grupo'
                         WHEN 4 THEN '4.º grupo' ELSE 'Más NBI' END AS "Grupo de departamentos",
       ROUND(tasa_anual_pct_promedio::numeric, 2) AS "Crecimiento anual promedio"
FROM mart.v_q3_crecimiento_por_quintil_nbi ORDER BY quintil_nbi""",
              "Grupo de departamentos", orientation="vertical", show_values="always", unit="percent", decimals=1,
              color="#4393c3",
              desc="Pregunta 3. Los de menos NBI crecen 0,5 % por año; el resto, cerca de 1 %. Los 527 departamentos se dividen en cinco grupos iguales según su NBI. Crecimiento: promedio anual de la población proyectada 2010-2025."), 12, 11),
    (table("Los extremos de cada provincia",
           f"""SELECT {PROV_CORTA} AS "Provincia", departamento_max_nbi AS "Más carencias", departamento_min_nbi AS "Menos carencias"
FROM mart.v_q4_desigualdad_provincial ORDER BY ranking_desigualdad""",
           desc="Ordenadas de la más desigual a la menos desigual."), 12, 11),
])

D3 = dashboard("obs-desigualdad", "3 · Desigualdad y crecimiento", b, [],
               "Preguntas 3 y 4: desigualdad de NBI dentro de cada provincia y crecimiento poblacional según el nivel de NBI.")

# =====================================================================
# Tablero 4 — Demografía (preguntas 5 y 6 y proyección vs. censo)
# =====================================================================
b = Board()
b.row([(text("""
### Demografía: ¿dónde envejece la población y dónde crece?
La edad sale del Censo 2022; el crecimiento, de las proyecciones de población del INDEC para 2010-2025.
"""), 24, 2)])

b.row([
    (stat("¿Cuántos departamentos crecen entre 2010 y 2025?",
          """SELECT COUNT(*) FILTER (WHERE clasificacion = 'Crece') AS "Crecen",
       COUNT(*) FILTER (WHERE clasificacion = 'Estable') AS "Se mantienen",
       COUNT(*) FILTER (WHERE clasificacion = 'Decrece') AS "Pierden población"
FROM mart.v_q6_tendencia_poblacional""",
          text_mode="value_and_name", color_mode="background",
          desc="Pregunta 6. Crece: más de 0,5 % por año. Pierde población: tasa negativa. Se mantiene: entre 0 y 0,5 %.") | {"fieldConfig": {"defaults": {"color": {"mode": "fixed", "fixedColor": "#2166ac"}},
              "overrides": [ov("Se mantienen", {"color": {"mode": "fixed", "fixedColor": "#8c8c8c"}}),
                            ov("Pierden población", {"color": {"mode": "fixed", "fixedColor": "#b35806"}})]}}, 12, 5),
    (stat("Departamentos donde la proyección falló por más de 10 %",
          "SELECT COUNT(*) FILTER (WHERE diferencia_mayor_10) AS departamentos FROM mart.v_ext_proyeccion_vs_censo",
          desc="Extensión. Compara la proyección INDEC para 2022 (hecha con el Censo 2010) con lo que contó el Censo 2022.") | {"fieldConfig": {"defaults": {
              "unit": "suffix: de 527", "color": {"mode": "fixed", "fixedColor": "#e08214"}}, "overrides": []}}, 12, 5),
])

ENV_STEPS = umbrales([(None, "#2166ac"), (5, "#6baed6"), (7, "#bdbdbd"), (9, "#f1a340"), (11, "#b35806")])
TEND_COLOR = {"color": {"mode": "thresholds"},
              "mappings": [{"type": "value", "options": {"1": {"text": "Pierde población", "color": "#b35806", "index": 0},
                                                         "2": {"text": "Se mantiene", "color": "#bdbdbd", "index": 1},
                                                         "3": {"text": "Crece", "color": "#2166ac", "index": 2}}}],
              "thresholds": umbrales([(None, "#b35806"), (2, "#bdbdbd"), (3, "#2166ac")])}
b.row([
    (geomap("Los más envejecidos están en CABA y en el interior pampeano: 47 de los 50 primeros",
            f"""SELECT departamento AS "Departamento", {PROV_CORTA} AS "Provincia", latitud, longitud,
       ROUND(pct_70_mas::numeric, 1) AS "Población de 70 años y más"
FROM mart.v_q5_envejecimiento ORDER BY pct_70_mas""",
            "Población de 70 años y más", {"color": {"mode": "thresholds"}, "thresholds": ENV_STEPS, "unit": "percent", "decimals": 0},
            legend=True, size=6,
            desc="Pregunta 5. Porcentaje de la población que tiene 70 años o más (Censo 2022)."), 12, 20),
    (geomap("Casi todo el país crece; los que pierden población (naranja) son pocos y dispersos",
            f"""SELECT departamento AS "Departamento", {PROV_CORTA} AS "Provincia", latitud, longitud,
       CASE clasificacion WHEN 'Decrece' THEN 1 WHEN 'Estable' THEN 2 ELSE 3 END AS "Tendencia 2010-2025"
FROM mart.v_q6_tendencia_poblacional ORDER BY 5 DESC""",
            "Tendencia 2010-2025", TEND_COLOR, legend=False, size=6,
            desc="Pregunta 6. Azul: crece; gris: se mantiene; naranja: pierde población."), 12, 20),
])

b.row([
    (table("Los 10 departamentos más envejecidos",
           f"""SELECT ranking_nacional AS "Puesto", {DEPTO_PROV} AS "Departamento",
       ROUND(pct_70_mas::numeric, 1) AS "70 años y más (%)"
FROM mart.v_q5_envejecimiento ORDER BY ranking_nacional LIMIT 10""",
           overrides=[ov("Puesto", {"custom.width": 70}), ov("70 años y más (%)", {"custom.width": 140, "decimals": 1})]), 12, 11),
    (table("Donde la proyección más se equivocó",
           f"""SELECT {DEPTO_PROV} AS "Departamento", poblacion_proyectada_2022 AS "Proyectado 2022",
       poblacion_censo_2022 AS "Censo 2022",
       CASE WHEN poblacion_censo_2022 < poblacion_proyectada_2022 THEN 'Menos de lo proyectado'
            ELSE 'Más de lo proyectado' END AS "El censo encontró"
FROM mart.v_ext_proyeccion_vs_censo ORDER BY ABS(diferencia_pct) DESC LIMIT 10""",
           desc="Los 10 departamentos con mayor diferencia relativa entre la proyección y el censo.",
           overrides=[ov("Proyectado 2022", {"custom.width": 130}), ov("Censo 2022", {"custom.width": 100}),
                      ov("El censo encontró", {"custom.width": 180})]), 12, 11),
])

D4 = dashboard("obs-demografia", "4 · Demografía: envejecimiento y crecimiento", b, [],
               "Preguntas 5 y 6 y comparación entre la proyección de población y el Censo 2022.")

# =====================================================================
# Tablero 6 — Metodología y calidad
# =====================================================================
b = Board()
b.row([(text("""
### Metodología y calidad de los datos
**Fuentes:** Censo 2022 (INDEC, por radio censal, agregado a departamento) y proyecciones de población por departamento 2010-2025 (INDEC).

**Cálculo del índice:**

1. Cada indicador se pasa a **puntaje z**: cuántos desvíos está el departamento del promedio de los 527. Si el indicador es una carencia (por ejemplo, *sin cloaca*), se le invierte el signo, así **siempre positivo = mejor**.
2. Los puntajes de cada dimensión se promedian y se vuelven a estandarizar, para que las tres dimensiones pesen en la misma escala.
3. Las tres dimensiones se combinan con los pesos del perfil elegido. Con el resultado se arma el ranking (1 = mejor) y los quintos (5 = mejor).

**Datos fuera del índice:** NBI y población de 70 años y más (se usan como contexto) y la tasa de desocupación (ver hallazgo abajo).
"""), 24, 7)])

b.row([
    (table("Los 15 indicadores calculados",
           f"""SELECT dimension AS "Dimensión", nombre AS "Indicador",
       CASE sentido WHEN 1 THEN 'Más alto' WHEN -1 THEN 'Más bajo' ELSE 'Neutro' END AS "Mejor si es",
       en_indice AS "En el índice"
FROM dw.dim_indicador WHERE indicador_key <> 0 AND {VIGENTE}
ORDER BY CASE dimension WHEN 'Vivienda' THEN 1 WHEN 'Educación' THEN 2 WHEN 'Trabajo' THEN 3 ELSE 4 END, en_indice DESC, nombre""",
           overrides=[ov("Dimensión", {"custom.width": 90}), ov("Mejor si es", {"custom.width": 95}),
                      ov("En el índice", {"custom.width": 95}),
                      ov("En el índice", {"custom.cellOptions": {"type": "color-text"}, "mappings": [
                          {"type": "value", "options": {"Sí": {"color": "#4393c3", "index": 0}, "No": {"color": "#8c8c8c", "index": 1}}}]})]), 14, 13),
    (table("Pesos de cada perfil",
           f"""SELECT perfil AS "Perfil", ROUND(100 * peso_vivienda) || ' %' AS "Vivienda",
       ROUND(100 * peso_educacion) || ' %' AS "Educación", ROUND(100 * peso_trabajo) || ' %' AS "Trabajo",
       descripcion AS "Idea"
FROM dw.dim_perfil_ponderacion WHERE perfil_key <> 0 AND {VIGENTE} ORDER BY orden""",
           overrides=[ov(c, {"custom.width": 72}) for c in ["Vivienda", "Educación", "Trabajo"]] +
                     [ov("Perfil", {"custom.width": 105})]), 10, 7),
])
# Hallazgo de desocupación debajo de la tabla de pesos
hall = barchart("Hallazgo: la desocupación casi no se relaciona con el índice",
                """SELECT 'Vivienda' AS "Dimensión", ROUND(correlacion_vivienda::numeric, 2) AS "Correlación con la desocupación" FROM mart.v_hallazgo_desocupacion LIMIT 1
UNION ALL SELECT 'Educación', ROUND(correlacion_educacion::numeric, 2) FROM mart.v_hallazgo_desocupacion LIMIT 1""",
                "Dimensión", show_values="always", decimals=2, color="#8c8c8c",
                desc="Correlación entre la tasa de desocupación y el puntaje de cada dimensión en los 527 departamentos (−1 a 1; cerca de 0 = sin relación). Por eso la desocupación no entra al índice: el trabajo se mide con la tasa de empleo y la cobertura de salud.")
hall["targets"][0]["rawSql"] = """SELECT d AS "Dimensión", ROUND(c::numeric, 2) AS "Correlación con la desocupación"
FROM (SELECT correlacion_vivienda, correlacion_educacion, correlacion_trabajo FROM mart.v_hallazgo_desocupacion LIMIT 1) h,
LATERAL (VALUES (1, 'Vivienda', h.correlacion_vivienda), (2, 'Educación', h.correlacion_educacion),
                (3, 'Trabajo', h.correlacion_trabajo)) AS v(o, d, c)
ORDER BY o"""
hall["fieldConfig"]["defaults"].update({"min": -1, "max": 1})
hall["id"] = b.next_id; b.next_id += 1
hall["gridPos"] = {"x": 14, "y": b.y - 13 + 7, "w": 10, "h": 6}
hall["datasource"] = DS
b.panels.append(hall)

b.row([
    (stat("Controles de calidad que pasan",
          "SELECT COUNT(*) FILTER (WHERE ok) || ' de ' || COUNT(*) AS resultado FROM mart.v_control_calidad",
          fields="/^resultado$/", color_mode="background",
          desc="Se recalculan cada vez que se consulta el tablero, sobre los datos cargados.") | {"fieldConfig": {"defaults": {
              "color": {"mode": "fixed", "fixedColor": "#1b7837"}}, "overrides": []}}, 6, 16),
    (table("Detalle de los controles de calidad",
           """SELECT replace(control, '_', ' ') AS "Control", esperado AS "Esperado", obtenido AS "Obtenido",
       CASE WHEN ok THEN 'OK' ELSE 'FALLA' END AS "Resultado"
FROM mart.v_control_calidad ORDER BY ok, control""",
           overrides=[ov("Esperado", {"custom.width": 110}), ov("Obtenido", {"custom.width": 110}),
                      ov("Resultado", {"custom.width": 90, "custom.cellOptions": {"type": "color-background", "mode": "basic"},
                                       "mappings": [{"type": "value", "options": {"OK": {"color": "#1b7837", "index": 0},
                                                                                  "FALLA": {"color": "#b2182b", "index": 1}}}]})]), 18, 16),
])

D6 = dashboard("obs-metodologia", "6 · Metodología y calidad", b, [],
               "Cómo se calcula el índice, qué indicadores usa y los controles de calidad de la carga.")

for d, f in [(D2, "2_perfiles.json"), (D3, "3_desigualdad.json"), (D4, "4_demografia.json"), (D6, "6_metodologia.json")]:
    with open(os.path.join(OUT, f), "w", encoding="utf-8") as fh:
        json.dump(d, fh, ensure_ascii=False, indent=2)
    print(f, len(d["panels"]), "paneles")
