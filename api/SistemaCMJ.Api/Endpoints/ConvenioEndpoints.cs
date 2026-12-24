// =============================================================================
//  SistemaCMJ.Api - Endpoints/ConvenioEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B5b)
//  Descrição : Convênios de cobrança do Sicredi (tela COB-0002).
//                GET  /api/cob/convenios                          um por conta, com os números e a quantidade sem boleto
//                GET  /api/cob/convenios/contas                   contas do Sicredi ainda sem convênio
//                POST /api/cob/convenios                          inclui (sem idConvenio) ou altera; ao ligar, qtdSemBoleto
//                     é a quantidade que a pessoa conferiu com o site: se mudou, o banco recusa
//                GET  /api/cob/convenios/{id}/sem-boleto          parcelas em aberto sem boleto e sem a marca do site
//                POST /api/cob/convenios/{id}/boletos-site        { parcelas: [1,2] } marca várias de uma vez
//                POST /api/cob/convenios/{id}/nosso-numero        { ano, byte, ultimo }
//                POST /api/cob/convenios/{id}/remessa-numero      { ultimo, homologacao }
//                POST /api/cob/convenios/{id}/testar-conexao      { ambiente } login do começo na API do Sicredi (B7b3);
//                     nada é gravado nem registrado no banco; a credencial nunca vem para a tela
//              Regras e permissões ficam nas procedures COBR_Convenio_* e COBR_*_Ajustar.
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record ConvenioPedido(int? IdConvenio, int? IdConta, string? Cooperativa, string? Posto, string? Beneficiario, string? Canal, string? Situacao, int? ByteCnab, int? ByteApi,
                                    bool Hibrido, string? Especie, bool Aceite, decimal? MultaPerc, decimal? JurosMesPerc, string? Instrucao, DateOnly? DtHomologacao, string? ChavePix, int? QtdSemBoleto);
public sealed record ConvenioParcelasPedido(long[]? Parcelas);
public sealed record ConvenioNossoNumeroPedido(int? Ano, int? Byte, int? Ultimo);
public sealed record ConvenioRemessaPedido(int? Ultimo, bool Homologacao);
public sealed record ConvenioConexaoPedido(string? Ambiente);

