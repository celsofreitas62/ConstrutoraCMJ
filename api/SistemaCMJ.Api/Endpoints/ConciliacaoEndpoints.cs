// =============================================================================
//  SistemaCMJ.Api - Endpoints/ConciliacaoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 30/11/2026 (etapa 04i1)
//  Descrição : Tela Bancos › Conciliação (desenho aprovado em 30/11/2026).
//              04i1: importação do extrato OFX.
//                POST /api/banco/conciliacao/importar   (multipart)
//                  arquivo            o .ofx
//                  idConta            conta escolhida (quando o sistema não
//                                     achou ou achou mais de uma)
//                  avisosConfirmados  códigos separados por vírgula
//                  conferir           1 = prévia (não grava)
//              O programa lê o arquivo (Infra/LeitorOfx.cs) e calcula o
//              hash; regras e gravação na BANCO.BANCO_Extrato_Importar.
//              Depois de importar, guarda uma cópia do arquivo em
//              <ANEXO_PASTA_RAIZ>\Extratos\<ano>\<hash>.ofx (falha ao
//              guardar só vai para o registro, não desfaz a importação).
//              Mesmo contrato de avisos da baixa:
//                tipo OK        importado / prévia sem bloqueio
//                tipo PENDENTE  há aviso a confirmar
//                tipo ATENCAO   bloqueio ou arquivo inválido (dados.avisos)
//              04i2c (30/11/2026): conciliação (banco nas procedures
//              BANCO_Conciliacao_*):
//                GET  /api/banco/conciliacao/resumo       idConta, de, ate
//                GET  /api/banco/conciliacao/linhas       idConta, de, ate,
//                                                         situacao, procurar
//                GET  /api/banco/conciliacao/movimentos   idConta, de, ate,
//                                                         todos, procurar
//                POST /api/banco/conciliacao/automatica[/conferir]
//                POST /api/banco/conciliacao/confirmar[/conferir]
//                POST /api/banco/conciliacao/altas[/conferir]
//                POST /api/banco/conciliacao/situacao     DESFAZER, IGNORAR,
//                                                         REABRIR
//              A importação devolve também qtdConciliadas, qtdSugestoes e
//              qtdSemPar (conciliação automática das linhas novas).
//              04i4a (02/12/2026): lançar pela linha (lançamento já baixado
//              e conciliado, BANCO_Conciliacao_Lancar):
//                GET  /api/banco/conciliacao/lancar/{idLinha}   ficha
//                POST /api/banco/conciliacao/lancar[/conferir]
//              04i4b (02/12/2026): regras de classificação
//                GET  /api/banco/conciliacao/regras          idConta, procurar,
//                                                            soAtivas
//                POST /api/banco/conciliacao/regras          gravar (id null = nova)
//                POST /api/banco/conciliacao/regras/{id}/excluir
//                POST /api/banco/conciliacao/regras/aplicar[/conferir]
//                                                            lançar as linhas com regra
//              Depois de importar (gravação), lança sozinho pelas regras
//              marcadas (BANCO_REGRA_LANCAR_AUTOMATICO = S); a resposta
//              traz qtdLancadasRegra (falha aqui só vai para o registro).
//              BA-b (19/12/2026): baixa automática na conciliação (linha com
//              uma única conta a receber de mesmo valor, mesma empresa e
//              vencimento próximo; BANCO_Conciliacao_Baixa_Auto):
//                POST /api/banco/conciliacao/baixa-auto/conferir  prévia
//                     { idConta, idExtratoArquivo? } (a tela chama depois de
//                     importar, só com o arquivo importado)
//                POST /api/banco/conciliacao/baixa-auto           gravar
//                     { idConta, linhas } (só as linhas que a pessoa
//                     confirmou na prévia)
//                dados: qtdAptas, qtdFora, qtdBaixadas, itens.
//              BA-c (19/12/2026): POST /api/banco/conciliacao/baixa-auto/estornar
//                { idExtratoLinha, motivo } (BANCO_Conciliacao_Baixa_Auto_Estornar:
//                desfaz a conciliação e estorna a baixa); a lista usa
//                situacao=BAIXA_AUTO em /linhas.
// =============================================================================
using System.Globalization;
using System.Security.Cryptography;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record ConciliacaoContaPedido(int? IdConta, string[]? Pares = null);

