USE AnalisisOpinionesDW;
SET NOCOUNT ON;

SELECT CanalOrigen, COUNT_BIG(*) AS Opiniones, COUNT_BIG(PuntajeSatisfaccion) AS Puntuadas,
       COUNT_BIG(CASE WHEN ClienteKey = 0 THEN 1 END) AS ClienteAusente,
       COUNT_BIG(CASE WHEN ClasificacionKey = 0 THEN 1 END) AS Pendientes
FROM dbo.HechoOpinion
GROUP BY CanalOrigen
ORDER BY CanalOrigen;

SELECT TOP (6) OpinionKey, CanalOrigen, IdOpinionOrigen, FechaKey, ClasificacionKey, PuntajeSatisfaccion
FROM dbo.HechoOpinion
ORDER BY CanalOrigen, OpinionKey;

SELECT Comentarios AS TotalOpiniones, OpinionesPuntuadas, Positivas, Negativas, Neutras, Pendientes
FROM dbo.vw_IndicadoresGenerales;

DECLARE @diferencias bigint;
SELECT @diferencias = COUNT_BIG(*)
FROM dbo.vw_OrigenHechoOpinion AS o
LEFT JOIN dbo.HechoOpinion AS h ON h.CanalOrigen = o.CanalOrigen AND h.IdOpinionOrigen = o.IdOpinionOrigen
WHERE h.OpinionKey IS NULL
   OR o.ProductoKey IS DISTINCT FROM h.ProductoKey
   OR o.ClienteKey IS DISTINCT FROM h.ClienteKey
   OR o.FechaKey IS DISTINCT FROM h.FechaKey
   OR o.FuenteKey IS DISTINCT FROM h.FuenteKey
   OR o.ClasificacionKey IS DISTINCT FROM h.ClasificacionKey
   OR o.FechaOpinion IS DISTINCT FROM h.FechaOpinion
   OR DATALENGTH(o.Comentario) <> DATALENGTH(h.Comentario)
   OR CONVERT(varbinary(max), o.Comentario) <> CONVERT(varbinary(max), h.Comentario)
   OR o.PuntajeSatisfaccion IS DISTINCT FROM h.PuntajeSatisfaccion;
DECLARE @sinOrigen bigint;
SELECT @sinOrigen = COUNT_BIG(*)
FROM dbo.HechoOpinion AS h
WHERE NOT EXISTS
(
    SELECT 1 FROM dbo.vw_OrigenHechoOpinion AS o
    WHERE o.CanalOrigen = h.CanalOrigen AND o.IdOpinionOrigen = h.IdOpinionOrigen
);

DECLARE @fkInvalidas int;
SELECT @fkInvalidas = 5 - COUNT(*)
FROM sys.foreign_keys
WHERE parent_object_id = OBJECT_ID(N'dbo.HechoOpinion') AND is_disabled = 0 AND is_not_trusted = 0;

SELECT @diferencias AS FaltantesODiferentes, @sinOrigen AS HechosSinOrigen, @fkInvalidas AS FKNoVerificadas;

IF @diferencias <> 0 OR @sinOrigen <> 0 OR @fkInvalidas <> 0
    THROW 51405, N'La conciliación de HechoOpinion encontró diferencias.', 1;
