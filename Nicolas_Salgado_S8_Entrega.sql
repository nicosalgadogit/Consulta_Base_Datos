-- BLOQUE 1: CONEXIÓN ADMIN (Creación de usuarios, roles y privilegios)

CREATE USER PRY2205_USER1 
IDENTIFIED BY "PRY2205.semana_8_U1"
DEFAULT TABLESPACE DATA
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON DATA;

CREATE USER PRY2205_USER2 
IDENTIFIED BY "PRY2205.semana_8_U2"
DEFAULT TABLESPACE DATA
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON DATA;

CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

GRANT CREATE TABLE, CREATE VIEW, CREATE SYNONYM TO PRY2205_ROL_D;
GRANT CREATE PUBLIC SYNONYM, DROP PUBLIC SYNONYM TO PRY2205_USER1;

GRANT CREATE SEQUENCE, CREATE PROCEDURE, CREATE ROLE TO PRY2205_ROL_P;

GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

ALTER USER PRY2205_USER1 DEFAULT ROLE PRY2205_ROL_D;
ALTER USER PRY2205_USER2 DEFAULT ROLE PRY2205_ROL_P;


-- BLOQUE 2: CONEXIÓN PRY2205_USER1 (Sinónimos y privilegios de objeto)

CREATE OR REPLACE SYNONYM syn_priv_det_prestamo FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;
CREATE OR REPLACE SYNONYM syn_priv_alumno       FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE SYNONYM syn_priv_carrera      FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE SYNONYM syn_priv_prestamo     FOR PRY2205_USER1.PRESTAMO;

CREATE OR REPLACE PUBLIC SYNONYM syn_prestamo      FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM syn_libro         FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM syn_alumno        FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE PUBLIC SYNONYM syn_carrera       FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE PUBLIC SYNONYM syn_valor_multa   FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM syn_rebaja_multa  FOR PRY2205_USER1.REBAJA_MULTA;
CREATE OR REPLACE PUBLIC SYNONYM syn_det_prestamo  FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;

GRANT SELECT ON PRY2205_USER1.PRESTAMO             TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.LIBRO                TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.ALUMNO               TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.CARRERA              TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.VALOR_MULTA_PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.REBAJA_MULTA         TO PRY2205_ROL_P;
GRANT SELECT, INSERT ON PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL TO PRY2205_ROL_P;


-- BLOQUE 3: CONEXIÓN PRY2205_USER2 (Caso 2: Informe de préstamos mensuales)

CREATE SEQUENCE SEQ_DET_PRESTAMO_MENSUAL
START WITH 1
INCREMENT BY 1
NOCACHE
NOCYCLE;

INSERT INTO syn_det_prestamo (
    correlativo,
    fecha_proceso,
    prestamoid,
    libro,
    ejemplarid,
    alumno,
    carrera,
    dias_atraso_devolucion,
    valor_multa
)
SELECT 
    SEQ_DET_PRESTAMO_MENSUAL.NEXTVAL AS correlativo,
    q.fecha_proceso,
    q.prestamoid,
    q.libro,
    q.ejemplarid,
    q.alumno,
    q.carrera,
    q.dias_atraso_devolucion,
    q.valor_multa
FROM (
    SELECT 
        TO_CHAR(SYSDATE, 'MM/YYYY') AS fecha_proceso,
        p.prestamoid AS prestamoid,
        INITCAP(l.nombre_libro) AS libro,
        p.ejemplarid AS ejemplarid,
        INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno) AS alumno,
        INITCAP(c.descripcion) AS carrera,
        CASE 
            WHEN TRUNC(p.fecha_entrega) > TRUNC(p.fecha_termino) THEN 
                TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino)
            ELSE 0
        END AS dias_atraso_devolucion,
        CASE 
            WHEN TRUNC(p.fecha_entrega) > TRUNC(p.fecha_termino) THEN
                ROUND(
                    NVL(
                        (SELECT MAX(vm.valor_multa)
                         FROM syn_valor_multa vm
                         WHERE (TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino)) 
                               BETWEEN vm.cant_dias_ini AND vm.cant_dias_ter),
                        0
                    ) * (1 - NVL(rm.porc_rebaja_multa, 0) / 100)
                )
            ELSE 0
        END AS valor_multa
    FROM syn_prestamo p
    JOIN syn_libro l 
        ON p.libroid = l.libroid
    JOIN syn_alumno a 
        ON p.alumnoid = a.alumnoid
    JOIN syn_carrera c 
        ON a.carreraid = c.carreraid
    LEFT JOIN syn_rebaja_multa rm 
        ON c.carreraid = rm.carreraid
    WHERE p.fecha_entrega IS NOT NULL
      AND TO_CHAR(p.fecha_inicio, 'MM/YYYY') = TO_CHAR(ADD_MONTHS(SYSDATE, -12), 'MM/YYYY')
    ORDER BY p.prestamoid ASC
) q;

