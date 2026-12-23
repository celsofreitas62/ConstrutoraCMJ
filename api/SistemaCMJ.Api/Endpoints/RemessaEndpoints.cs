// =============================================================================
//  SistemaCMJ.Api - Endpoints/RemessaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B3c)
//  Descrição : Remessa de boletos do Sicredi (arquivo CNAB 240).
//                GET  /api/cob/remessas/convenios                convênios que geram remessa e quanto há para enviar (B5d)
//                GET  /api/cob/remessas/previa?idConvenio=1      o que vai, o que fica de fora e por quê
//                GET  /api/cob/remessas?idConvenio=&pagina=      remessas geradas e o que dá para fazer em cada uma
//                GET  /api/cob/remessas/pendentes                lembrete: geradas e ainda não enviadas
//                POST /api/cob/remessas                          { idConvenio, qtdEntradas, qtdBaixas, valorEntradas }
//                     os três totais são os da prévia que a pessoa viu e são obrigatórios:
//                     se a lista mudou, o banco recusa
//                POST /api/cob/remessas/{id}/arquivo             baixa o arquivo (sempre o mesmo) e registra quem baixou
//                POST /api/cob/remessas/{id}/enviada             "Já enviei"
//                POST /api/cob/remessas/{id}/desfazer            { motivo }
//              Regras e permissões ficam nas procedures COBR_Remessa_*. O arquivo só sai
//              se o código SHA-256 bater também aqui, depois de passar pela conexão.
//              Botões: janela Remessa da tela Boletos (js/cob/remessa.js, B5d).
// =============================================================================
using System.Security.Cryptography;
using System.Text;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record RemessaPedido(int? IdConvenio, int? QtdEntradas, int? QtdBaixas, decimal? ValorEntradas);
public sealed record RemessaDesfazerPedido(string? Motivo);

public static class RemessaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cob/remessas/convenios", Convenios);
        app.MapGet("/api/cob/remessas/previa", Previa);
        app.MapGet("/api/cob/remessas/pendentes", Pendentes);
        app.MapGet("/api/cob/remessas", Listar);
        app.MapPost("/api/cob/remessas", Gerar);
        app.MapPost("/api/cob/remessas/{id:long}/arquivo", Arquivo);
        app.MapPost("/api/cob/remessas/{id:long}/enviada", Enviada);
        app.MapPost("/api/cob/remessas/{id:long}/desfazer", Desfazer);
    }

    private static Task<IResult> Convenios(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("COBR.COBR_Remessa_Convenio_Listar", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Previa(int? idConvenio, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Remessa_Previa_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConvenio"] = idConvenio ?? 0
            }, usuario, http.RequestAborted);
            var geral = linhas[0];
            // nada pode ir e nenhum boleto para explicar o motivo: só a frase
            if (!geral.Bool("SUCESSO_GERAL") && geral.Long("ID_BOLETO") is null) return Resposta.Atencao(geral.Texto("MENSAGEM_GERAL"));
            return Resposta.Ok(new
            {
                podeGerar = geral.Bool("SUCESSO_GERAL"), aviso = geral.Texto("AVISO_GERAL"), homologacao = geral.Bool("HOMOLOGACAO"), proximoNumero = geral.Int("PROXIMO_NUMERO"),
                qtdEntradas = geral.Int("QTD_ENTRADAS"), qtdBaixas = geral.Int("QTD_BAIXAS"), qtdFora = geral.Int("QTD_FORA"), valorEntradas = geral["VALOR_ENTRADAS"],
                boletos = linhas.Where(l => l.Long("ID_BOLETO") is not null).Select(l => new
                {
                    id = l.Long("ID_BOLETO"), movimento = l.Texto("MOVIMENTO"), codigo = l.Texto("CODIGO"), mensagem = l.Texto("MENSAGEM"), aviso = l.Texto("AVISO").Trim(),
                    nossoNumero = l.Texto("NOSSO_NUMERO"), cliente = l.Texto("CLIENTE"), parcela = l.Int("PARCELA"), qtdParcelas = l.Int("QTD_PARCELAS"),
                    vencimento = l["DT_VENCIMENTO"] is null ? "" : Convert.ToDateTime(l["DT_VENCIMENTO"]).ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture), valor = l["VALOR"]
                }).ToList()
            }, geral.Texto("MENSAGEM_GERAL"));
        });

    private static Task<IResult> Lista(int? idConvenio, bool soPendentes, int? pagina, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("COBR.COBR_Remessa_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConvenio"] = idConvenio,
                ["SoPendentes"] = soPendentes,
                ["Pagina"] = pagina ?? 1
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Listar(int? idConvenio, int? pagina, HttpContext http, Banco banco, ILogger<Program> logger) => Lista(idConvenio, false, pagina, http, banco, logger);

    private static Task<IResult> Pendentes(HttpContext http, Banco banco, ILogger<Program> logger) => Lista(null, true, 1, http, banco, logger);

    private static Task<IResult> Gerar(RemessaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.IdConvenio is null || p.QtdEntradas is null || p.QtdBaixas is null || p.ValorEntradas is null) return Resposta.Atencao("Confira a prévia antes de gerar a remessa.");
            var usuario = http.Usuario();
            var l = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Remessa_Gerar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConvenio"] = p.IdConvenio,
                ["QtdEntradas"] = p.QtdEntradas,
                ["QtdBaixas"] = p.QtdBaixas,
                ["ValorEntradas"] = p.ValorEntradas
            }, usuario);
            return l.Bool("SUCESSO") ? Resposta.Ok(new { id = l.Long("ID"), numero = l.Int("NUMERO"), arquivo = l.Texto("ARQUIVO"), homologacao = l.Bool("HOMOLOGACAO") }, l.Texto("MENSAGEM"))
                                     : Resposta.Atencao(l.Texto("MENSAGEM"));
        });

    private static Task<IResult> Arquivo(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var l = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Remessa_Arquivo_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRemessa"] = id
            }, usuario);
            if (!l.Bool("SUCESSO")) return Resposta.Atencao(l.Texto("MENSAGEM"));

            var conteudo = Encoding.ASCII.GetBytes(l.Texto("CONTEUDO"));
            if (!Convert.ToHexString(SHA256.HashData(conteudo)).Equals(l.Texto("HASH_SHA256"), StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("Remessa " + id + ": o arquivo lido não confere com o código SHA-256 guardado.");
            return Results.File(conteudo, "application/octet-stream", l.Texto("ARQUIVO"));
        });

    private static Task<IResult> Enviada(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("COBR.COBR_Remessa_Enviada_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRemessa"] = id
            }, usuario));
        });

    private static Task<IResult> Desfazer(long id, RemessaDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("COBR.COBR_Remessa_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRemessa"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo, 300)
            }, usuario));
        });
}
