namespace ETL.Entities.Carga;

public sealed record HechoOpinion(
    string CanalOrigen, string IdOpinionOrigen, int ProductoKey, int ClienteKey, int FechaKey,
    int FuenteKey, byte ClasificacionKey, DateTime FechaOpinion, string Comentario, byte? PuntajeSatisfaccion);
