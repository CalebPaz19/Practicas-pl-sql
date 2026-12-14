/*1. Desarrolle un trigger que se active antes de insertar una nueva reproducción en la tabla reproducciones. El trigger 
debe verificar que el usuario y la canción correspondientes existan, y que ese mismo usuario no tenga ya registrada 
una reproducción de la misma canción en los últimos 5 minutos (para evitar registros duplicados por clics 
repetidos). En caso de que exista una reproducción reciente así, debe lanzar un error e impedir la inserción. 
Además, si la reproducción es válida, el trigger debe actualizar automáticamente el campo 
cantidad_reproducciones de la canción en la tabla canciones, y debe insertar o actualizar (según corresponda) el 
registro del usuario y la canción en la tabla estadisticas, sumando la cantidad de reproducciones y los minutos 
escuchados, y refrescando la fecha de última reproducción. Utilice excepciones personalizadas y parámetros de 
salida para informar sobre el resultado de la ejecución. */

CREATE OR REPLACE TRIGGER TRG_NUEVA_REPRODUCCION
BEFORE INSERT ON REPRODUCCIONES
FOR EACH ROW
DECLARE
V_CANTIDAD_USUARIOS NUMBER;
V_CANTIDAD_CANCIONES NUMBER;
V_CANTIDAD_REPRODUCCIONES NUMBER;
V_CANTIDAD_ESTADISTICAS NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO V_CANTIDAD_USUARIOS
    FROM USUARIOS
    WHERE ID_USUARIO = :NEW.ID_USUARIO;

    IF V_CANTIDAD_USUARIOS = 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'El usuario no existe');
    END IF;

    SELECT COUNT(*)
    INTO V_CANTIDAD_CANCIONES
    FROM CANCIONES
    WHERE ID_CANCION = :NEW.ID_CANCION;

    IF V_CANTIDAD_CANCIONES = 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'La cancion no existe');
    END IF;

    SELECT COUNT(*)
    INTO V_CANTIDAD_REPRODUCCIONES
    FROM REPRODUCCIONES
    WHERE ID_USUARIO = :NEW.ID_USUARIO
    AND ID_CANCION = :NEW.ID_CANCION
    AND FECHA_REPRODUCCION > SYSDATE - INTERVAL '5' MINUTE;
 
 
    IF V_CANTIDAD_REPRODUCCIONES > 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'El usuario ya tiene una reproduccion para esta cancion en los ultimos 5 minutos');
    END IF;

    update canciones
    set     CANTIDAD_REPRODUCCIONES = CANTIDAD_REPRODUCCIONES + 1
    where ID_CANCION = :NEW.ID_CANCION;

    SELECT COUNT(*)
    INTO V_CANTIDAD_ESTADISTICAS
    FROM ESTADISTICAS
    WHERE ID_USUARIO = :NEW.ID_USUARIO
    AND ID_CANCION = :NEW.ID_CANCION;

    IF V_CANTIDAD_ESTADISTICAS = 0 THEN
        insert into estadisticas (
            id_usuario,
            id_cancion,
            cantidad_reproducciones,
            fecha_ultima_reproduccion,
            cantidad_minutos_reproduccion
            ) values ( 
                :NEW.ID_USUARIO,
                :NEW.ID_CANCION,
                1,
                SYSDATE,
                :NEW.DURACION_REPRODUCCION_SEGUNDOS / 60 
            );
    ELSE 
        update estadisticas
        set CANTIDAD_REPRODUCCIONES = CANTIDAD_REPRODUCCIONES + 1,
            FECHA_ULTIMA_REPRODUCCION = :NEW.FECHA_REPRODUCCION,
            CANTIDAD_MINUTOS_REPRODUCCION = CANTIDAD_MINUTOS_REPRODUCCION + :NEW.DURACION_REPRODUCCION_SEGUNDOS/60
        where id_usuario = :NEW.ID_USUARIO
        and id_cancion = :NEW.ID_CANCION;
    END IF;
