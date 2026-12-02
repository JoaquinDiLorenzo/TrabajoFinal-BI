# Puesta en marcha del proyecto

Guía para levantar el Observatorio de Perfiles Territoriales en una Mac, paso a paso, tal como se probó el 2/12/2026 en una MacBook Air con chip Apple. Lleva unos 30 minutos la primera vez, la mayor parte en descargas.

Al terminar vas a tener:

- PostgreSQL 16 y Grafana 11 corriendo en Docker.
- Spoon (la interfaz gráfica de PDI) conectado a la base con la conexión `dw`.

Cada paso dice qué tenés que ver si salió bien (✅) y qué hacer si no (❌). Todos los comandos se escriben en la app **Terminal**.

---

## 0. Requisitos

| Programa | Para qué | Cómo comprobar que lo tenés |
| --- | --- | --- |
| Docker Desktop | Corre PostgreSQL y Grafana | `docker --version` |
| Git | Clonar el repo | `git --version` |
| Pentaho Data Integration (PDI) | El ETL; su interfaz gráfica se llama **Spoon** | Ver paso 5.1 |
| Java 17 | Lo necesita PDI | `/usr/libexec/java_home -V` |

**Docker Desktop:** si no lo tenés, descargalo de <https://www.docker.com/products/docker-desktop/> (versión "Apple Silicon" si tu Mac tiene chip M1, M2, M3 o M4). Abrilo una vez y esperá a que el ícono de la ballena de la barra de menú deje de moverse.

**Java 17:** el comando `/usr/libexec/java_home -V` tiene que listar una línea con `17.0`. Si no aparece, instalá Temurin 17 desde <https://adoptium.net/temurin/releases/?version=17> (macOS, aarch64, JDK, `.pkg`). Tener además otras versiones (por ejemplo Java 25) no molesta: PDI va a usar la 17 porque se lo indicamos al abrirlo.

---

## 1. Clonar el repo y copiar los datos

1. Cloná el repositorio donde prefieras (en este ejemplo, el Escritorio) y entrá a la carpeta:
   ```
   cd ~/Desktop
   git clone <url-del-repo> TrabajoFinal-BI
   cd TrabajoFinal-BI
   ```
2. **Copiá los datos de origen.** Los cuatro `.dbf` del INDEC no están en Git porque pesan unos 150 MB. Pediselos a un compañero o sacalos del zip `indec` y copialos en `data/raw/`:
   - `IndicadoresPersonas_2022.dbf`
   - `IndicadoresHogares_2022.dbf`
   - `Censo2022.dbf`
   - `ProyeccionesDepartamento_2010-2025.dbf`
3. Verificá que la copia esté completa:
   ```
   ls -la data/raw/
   ```
   ✅ Esperado: los cuatro archivos, con tamaños cercanos a 64 MB, 54 MB, 37 MB y 0,3 MB. Si querés comprobarlos byte por byte, [`data/raw/README.md`](data/raw/README.md) tiene los códigos de verificación.

---

## 2. Configurar los puertos (`.env`)

4. Fijate si algo ya usa los puertos de PostgreSQL (5432) y Grafana (3000):
   ```
   lsof -nP -iTCP:5432 -sTCP:LISTEN
   lsof -nP -iTCP:3000 -sTCP:LISTEN
   ```
   ✅ Esperado: ninguna salida (los puertos están libres).
5. Creá tu archivo de configuración local:
   ```
   cp .env.example .env
   ```
   ❌ Si en el paso 4 el 5432 estaba ocupado (por ejemplo, por otro PostgreSQL instalado), abrí el archivo con `open -e .env` y cambiá `PG_PORT=5432` por `PG_PORT=5433`. Si el ocupado era el 3000, cambiá `GF_PORT=3000` por `GF_PORT=3001`. Anotá los cambios: los vas a usar en los pasos 3 y 5.

El `.env` no se sube a Git: es de cada máquina.

---

## 3. Levantar PostgreSQL y Grafana

6. Con Docker Desktop abierto:
   ```
   docker compose up -d
   ```
   La primera vez descarga las imágenes y tarda unos minutos.
   ✅ Esperado: al final, `Container tabi-postgres Healthy` (o `Started`) y `Container tabi-grafana Started`.
7. Revisá el estado:
   ```
   docker compose ps
   ```
   ✅ Esperado: `tabi-postgres` en estado `Up … (healthy)` y `tabi-grafana` en `Up`.
