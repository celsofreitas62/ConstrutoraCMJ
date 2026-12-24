// =============================================================================
//  SistemaCMJ.Api - Endpoints/SicrediEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (B7f)
//  Descrição : Comunicação com a API do Sicredi, vista da tela Boletos (COB-0001):
//                GET  /api/cob/sicredi                          { pedidos, pagos }: o que ainda não terminou e
//                     a situação da consulta dos boletos pagos de cada empresa
//                GET  /api/cob/sicredi/boletos/{id}             só os pedidos em aberto desse boleto
//                POST /api/cob/sicredi/pedidos/{id}/reenviar    pedido parado volta para a fila
//                POST /api/cob/sicredi/pagos/{id}/consultar     consulta os pagos do convênio sem esperar a hora
//              Quem fala com o banco são os serviços (Infra/SicrediFila.cs e SicrediPagamentos.cs): aqui só
//              se lê a situação, se grava o pedido e se acorda o serviço. Regras e permissões ficam
//              nas procedures COBR_Api_*.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class SicrediEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cob/sicredi", Situacao);
        app.MapGet("/api/cob/sicredi/boletos/{id:long}", DoBoleto);
        app.MapPost("/api/cob/sicredi/pedidos/{id:long}/reenviar", Reenviar);
        app.MapPost("/api/cob/sicredi/pagos/{id:int}/consultar", Consultar);
    }

    private static Task<IResult> Situacao(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var pedidos = await banco.ExecutarAsync("COBR.COBR_Api_Pedido_Listar", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            var pagos = await banco.ExecutarAsync("COBR.COBR_Api_Pagos_Listar", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(new { pedidos, pagos });
        });

    private static Task<IResult> DoBoleto(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("COBR.COBR_Api_Pedido_Listar", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["IdBoleto"] = id }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Reenviar(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Api_Pedido_Reenviar", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["IdPedido"] = id }, usuario);
            if (linha.Bool("SUCESSO")) http.RequestServices.GetService<SicrediFila>()?.Acordar();
            return Resposta.DeGravacao(linha);
        });

    private static Task<IResult> Consultar(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Api_Pagos_Agora", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["IdConvenio"] = id }, usuario);
            if (linha.Bool("SUCESSO")) http.RequestServices.GetService<SicrediPagamentos>()?.Acordar();
            return Resposta.DeGravacao(linha);
        });
}
