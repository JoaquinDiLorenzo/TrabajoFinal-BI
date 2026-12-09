# Puesta en marcha

Guía para levantar el Observatorio de Perfiles Territoriales en Windows, macOS o Linux.

Al terminar vas a tener PostgreSQL y Grafana corriendo en Docker, el data warehouse cargado con el ETL de Pentaho y los seis tableros funcionando.

Los comandos se escriben en una terminal (Terminal en macOS y Linux, **cmd** en Windows), parado en la carpeta del repo. Cuando un comando cambia según el sistema, aparecen las dos versiones.

---

## 1. Requisitos

| Programa                                                                                                                                                      | Para qué                                                 | Cómo comprobarlo                                              |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | -------------------------------------------------------------- |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) (en Linux alcanza Docker Engine con el plugin Compose)                                       | Corre PostgreSQL 16 y Grafana 11                          | `docker compose version`                                     |
| [Java 17](https://adoptium.net/temurin/releases/?version=17)                                                                                                   | Lo necesita Pentaho; con versiones más nuevas no arranca | `java -version`                                              |
| [Pentaho Data Integration 9.4 CE](https://www.hitachivantara.com/es-latam/products/pentaho-platform/data-integration-analytics/pentaho-community-edition.html) | El ETL                                                    | Se descomprime el zip y queda una carpeta `data-integration` |

Docker Desktop tiene que estar abierto mientras se usa el proyecto.

Si ya tenés otra versión de Java, no hace falta desinstalarla: en el paso 4 se le indica a Pentaho que use la 17.

---

## 2. Repositorio y datos

1. Bajá el repositorio (o descomprimí el `.zip` entregado) y entrá a la carpeta:

   ```
   git clone https://github.com/JoaquinDiLorenzo/TrabajoFinal-BI.git
   cd TrabajoFinal-BI
   ```
2. Descargá los cuatro archivos `.dbf` del INDEC desde **ENLACE_DRIVE_A_COMPLETAR** y copialos en `data/raw/`. No están en Git porque pesan unos 150 MB.

   | Archivo                                    | Tamaño |
   | ------------------------------------------ | ------- |
   | `IndicadoresPersonas_2022.dbf`           | 64 MB   |
   | `IndicadoresHogares_2022.dbf`            | 54 MB   |
   | `Censo2022.dbf`                          | 37 MB   |
   | `ProyeccionesDepartamento_2010-2025.dbf` | 0,3 MB  |

   Para comprobar que se copiaron bien, [`data/raw/README.md`](data/raw/README.md) tiene el código de verificación de cada uno.

---

## 3. Levantar la base y Grafana

```
cp .env.example .env
docker compose up -d
docker compose ps
```

En Windows, la primera línea es `copy .env.example .env`.

✅ `tabi-postgres` aparece como `healthy` y `tabi-grafana` como `Up`. La primera vez tarda unos minutos porque descarga las imágenes.

❌ Si falla porque un puerto está ocupado, editá `.env`: cambiá `PG_PORT=5432` por `5433` o `GF_PORT=3000` por `3001`. Si cambiaste `PG_PORT`, usá el mismo número en `DW_PORT` en el paso 4.

---

## 4. Configurar Pentaho (una sola vez)

El ETL no tiene rutas ni contraseñas escritas: las lee de seis variables del archivo `kettle.properties`. La conexión a la base (`dw`) ya viene dentro de los archivos del ETL, así que no hace falta crearla.

1. Abrí el archivo, o crealo si no existe (también la carpeta `.kettle`):

   - macOS y Linux: `~/.kettle/kettle.properties`
   - Windows: `C:\Users\<usuario>\.kettle\kettle.properties`
2. Agregá estas líneas (están también en [`etl/kettle.properties.example`](etl/kettle.properties.example)):

   ```
   TABI_HOME=/ruta/absoluta/al/repo
   DW_HOST=localhost
   DW_PORT=5432
   DW_DB=tabi
   DW_USER=tabi
   DW_PASSWORD=tabi
   ```

   `TABI_HOME` es la ruta de la carpeta del repo: la muestra `pwd` (macOS y Linux) o `cd` (Windows) parado dentro de ella. En Windows va con barras normales, por ejemplo `C:/Users/ana/TrabajoFinal-BI`.
3. Si `java -version` no muestra la 17, indicale a Pentaho dónde está Java 17. Se hace en la misma terminal en la que vas a correr el ETL:

   - macOS: no hace falta, el script del paso 5 la busca solo.
   - Linux: `export PENTAHO_JAVA_HOME=/usr/lib/jvm/<carpeta-de-java-17>`
   - Windows: `set PENTAHO_JAVA_HOME=C:\Program Files\Eclipse Adoptium\<carpeta-jdk-17>`

---

## 5. Cargar los datos (ETL)

Un solo job, [`etl/main.kjb`](etl/main.kjb), hace todo: crea las tablas que falten, carga el staging, las dimensiones y los hechos, recrea las vistas y corre 21 controles de calidad. Si un control falla, el job termina con error.

Reemplazá la ruta por la de tu carpeta `data-integration`.

macOS y Linux:

```
PDI_HOME=/ruta/a/data-integration ./scripts/run_etl.sh
```

Windows:

```
set PDI_HOME=C:\ruta\a\data-integration
scripts\run_etl.bat
```

✅ En unos 10 segundos termina con `Kitchen - Finished!` y sin líneas `ERROR`. La salida completa queda en la carpeta `logs/`.

Para confirmar los controles de calidad:

```
docker compose exec postgres psql -U tabi -d tabi -c "SELECT count(*) FILTER (WHERE ok) AS ok, count(*) AS total FROM mart.v_control_calidad"
```

✅ `ok` = 21 y `total` = 21.

El ETL se puede correr las veces que quieras: siempre deja el mismo resultado.

---

## 6. Ver los tableros

Abrí [http://localhost:3000](http://localhost:3000) (o el puerto de `GF_PORT`) con usuario `admin` y contraseña `admin`. Si pide cambiar la contraseña, tocá **Skip**. Entrá a **Dashboards → Observatorio**.

Estos valores tienen que dar igual en cualquier máquina:

| Tablero                          | Valor esperado                                            |
| -------------------------------- | --------------------------------------------------------- |
| 1 · Panorama                    | Comuna 14 (CABA) primera y Ramón Lista (Formosa) última |
| 2 · ¿Importa cómo se pondera? | «120 de 527» y «42 de 527»                            |
| 4 · Demografía                 | Crecen 379, se mantienen 106, pierden población 42       |
| 6 · Metodología y calidad      | «21 de 21»                                              |

---

# Comandos útiles

| Para…                                               | Comando                                                    |
| ---------------------------------------------------- | ---------------------------------------------------------- |
| Apagar la base y Grafana sin perder datos            | `docker compose stop`                                    |
| Volver a levantarlos                                 | `docker compose up -d`                                   |
| Borrar todo y empezar de cero                        | `docker compose down -v`                                 |
| Entrar a la base                                     | `docker compose exec postgres psql -U tabi -d tabi`      |
| Regenerar los tableros después de cambiar el script | `python3 grafana/generar_tableros.py grafana/dashboards` |