8. Comprobá la base de datos:
   ```
   docker compose exec postgres psql -U tabi -d tabi -c "select version();"
   docker compose exec postgres psql -U tabi -d tabi -c "\du"
   ```
   ✅ Esperado: la primera línea empieza con `PostgreSQL 16.`; en la segunda aparecen los usuarios `grafana_ro` y `tabi`.
   ❌ Si `grafana_ro` no aparece, el volumen de la base ya existía de antes y el script de inicio no corrió. Recrealo (esto borra la base; al principio está vacía):
   ```
   docker compose down -v
   docker compose up -d
   ```

---

## 4. Comprobar Grafana

9. Abrí <http://localhost:3000> (o el puerto de `GF_PORT`). Entrá con usuario `admin` y contraseña `admin`. Si te pide cambiarla, podés tocar **Skip**.
10. Abrí directamente la fuente de datos del proyecto:
    <http://localhost:3000/connections/datasources/edit/tabi-dw>
    Abajo de todo, tocá **Test**.
    ✅ Esperado: cartel verde *Database Connection OK*.
    ❌ Si la página dice que no existe, comprobá que Grafana la haya creado:
    ```
    curl -s -u admin:admin http://localhost:3000/api/datasources
    ```
    Tiene que aparecer `"name":"TABI DW"`. Si la lista está vacía, mirá el log con `docker compose logs grafana 2>&1 | grep -i -E "datasource|provision"`.
    ❌ Si Grafana no ve los archivos del repo: Configuración del Sistema → Privacidad y seguridad → Archivos y carpetas → Docker → activar la carpeta donde está el repo (por ejemplo, "Carpeta Escritorio"). Después, reiniciá Docker Desktop y corré `docker compose down -v && docker compose up -d`.

En este punto Grafana conecta, pero todavía no ve tablas: los permisos sobre los esquemas se crean en la Fase 2.

Los mensajes `database is locked`, `plugins` o `alerting` en el log de Grafana son normales y no indican ningún problema.

---

## 5. Abrir Spoon (PDI)

### 5.1 Encontrar dónde está instalado

Spoon es la interfaz gráfica de PDI. No se abre desde Aplicaciones: se lanza con el archivo `spoon.sh` que viene dentro de la carpeta `data-integration`. Para encontrarla:

```
find ~ /Applications -maxdepth 5 \( -iname "spoon.sh" -o -iname "Data Integration.app" \) 2>/dev/null
```

✅ Esperado: una o más rutas terminadas en `/data-integration/spoon.sh` (por ejemplo, `~/Downloads/data-integration/spoon.sh`).

No uses `mdfind`: Spotlight no siempre indexa esa carpeta. Y si pegás comandos con `*`, zsh corta el comando entero cuando un patrón no encuentra nada.

