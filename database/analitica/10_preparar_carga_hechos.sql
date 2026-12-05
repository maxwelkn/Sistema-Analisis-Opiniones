USE AnalisisOpinionesDW;
GO

IF TYPE_ID(N'dbo.LoteHechoOpinion') IS NULL
BEGIN
    CREATE TYPE dbo.LoteHechoOpinion AS TABLE
    (
        CanalOrigen nvarchar(20) COLLATE Latin1_General_100_BIN2 NOT NULL,
        IdOpinionOrigen nvarchar(50) COLLATE Latin1_General_100_BIN2 NOT NULL,
        ProductoKey int NOT NULL,
        ClienteKey int NOT NULL,
        FechaKey int NOT NULL,
        FuenteKey int NOT NULL,
        ClasificacionKey tinyint NOT NULL,
        FechaOpinion datetime2(0) NOT NULL,
        Comentario nvarchar(max) NOT NULL,
        PuntajeSatisfaccion tinyint NULL,
        PRIMARY KEY (CanalOrigen, IdOpinionOrigen)
    );
END;
GO

CREATE OR ALTER VIEW dbo.vw_OrigenHechoOpinion
AS
SELECT o.Canal COLLATE Latin1_General_100_BIN2 AS CanalOrigen,
       o.IdExterno COLLATE Latin1_General_100_BIN2 AS IdOpinionOrigen,
       dp.ProductoKey,
       dc.ClienteKey,
       dt.FechaKey,
       df.FuenteKey,
       ds.ClasificacionKey,
       o.Fecha AS FechaOpinion,
       o.Comentario,
       o.PuntajeSatisfaccion
FROM AnalisisOpinionesClientes.dbo.Opiniones AS o
LEFT JOIN AnalisisOpinionesClientes.dbo.Productos AS p ON p.IdProducto = o.IdProducto
LEFT JOIN AnalisisOpinionesClientes.dbo.Clientes AS c ON c.IdCliente = o.IdCliente
LEFT JOIN AnalisisOpinionesClientes.dbo.FuenteDatos AS f ON f.IdFuente = o.IdFuente
LEFT JOIN dbo.DimProducto AS dp ON dp.IdProductoOrigen = p.IdExterno COLLATE Latin1_General_100_BIN2
LEFT JOIN dbo.DimCliente AS dc
    ON dc.IdClienteOrigen = c.IdExterno COLLATE Latin1_General_100_BIN2
    OR (o.IdCliente IS NULL AND o.IdClienteOrigen IS NULL AND dc.ClienteKey = 0)
LEFT JOIN dbo.DimFecha AS dt ON dt.Fecha = CONVERT(date, o.Fecha)
LEFT JOIN dbo.DimFuente AS df
    ON df.IdFuenteOrigen = f.IdExterno COLLATE Latin1_General_100_BIN2
    AND df.Canal = o.Canal COLLATE Latin1_General_100_BIN2
LEFT JOIN dbo.DimClasificacion AS ds ON ds.Nombre = COALESCE(o.Clasificacion, N'Pendiente') COLLATE Latin1_General_100_BIN2;
GO

