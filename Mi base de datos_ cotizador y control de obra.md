# Mi base de datos: cotizador y control de obra

## Diagrama de relaciones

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

## Tablas más importantes

| Tabla | Para qué sirve |
|---|---|
| `tipo_proyecto` | Guarda el porcentaje de utilidad según el tipo de obra. |
| `rubro` | Guarda Equipos, Materiales, Mano de obra y los demás rubros. |
| `catalogo_precio` | Es la fuente única de precios. |
| `parametro` | Guarda Administración, Imprevistos e IVA para que sean editables. |
| `consumo_combustible` | Guarda el consumo según el diámetro de perforación. |
| `obra` | Guarda los datos generales del proyecto y referencia el consumo mediante `id_consumo_combustible`. |
| `cotizacion` | Identifica la cotización de la obra. |
| `detalle_cotizacion` | Guarda los ítems y las cantidades presupuestadas. |
| `ejecucion_obra` | Guarda los días y metros reales. |
| `gasto_real` | Guarda el gasto real por cada rubro. |



## Disparadores

El script también incluye disparadores (`TRIGGER`) para tareas que sí deben ocurrir automáticamente:

- `antes_insertar_detalle_cotizacion`: toma el precio y la vida útil vigentes del catálogo cuando se agrega una línea.
- `despues_actualizar_catalogo_precio`: guarda el cambio de precio en `historial_precio`.
- `auditar_actualizacion_catalogo_precio`: registra cambios del catálogo en `auditoria`.
- `auditar_insertar_detalle_cotizacion` y `auditar_eliminar_detalle_cotizacion`: conservan altas y eliminaciones de líneas.
- `auditar_cambio_gasto_real`, `auditar_insertar_gasto_real` y `auditar_eliminar_gasto_real`: conservan el historial de gastos reales.