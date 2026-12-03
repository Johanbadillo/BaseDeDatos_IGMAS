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
        decimal metros_planeados
        decimal diametro_pulgadas FK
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
    UNIDAD {
        int id PK
        varchar nombre
    }
    CONSUMO_COMBUSTIBLE{
        int id PK
        decimal diametro_pulgadas
        decimal galones_por_metro 
    }

```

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
