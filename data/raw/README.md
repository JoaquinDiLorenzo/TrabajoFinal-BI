# data/raw — datos de origen (no se versionan)

Esta carpeta está ignorada por Git: los archivos pesan unos 150 MB. Cada integrante copia acá estos cuatro `.dbf`, tomados del zip `indec` (carpetas del mismo nombre):

| Archivo | Tamaño | Contenido |
| --- | --- | --- |
| `IndicadoresPersonas_2022.dbf` | 64 MB | Censo 2022 por radio: sexo, edad, educación, cobertura de salud |
| `IndicadoresHogares_2022.dbf` | 54 MB | Censo 2022 por radio: condiciones de la vivienda y NBI |
| `Censo2022.dbf` | 37 MB | Censo 2022 por radio: actividad, empleo, desocupación |
| `ProyeccionesDepartamento_2010-2025.dbf` | 0,3 MB | Proyecciones de población por departamento 2010-2025 |

Solo se necesita el `.dbf` (PDI lo lee con el paso XBase input); los `.shp`, `.shx`, `.prj` y `.cpg` no hacen falta.

Para verificar que la copia es correcta: `shasum -a 256 -c SHA256SUMS` (Mac) con este contenido:

```
802bca897216b613b1a0b5a23321d477ee7fb6fc44ecece3813a0c54dcc10197  Censo2022.dbf
69ed0dedbe872fb9df8a13904f9551690f72af903771d66e3b6f92e44890473d  IndicadoresHogares_2022.dbf
3c6931ebc85ba8ad9fce0ddd9d10d3622a5a39f2345778619e8e4c952c0a0e56  IndicadoresPersonas_2022.dbf
6aec1bc093effa82cb6d42be2cb2fcba51d798287ff7ddfb170280c4d2f027a9  ProyeccionesDepartamento_2010-2025.dbf
```

El significado de cada columna está en `docs/diccionario_datos.md`.
