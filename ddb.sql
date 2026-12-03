-- =============================================================
-- BASE DE DATOS DEL COTIZADOR Y CONTROL DE OBRA
-- =============================================================

DROP DATABASE IF EXISTS cotizador_obra;
CREATE DATABASE cotizador_obra;
USE cotizador_obra;

-- -------------------------------------------------------------
-- TABLAS DE APOYO
-- -------------------------------------------------------------

CREATE TABLE tipo_proyecto(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    nombre VARCHAR(80) NOT NULL,
    porcentaje_utilidad DECIMAL(8,5) NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE rubro(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    nombre VARCHAR(80) NOT NULL,
    orden INT NOT NULL
);

CREATE TABLE unidad(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    nombre VARCHAR(50) NOT NULL
);

CREATE TABLE parametro(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    codigo VARCHAR(50) NOT NULL UNIQUE,
    nombre VARCHAR(80) NOT NULL,
    valor DECIMAL(12,6) NOT NULL,
    descripcion VARCHAR(200)
);

CREATE TABLE consumo_combustible(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    diametro_pulgadas DECIMAL(5,2) NOT NULL UNIQUE,
    galones_por_metro DECIMAL(10,4) NOT NULL
);

-- -------------------------------------------------------------
-- CATALOGO DE PRECIOS
-- -------------------------------------------------------------

CREATE TABLE catalogo_precio(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    nombre VARCHAR(100) NOT NULL,
    id_rubro INT NOT NULL,
    id_unidad INT NOT NULL,
    precio_unitario DECIMAL(15,2) NOT NULL,
    vida_util_metros DECIMAL(12,2),
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    FOREIGN KEY (id_rubro) REFERENCES rubro(id),
    FOREIGN KEY (id_unidad) REFERENCES unidad(id)
);

-- -------------------------------------------------------------
-- OBRA Y COTIZACION
-- -------------------------------------------------------------

CREATE TABLE obra(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    nombre VARCHAR(150) NOT NULL,
    id_tipo_proyecto INT NOT NULL,
    id_consumo_combustible INT NOT NULL,
    metros_planeados DECIMAL(12,2) NOT NULL,
    dias_planeados DECIMAL(10,2) NOT NULL,
    estado ENUM('BORRADOR','COTIZADA','EN_EJECUCION','CERRADA') NOT NULL DEFAULT 'BORRADOR',
    FOREIGN KEY (id_tipo_proyecto) REFERENCES tipo_proyecto(id),
    FOREIGN KEY (id_consumo_combustible) REFERENCES consumo_combustible(id)
);

CREATE TABLE cotizacion(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    id_obra INT NOT NULL,
    codigo VARCHAR(50) NOT NULL UNIQUE,
    fecha DATE NOT NULL,
    estado ENUM('BORRADOR','APROBADA','CANCELADA') NOT NULL DEFAULT 'BORRADOR',
    observacion VARCHAR(250),
    FOREIGN KEY (id_obra) REFERENCES obra(id)
);

CREATE TABLE detalle_cotizacion(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    id_cotizacion INT NOT NULL,
    id_catalogo INT NOT NULL,
    cantidad DECIMAL(14,4) NOT NULL,
    precio_unitario DECIMAL(15,2) NOT NULL,
    vida_util_metros DECIMAL(12,2),
    tipo_calculo ENUM('NORMAL','DESGASTE','COMBUSTIBLE') NOT NULL DEFAULT 'NORMAL',
    FOREIGN KEY (id_cotizacion) REFERENCES cotizacion(id),
    FOREIGN KEY (id_catalogo) REFERENCES catalogo_precio(id)
);

-- -------------------------------------------------------------
-- CONTROL DE LO REALMENTE EJECUTADO
-- -------------------------------------------------------------

CREATE TABLE ejecucion_obra(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    id_cotizacion INT NOT NULL UNIQUE,
    dias_reales DECIMAL(10,2) NOT NULL,
    metros_reales DECIMAL(12,2) NOT NULL,
    fecha_ejecucion DATE,
    observacion VARCHAR(250),
    FOREIGN KEY (id_cotizacion) REFERENCES cotizacion(id)
);

CREATE TABLE gasto_real(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    id_cotizacion INT NOT NULL,
    id_rubro INT NOT NULL,
    valor_real DECIMAL(15,2) NOT NULL,
    observacion VARCHAR(250),
    FOREIGN KEY (id_cotizacion) REFERENCES cotizacion(id),
    FOREIGN KEY (id_rubro) REFERENCES rubro(id),
    UNIQUE (id_cotizacion, id_rubro)
);

CREATE TABLE auditoria(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    tabla_afectada VARCHAR(80) NOT NULL,
    operacion ENUM('INSERT','UPDATE','DELETE') NOT NULL,
    id_registro INT,
    fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario VARCHAR(100) NOT NULL,
    valor_anterior JSON,
    valor_nuevo JSON
);

CREATE TABLE historial_precio(
    id INT PRIMARY KEY AUTO_INCREMENT NOT NULL,
    id_catalogo INT NOT NULL,
    precio_anterior DECIMAL(15,2) NOT NULL,
    precio_nuevo DECIMAL(15,2) NOT NULL,
    fecha_cambio DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario VARCHAR(100) NOT NULL,
    FOREIGN KEY (id_catalogo) REFERENCES catalogo_precio(id)
);

-- -------------------------------------------------------------
-- DISPARADORES DE CONTROL
-- -------------------------------------------------------------

DELIMITER $$

CREATE TRIGGER antes_insertar_detalle_cotizacion
BEFORE INSERT ON detalle_cotizacion
FOR EACH ROW
BEGIN
    DECLARE precio DECIMAL(15,2);
    DECLARE vida DECIMAL(12,2);

    SELECT precio_unitario, vida_util_metros
    INTO precio, vida
    FROM catalogo_precio
    WHERE id = NEW.id_catalogo AND activo = TRUE;

    IF precio IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'El producto no existe o esta inactivo en el catalogo';
    END IF;

    SET NEW.precio_unitario = precio;
    SET NEW.vida_util_metros = vida;
END$$

CREATE TRIGGER despues_actualizar_catalogo_precio
AFTER UPDATE ON catalogo_precio
FOR EACH ROW
BEGIN
    IF OLD.precio_unitario <> NEW.precio_unitario THEN
        INSERT INTO historial_precio
        (id_catalogo, precio_anterior, precio_nuevo, usuario)
        VALUES
        (NEW.id, OLD.precio_unitario, NEW.precio_unitario, CURRENT_USER());
    END IF;
END$$

CREATE TRIGGER auditar_actualizacion_catalogo_precio
AFTER UPDATE ON catalogo_precio
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_anterior, valor_nuevo)
    VALUES
    ('catalogo_precio', 'UPDATE', NEW.id, CURRENT_USER(),
     JSON_OBJECT('nombre', OLD.nombre, 'precio_unitario', OLD.precio_unitario, 'activo', OLD.activo),
     JSON_OBJECT('nombre', NEW.nombre, 'precio_unitario', NEW.precio_unitario, 'activo', NEW.activo));
