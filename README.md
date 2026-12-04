# Base de datos IGMAS

Base de datos MySQL del sistema **IGMAS: cotizador y control de obra**.

Este repositorio contiene el modelo relacional, el script de creación, los datos iniciales, las vistas de consulta, los disparadores y las estructuras de auditoría utilizadas por el backend y el frontend del sistema.

## Repositorios relacionados

- **Frontend:** [Front_IGMAS](https://github.com/Johanbadillo/Front_IGMAS)

- **Backend:** [Backend_IGMAS](https://github.com/Johanbadillo/Backend_IGMAS.git)


## Propósito

La base de datos permite administrar el ciclo completo de una obra:

- Clasificar la obra por tipo de proyecto.

- Definir los metros y días planeados.

- Asociar un diámetro y consumo de combustible.

- Crear cotizaciones para cada obra.

- Registrar los detalles presupuestados.

- Consultar precios y unidades desde un catálogo centralizado.

- Registrar la ejecución real de la obra.

- Registrar los gastos reales por rubro.

- Comparar el presupuesto con la ejecución.

- Mantener el historial de cambios de precios, detalles y gastos.

## Requisitos

- MySQL 8.0 o una versión compatible.

## Instalación

1. Instala e inicia el servidor MySQL.

1. Descarga o clona este repositorio.

1. Abre el script SQL principal incluido en el proyecto.

1. Ejecútalo desde MySQL Workbench, la consola de MySQL o una herramienta equivalente.

1. Verifica que se hayan creado las tablas, los datos iniciales, las vistas y los triggers.

1. Configura el backend para conectarse a la base de datos creada.


El nombre definitivo de la base de datos debe coincidir con el nombre configurado en el backend.

## Modelo relacional

```mermaid
erDiagram
    TIPO_PROYECTO ||--o{ OBRA : clasifica
    CONSUMO_COMBUSTIBLE ||--o{ OBRA : define_diametro
    OBRA ||--o{ COTIZACION : tiene
    COTIZACION ||--o{ DETALLE_COTIZACION : contiene
    CATALOGO_PRECIO ||--o{ DETALLE_COTIZACION : utiliza
    RUBRO ||--o{ CATALOGO_PRECIO : agrupa
    UNIDAD ||--o{ CATALOGO_PRECIO : mide
    COTIZACION ||--o| EJECUCION_OBRA : controla
    COTIZACION ||--o{ GASTO_REAL : registra
    RUBRO ||--o{ GASTO_REAL : clasifica

    TIPO_PROYECTO {
        int id PK
        varchar nombre
        decimal porcentaje_utilidad
    }
    OBRA {
        int id PK
        varchar nombre
        int id_tipo_proyecto FK
        int id_consumo_combustible FK
        decimal metros_planeados
        decimal dias_planeados
        enum estado
    }
    COTIZACION {
        int id PK
        int id_obra FK
        varchar codigo UK
        date fecha
        enum estado
    }
    DETALLE_COTIZACION {
        int id PK
        int id_cotizacion FK
        int id_catalogo FK
        decimal cantidad
        enum tipo_calculo
    }
    CATALOGO_PRECIO {
        int id PK
        varchar nombre
        int id_rubro FK
        int id_unidad FK
        decimal precio_unitario
        decimal vida_util_metros
    }
    RUBRO {
        int id PK
        varchar nombre
        int orden
    }
    EJECUCION_OBRA {
        int id PK
        int id_cotizacion FK
        decimal dias_reales
        decimal metros_reales
    }
    GASTO_REAL {
        int id PK
        int id_cotizacion FK
        int id_rubro FK
        decimal valor_real
    }
```

## Tablas principales

| Tabla | Propósito |
| --- | --- |
| `tipo_proyecto` | Guarda los tipos de obra y el porcentaje de utilidad correspondiente. |
| `rubro` | Clasifica los costos, por ejemplo equipos, materiales, mano de obra, transporte, combustible, alimentación y diversos. |
| `unidad` | Define la unidad de medida utilizada por los elementos del catálogo. |
| `catalogo_precio` | Es la fuente central de precios, unidades y vida útil de los elementos cotizables. |
| `parametro` | Guarda porcentajes editables como administración, imprevistos e IVA. |
| `consumo_combustible` | Guarda el consumo de combustible según el diámetro de perforación. |
| `obra` | Guarda los datos generales del proyecto y referencia el consumo mediante `id_consumo_combustible`. |
| `cotizacion` | Identifica la cotización asociada a una obra. |
| `detalle_cotizacion` | Guarda los ítems, cantidades y valores utilizados en el presupuesto. |
| `ejecucion_obra` | Guarda los días y metros ejecutados realmente. |
| `gasto_real` | Guarda el gasto ejecutado por cotización y rubro. |
| `historial_precio` | Conserva los cambios realizados a los precios del catálogo. |
| `auditoria` | Registra operaciones relevantes de inserción, actualización y eliminación. |

## Organización de una obra

```
OBRA
│
├── COTIZACION
│   │
│   └── DETALLE_COTIZACION
│       ├── Equipos
│       ├── Materiales
│       ├── Mano de obra
│       ├── Transporte
│       ├── Combustible
│       ├── Alimentación
│       └── Diversos
│
├── EJECUCION_OBRA
│   ├── Días reales
│   └── Metros reales
│
└── GASTO_REAL
    ├── Equipos
    ├── Materiales
    ├── Mano de obra
    ├── Transporte
    ├── Combustible
    ├── Alimentación
    └── Diversos
```

## Vistas de consulta

Las vistas entregan la información calculada que consume el backend:

- `vista_detalle_cotizacion`: muestra cada ítem de una cotización con su subtotal.

- `vista_resumen_cotizacion`: muestra costos directos, administración, imprevistos, utilidad, IVA y total.

- `vista_presupuesto_vs_real`: compara el presupuesto con el gasto real por rubro y muestra la desviación.

- `vista_control_obra`: muestra sobrecostos, utilidad real y rendimiento de la obra.

Las vistas no almacenan los totales de forma permanente. Los cálculos se realizan nuevamente cada vez que se consultan. Por eso, el resultado se actualiza cuando se modifica una cantidad, se agrega o elimina un detalle o se registra un gasto real.

Consultas de validación:

```sql
SELECT * FROM vista_detalle_cotizacion;
SELECT * FROM vista_resumen_cotizacion;
SELECT * FROM vista_presupuesto_vs_real;
SELECT * FROM vista_control_obra;
```

## Triggers y auditoría

El script incluye triggers para automatizar tareas y conservar el historial de cambios:

- `antes_insertar_detalle_cotizacion`: toma el precio y la vida útil vigentes del catálogo al agregar una línea.

- `despues_actualizar_catalogo_precio`: registra el cambio de precio en `historial_precio`.

- `auditar_actualizacion_catalogo_precio`: registra actualizaciones del catálogo en `auditoria`.

- `auditar_insertar_detalle_cotizacion`: registra la creación de líneas de cotización.

- `auditar_eliminar_detalle_cotizacion`: registra la eliminación de líneas de cotización.

- `auditar_cambio_gasto_real`: registra modificaciones de gastos reales.

- `auditar_insertar_gasto_real`: registra nuevos gastos reales.

- `auditar_eliminar_gasto_real`: registra la eliminación de gastos reales.

El precio también queda guardado en `detalle_cotizacion`. De esta manera, si el precio actual del catálogo cambia, las cotizaciones nuevas utilizan el precio actualizado, mientras que las cotizaciones anteriores conservan el valor utilizado originalmente.

## Relación con el backend

El backend Spring Boot se conecta a esta base de datos mediante JPA y expone los endpoints REST que utiliza el frontend.

El backend consulta principalmente las entidades y recursos relacionados con:

```
obra
cotizacion
detalle-cotizacion
gasto-real
ejecucion-obra
parametro
rubro
tipo-proyecto
consumo-combustible
catalogo-precio
```

El frontend consume estos datos desde el backend, normalmente en:

```
http://localhost:8080
```

La base de datos no se consulta directamente desde el navegador. La comunicación correcta es:

```
Frontend → Backend Spring Boot → MySQL
```

## Caso de prueba

El sistema puede utilizar el caso de una perforación de **120 metros lineales para anclajes de un talud**, con diámetro de **4 pulgadas** y una duración planeada de **6 días**.

La ejecución real corresponde a **120 metros en 7 días**, lo que permite validar:

- Diferencias entre días planeados y reales.

- Diferencias entre metros planeados y reales.

- Gastos reales por rubro.

- Sobrecostos.

- Utilidad real.

- Rendimiento de la obra.

## Validaciones después de la instalación

Después de ejecutar el script, se recomienda confirmar que existan las tablas principales:

```sql
SHOW TABLES;
```

Para revisar las vistas:

```sql
SHOW FULL TABLES WHERE TABLE_TYPE = 'VIEW';
```

Para revisar los triggers:

```sql
SHOW TRIGGERS;
```

También se pueden consultar los datos iniciales:

```sql
SELECT * FROM tipo_proyecto;
SELECT * FROM rubro;
SELECT * FROM unidad;
SELECT * FROM parametro;
SELECT * FROM consumo_combustible;
SELECT * FROM catalogo_precio;
```

## Notas importantes

- El script SQL debe ejecutarse antes de iniciar el backend.

- Las credenciales de MySQL deben configurarse en el backend y no deben publicarse en el repositorio.

- Las tablas, vistas y triggers deben conservar sus nombres para que coincidan con las consultas y entidades del backend.

- Las vistas calculan los resultados actuales y los triggers se encargan de copiar precios históricos y registrar cambios.