public static class ConvenioEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cob/convenios", (HttpContext http, Banco banco, ILogger<Program> logger) => Lista("COBR.COBR_Convenio_Listar", null, http, banco, logger));
        app.MapGet("/api/cob/convenios/contas", (HttpContext http, Banco banco, ILogger<Program> logger) => Lista("COBR.COBR_Convenio_Conta_Listar", null, http, banco, logger));
        app.MapGet("/api/cob/convenios/{id:int}/sem-boleto", (int id, HttpContext http, Banco banco, ILogger<Program> logger) => Lista("COBR.COBR_Convenio_Sem_Boleto_Listar", id, http, banco, logger));
        app.MapPost("/api/cob/convenios", Gravar);
        app.MapPost("/api/cob/convenios/{id:int}/boletos-site", MarcarSite);
        app.MapPost("/api/cob/convenios/{id:int}/nosso-numero", NossoNumero);
        app.MapPost("/api/cob/convenios/{id:int}/remessa-numero", RemessaNumero);
        app.MapPost("/api/cob/convenios/{id:int}/testar-conexao", TestarConexao);
    }

    private static Task<IResult> Lista(string procedure, int? idConvenio, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var parametros = new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario };
            if (idConvenio is not null) parametros["IdConvenio"] = idConvenio;
            return Resposta.Ok(await banco.ExecutarAsync(procedure, parametros, usuario, http.RequestAborted));
        });

    private static Task<IResult> Gravacao(string procedure, Dictionary<string, object?> parametros, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            parametros["IdUsuario"] = usuario.IdUsuario;
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync(procedure, parametros, usuario));
        });

    /// <summary>Número fora da faixa do tipo do banco vira nulo, e a procedure recusa com a frase certa.</summary>
    private static int? Ate(int? valor, int maximo) => valor >= 0 && valor <= maximo ? valor : null;

    private static Task<IResult> Gravar(ConvenioPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        p.MultaPerc is < 0 or > 100 || p.JurosMesPerc is < 0 or > 100
            ? Task.FromResult(Resposta.Atencao("Multa e juros: informe de 0 a 20%."))
            : Gravacao("COBR.COBR_Convenio_Gravar", new Dictionary<string, object?>
            {
                ["IdConvenio"] = p.IdConvenio is > 0 ? p.IdConvenio : null,
                ["IdConta"] = p.IdConta,
                ["Cooperativa"] = Banco.Cortar(p.Cooperativa?.Trim(), 10),
                ["Posto"] = Banco.Cortar(p.Posto?.Trim(), 10),
                ["Beneficiario"] = Banco.Cortar(p.Beneficiario?.Trim(), 10),
                ["Canal"] = Banco.Cortar(p.Canal, 10),
                ["Situacao"] = Banco.Cortar(p.Situacao, 12),
                ["ByteCnab"] = Ate(p.ByteCnab, 255),
                ["ByteApi"] = Ate(p.ByteApi, 255),
                ["Hibrido"] = p.Hibrido,
                ["Especie"] = Banco.Cortar(p.Especie, 3),
                ["Aceite"] = p.Aceite,
                ["MultaPerc"] = p.MultaPerc,
                ["JurosMesPerc"] = p.JurosMesPerc,
                ["Instrucao"] = Banco.Cortar(p.Instrucao?.Trim(), 400) ?? "",
                ["DtHomologacao"] = p.DtHomologacao,
                ["ChavePix"] = Banco.Cortar(p.ChavePix?.Trim(), 100),
                ["QtdSemBoleto"] = p.QtdSemBoleto
            }, http, banco, logger);

    private static Task<IResult> MarcarSite(int id, ConvenioParcelasPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Gravacao("COBR.COBR_Convenio_Boleto_Site_Marcar", new Dictionary<string, object?>
        {
            ["IdConvenio"] = id,
            ["Parcelas"] = JsonSerializer.Serialize(p.Parcelas ?? Array.Empty<long>())
        }, http, banco, logger);

    private static Task<IResult> NossoNumero(int id, ConvenioNossoNumeroPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Gravacao("COBR.COBR_Nosso_Numero_Ajustar", new Dictionary<string, object?>
        {
            ["IdConvenio"] = id,
            ["Ano"] = Ate(p.Ano, 9999),
            ["Byte"] = Ate(p.Byte, 255),
            ["UltimoNumero"] = p.Ultimo
        }, http, banco, logger);

    /// <summary>"Testar conexão" (B7b3): o banco diz a conta e se o ambiente pode ser usado; o login é do SicrediLogin.</summary>
    private static Task<IResult> TestarConexao(int id, ConvenioConexaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Convenio_Conexao_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConvenio"] = id,
                ["Ambiente"] = Banco.Cortar(p.Ambiente, 10)
            }, usuario);
            if (!linha.Bool("SUCESSO")) return Resposta.DeGravacao(linha);

            var ambiente = linha.Texto("AMBIENTE");
            try
            {
                var conta = SicrediConta.De(ambiente, linha.Texto("COOPERATIVA"), linha.Texto("POSTO"), linha.Texto("BENEFICIARIO"));
                await http.RequestServices.GetRequiredService<SicrediLogin>().EntrarDeNovoAsync(conta, http.RequestAborted);
                logger.LogInformation("Sicredi: conexão testada por {Login} ({Ambiente}, convênio {Convenio}): certa", usuario.Login, ambiente, id);
                return Resposta.Ok(null, ambiente switch
                {
                    SicrediConta.Producao => "Conexão certa: o Sicredi aceitou a chave e o código de acesso desta conta.",
                    SicrediConta.Teste => "Conexão certa com o ambiente de testes do Sicredi: a chave de testes desta empresa foi aceita. O código de acesso desta conta só é conferido na produção.",
                    _ => "Conexão certa com o simulador. Nada foi enviado ao Sicredi."
                });
            }
            catch (SicrediErro erro)
            {
                logger.LogWarning("Sicredi: conexão testada por {Login} ({Ambiente}, convênio {Convenio}): {Falha}, resposta {Http}", usuario.Login, ambiente, id, erro.Falha, erro.Http);
                return Resposta.Atencao(erro.MensagemDoTeste);
            }
        });

    private static Task<IResult> RemessaNumero(int id, ConvenioRemessaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Gravacao("COBR.COBR_Remessa_Numero_Ajustar", new Dictionary<string, object?>
        {
            ["IdConvenio"] = id,
            ["UltimoNumero"] = p.Ultimo,
            ["Homologacao"] = p.Homologacao
        }, http, banco, logger);
}