END$$

CREATE TRIGGER auditar_cambio_detalle_cotizacion
AFTER UPDATE ON detalle_cotizacion
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_anterior, valor_nuevo)
    VALUES
    ('detalle_cotizacion', 'UPDATE', NEW.id, CURRENT_USER(),
     JSON_OBJECT('cantidad', OLD.cantidad, 'tipo_calculo', OLD.tipo_calculo),
     JSON_OBJECT('cantidad', NEW.cantidad, 'tipo_calculo', NEW.tipo_calculo));
END$$

CREATE TRIGGER auditar_insertar_detalle_cotizacion
AFTER INSERT ON detalle_cotizacion
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_nuevo)
    VALUES
    ('detalle_cotizacion', 'INSERT', NEW.id, CURRENT_USER(),
     JSON_OBJECT('id_cotizacion', NEW.id_cotizacion, 'id_catalogo', NEW.id_catalogo,
                 'cantidad', NEW.cantidad, 'precio_unitario', NEW.precio_unitario));
END$$

CREATE TRIGGER auditar_eliminar_detalle_cotizacion
AFTER DELETE ON detalle_cotizacion
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_anterior)
    VALUES
    ('detalle_cotizacion', 'DELETE', OLD.id, CURRENT_USER(),
     JSON_OBJECT('id_cotizacion', OLD.id_cotizacion, 'id_catalogo', OLD.id_catalogo,
                 'cantidad', OLD.cantidad, 'precio_unitario', OLD.precio_unitario));
END$$