public sealed record ConciliacaoConfirmarPedido(long? IdExtratoLinha, long[]? Movimentos, string[]? AvisosConfirmados = null, long[]? LinhasExtras = null);

public sealed record ConciliacaoBaixarPedido(long? IdExtratoLinha, long[]? Parcelas, string? Forma = null, string[]? AvisosConfirmados = null, string? Motivo = null);

public sealed record ConciliacaoTransferirPedido(long? IdExtratoLinha, int? IdOutraConta, string? Historico = null, string[]? AvisosConfirmados = null, string? Motivo = null, bool LembrarRegra = false);

public sealed record ConciliacaoSituacaoPedido(string? Acao, long[]? Linhas, string? Motivo);

public sealed record ConciliacaoLancarPedido(long? IdExtratoLinha, int? IdPessoa, int? IdCentroCusto, int? IdPlanoConta, int? IdHistoricoPadrao,
                                             string? Historico, string? Documento, string? Forma, string? Observacao,
                                             string[]? AvisosConfirmados = null, string? Motivo = null, bool MarcarTipoParceiro = false,
                                             bool LembrarRegra = true, bool? LancarAutomatico = null);

public sealed record ConciliacaoRegraPedido(int? IdRegra, int? IdConta, string? Sinal, string? Condicao, string? Texto, int? IdPessoa,
                                            int? IdCentroCusto, int? IdPlanoConta, string? Historico, string? Forma,
                                            bool LancarAutomatico = false, bool Ativo = true, int? IdContaTransferencia = null);

public sealed record ConciliacaoAplicarPedido(int? IdConta, long[]? Linhas);

public sealed record ConciliacaoBaixaAutoPedido(int? IdConta, long? IdExtratoArquivo = null, long[]? Linhas = null);

public sealed record ConciliacaoBaixaAutoEstornarPedido(long? IdExtratoLinha, string? Motivo);