COMMIT;

SELECT 
    correlativo AS "CORRELATIVO",
    fecha_proceso AS "FECHA_PROCESO",
    prestamoid AS "PRESTAMOID",
    libro AS "LIBRO",
    ejemplarid AS "EJEMPLARID",
    alumno AS "ALUMNO",
    carrera AS "CARRERA",
    dias_atraso_devolucion AS "DIAS_ATRASO_DEVOLUCION",
    TO_CHAR(valor_multa, '$999G999') AS "VALOR_MULTA"
FROM syn_det_prestamo
ORDER BY correlativo ASC;


-- BLOQUE 4: CONEXIÓN PRY2205_USER1 (Caso 3.1 Vista y Caso 3.2 Índices)

CREATE OR REPLACE VIEW VW_RESUMEN_PRESTAMO_MENSUAL AS
SELECT 
    ROWNUM AS "CORRELATIVO",
    res.fecha_proceso AS "FECHA_PROCESO",
    res.carrera AS "CARRERA",
    res.total_alumnos_carrera AS "TOTAL_ALUMNOS_CARRERA",
    res.total_alumnos_solic_libro AS "TOTAL_ALUMNOS_SOLIC_LIBRO",
    res.total_devol_en_plazo AS "TOTAL_DEVOL_EN_PLAZO",
    res.total_devol_fuera_plazo AS "TOTAL_DEVOL_FUERA_PLAZO",
    res.valor_total_multa AS "VALOR_TOTAL_MULTA"
FROM (
    SELECT 
        d.fecha_proceso,
        d.carrera,
        (SELECT COUNT(a.alumnoid)
         FROM syn_priv_alumno a
         JOIN syn_priv_carrera c ON a.carreraid = c.carreraid
         WHERE INITCAP(c.descripcion) = d.carrera) AS total_alumnos_carrera,
        COUNT(DISTINCT d.alumno) AS total_alumnos_solic_libro,
        SUM(CASE WHEN d.dias_atraso_devolucion = 0 THEN 1 ELSE 0 END) AS total_devol_en_plazo,
        SUM(CASE WHEN d.dias_atraso_devolucion > 0 THEN 1 ELSE 0 END) AS total_devol_fuera_plazo,
        TO_CHAR(ROUND(NVL(SUM(d.valor_multa), 0)), '$999G999G999') AS valor_total_multa
    FROM syn_priv_det_prestamo d
    WHERE d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
    GROUP BY 
        d.fecha_proceso,
        d.carrera
    ORDER BY d.carrera ASC
) res;

SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL;

EXPLAIN PLAN FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

CREATE INDEX IDX_DET_PREST_PROC_CARRERA 
ON DETALLE_PRESTAMO_MENSUAL (fecha_proceso, carrera);

CREATE INDEX IDX_ALUMNO_CARRERAID 
ON ALUMNO (carreraid);

CREATE INDEX IDX_CARRERA_DESC_FUNC 
ON CARRERA (INITCAP(descripcion));

EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => 'PRY2205_USER1', tabname => 'DETALLE_PRESTAMO_MENSUAL', estimate_percent => 100);
EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => 'PRY2205_USER1', tabname => 'ALUMNO', estimate_percent => 100);
EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => 'PRY2205_USER1', tabname => 'CARRERA', estimate_percent => 100);

EXPLAIN PLAN FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);