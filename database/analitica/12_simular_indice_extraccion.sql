USE AnalisisOpinionesDW;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

IF @@TRANCOUNT <> 0
BEGIN
    RAISERROR(N'La simulación requiere una sesión dedicada.', 16, 1);
    RETURN;
END;

BEGIN TRY
    BEGIN TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM dbo.HechoOpinion)
        THROW 51406, N'Ejecuta la simulación después de la carga inicial para comparar un origen conciliado.', 1;

    IF EXISTS
    (
        SELECT 1
        FROM AnalisisOpinionesClientes.sys.indexes
        WHERE object_id = OBJECT_ID(N'AnalisisOpinionesClientes.dbo.Opiniones')
          AND name = N'IX_Opiniones_ExtraccionHechos_Prueba'
    )
        THROW 51407, N'El nombre del índice de simulación ya está ocupado.', 1;

    SELECT N'Plan con índices vigentes' AS Escenario;
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC dbo.ExtraerCambiosHechoOpinion WITH RECOMPILE;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;

    CREATE INDEX IX_Opiniones_ExtraccionHechos_Prueba
        ON AnalisisOpinionesClientes.dbo.Opiniones (Canal, IdExterno)
        INCLUDE (IdProducto, IdCliente, IdClienteOrigen, IdFuente, Fecha, Comentario, Clasificacion, PuntajeSatisfaccion);

    SELECT N'Plan con índice de cobertura temporal' AS Escenario;
    SET STATISTICS IO ON;
    SET STATISTICS XML ON;
    EXEC dbo.ExtraerCambiosHechoOpinion WITH RECOMPILE;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    SET STATISTICS XML OFF;
    SET STATISTICS IO OFF;
    THROW;
END CATCH;
