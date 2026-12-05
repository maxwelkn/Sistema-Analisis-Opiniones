using System.Data;
using ETL.Entities.Carga;
using ETL.Entities.Contratos;
using Microsoft.Data.SqlClient;

namespace ETL.DAL;

public sealed class PersistenciaHechosSql(string cadenaConexion) : IPersistenciaHechos
{
    public async Task<(long Origen, long Insertadas, long Actualizadas)> CargarCambiosAsync(
        CancellationToken cancellationToken)
    {
        var configuracion = new SqlConnectionStringBuilder(cadenaConexion) { InitialCatalog = "AnalisisOpinionesDW" };
        await using var conexion = new SqlConnection(configuracion.ConnectionString);
        await conexion.OpenAsync(cancellationToken);
        await using var transaccion = (SqlTransaction)await conexion.BeginTransactionAsync(
            IsolationLevel.Serializable, cancellationToken);

        var (origen, cambios) = await ExtraerCambiosAsync(conexion, transaccion, cancellationToken);
        var (insertadas, actualizadas) = cambios.Count == 0
            ? (0L, 0L) : await AplicarCambiosAsync(conexion, transaccion, cambios, cancellationToken);
        if (insertadas + actualizadas != cambios.Count)
            throw new ErrorPersistenciaException("El total escrito no coincide con los cambios extraídos.");

        cancellationToken.ThrowIfCancellationRequested();
        try
        {
            await transaccion.CommitAsync(CancellationToken.None);
        }
        catch (Exception error) when (error is SqlException or InvalidOperationException)
        {
            throw new ErrorPersistenciaException(
                "Confirmación indeterminada. Concilia los hechos en SQL Server antes de repetir la carga.", error);
        }

        return (origen, insertadas, actualizadas);
    }

    private static async Task<(long Origen, List<HechoOpinion> Cambios)> ExtraerCambiosAsync(
        SqlConnection conexion, SqlTransaction transaccion, CancellationToken cancellationToken)
    {
        await using var comando = new SqlCommand("dbo.ExtraerCambiosHechoOpinion", conexion, transaccion)
        {
            CommandType = CommandType.StoredProcedure
        };
        await using var lector = await comando.ExecuteReaderAsync(cancellationToken);
        if (!await lector.ReadAsync(cancellationToken))
            throw new ErrorPersistenciaException("La extracción no devolvió el conteo de origen.");

        var origen = lector.GetInt64(0);
        if (!await lector.NextResultAsync(cancellationToken))
            throw new ErrorPersistenciaException("La extracción no devolvió el conjunto de cambios.");

        var cambios = new List<HechoOpinion>();
        while (await lector.ReadAsync(cancellationToken))
        {
            cambios.Add(new HechoOpinion(lector.GetString(0), lector.GetString(1), lector.GetInt32(2),
                lector.GetInt32(3), lector.GetInt32(4), lector.GetInt32(5), lector.GetByte(6),
                lector.GetDateTime(7), lector.GetString(8), lector.IsDBNull(9) ? null : lector.GetByte(9)));
        }

        return (origen, cambios);
    }

    private static async Task<(long Insertadas, long Actualizadas)> AplicarCambiosAsync(
        SqlConnection conexion, SqlTransaction transaccion, List<HechoOpinion> cambios,
        CancellationToken cancellationToken)
    {
        using var tabla = new DataTable();
        tabla.Columns.Add("CanalOrigen", typeof(string));
        tabla.Columns.Add("IdOpinionOrigen", typeof(string));
        tabla.Columns.Add("ProductoKey", typeof(int));
        tabla.Columns.Add("ClienteKey", typeof(int));
        tabla.Columns.Add("FechaKey", typeof(int));
        tabla.Columns.Add("FuenteKey", typeof(int));
        tabla.Columns.Add("ClasificacionKey", typeof(byte));
        tabla.Columns.Add("FechaOpinion", typeof(DateTime));
        tabla.Columns.Add("Comentario", typeof(string));
        tabla.Columns.Add("PuntajeSatisfaccion", typeof(byte));
        foreach (var hecho in cambios)
        {
            cancellationToken.ThrowIfCancellationRequested();
            tabla.Rows.Add(hecho.CanalOrigen, hecho.IdOpinionOrigen, hecho.ProductoKey,
                hecho.ClienteKey, hecho.FechaKey, hecho.FuenteKey, hecho.ClasificacionKey,
                hecho.FechaOpinion, hecho.Comentario, (object?)hecho.PuntajeSatisfaccion ?? DBNull.Value);
        }

        await using var comando = new SqlCommand("dbo.CargarLoteHechoOpinion", conexion, transaccion)
        {
            CommandType = CommandType.StoredProcedure
        };
        comando.Parameters.Add(new SqlParameter("@Lote", SqlDbType.Structured)
        {
            TypeName = "dbo.LoteHechoOpinion",
            Value = tabla
        });

        await using var lector = await comando.ExecuteReaderAsync(cancellationToken);
        if (!await lector.ReadAsync(cancellationToken))
            throw new ErrorPersistenciaException("El procedimiento no devolvió el resumen de escritura.");

        var resultado = (lector.GetInt64(0), lector.GetInt64(1));
        while (await lector.NextResultAsync(cancellationToken)) { }
        return resultado;
    }
}