public static class ConciliacaoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapPost("/api/banco/conciliacao/importar", Importar);
        app.MapGet("/api/banco/conciliacao/resumo", Resumo);
        app.MapGet("/api/banco/conciliacao/linhas", Linhas);
        app.MapGet("/api/banco/conciliacao/movimentos", Movimentos);
        app.MapPost("/api/banco/conciliacao/automatica/conferir", (ConciliacaoContaPedido p, HttpContext h, Banco b, ILogger<Program> l) => Automatica(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/automatica", (ConciliacaoContaPedido p, HttpContext h, Banco b, ILogger<Program> l) => Automatica(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/altas/conferir", (ConciliacaoContaPedido p, HttpContext h, Banco b, ILogger<Program> l) => Altas(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/altas", (ConciliacaoContaPedido p, HttpContext h, Banco b, ILogger<Program> l) => Altas(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/confirmar/conferir", (ConciliacaoConfirmarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Confirmar(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/confirmar", (ConciliacaoConfirmarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Confirmar(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/situacao", Situacao);
        app.MapGet("/api/banco/conciliacao/lancar/{idLinha:long}", LancarObter);
        app.MapGet("/api/banco/conciliacao/parcelas/{idLinha:long}", ParcelasListar);
        app.MapPost("/api/banco/conciliacao/transferir/conferir", (ConciliacaoTransferirPedido p, HttpContext h, Banco b, ILogger<Program> l) => Transferir(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/transferir", (ConciliacaoTransferirPedido p, HttpContext h, Banco b, ILogger<Program> l) => Transferir(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/baixar/conferir", (ConciliacaoBaixarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Baixar(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/baixar", (ConciliacaoBaixarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Baixar(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/lancar/conferir", (ConciliacaoLancarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Lancar(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/lancar", (ConciliacaoLancarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Lancar(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/baixa-auto/conferir", (ConciliacaoBaixaAutoPedido p, HttpContext h, Banco b, ILogger<Program> l) => BaixaAuto(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/baixa-auto", (ConciliacaoBaixaAutoPedido p, HttpContext h, Banco b, ILogger<Program> l) => BaixaAuto(p, h, b, l, conferir: false));
        app.MapPost("/api/banco/conciliacao/baixa-auto/estornar", BaixaAutoEstornar);
        app.MapGet("/api/banco/conciliacao/regras", RegrasListar);
        app.MapPost("/api/banco/conciliacao/regras", RegraGravar);
        app.MapPost("/api/banco/conciliacao/regras/{id:int}/excluir", RegraExcluir);
        app.MapPost("/api/banco/conciliacao/regras/aplicar/conferir", (ConciliacaoAplicarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Aplicar(p, h, b, l, conferir: true));
        app.MapPost("/api/banco/conciliacao/regras/aplicar", (ConciliacaoAplicarPedido p, HttpContext h, Banco b, ILogger<Program> l) => Aplicar(p, h, b, l, conferir: false));
    }

    // ------------------------------------------------------------- consultas
    private static Task<IResult> Resumo(int? idConta, DateOnly? de, DateOnly? ate, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (idConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Conciliacao_Resumo", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = idConta,
                ["De"] = de,
                ["Ate"] = ate
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas.FirstOrDefault());
        });

    private static Task<IResult> Linhas(int? idConta, DateOnly? de, DateOnly? ate, string? situacao, string? procurar,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (idConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Conciliacao_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = idConta,
                ["De"] = de,
                ["Ate"] = ate,
                ["Situacao"] = Banco.Cortar(situacao?.Trim().ToUpperInvariant(), 10),
                ["Procurar"] = Banco.Cortar(procurar?.Trim(), 100)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Movimentos(int? idConta, DateOnly? de, DateOnly? ate, bool? todos, string? procurar,
                                            HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (idConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Conciliacao_Movimentos_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = idConta,
                ["De"] = de,
                ["Ate"] = ate,
                ["SoNaoConciliados"] = todos != true,
                ["Procurar"] = Banco.Cortar(procurar?.Trim(), 100)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    // ------------------------------------------------------------- ações
    private static Task<IResult> Automatica(ConciliacaoContaPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Automatica", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = p.IdConta,
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var dados = new
            {
                idConta = linha.Int("ID_CONTA"),
                qtdConciliadas = linha.Int("QTD_CONCILIADAS"),
                qtdSugestoes = linha.Int("QTD_SUGESTOES"),
                qtdSemPar = linha.Int("QTD_SEM_PAR")
            };
            return linha.Bool("SUCESSO") ? Resposta.Ok(dados, linha.Texto("MENSAGEM"))
                                         : Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem = linha.Texto("MENSAGEM"), dados });
        });

    private static Task<IResult> Altas(ConciliacaoContaPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var pares = (p.Pares ?? []).Select(x => x.Trim()).Where(x => x.Contains(':')).ToArray();
            if (!conferir && pares.Length == 0)
                return Resposta.Atencao("Marque pelo menos uma sugestão para aceitar.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Aceitar_Altas", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = p.IdConta,
                ["Pares"] = pares.Length == 0 ? null : string.Join(",", pares),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var dados = new { idConta = linha.Int("ID_CONTA"), qtd = linha.Int("QTD"), pares = ComoJson(linha.Texto("PARES")) };
            return linha.Bool("SUCESSO") ? Resposta.Ok(dados, linha.Texto("MENSAGEM"))
                                         : Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem = linha.Texto("MENSAGEM"), dados });
        });

    private static Task<IResult> Confirmar(ConciliacaoConfirmarPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdExtratoLinha is not > 0)
                return Resposta.Atencao("Escolha a linha do extrato.");
            var movimentos = (p.Movimentos ?? []).Where(m => m > 0).Distinct().ToArray();
            if (movimentos.Length == 0)
                return Resposta.Atencao("Escolha pelo menos um movimento do sistema.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Confirmar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = p.IdExtratoLinha,
                ["Movimentos"] = string.Join(",", movimentos.Select(m => m.ToString(CultureInfo.InvariantCulture))),
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["SomenteConferir"] = conferir,
                ["LinhasExtras"] = (p.LinhasExtras ?? []).Where(x => x > 0).Distinct().ToArray() is { Length: > 0 } extras
                    ? string.Join(",", extras.Select(x => x.ToString(CultureInfo.InvariantCulture))) : null
            }, usuario, http.RequestAborted);
            var dados = new
            {
                id = linha.Long("ID"),
                qtdMovimentos = linha.Int("QTD_MOVIMENTOS"),
                soma = linha.GetValueOrDefault("SOMA"),
                valorLinha = linha.GetValueOrDefault("VALOR_LINHA"),
                pendente = linha.Bool("PENDENTE"),
                avisos = ComoJson(linha.Texto("AVISOS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    private static Task<IResult> Situacao(ConciliacaoSituacaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var acao = (p.Acao ?? "").Trim().ToUpperInvariant();
            if (acao is not ("DESFAZER" or "IGNORAR" or "REABRIR"))
                return Resposta.Atencao("Ação inválida.");
            var linhas = (p.Linhas ?? []).Where(x => x > 0).Distinct().ToArray();
            if (linhas.Length == 0)
                return Resposta.Atencao("Escolha pelo menos uma linha do extrato.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Situacao_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Acao"] = acao,
                ["Linhas"] = string.Join(",", linhas.Select(x => x.ToString(CultureInfo.InvariantCulture))),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 300)
            }, usuario, http.RequestAborted);
            var dados = new { qtdLinhas = linha.Int("QTD_LINHAS"), qtdMovimentos = linha.Int("QTD_MOVIMENTOS") };
            return linha.Bool("SUCESSO") ? Resposta.Ok(dados, linha.Texto("MENSAGEM"))
                                         : Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem = linha.Texto("MENSAGEM"), dados });
        });

    // ------------------------------------------------------------- lançar pela linha (04i4)
    private static Task<IResult> LancarObter(long idLinha, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Conciliacao_Lancar_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = idLinha
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas.FirstOrDefault());
        });

    // R06 (M7): baixar pela linha do extrato a conta em aberto
    private static Task<IResult> ParcelasListar(long idLinha, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Conciliacao_Parcelas_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = idLinha
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Baixar(ConciliacaoBaixarPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdExtratoLinha is not > 0)
                return Resposta.Atencao("Escolha a linha do extrato.");
            var parcelas = (p.Parcelas ?? []).Where(x => x > 0).Distinct().ToArray();
            if (parcelas.Length == 0)
                return Resposta.Atencao("Escolha pelo menos uma conta em aberto.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Baixar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = p.IdExtratoLinha,
                ["Parcelas"] = string.Join(",", parcelas.Select(x => x.ToString(CultureInfo.InvariantCulture))),
                ["Forma"] = Banco.Cortar(p.Forma?.Trim().ToUpperInvariant(), 12),
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var dados = new
            {
                id = linha.Long("ID"),
                idMovimento = linha.GetValueOrDefault("ID_MOVIMENTO"),
                qtdParcelas = linha.Int("QTD_PARCELAS"),
                pendente = linha.Bool("PENDENTE"),
                avisos = ComoJson(linha.Texto("AVISOS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    // BA-b: baixa automática na conciliação (prévia e gravação das linhas confirmadas)
    private static Task<IResult> BaixaAuto(ConciliacaoBaixaAutoPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linhasEscolhidas = (p.Linhas ?? []).Where(x => x > 0).Distinct().ToArray();
            if (!conferir && linhasEscolhidas.Length == 0)
                return Resposta.Atencao("Marque pelo menos uma linha para baixar.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Baixa_Auto", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = p.IdConta,
                ["IdExtratoArquivo"] = p.IdExtratoArquivo is > 0 ? p.IdExtratoArquivo : null,
                ["Linhas"] = conferir ? null : string.Join(",", linhasEscolhidas.Select(x => x.ToString(CultureInfo.InvariantCulture))),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var dados = new
            {
                qtdAptas = linha.Int("QTD_APTAS") ?? 0,
                qtdFora = linha.Int("QTD_FORA") ?? 0,
                qtdBaixadas = linha.Int("QTD_BAIXADAS") ?? 0,
                itens = ComoJson(linha.Texto("ITENS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    // BA-c: estornar a baixa automática (desfaz a conciliação e estorna a baixa)
    private static Task<IResult> BaixaAutoEstornar(ConciliacaoBaixaAutoEstornarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdExtratoLinha is not > 0)
                return Resposta.Atencao("Escolha a linha do extrato.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = p.IdExtratoLinha,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 300)
            }, usuario, http.RequestAborted);
            var dados = new { id = linha.Long("ID"), qtdBaixas = linha.Int("QTD_BAIXAS") ?? 0 };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    // R09 (M8): transferência pela linha do extrato (resgate e aplicação)
    private static Task<IResult> Transferir(ConciliacaoTransferirPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdExtratoLinha is not > 0)
                return Resposta.Atencao("Escolha a linha do extrato.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Transferir", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = p.IdExtratoLinha,
                ["IdOutraConta"] = p.IdOutraConta is > 0 ? p.IdOutraConta : null,
                ["Historico"] = Banco.Cortar(p.Historico?.Trim(), 200),
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SomenteConferir"] = conferir,
                ["LembrarRegra"] = p.LembrarRegra
            }, usuario, http.RequestAborted);
            var dados = new
            {
                id = linha.Long("ID"),
                idTransferencia = linha.GetValueOrDefault("ID_TRANSFERENCIA"),
                idMovimento = linha.GetValueOrDefault("ID_MOVIMENTO"),
                pendente = linha.Bool("PENDENTE"),
                avisos = ComoJson(linha.Texto("AVISOS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    private static Task<IResult> Lancar(ConciliacaoLancarPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdExtratoLinha is not > 0)
                return Resposta.Atencao("Escolha a linha do extrato.");
            var parametros = new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdExtratoLinha"] = p.IdExtratoLinha,
                ["IdPessoa"] = p.IdPessoa is > 0 ? p.IdPessoa : null,
                ["IdCentroCusto"] = p.IdCentroCusto is > 0 ? p.IdCentroCusto : null,
                ["IdPlanoConta"] = p.IdPlanoConta is > 0 ? p.IdPlanoConta : null,
                ["IdHistoricoPadrao"] = p.IdHistoricoPadrao is > 0 ? p.IdHistoricoPadrao : null,
                ["Historico"] = Banco.Cortar(p.Historico?.Trim(), 200),
                ["Documento"] = Banco.Cortar(p.Documento?.Trim() ?? "", 40),
                ["Forma"] = Banco.Cortar(p.Forma?.Trim().ToUpperInvariant(), 12),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400),
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["MarcarTipoParceiro"] = p.MarcarTipoParceiro,
                ["LembrarRegra"] = p.LembrarRegra,
                ["LancarAutomatico"] = p.LancarAutomatico,
                ["SomenteConferir"] = conferir
            };
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Lancar", parametros, usuario, http.RequestAborted);
            var dados = new
            {
                id = linha.Long("ID"),
                idLancamento = linha.GetValueOrDefault("ID_LANCAMENTO"),
                idMovimento = linha.GetValueOrDefault("ID_MOVIMENTO"),
                pendente = linha.Bool("PENDENTE"),
                avisos = ComoJson(linha.Texto("AVISOS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    // ------------------------------------------------------------- regras (04i4b)
    private static Task<IResult> RegrasListar(int? idConta, string? procurar, bool? soAtivas, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("BANCO.BANCO_Regra_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = idConta is > 0 ? idConta : null,
                ["Procurar"] = Banco.Cortar(procurar?.Trim(), 100),
                ["SoAtivas"] = soAtivas == true
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> RegraGravar(ConciliacaoRegraPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var resultado = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Regra_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRegra"] = p.IdRegra is > 0 ? p.IdRegra : null,
                ["IdConta"] = p.IdConta is > 0 ? p.IdConta : null,
                ["Sinal"] = Banco.Cortar(p.Sinal?.Trim().ToUpperInvariant(), 1),
                ["Condicao"] = Banco.Cortar(p.Condicao?.Trim().ToUpperInvariant(), 10),
                ["Texto"] = Banco.Cortar(p.Texto?.Trim(), 400),
                ["IdPessoa"] = p.IdPessoa is > 0 ? p.IdPessoa : null,
                ["IdCentroCusto"] = p.IdCentroCusto is > 0 ? p.IdCentroCusto : null,
                ["IdPlanoConta"] = p.IdPlanoConta is > 0 ? p.IdPlanoConta : null,
                ["Historico"] = Banco.Cortar(p.Historico?.Trim(), 200),
                ["Forma"] = Banco.Cortar(p.Forma?.Trim().ToUpperInvariant(), 12),
                ["LancarAutomatico"] = p.LancarAutomatico,
                ["Ativo"] = p.Ativo,
                ["IdContaTransferencia"] = p.IdContaTransferencia is > 0 ? p.IdContaTransferencia : null
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(resultado);
        });

    private static Task<IResult> RegraExcluir(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var resultado = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Regra_Excluir", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRegra"] = id
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(resultado);
        });

    private static Task<IResult> Aplicar(ConciliacaoAplicarPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdConta is not > 0)
                return Resposta.Atencao("Escolha a conta.");
            var linhas = (p.Linhas ?? []).Where(x => x > 0).Distinct().ToArray();
            if (linhas.Length == 0)
                return Resposta.Atencao("Marque pelo menos uma linha com regra.");
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Regras_Aplicar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = p.IdConta,
                ["Linhas"] = string.Join(",", linhas.Select(x => x.ToString(CultureInfo.InvariantCulture))),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var dados = new
            {
                qtd = linha.Int("QTD"),
                qtdOk = linha.Int("QTD_OK"),
                qtdPendentes = linha.Int("QTD_PENDENTES"),
                qtdRecusadas = linha.Int("QTD_RECUSADAS"),
                linhas = ComoJson(linha.Texto("LINHAS"))
            };
            return linha.Bool("SUCESSO") ? Resposta.Ok(dados, linha.Texto("MENSAGEM"))
                                         : Results.Json(new { sucesso = false, tipo = "ATENCAO", mensagem = linha.Texto("MENSAGEM"), dados });
        });

    private static async Task<int> LancarPelasRegras(Banco banco, ILogger logger, Contexto usuario, int idConta, CancellationToken ct)
    {
        try
        {
            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Conciliacao_Regras_Aplicar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdConta"] = idConta,
                ["SoAutomaticas"] = true,
                ["SomenteConferir"] = false
            }, usuario, ct);
            return linha.Int("QTD_OK") ?? 0;
        }
        catch (Exception e)
        {
            logger.LogWarning(e, "Extrato importado, mas o lançamento automático pelas regras falhou (conta {Conta}).", idConta);
            return 0;
        }
    }

    // ------------------------------------------------------------- importação

    private static Task<IResult> Importar(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!http.Request.HasFormContentType)
                return Resposta.Atencao("Escolha o arquivo OFX do extrato.");
            var form = await http.Request.ReadFormAsync(http.RequestAborted);
            var arquivo = form.Files.GetFile("arquivo");
            if (arquivo is null || arquivo.Length == 0)
                return Resposta.Atencao("Escolha o arquivo OFX do extrato.");

            var maxKb = await banco.ParametroInteiroAsync("BANCO_OFX_TAMANHO_MAX_KB", http.RequestAborted);
            if (maxKb <= 0) maxKb = 5120;
            if (arquivo.Length > (long)maxKb * 1024)
                return Resposta.Atencao("O arquivo precisa ter até " + maxKb + " KB.");

            var nome = Path.GetFileName(arquivo.FileName ?? "").Trim();
            if (nome.Length == 0)
                nome = "extrato.ofx";

            byte[] conteudo;
            await using (var origem = arquivo.OpenReadStream())
            using (var memoria = new MemoryStream())
            {
                await origem.CopyToAsync(memoria, http.RequestAborted);
                conteudo = memoria.ToArray();
            }
            var hash = Convert.ToHexStringLower(SHA256.HashData(conteudo));

            OfxExtrato ofx;
            try
            {
                ofx = LeitorOfx.Ler(conteudo);
            }
            catch (OfxInvalidoException e)
            {
                return Resposta.Atencao(e.Message);
            }

            var linhas = JsonSerializer.Serialize(ofx.Linhas.Select(l => new
            {
                fitid = l.Fitid,
                data = l.Data.ToString("yyyy-MM-dd"),
                valor = l.Valor,
                tipo = l.Tipo,
                documento = l.Documento,
                historico = l.Historico
            }));

            int? idConta = int.TryParse(form["idConta"], out var ic) && ic > 0 ? ic : null;
            var conferir = form["conferir"].ToString() == "1";
            var avisos = form["avisosConfirmados"].ToString().Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                                                   .Select(a => a.ToUpperInvariant());

            var linha = await banco.ExecutarUmaLinhaAsync("BANCO.BANCO_Extrato_Importar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["NomeArquivo"] = Banco.Cortar(nome, 260),
                ["Hash"] = hash,
                ["Origem"] = "ENVIO",
                ["BancoOfx"] = Banco.Cortar(ofx.Banco, 10),
                ["AgenciaOfx"] = Banco.Cortar(ofx.Agencia, 20),
                ["ContaOfx"] = Banco.Cortar(ofx.Conta, 30),
                ["DtInicio"] = ofx.DtInicio,
                ["DtFim"] = ofx.DtFim,
                ["SaldoFinal"] = ofx.Saldo,
                ["DtSaldoFinal"] = ofx.DtSaldo,
                ["Linhas"] = linhas,
                ["IdConta"] = idConta,
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", avisos), 1000),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);

            var qtdLancadasRegra = 0;
            if (!conferir && linha.Bool("SUCESSO"))
            {
                await GuardarCopia(banco, logger, conteudo, hash, http.RequestAborted);
                if (linha.Int("ID_CONTA") is int contaImportada and > 0)
                    qtdLancadasRegra = await LancarPelasRegras(banco, logger, usuario, contaImportada, http.RequestAborted);
            }

            var dados = new
            {
                id = linha.Long("ID"),
                idConta = linha.Int("ID_CONTA"),
                contaDescricao = linha.Texto("CONTA_DESCRICAO"),
                qtdLinhas = linha.Int("QTD_LINHAS"),
                qtdNovas = linha.Int("QTD_NOVAS"),
                qtdRepetidas = linha.Int("QTD_REPETIDAS"),
                qtdAntesSaldo = linha.Int("QTD_ANTES_SALDO"),
                saldoBanco = linha.GetValueOrDefault("SALDO_BANCO"),
                dtSaldo = linha.GetValueOrDefault("DT_SALDO"),
                saldoSistema = linha.GetValueOrDefault("SALDO_SISTEMA"),
                pendente = linha.Bool("PENDENTE"),
                avisos = ComoJson(linha.Texto("AVISOS")),
                contas = ComoJson(linha.Texto("CONTAS")),
                qtdConciliadas = linha.Int("QTD_CONCILIADAS"),
                qtdSugestoes = linha.Int("QTD_SUGESTOES"),
                qtdSemPar = linha.Int("QTD_SEM_PAR"),
                qtdLancadasRegra,
                arquivo = new
                {
                    nome,
                    banco = ofx.Banco,
                    agencia = ofx.Agencia,
                    conta = ofx.Conta,
                    dtInicio = ofx.DtInicio?.ToString("yyyy-MM-dd"),
                    dtFim = ofx.DtFim?.ToString("yyyy-MM-dd")
                }
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    private static async Task GuardarCopia(Banco banco, ILogger logger, byte[] conteudo, string hash, CancellationToken ct)
    {
        try
        {
            var raiz = (await banco.ParametroAsync("ANEXO_PASTA_RAIZ", ct)).Trim();
            if (raiz.Length == 0)
                return;
            var pasta = Path.Combine(raiz, "Extratos", DateTime.Now.ToString("yyyy"));
            Directory.CreateDirectory(pasta);
            var caminho = Path.Combine(pasta, hash + ".ofx");
            if (!File.Exists(caminho))
                await File.WriteAllBytesAsync(caminho, conteudo, ct);
        }
        catch (Exception e)
        {
            logger.LogWarning(e, "Extrato importado, mas a cópia do arquivo não foi guardada ({Hash}).", hash);
        }
    }

    private static JsonElement? ComoJson(string texto)
    {
        if (string.IsNullOrWhiteSpace(texto))
            return null;
        try { return JsonDocument.Parse(texto).RootElement.Clone(); }
        catch (JsonException) { return null; }
    }
}
