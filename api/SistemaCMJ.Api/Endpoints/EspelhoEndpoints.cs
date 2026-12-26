// =============================================================================
//  SistemaCMJ.Api - Endpoints/EspelhoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 26/12/2026 (etapa I5)
//  Descrição : Tela "Espelho de vendas" (IMOB_ESPELHO): as unidades de uma obra
//              ou de todas, com situação e preço em vigor. Só leitura: a API
//              repassa a IMOB_Espelho_Listar, que confere a permissão e só
//              devolve o preço a quem vê a tabela de preços. Mudar a situação
//              usa o endpoint da unidade.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class EspelhoEndpoints
{
    public static void Mapear(WebApplication app) => app.MapGet("/api/imob/espelho", Listar);

    private static Task<IResult> Listar(int? idEmpreendimento, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Espelho_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = idEmpreendimento is > 0 ? idEmpreendimento : null
            }, usuario, http.RequestAborted));
        });
}
