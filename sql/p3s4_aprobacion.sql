-- =====================================================================
--  p3s4_aprobacion.sql — El conductor APRUEBA el viaje desde la app.
--
--  Se ejecuta UNA sola vez con el USUARIO MAESTRO de la RDS, ANTES de
--  desplegar el código. Si se vuelve a ejecutar no pasa nada. No borra
--  ni cambia datos que ya existen: amplía dos reglas y agrega una tabla.
--
--  Cómo funciona:
--    · al crear un envío en la página, se le OFRECE al camión elegido
--      (envío 'por_aprobar'); el camión sigue 'disponible';
--    · el conductor tiene 5 minutos para Aceptar o Rechazar en la app;
--    · si acepta, el envío y el camión pasan a 'asignado' (como antes);
--    · si rechaza o no responde, se le ofrece solo al siguiente camión
--      candidato; si ya no queda ninguno, el envío queda 'sin_camion' y
--      el operador puede buscar otra vez o cancelarlo.
--
--  Qué cambia:
--    envios          estados nuevos 'por_aprobar' y 'sin_camion'
--                    un camión tampoco puede tener dos ofertas a la vez
--    ofertas_envio   (nueva) cada oferta: a qué camión, cuándo vence y
--                    qué respondió (aceptado | rechazado | vencido | cancelado)
-- =====================================================================

BEGIN;

ALTER TABLE envios DROP CONSTRAINT IF EXISTS envios_estado;
ALTER TABLE envios ADD CONSTRAINT envios_estado
    CHECK (estado IN ('por_aprobar', 'sin_camion', 'asignado', 'en_ruta', 'en_destino', 'finalizado', 'cancelado'));

-- Un camión no puede tener dos envíos abiertos (ni dos ofertas) al mismo tiempo.
DROP INDEX IF EXISTS envios_un_viaje_por_camion;
CREATE UNIQUE INDEX envios_un_viaje_por_camion
    ON envios (placa) WHERE estado IN ('por_aprobar', 'asignado', 'en_ruta', 'en_destino');

CREATE TABLE IF NOT EXISTS ofertas_envio (
    id             SERIAL PRIMARY KEY,
    id_envio       INTEGER NOT NULL REFERENCES envios (id),
    placa          TEXT NOT NULL REFERENCES camiones (placa),
    ronda          SMALLINT NOT NULL DEFAULT 1,       -- sube cuando el operador pide "buscar otra vez"
    ofrecido_en    TIMESTAMPTZ NOT NULL DEFAULT now(),
    vence_en       TIMESTAMPTZ NOT NULL,
    respuesta      TEXT,                              -- NULL = esperando respuesta
    respondido_en  TIMESTAMPTZ,
    motivo         TEXT,
    CONSTRAINT ofertas_respuesta CHECK (respuesta IS NULL OR respuesta IN ('aceptado', 'rechazado', 'vencido', 'cancelado'))
);
CREATE INDEX IF NOT EXISTS ofertas_por_envio ON ofertas_envio (id_envio);
CREATE INDEX IF NOT EXISTS ofertas_pendientes ON ofertas_envio (vence_en) WHERE respuesta IS NULL;

GRANT SELECT, INSERT, UPDATE ON ofertas_envio TO app_rastreo;
GRANT USAGE, SELECT ON SEQUENCE ofertas_envio_id_seq TO app_rastreo;

COMMIT;


-- ---------------------------------------------------------------------
--  Comprobación rápida: debe salir 1 fila con ofertas_envio y 1 con la regla nueva.
-- ---------------------------------------------------------------------
SELECT 'tabla' AS que, table_name AS nombre FROM information_schema.tables WHERE table_name = 'ofertas_envio'
UNION ALL
SELECT 'regla', pg_get_constraintdef(oid) FROM pg_constraint WHERE conname = 'envios_estado';

-- ---------------------------------------------------------------------
--  Para deshacer (solo si NO hay envíos en 'por_aprobar' ni 'sin_camion'):
--    BEGIN;
--    DROP TABLE ofertas_envio;
--    ALTER TABLE envios DROP CONSTRAINT envios_estado;
--    ALTER TABLE envios ADD CONSTRAINT envios_estado
--        CHECK (estado IN ('asignado', 'en_ruta', 'en_destino', 'finalizado', 'cancelado'));
--    DROP INDEX envios_un_viaje_por_camion;
--    CREATE UNIQUE INDEX envios_un_viaje_por_camion
--        ON envios (placa) WHERE estado IN ('asignado', 'en_ruta', 'en_destino');
--    COMMIT;
-- ---------------------------------------------------------------------
