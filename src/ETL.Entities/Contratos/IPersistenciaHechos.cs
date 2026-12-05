namespace ETL.Entities.Contratos;

public interface IPersistenciaHechos
{
    Task<(long Origen, long Insertadas, long Actualizadas)> CargarCambiosAsync(CancellationToken cancellationToken);
}