CREATE OR ALTER PROCEDURE dbo.ExtraerCambiosHechoOpinion
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @@TRANCOUNT <> 1
        THROW 51400, N'La extracción requiere una transacción de carga.', 1;

    DECLARE @bloqueo int;
    EXEC @bloqueo = sys.sp_getapplock
        @Resource = N'CargaHechoOpinion',
        @LockMode = N'Exclusive',
        @LockOwner = N'Transaction',
        @LockTimeout = 10000;

    IF @bloqueo < 0
        THROW 51401, N'No se pudo obtener el bloqueo de carga de hechos.', 1;

    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    IF EXISTS
    (
        SELECT 1 FROM dbo.vw_OrigenHechoOpinion
        WHERE ProductoKey IS NULL OR ClienteKey IS NULL OR FechaKey IS NULL
            OR FuenteKey IS NULL OR ClasificacionKey IS NULL
            OR LEN(LTRIM(RTRIM(IdOpinionOrigen))) = 0 OR LEN(LTRIM(RTRIM(Comentario))) = 0
            OR (PuntajeSatisfaccion IS NOT NULL AND PuntajeSatisfaccion NOT BETWEEN 1 AND 5)
    )
        THROW 51402, N'El origen contiene una opinión inválida o una referencia sin dimensión.', 1;

    IF EXISTS
    (
        SELECT 1 FROM dbo.vw_OrigenHechoOpinion
        GROUP BY CanalOrigen, IdOpinionOrigen
        HAVING COUNT_BIG(*) > 1
    )
        THROW 51403, N'Hay claves duplicadas en el origen de hechos.', 1;

    SELECT COUNT_BIG(*) AS OpinionesOrigen FROM dbo.vw_OrigenHechoOpinion;

    SELECT o.CanalOrigen, o.IdOpinionOrigen, o.ProductoKey, o.ClienteKey, o.FechaKey,
           o.FuenteKey, o.ClasificacionKey, o.FechaOpinion, o.Comentario, o.PuntajeSatisfaccion
    FROM dbo.vw_OrigenHechoOpinion AS o
    LEFT JOIN dbo.HechoOpinion AS h ON h.CanalOrigen = o.CanalOrigen AND h.IdOpinionOrigen = o.IdOpinionOrigen
    WHERE h.OpinionKey IS NULL OR EXISTS
    (
        SELECT o.ProductoKey, o.ClienteKey, o.FechaKey, o.FuenteKey, o.ClasificacionKey,
               o.FechaOpinion, DATALENGTH(o.Comentario), CONVERT(varbinary(max), o.Comentario), o.PuntajeSatisfaccion
        EXCEPT
        SELECT h.ProductoKey, h.ClienteKey, h.FechaKey, h.FuenteKey, h.ClasificacionKey,
               h.FechaOpinion, DATALENGTH(h.Comentario), CONVERT(varbinary(max), h.Comentario), h.PuntajeSatisfaccion
    );
END;
GO

CREATE OR ALTER PROCEDURE dbo.CargarLoteHechoOpinion
    @Lote dbo.LoteHechoOpinion READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @@TRANCOUNT <> 1 OR APPLOCK_MODE(N'public', N'CargaHechoOpinion', N'Transaction') <> N'Exclusive'
        THROW 51404, N'El lote requiere la misma transacción usada en la extracción.', 1;

    UPDATE destino
    SET ProductoKey = origen.ProductoKey,
        ClienteKey = origen.ClienteKey,
        FechaKey = origen.FechaKey,
        FuenteKey = origen.FuenteKey,
        ClasificacionKey = origen.ClasificacionKey,
        FechaOpinion = origen.FechaOpinion,
        Comentario = origen.Comentario,
        PuntajeSatisfaccion = origen.PuntajeSatisfaccion
    FROM dbo.HechoOpinion AS destino
    JOIN @Lote AS origen ON origen.CanalOrigen = destino.CanalOrigen
        AND origen.IdOpinionOrigen = destino.IdOpinionOrigen
    WHERE EXISTS
    (
        SELECT origen.ProductoKey, origen.ClienteKey, origen.FechaKey, origen.FuenteKey, origen.ClasificacionKey,
               origen.FechaOpinion, DATALENGTH(origen.Comentario), CONVERT(varbinary(max), origen.Comentario), origen.PuntajeSatisfaccion
        EXCEPT
        SELECT destino.ProductoKey, destino.ClienteKey, destino.FechaKey, destino.FuenteKey, destino.ClasificacionKey,
               destino.FechaOpinion, DATALENGTH(destino.Comentario), CONVERT(varbinary(max), destino.Comentario), destino.PuntajeSatisfaccion
    );
    DECLARE @actualizadas bigint = ROWCOUNT_BIG();

    INSERT dbo.HechoOpinion
    (
        CanalOrigen, IdOpinionOrigen, ProductoKey, ClienteKey, FechaKey, FuenteKey,
        ClasificacionKey, FechaOpinion, Comentario, PuntajeSatisfaccion
    )
    SELECT o.CanalOrigen, o.IdOpinionOrigen, o.ProductoKey, o.ClienteKey, o.FechaKey,
           o.FuenteKey, o.ClasificacionKey, o.FechaOpinion, o.Comentario, o.PuntajeSatisfaccion
    FROM @Lote AS o
    WHERE NOT EXISTS
    (
        SELECT 1 FROM dbo.HechoOpinion AS h
        WHERE h.CanalOrigen = o.CanalOrigen AND h.IdOpinionOrigen = o.IdOpinionOrigen
    );

    SELECT ROWCOUNT_BIG() AS Insertadas, @actualizadas AS Actualizadas;
END;
GO