CREATE TRIGGER auditar_cambio_gasto_real
AFTER UPDATE ON gasto_real
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_anterior, valor_nuevo)
    VALUES
    ('gasto_real', 'UPDATE', NEW.id, CURRENT_USER(),
     JSON_OBJECT('valor_real', OLD.valor_real, 'observacion', OLD.observacion),
     JSON_OBJECT('valor_real', NEW.valor_real, 'observacion', NEW.observacion));
END$$

CREATE TRIGGER auditar_insertar_gasto_real
AFTER INSERT ON gasto_real
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_nuevo)
    VALUES
    ('gasto_real', 'INSERT', NEW.id, CURRENT_USER(),
     JSON_OBJECT('id_cotizacion', NEW.id_cotizacion, 'id_rubro', NEW.id_rubro,
                 'valor_real', NEW.valor_real));
END$$

CREATE TRIGGER auditar_eliminar_gasto_real
AFTER DELETE ON gasto_real
FOR EACH ROW
BEGIN
    INSERT INTO auditoria
    (tabla_afectada, operacion, id_registro, usuario, valor_anterior)
    VALUES
    ('gasto_real', 'DELETE', OLD.id, CURRENT_USER(),
     JSON_OBJECT('id_cotizacion', OLD.id_cotizacion, 'id_rubro', OLD.id_rubro,
                 'valor_real', OLD.valor_real));
END$$

DELIMITER ;

-- -------------------------------------------------------------
-- DATOS INICIALES
-- -------------------------------------------------------------

INSERT INTO tipo_proyecto (nombre, porcentaje_utilidad) VALUES
('Construccion solo mano de obra', 0.30000),
('Construccion con materiales', 0.12000),
('Consultoria', 0.20000);

INSERT INTO rubro (nombre, orden) VALUES
('Equipos', 1),
('Materiales', 2),
('Mano de obra', 3),
('Transporte', 4),
('Combustible', 5),
('Alimentacion e hidratacion', 6),
('Diversos', 7);

INSERT INTO unidad (nombre) VALUES
('dia'),
('unidad'),
('metro'),
('bulto 50 kg'),
('viaje'),
('galon'),
('persona-dia'),
('paso');

INSERT INTO parametro (codigo, nombre, valor, descripcion) VALUES
('ADMINISTRACION', 'Administracion', 0.100000, 'Porcentaje aplicado a los costos directos'),
('IMPREVISTOS', 'Imprevistos', 0.050000, 'Porcentaje aplicado a los costos directos'),
('IVA', 'IVA', 0.190000, 'Porcentaje aplicado unicamente sobre la utilidad');

INSERT INTO consumo_combustible (diametro_pulgadas, galones_por_metro) VALUES
(3.00, 0.3000),
(4.00, 0.4500),
(6.00, 0.7000);

INSERT INTO catalogo_precio (nombre, id_rubro, id_unidad, precio_unitario, vida_util_metros) VALUES
('Compresor', 1, 1, 450000, NULL),
('Perforadora', 1, 1, 350000, NULL),
('Broca de 4 pulgadas', 1, 2, 2400000, 1000),
('Barra de anclaje', 2, 3, 38000, NULL),
('Cemento para lechada', 2, 4, 34000, NULL),
('Platina y tuerca de anclaje', 2, 2, 45000, NULL),
('Operador de perforadora', 3, 1, 180000, NULL),
('Ayudante', 3, 1, 95000, NULL),
('Residente de obra', 3, 1, 250000, NULL),
('Movilizacion de equipos', 4, 5, 800000, NULL),
('ACPM', 5, 6, 16500, NULL),
('Alimentacion e hidratacion', 6, 7, 28000, NULL),
('Peaje', 7, 8, 18000, NULL);

INSERT INTO obra (nombre, id_tipo_proyecto, id_consumo_combustible, metros_planeados, dias_planeados, estado)
VALUES ('Perforacion para anclajes de un talud', 2, 2, 120, 6, 'EN_EJECUCION');

INSERT INTO cotizacion (id_obra, codigo, fecha, estado, observacion)
VALUES (1, 'COT-2026-001', '2026-12-02', 'APROBADA', 'Cotizacion inicial del reto tecnico');

