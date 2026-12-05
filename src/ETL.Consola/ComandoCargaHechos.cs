using ETL.BLL.Carga;
using ETL.DAL;
using ETL.Entities.Carga;
using Microsoft.Data.SqlClient;

namespace ETL.Consola;

internal static class ComandoCargaHechos
{
    public static async Task<int> EjecutarAsync(
        TextWriter salida, TextWriter errores, CancellationToken cancellationToken)
    {
        var conexion = Environment.GetEnvironmentVariable("ETL_SQL_CONNECTION");
        if (string.IsNullOrWhiteSpace(conexion))
        {
            await errores.WriteLineAsync("Define ETL_SQL_CONNECTION para ejecutar --cargar-hechos.");
            return 1;
        }

        try
        {
            var servicio = new ServicioCargaHechos(new PersistenciaHechosSql(conexion));
            var resultado = await servicio.CargarAsync(cancellationToken);
            await salida.WriteLineAsync("Carga de HechoOpinion confirmada");
            await salida.WriteLineAsync($"Opiniones en origen: {resultado.Origen}");
            await salida.WriteLineAsync($"Filas transferidas a la aplicación: {resultado.Transferidas}");
            await salida.WriteLineAsync($"Insertadas: {resultado.Insertadas}");
            await salida.WriteLineAsync($"Actualizadas: {resultado.Actualizadas}");
            await salida.WriteLineAsync($"Sin cambios: {resultado.SinCambios}");
            return 0;
        }
        catch (OperationCanceledException)
        {
            await errores.WriteLineAsync("Carga de hechos cancelada.");
            return 130;
        }
        catch (ErrorPersistenciaException error)
        {
            await errores.WriteLineAsync(error.Message);
            return 1;
        }
        catch (SqlException error)
        {
            var detalle = error.Number is >= 51400 and <= 51405 ? $" {error.Message}" : "";
            await errores.WriteLineAsync($"La carga de hechos falló (SQL {error.Number}).{detalle}");
            return 1;
        }
        catch (ArgumentException)
        {
            await errores.WriteLineAsync("Revisa la configuración de ETL_SQL_CONNECTION.");
            return 1;
        }
    }
}
