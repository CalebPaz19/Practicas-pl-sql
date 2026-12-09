/*1. Crear un trigger que se active antes de insertar un registro en la tabla TBL_USUARIOS. El trigger 
debe verificar que la fecha de nacimiento del usuario indique que tiene al menos 18 años. Si no 
cumple este requisito, debe generar un error con un mensaje adecuado y evitar que se inserte el 
registro. */

SELECT * FROM TBL_USUARIOS;

CREATE OR REPLACE TRIGGER TRG_REGISTRO_USUARIO
BEFORE INSERT ON TBL_USUARIOS
FOR EACH ROW     
BEGIN
    IF (TRUNC(:NEW.FECHA_NACIMIENTO_USUARIO) > ADD_MONTHS(TRUNC(SYSDATE), -18*12)) THEN
        RAISE_APPLICATION_ERROR(-20001, 'Tienes que ser mayor de edad para registrate');
    END IF;
END;
/
/*2. Crear un trigger que se active después de eliminar un registro en la tabla TBL_PUBLICACIONES. El 
trigger debe insertar un registro en una tabla de auditoría (TBL_AUDITORIA_ELIMINACIONES), 
almacenando el código de la publicación eliminada, el usuario que la eliminó y la fecha y hora de la 
operación. Cree dicha tabla con los atributos que considere necesarios.*/

SELECT * FROM TBL_AUDITORIA_ELIMINACIONES;
SELECT * FROM TBL_PUBLICACIONES;


CREATE OR REPLACE TRIGGER TRG_AUDITORIA_ELIMINACIONES
AFTER DELETE ON TBL_PUBLICACIONES
FOR EACH ROW
BEGIN
    INSERT INTO TBL_AUDITORIA_ELIMINACIONES (
        CODIGO_PUBLICACION,
        USUARIO_ELIMINO,
        FECHA_ELIMINACION
) values (
    :OLD.CODIGO_PUBLICACION,
    SYS_CONTEXT('USERENV', 'SESSION_USER'),
    SYSDATE
    );
END;
/

/*3. Crear un trigger que se active antes de insertar un registro en la tabla TBL_PUBLICACIONES. El 
trigger debe verificar que el contenido de la publicación no sea idéntico a otra publicación hecha 
por el mismo usuario en los últimos 30 días. Si se encuentra un duplicado, debe bloquear la 
operación con un mensaje de error. */


SELECT * FROM TBL_PUBLICACIONES;

CREATE OR REPLACE TRIGGER TRG_PUBLICACION_DUPLICADA
BEFORE INSERT ON TBL_PUBLICACIONES
FOR EACH ROW
DECLARE
V_CANTIDAD_PUBLICACIONES NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO V_CANTIDAD_PUBLICACIONES
    FROM TBL_PUBLICACIONES
    WHERE UPPER(TRIM(CONTENIDO_PUBLICACION)) = UPPER(TRIM(:NEW.CONTENIDO_PUBLICACION))
    AND CODIGO_USUARIO = :NEW.CODIGO_USUARIO
    AND FECHA_PUBLICACION >= TRUNC(SYSDATE -30);

    IF (V_CANTIDAD_PUBLICACIONES > 0 ) THEN
        RAISE_APPLICATION_ERROR(-20002, 'Ya existe una publicación idéntica de este usuario en los últimos 30 días');
    END IF;
END;
/

SELECt * FROM TBL_PUBLICACIONES;

insert into tbl_publicaciones (
   codigo_publicacion,
   codigo_usuario,
   codigo_grupo,
   contenido_publicacion,
   fecha_publicacion
) values
   ( 8,
     1,
     null,
     'PUBLICACION 1',
     SYSDATE);

/*4. Crear una tabla llamada TBL_DWH_USUARIOS, que no tenga relación con ninguna tabla y que en 
vez de almacenar campos como el código del trabajo y el código del país almacene los textos 
correspondientes, hacer un procedimiento de ETL volátil que inserte en la tabla 
TBL_DWH_USUARIOS la información de la tabla TBL_USUARIOS.  Por ultimo consulte cree un job 
que calendarice la ejecución de este procedimiento almacenado todos los días a la 1 de la mañana 
(Ejemplo de frecuencia diario: 'FREQ=DAILY; BYDAY=MON,TUE,WED,THU,FRI,SAT,SUN; 
BYHOUR=20;'). */

SELECT * FROM TBL_USUARIOS;
SELECT * FROM TBL_TRABAJOS;
SELECT * FROM TBL_PAISES;

CREATE OR REPLACE PROCEDURE P_ETL_USUARIOS AS
BEGIN
    DELETE FROM TBL_DWH_USUARIOS;

    INSERT INTO TBL_DWH_USUARIOS 
    (
        CODIGO_USUARIO,
        TRABAJO,
        PAIS,
        NOMBRE_USUARIO,
        FECHA_NACIMIENTO_USUARIO,
        FECHA_REGISTRO,
        GENERO_USUARIO,
        FOTO_PERFIL,
        EDAD
    )
    SELECT
        a.CODIGO_USUARIO,
        b.NOMBRE_TRABAJO AS TRABAJO,
        C.NOMBRE_PAIS AS PAIS,
        a.NOMBRE_USUARIO,
        a.FECHA_NACIMIENTO_USUARIO,
        a.FECHA_REGISTRO,
        a.GENERO_USUARIO,
        a.FOTO_PERFIL,
        a.EDAD
    FROM TBL_USUARIOS a
    INNER JOIN TBL_TRABAJOS b
        ON a.CODIGO_TRABAJO = b.CODIGO_TRABAJO
    INNER JOIN TBL_PAISES c
        ON a.CODIGO_PAIS = c.CODIGO_PAIS;
    
EXCEPTION
    WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END;
/

--PAQUETE DBMS_SCHEDULER jobs

begin
    dbms_scheduler.create_job (
        job_name => 'JOB_ETL_USUARIOS',
        job_type => 'PLSQL_BLOCK',
        job_action => 'begin P_ETL_USUARIOS; end;',
        number_of_arguments => 0,
        start_date => SYSTIMESTAMP,
        REPEAT_INTERVAL => 'FREQ=DAILY; BYDAY=MON,TUE,WED,THU,FRI,SAT,SUN; BYHOUR=20;',
        job_class => 'DEFAULT_JOB_CLASS', -- Priority Group
        enabled => TRUE,
        auto_drop => FALSE,
        comments => 'ETL diario de TBL_USUARIOS hacia TBL_DWH_USUARIOS a la 1:00 AM'
    );
end;
/