INSERT INTO detalle_cotizacion (id_cotizacion, id_catalogo, cantidad, tipo_calculo) VALUES
(1, 1, 6, 'NORMAL'),
(1, 2, 6, 'NORMAL'),
(1, 3, 120, 'DESGASTE'),
(1, 4, 120, 'NORMAL'),
(1, 5, 60, 'NORMAL'),
(1, 6, 20, 'NORMAL'),
(1, 7, 6, 'NORMAL'),
(1, 8, 18, 'NORMAL'),
(1, 9, 6, 'NORMAL'),
(1, 10, 2, 'NORMAL'),
(1, 11, 120, 'COMBUSTIBLE'),
(1, 12, 30, 'NORMAL'),
(1, 13, 4, 'NORMAL');

INSERT INTO ejecucion_obra (id_cotizacion, dias_reales, metros_reales, fecha_ejecucion, observacion)
VALUES (1, 7, 120, '2026-12-02', 'La obra termino en 7 dias en vez de 6');

INSERT INTO gasto_real (id_cotizacion, id_rubro, valor_real, observacion) VALUES
(1, 1, 5500000, 'Gasto real de equipos'),
(1, 2, 7350000, 'Gasto real de materiales'),
(1, 3, 4850000, 'Gasto real de mano de obra'),
(1, 4, 1600000, 'Gasto real de transporte'),
(1, 5, 1060000, 'Gasto real de combustible'),
(1, 6, 980000, 'Gasto real de alimentacion'),
(1, 7, 72000, 'Gasto real de diversos');


-- -------------------------------------------------------------
-- VISTAS: calculos listos para usar en la aplicacion
-- -------------------------------------------------------------

CREATE OR REPLACE VIEW vista_detalle_cotizacion AS
SELECT
    dc.id,
    c.codigo AS codigo_cotizacion,
    cp.nombre AS item,
    r.nombre AS rubro,
    u.nombre AS unidad,
    dc.cantidad,
    dc.tipo_calculo,
    dc.precio_unitario,
    CASE
        WHEN dc.tipo_calculo = 'DESGASTE'
            THEN ROUND((dc.cantidad / dc.vida_util_metros) * dc.precio_unitario, 2)
        WHEN dc.tipo_calculo = 'COMBUSTIBLE'
            THEN ROUND(dc.cantidad * cc.galones_por_metro * dc.precio_unitario, 2)
        ELSE ROUND(dc.cantidad * dc.precio_unitario, 2)
    END AS subtotal
FROM detalle_cotizacion dc
JOIN cotizacion c ON c.id = dc.id_cotizacion
JOIN catalogo_precio cp ON cp.id = dc.id_catalogo
JOIN rubro r ON r.id = cp.id_rubro
JOIN unidad u ON u.id = cp.id_unidad
JOIN obra o ON o.id = c.id_obra
LEFT JOIN consumo_combustible cc ON cc.id = o.id_consumo_combustible;

CREATE OR REPLACE VIEW vista_presupuesto_rubro AS
SELECT
    c.id AS id_cotizacion,
    c.codigo AS codigo_cotizacion,
    r.id AS id_rubro,
    r.nombre AS rubro,
    ROUND(SUM(v.subtotal), 2) AS valor_presupuestado
FROM vista_detalle_cotizacion v
JOIN cotizacion c ON c.codigo = v.codigo_cotizacion
JOIN rubro r ON r.nombre = v.rubro
GROUP BY c.id, c.codigo, r.id, r.nombre;

CREATE OR REPLACE VIEW vista_resumen_cotizacion AS
SELECT
    c.id AS id_cotizacion,
    c.codigo AS codigo_cotizacion,
    o.nombre AS obra,
    tp.nombre AS tipo_proyecto,
    o.metros_planeados,
    cc.diametro_pulgadas,
    o.dias_planeados,
    ROUND(SUM(v.subtotal), 2) AS costos_directos,
    ROUND(SUM(v.subtotal) * (SELECT valor FROM parametro WHERE codigo = 'ADMINISTRACION'), 2) AS administracion,
    ROUND(SUM(v.subtotal) * (SELECT valor FROM parametro WHERE codigo = 'IMPREVISTOS'), 2) AS imprevistos,
    ROUND(SUM(v.subtotal) * tp.porcentaje_utilidad, 2) AS utilidad,
    ROUND(SUM(v.subtotal) * tp.porcentaje_utilidad * (SELECT valor FROM parametro WHERE codigo = 'IVA'), 2) AS iva,
    ROUND(SUM(v.subtotal) * (
        1
        + (SELECT valor FROM parametro WHERE codigo = 'ADMINISTRACION')
        + (SELECT valor FROM parametro WHERE codigo = 'IMPREVISTOS')
        + tp.porcentaje_utilidad
        + tp.porcentaje_utilidad * (SELECT valor FROM parametro WHERE codigo = 'IVA')
    ), 2) AS total_cotizacion,
    ROUND(o.metros_planeados / o.dias_planeados, 4) AS rendimiento_planeado