❌ Si no tenés PDI, descargá `pdi-ce-9.4.0.0-343.zip` (Pentaho Data Integration, Base Install) desde la [página de Pentaho Community Edition](https://www.hitachivantara.com/es-latam/products/pentaho-platform/data-integration-analytics/pentaho-community-edition.html), descomprimilo y quitá el bloqueo de macOS con `xattr -dr com.apple.quarantine <carpeta>/data-integration`.

### 5.2 Abrirlo con Java 17

Reemplazá la ruta por la que encontraste en 5.1:

```
cd ~/Downloads/data-integration
export PENTAHO_JAVA_HOME=$(/usr/libexec/java_home -v 17)
./spoon.sh
```

✅ Esperado: en uno o dos minutos aparece la ventana de Spoon. **Dejá esa Terminal abierta** mientras uses Spoon; para correr otros comandos, abrí una pestaña nueva con Cmd+T.

La línea `export` es importante: si la Mac tiene una versión de Java más nueva por defecto (por ejemplo, la 25), PDI suele no arrancar con ella.

❌ Si no abre, probá con doble clic en `Data Integration.app` (en la misma carpeta) y revisá las últimas líneas de la Terminal.

**Usá siempre la misma copia de PDI.** La conexión y las variables se guardan en `~/.kettle`, que comparten todas las copias, pero conviene no mezclar versiones.

---

## 6. Variables de PDI (`kettle.properties`)

Las transformaciones del proyecto no tienen rutas ni contraseñas escritas: las leen de estas variables. Así funcionan igual en todas las máquinas.

11. En Spoon: menú **Edit** → **Edit the kettle.properties file**. Se abre una tabla *Variable / Value*. Si ya tiene filas de la cursada, no las borres. Agregá estas seis:

    | Variable | Value |
    | --- | --- |
    | `TABI_HOME` | ruta absoluta del repo en **tu** máquina, por ejemplo `/Users/<tu-usuario>/Desktop/TrabajoFinal-BI` |
    | `DW_HOST` | `localhost` |
    | `DW_PORT` | `5432` (o `5433` si lo cambiaste en el paso 5) |
    | `DW_DB` | `tabi` |
    | `DW_USER` | `tabi` |
    | `DW_PASSWORD` | `tabi` |

    Para saber la ruta exacta del repo, corré `pwd` en la Terminal estando dentro de la carpeta. Tocá **OK** para guardar.
    Si la opción no aparece en el menú, cerrá Spoon y editá el archivo con `open -e ~/.kettle/kettle.properties`, agregando una línea por variable con el formato `DW_HOST=localhost`. La plantilla está en [`etl/kettle.properties.example`](etl/kettle.properties.example).
12. **Reiniciá Spoon** (File → Exit y volver a correr `./spoon.sh`). Las variables solo se leen al arrancar.

---

## 7. Crear la conexión `dw`

13. **File** → **New** → **Transformation**.
14. Panel izquierdo, pestaña **View** → clic derecho en **Database connections** → **New**.
15. Completá:
    - **Connection name:** `dw` (en minúscula, exactamente así: todas las transformaciones del proyecto la buscan con ese nombre)
    - **Connection type:** PostgreSQL
    - **Access:** Native (JDBC)
    - **Host name:** `${DW_HOST}`
    - **Database name:** `${DW_DB}`
    - **Port number:** `${DW_PORT}`
    - **Username:** `${DW_USER}`
    - **Password:** `${DW_PASSWORD}`
16. Tocá **Test**.
    ✅ Esperado: *Connection to database [dw] is OK*.
    ❌ Si el error menciona `${DW_HOST}` o "unknown host", Spoon no leyó las variables: revisá el paso 11 y que hayas reiniciado Spoon.
    ❌ Si dice "Connection refused", Docker no está corriendo: revisá con `docker compose ps`.
17. **OK**. Después, clic derecho sobre `dw` → **Share**. El nombre pasa a negrita: queda disponible en todas las transformaciones.
18. Cerrá la transformación sin guardarla (**File** → **Close** → **No**). La conexión compartida ya quedó guardada en `~/.kettle/shared.xml`.

---

## 8. Listo

Si llegaste hasta acá con todos los ✅, el entorno está completo. Qué hacer después depende de la fase en la que esté el proyecto: ver [`docs/roadmap.md`](docs/roadmap.md).

---

## Uso diario

| Para… | Comando (dentro de la carpeta del repo) |
| --- | --- |
| Levantar la base y Grafana | `docker compose up -d` |
| Ver si están corriendo | `docker compose ps` |
| Apagarlos sin perder datos | `docker compose stop` |
| Borrar todo y empezar de cero (se pierden los datos cargados) | `docker compose down -v` y después `docker compose up -d` |
| Abrir Spoon | `cd <carpeta>/data-integration`, `export PENTAHO_JAVA_HOME=$(/usr/libexec/java_home -v 17)`, `./spoon.sh` |
| Entrar a la base desde la Terminal | `docker compose exec postgres psql -U tabi -d tabi` |

Docker Desktop tiene que estar abierto para que funcione cualquiera de los comandos `docker`.

---

## Problemas conocidos

| Síntoma | Causa | Solución |
| --- | --- | --- |
| No encuentro "TABI DW" en Connections → Data sources | Se buscó en otra pantalla | Entrar directo a <http://localhost:3000/connections/datasources/edit/tabi-dw> |
| `grafana_ro` no aparece en `\du` | El volumen de la base es de una corrida anterior | `docker compose down -v` y `docker compose up -d` |
| `docker compose up` falla por un puerto | Otro programa usa el 5432 o el 3000 | Cambiar `PG_PORT` o `GF_PORT` en `.env` (y `DW_PORT` en kettle.properties) |
| Spoon no abre o se cierra al arrancar | Java demasiado nuevo | Abrirlo con la línea `export PENTAHO_JAVA_HOME=...` del paso 5.2 |
| `zsh: no matches found` | Un patrón con `*` no encontró archivos y zsh cortó el comando | Usar el comando `find` del paso 5.1 |
| `mdfind` no encuentra PDI aunque esté instalado | Spotlight no indexa esa carpeta | Usar el comando `find` del paso 5.1 |
| La conexión `dw` falla con `${DW_HOST}` | Spoon no leyó `kettle.properties` | Revisar las variables y reiniciar Spoon |

## En Windows

Los pasos son los mismos con estas diferencias:

- Docker Desktop, con el backend WSL 2.
- `copy .env.example .env` en lugar de `cp`.
- Spoon se abre con `Spoon.bat`, dentro de `data-integration`.
- `kettle.properties` está en `C:\Users\<usuario>\.kettle\` y `TABI_HOME` va con barras normales: `C:/Users/<usuario>/.../TrabajoFinal-BI`.
