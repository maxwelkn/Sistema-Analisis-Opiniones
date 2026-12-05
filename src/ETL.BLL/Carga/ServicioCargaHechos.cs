using ETL.Entities.Contratos;

namespace ETL.BLL.Carga;

public sealed class ServicioCargaHechos(IPersistenciaHechos persistencia)
{
    public async Task<ResumenCargaHechos> CargarAsync(CancellationToken cancellationToken)
    {
        var (origen, insertadas, actualizadas) = await persistencia.CargarCambiosAsync(cancellationToken);
        return new ResumenCargaHechos(origen, insertadas + actualizadas, insertadas, actualizadas,
            origen - insertadas - actualizadas);
    }
}

public sealed record ResumenCargaHechos(long Origen, long Transferidas, long Insertadas, long Actualizadas, long SinCambios);