FROM cotizacion c
JOIN obra o ON o.id = c.id_obra
JOIN tipo_proyecto tp ON tp.id = o.id_tipo_proyecto
JOIN consumo_combustible cc ON cc.id = o.id_consumo_combustible
JOIN vista_detalle_cotizacion v ON v.codigo_cotizacion = c.codigo
GROUP BY c.id, c.codigo, o.nombre, tp.nombre, o.metros_planeados,
         cc.diametro_pulgadas, o.dias_planeados, tp.porcentaje_utilidad;

CREATE OR REPLACE VIEW vista_presupuesto_vs_real AS
SELECT
    c.codigo AS codigo_cotizacion,
    r.nombre AS rubro,
    ROUND(COALESCE(p.valor_presupuestado, 0), 2) AS valor_presupuestado,
    ROUND(COALESCE(g.valor_real, 0), 2) AS valor_real,
    ROUND(
        COALESCE(g.valor_real, 0) - COALESCE(p.valor_presupuestado, 0),
        2
    ) AS diferencia,
    ROUND(
        CASE
            WHEN COALESCE(p.valor_presupuestado, 0) = 0 THEN NULL
            ELSE (
                (
                    COALESCE(g.valor_real, 0) - p.valor_presupuestado
                ) / p.valor_presupuestado
            ) * 100
        END,
        2
    ) AS porcentaje_diferencia,
    CASE
        WHEN COALESCE(p.valor_presupuestado, 0) = 0 THEN 'VERDE'
        WHEN (
            COALESCE(g.valor_real, 0) - p.valor_presupuestado
        ) / NULLIF(p.valor_presupuestado, 0) <= 0 THEN 'VERDE'
        WHEN (
            COALESCE(g.valor_real, 0) - p.valor_presupuestado
        ) / NULLIF(p.valor_presupuestado, 0) <= 0.10 THEN 'AMARILLO'
        ELSE 'ROJO'
    END AS semaforo
FROM cotizacion c
CROSS JOIN rubro r
LEFT JOIN vista_presupuesto_rubro p
    ON p.id_cotizacion = c.id
    AND p.id_rubro = r.id
LEFT JOIN gasto_real g
    ON g.id_cotizacion = c.id
    AND g.id_rubro = r.id;

CREATE OR REPLACE VIEW vista_control_obra AS
SELECT
    rc.codigo_cotizacion,
    rc.costos_directos AS costos_directos_presupuestados,
    ROUND(SUM(pr.valor_real), 2) AS costos_directos_reales,
    ROUND(SUM(pr.valor_real) - rc.costos_directos, 2) AS sobrecosto,
    rc.imprevistos,
    ROUND(GREATEST(SUM(pr.valor_real) - rc.costos_directos - rc.imprevistos, 0), 2) AS descuento_utilidad,
    ROUND(rc.utilidad - GREATEST(SUM(pr.valor_real) - rc.costos_directos - rc.imprevistos, 0), 2) AS utilidad_real,
    rc.rendimiento_planeado,
    ROUND(eo.metros_reales / eo.dias_reales, 4) AS rendimiento_real,
    ROUND((eo.metros_reales / eo.dias_reales) - rc.rendimiento_planeado, 4) AS diferencia_rendimiento,
    ROUND(((eo.metros_reales / eo.dias_reales) / rc.rendimiento_planeado - 1) * 100, 2) AS porcentaje_rendimiento
FROM vista_resumen_cotizacion rc
JOIN ejecucion_obra eo ON eo.id_cotizacion = rc.id_cotizacion
JOIN vista_presupuesto_vs_real pr ON pr.codigo_cotizacion = rc.codigo_cotizacion
GROUP BY rc.codigo_cotizacion, rc.costos_directos, rc.imprevistos, rc.utilidad,
         rc.rendimiento_planeado, eo.metros_reales, eo.dias_reales;

-- CONSULTAS PARA PROBAR LA BASE DE DATOS
-- SELECT * FROM vista_detalle_cotizacion;
-- SELECT * FROM vista_resumen_cotizacion;
-- SELECT * FROM vista_presupuesto_vs_real;
-- SELECT * FROM vista_control_obra;
