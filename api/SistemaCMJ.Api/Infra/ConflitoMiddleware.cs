// =============================================================================
//  SistemaCMJ.Api - Infra/ConflitoMiddleware.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (PF2, pente fino da 3.6)
//  Descrição : Dois usuários no mesmo registro. A ficha manda no POST o
//              cabeçalho X-Registro-Lido: "REGISTRO|id|data da última alteração
//              lida" (Api.marcarLido, js/api.js). Se o registro mudou depois
//              disso (SIS.SIS_Registro_Conflito_Obter), nada é gravado e a
//              resposta é CONFLITO; a tela mostra quem mudou e quando e
//              pergunta se grava por cima (X-Registro-Por-Cima: 1).
//              Sem o cabeçalho, ou com ele ilegível, segue como sempre.
//              Roda depois do SessaoMiddleware (usuário já conferido).
// =============================================================================
using System.Globalization;

namespace SistemaCMJ.Api.Infra;

public sealed class ConflitoMiddleware(RequestDelegate proximo)
{
    public async Task InvokeAsync(HttpContext http, Banco banco, ILogger<ConflitoMiddleware> logger)
    {
        var lido = http.Request.Headers["X-Registro-Lido"].ToString();
        if (lido.Length == 0 || http.Items["contexto"] is not Contexto usuario || !HttpMethods.IsPost(http.Request.Method)
            || http.Request.Headers["X-Registro-Por-Cima"] == "1")
        {
            await proximo(http);
            return;
        }

        var partes = lido.Split('|');
        if (partes.Length != 3 || !long.TryParse(partes[1], NumberStyles.None, CultureInfo.InvariantCulture, out var id)
            || !DateTime.TryParse(partes[2], CultureInfo.InvariantCulture, DateTimeStyles.None, out var data))
        {
            await proximo(http);
            return;
        }

        var mensagem = "";
        var resposta = await Resposta.Rodar(http, banco, logger, async () =>
        {
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Registro_Conflito_Obter", new Dictionary<string, object?>
            {
                ["Registro"] = Banco.Cortar(partes[0], 20), ["IdRegistro"] = id, ["Lido"] = data
            }, usuario, http.RequestAborted);
            if (linha.Bool("CONFLITO")) mensagem = linha.Texto("MENSAGEM");
            return mensagem.Length > 0 ? Resposta.Conflito(mensagem) : Results.Empty;
        });

        // Falha na conferência: já foi registrada; não grava às cegas.
        if (mensagem.Length > 0 || resposta != Results.Empty)
        {
            await resposta.ExecuteAsync(http);
            return;
        }
        await proximo(http);
    }
}