END;
/
/*2. Cree un procedimiento almacenado que calcule el top de artistas/grupos más reproducidos del mes en curso 
(sumando las reproducciones de sus canciones registradas en reproducciones) y almacene el resultado en la tabla 
top_artistas_mensuales, incluyendo el año, el mes, la cantidad de reproducciones y la posición en el ranking. Antes 
de insertar los nuevos resultados, el procedimiento debe eliminar cualquier registro previo correspondiente al 
mismo año y mes para evitar duplicados. Este procedimiento debe ejecutarse automáticamente cada mes 
mediante un job calendarizado. (Ejemplo de frecuencia de ejecución mensual: FREQ=MONTHLY;INTERVAL=1) */

SELECT * FROM TOP_ARTISTAS_MENSUALES;

    CREATE OR REPLACE PROCEDURE P_TOP_ARTISTAS AS
    V_ANIO NUMBER := EXTRACT(YEAR FROM SYSDATE);
    V_MES varchar2(200) := TO_CHAR(SYSDATE, 'MM');
    BEGIN

    DELETE FROM TOP_ARTISTAS_MENSUALES 
    WHERE ANIO = V_ANIO
    AND MES = V_MES;

    insert into top_artistas_mensuales (
    id_artista,
    id_grupo,
    anio,
    mes,
    cantidad_reproducciones,
    posicion
    ) SELECT 
            C.ID_ARTISTA,
            C.ID_GRUPO,
            V_ANIO,
            V_MES,
            COUNT(*),
            RANK() OVER (ORDER BY COUNT(*) DESC)
        FROM REPRODUCCIONES R
        INNER JOIN CANCIONES c
        ON C.ID_CANCION = R.ID_CANCION
        WHERE R.FECHA_REPRODUCCION >= TRUNc(SYSDATE, 'MM')
        AND R.FECHA_REPRODUCCION < ADD_MONTHS(TRUNC(SYSDATE), 1)  
        GROUP BY C.ID_ARTISTA , C.ID_GRUPO;
        COMMIT;
    END;
    /

BEGIN
DBMS_SCHEDULER.CREATE_JOB(
    JOB_NAME => 'JOB_ARTISTAS_MENSUALES',
    JOB_TYPE => 'PLSQL_BLOCK',
    JOB_ACTION => 'BEGIN P_TOP_ARTISTAS; END;',
    START_DATE => SYSTIMESTAMP,
    REPEAT_INTERVAL => 'FREQ=MONTHLY;INTERVAL=1',
    ENABLED => TRUE,
    AUTO_DROP => FALSE,
    COMMENTS => 'JOB QUE CARGA LOS ARTISTAS MENSUALES'
);
END;
/
/*3. Diseñe un trigger que se ejecute antes de actualizar o eliminar un plan de la tabla planes. El trigger debe verificar 
si existen usuarios suscritos a ese plan o pagos registrados asociados a él. Si existen, se debe impedir la operación 
y mostrar un mensaje de error indicando que no es posible modificar o eliminar un plan que tiene usuarios o pagos 
vinculados. Si no existen dependencias, se permite la operación normalmente.*/

CREATE OR REPLACE TRIGGER TGR_ADMINISTRAR_PLANES
BEFORE UPDATE OR DELETE ON PLANES
FOR EACH ROW
DECLARE
V_CANTIDAD_SUSCRITOS NUMBER;
V_CANTIDAD_PAGOS NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO V_CANTIDAD_SUSCRITOS
    FROM USUARIOS
    WHERE ID_PLAN = :OLD.ID_PLAN;

    IF V_CANTIDAD_SUSCRITOS > 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'No es posible modificar o eliminar este plan, hay usuarios registrados a este plan');
    END IF;

    SELECT COUNT(*)
    INTO V_CANTIDAD_PAGOS
    FROM PAGOS
    WHERE ID_PLAN = :OLD.ID_PLAN;

    IF V_CANTIDAD_PAGOS > 0 THEN
        RAISE_APPLICATION_ERROR(-20005, 'No es posible modificar o eliminar este plan, hay pagos asociados a este plan'); 
    END IF;
END;
/