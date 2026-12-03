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