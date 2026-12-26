// =============================================================================
//  SistemaCMJ.Api - Endpoints/UnidadeEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 26/12/2026 (etapa I3b)
//  Descrição : Tela "Unidades" (IMOB_UNIDADE): unidades e vagas do
//              empreendimento, inclusão de várias de uma vez (conferir devolve só
//              a prévia) e mudança da situação com motivo. A API só repassa:
//              permissão, validação e travas estão nas procedures IMOB_Unidade_*
//              e IMOB_Vaga_*. Gravar pode devolver tipo PENDENTE com o motivo a
//              informar (unidade vendida ou permutada), como no Financeiro.
//              Excluir (lixeira), Histórico e Anexos usam os endpoints gerais.
//              Número fora da faixa do banco é recusado aqui, com a frase certa.
//              I6b (26/12/2026): planilha da obra (Infra/PlanilhaUnidades.cs):
//                POST /unidades/planilha/baixar    { idEmpreendimento } -> .xlsx
//                POST /unidades/planilha/conferir  formulário: arquivo, idEmpreendimento (só a prévia)
//                POST /unidades/planilha           o mesmo formulário: grava, tudo ou nada
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record UnidadePedido(
    int? IdUnidade,
    int? IdEmpreendimento,
    int? IdBloco,
    string? Tipo,
    string? Numero,
    string? NumeroUnidade,
    int? Pavimento,
    int? Dormitorios,
    int? Suites,
    int? Banheiros,
    string? Comodos,
    decimal? AreaPrivativa,
    decimal? AreaPrivativaPadrao,
    decimal? AreaPrivativaDiferente,
    decimal? AreaVaranda,
    decimal? AreaGaragem,
    decimal? AreaComum,
    decimal? AreaTotal,
    decimal? AreaDescoberta,
    decimal? FracaoIdeal,
    decimal? FracaoTerreno,
    string? Matricula,
    string? Confrontacoes,
    string? DescricaoContrato,
    string? Observacao,
    string[]? AvisosConfirmados,
    string? Motivo);

public sealed record UnidadeLotePedido(
    int? IdEmpreendimento,
    int? IdBloco,
    string? Tipo,
    int? PavimentoDe,
    int? PavimentoAte,
    int? QtdPorPavimento,
    int? Digitos,
    int? NumeroInicial,
    int? UnidadeInicial);

public sealed record UnidadeSituacaoPedido(string? Situacao, string? Motivo);

public sealed record VagaPedido(
    int? IdVaga,
    int? IdEmpreendimento,
    int? IdBloco,
    string? Numero,
    string? LocalVaga,
    bool? Coberta,
    decimal? Area,
    int? IdUnidade,
    string? Observacao,
    string[]? AvisosConfirmados,
    string? Motivo);

public sealed record VagaLotePedido(int? IdEmpreendimento, int? IdBloco, int? NumeroDe, int? NumeroAte, string? LocalVaga, bool? Coberta, decimal? Area);

public sealed record UnidadePlanilhaPedido(int? IdEmpreendimento);

public static class UnidadeEndpoints
{
    // proteção técnica, não regra de negócio: uma obra de 300 unidades não chega a 100 KB
    private const int PlanilhaMaximoMb = 5;
    private const string Unidades = "/api/imob/unidades";
    private const string Vagas = "/api/imob/vagas";

    public static void Mapear(WebApplication app)
    {
        app.MapGet(Unidades, Listar);
        app.MapPost(Unidades, Gravar);
        app.MapGet(Unidades + "/{id:int}", Obter);
        app.MapGet(Unidades + "/{id:int}/situacoes", Situacoes);
        app.MapPost(Unidades + "/{id:int}/situacao", MudarSituacao);
        app.MapPost(Unidades + "/{id:int}/excluir", (int id, ExcluirPedido p, HttpContext h, Banco b, ILogger<Program> l) =>
            Desativar("IMOB.IMOB_Unidade_Excluir", "IdUnidade", id, p, h, b, l));
        app.MapPost(Unidades + "/lote/conferir", (UnidadeLotePedido p, HttpContext h, Banco b, ILogger<Program> l) => LoteUnidades(p, h, b, l, true));
        app.MapPost(Unidades + "/lote", (UnidadeLotePedido p, HttpContext h, Banco b, ILogger<Program> l) => LoteUnidades(p, h, b, l, false));

        app.MapPost(Unidades + "/planilha/baixar", BaixarPlanilha);
        app.MapPost(Unidades + "/planilha/conferir", (HttpContext h, Banco b, ILogger<Program> l) => ImportarPlanilha(h, b, l, true));
        app.MapPost(Unidades + "/planilha", (HttpContext h, Banco b, ILogger<Program> l) => ImportarPlanilha(h, b, l, false));

        app.MapGet(Vagas, ListarVagas);
        app.MapPost(Vagas, GravarVaga);
        app.MapPost(Vagas + "/{id:int}/excluir", (int id, ExcluirPedido p, HttpContext h, Banco b, ILogger<Program> l) =>
            Desativar("IMOB.IMOB_Vaga_Excluir", "IdVaga", id, p, h, b, l));
        app.MapPost(Vagas + "/lote/conferir", (VagaLotePedido p, HttpContext h, Banco b, ILogger<Program> l) => LoteVagas(p, h, b, l, true));
        app.MapPost(Vagas + "/lote", (VagaLotePedido p, HttpContext h, Banco b, ILogger<Program> l) => LoteVagas(p, h, b, l, false));
    }

    private static int? Id(int? id) => id is > 0 ? id : null;
    private static string? Avisos(string[]? avisos) => Banco.Cortar(string.Join(",", (avisos ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000);

    private static Task<IResult> Listar(int? idEmpreendimento, bool? somenteAtivos, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Unidade_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(idEmpreendimento),
                ["SomenteAtivos"] = somenteAtivos == true
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Obter(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Unidade_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdUnidade"] = id
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Situacoes(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Unidade_Situacao_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdUnidade"] = id
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Gravar(UnidadePedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Pavimento is < -99 or > 999) return Resposta.Atencao("Pavimento: informe um número de -99 a 999.");
            if (p.Dormitorios is < 0 or > 99 || p.Suites is < 0 or > 99 || p.Banheiros is < 0 or > 99)
                return Resposta.Atencao("Dormitórios, suítes e banheiros: informe um número de 0 a 99.");
            foreach (var area in new[] { p.AreaPrivativa, p.AreaPrivativaPadrao, p.AreaPrivativaDiferente, p.AreaVaranda, p.AreaGaragem, p.AreaComum, p.AreaTotal, p.AreaDescoberta, p.FracaoTerreno })
                if (area is < 0 or >= 99_999_999) return Resposta.Atencao("Área: informe um valor em m² válido, sem ser negativo.");
            if (p.FracaoIdeal is <= 0 or > 100) return Resposta.Atencao("A fração ideal é um percentual maior que 0 e até 100.");

            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Unidade_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdUnidade"] = Id(p.IdUnidade),
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["IdBloco"] = Id(p.IdBloco),
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim(), 12),
                ["Numero"] = Banco.Cortar(p.Numero?.Trim(), 20),
                ["NumeroUnidade"] = Banco.Cortar(p.NumeroUnidade?.Trim(), 10),
                ["Pavimento"] = p.Pavimento,
                ["Dormitorios"] = p.Dormitorios,
                ["Suites"] = p.Suites,
                ["Banheiros"] = p.Banheiros,
                ["Comodos"] = Banco.Cortar(p.Comodos?.Trim(), 1000),
                ["AreaPrivativa"] = p.AreaPrivativa,
                ["AreaPrivativaPadrao"] = p.AreaPrivativaPadrao,
                ["AreaPrivativaDiferente"] = p.AreaPrivativaDiferente,
                ["AreaVaranda"] = p.AreaVaranda,
                ["AreaGaragem"] = p.AreaGaragem,
                ["AreaComum"] = p.AreaComum,
                ["AreaTotal"] = p.AreaTotal,
                ["AreaDescoberta"] = p.AreaDescoberta,
                ["FracaoIdeal"] = p.FracaoIdeal,
                ["FracaoTerreno"] = p.FracaoTerreno,
                ["Matricula"] = Banco.Cortar(p.Matricula?.Trim(), 40),
                ["Confrontacoes"] = Banco.Cortar(p.Confrontacoes?.Trim(), 1000),
                ["DescricaoContrato"] = Banco.Cortar(p.DescricaoContrato?.Trim(), 4000),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 1000),
                ["AvisosConfirmados"] = Avisos(p.AvisosConfirmados),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return Gravado(linha);
        });

    private static Task<IResult> MudarSituacao(int id, UnidadeSituacaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Unidade_Situacao_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdUnidade"] = id,
                ["Situacao"] = Banco.Cortar(p.Situacao?.Trim(), 12),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> LoteUnidades(UnidadeLotePedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.PavimentoDe is < -99 or > 999 || p.PavimentoAte is < -99 or > 999) return Resposta.Atencao("Pavimento: informe um número de -99 a 999.");
            if (p.QtdPorPavimento is < 1 or > 9999) return Resposta.Atencao("Unidades por pavimento: informe um número válido, maior que zero.");
            if (p.Digitos is < 0 or > 2) return Resposta.Atencao("Escolha como numerar as unidades.");
            if (p.NumeroInicial is < 0 or > 999_999 || p.UnidadeInicial is < 0 or > 999_999) return Resposta.Atencao("Primeiro número: informe um número de 0 a 999999.");
            return DoLote(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Unidade_Lote_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["IdBloco"] = Id(p.IdBloco),
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim(), 12),
                ["PavimentoDe"] = p.PavimentoDe,
                ["PavimentoAte"] = p.PavimentoAte,
                ["QtdPorPavimento"] = p.QtdPorPavimento,
                ["Digitos"] = p.Digitos ?? 2,
                ["NumeroInicial"] = p.NumeroInicial ?? 1,
                ["UnidadeInicial"] = p.UnidadeInicial,
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted), conferir);
        });

    private static Task<IResult> BaixarPlanilha(UnidadePlanilhaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (Id(p.IdEmpreendimento) is not int idObra) return Resposta.Atencao("Escolha o empreendimento.");
            var unidades = await banco.ExecutarAsync("IMOB.IMOB_Unidade_Planilha_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = idObra
            }, usuario, http.RequestAborted);
            var vagas = await banco.ExecutarAsync("IMOB.IMOB_Vaga_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = idObra,
                ["SomenteAtivos"] = true
            }, usuario, http.RequestAborted);
            var obra = unidades[0].Texto("EMPREENDIMENTO"); // obra sem unidade também devolve uma linha
            var nome = string.Concat(obra.Select(c => char.IsLetterOrDigit(c) ? c : '_')).Trim('_');
            return Results.File(PlanilhaUnidades.Gerar(obra, unidades, vagas), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "Unidades_" + nome + ".xlsx");
        });

    private static Task<IResult> ImportarPlanilha(HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            const string escolha = "Escolha a planilha de unidades, no formato do Excel (.xlsx).";
            if (!http.Request.HasFormContentType) return Resposta.Atencao(escolha);
            var form = await http.Request.ReadFormAsync(http.RequestAborted);
            if (!int.TryParse(form["idEmpreendimento"], out var idObra) || idObra <= 0) return Resposta.Atencao("Escolha o empreendimento.");
            var arquivo = form.Files.GetFile("arquivo");
            if (arquivo is null || arquivo.Length == 0) return Resposta.Atencao(escolha);
            if (arquivo.Length > PlanilhaMaximoMb * 1048576L) return Resposta.Atencao("O arquivo é grande demais para uma planilha de unidades. Confira se escolheu o arquivo certo.");
            using var memoria = new MemoryStream();
            await arquivo.CopyToAsync(memoria, http.RequestAborted);
            var lida = PlanilhaUnidades.Ler(memoria.ToArray());
            if (lida.Erro.Length > 0) return Resposta.Atencao(lida.Erro);

            // na gravação não se cancela: a pessoa sair da tela não pode parar no meio
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Unidade_Carga_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = idObra,
                ["Unidades"] = JsonSerializer.Serialize(lida.Unidades),
                ["Vagas"] = JsonSerializer.Serialize(lida.Vagas),
                ["SomenteConferir"] = conferir
            }, usuario, conferir ? http.RequestAborted : CancellationToken.None);
            return BaixaEndpoints.ComAvisos(linha, conferir, new
            {
                obraDaPlanilha = lida.Obra,
                qtdNovas = linha.Int("QTD_NOVAS"),
                qtdAlteradas = linha.Int("QTD_ALTERADAS"),
                qtdIguais = linha.Int("QTD_IGUAIS"),
                qtdFora = linha.Int("QTD_FORA"),
                qtdVagas = linha.Int("QTD_VAGAS"),
                qtdErros = linha.Int("QTD_ERROS"),
                idLote = linha.Long("ID_LOTE"),
                itens = BaixaEndpoints.ComoJson(linha.Texto("ITENS"))
            });
        });

    private static Task<IResult> ListarVagas(int? idEmpreendimento, int? idUnidade, bool? somenteLivres, bool? somenteAtivos, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Vaga_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(idEmpreendimento),
                ["IdUnidade"] = Id(idUnidade),
                ["SomenteLivres"] = somenteLivres == true,
                ["SomenteAtivos"] = somenteAtivos == true
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> GravarVaga(VagaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Area is <= 0 or >= 99_999_999) return Resposta.Atencao("Área: informe um valor em m² maior que zero.");
            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Vaga_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdVaga"] = Id(p.IdVaga),
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["IdBloco"] = Id(p.IdBloco),
                ["Numero"] = Banco.Cortar(p.Numero?.Trim(), 10),
                ["LocalVaga"] = Banco.Cortar(p.LocalVaga?.Trim(), 60),
                ["Coberta"] = p.Coberta ?? true,
                ["Area"] = p.Area,
                ["IdUnidade"] = Id(p.IdUnidade),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400),
                ["AvisosConfirmados"] = Avisos(p.AvisosConfirmados),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return Gravado(linha);
        });

    private static Task<IResult> LoteVagas(VagaLotePedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Area is <= 0 or >= 99_999_999) return Resposta.Atencao("Área: informe um valor em m² maior que zero.");
            return DoLote(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Vaga_Lote_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["IdBloco"] = Id(p.IdBloco),
                ["NumeroDe"] = p.NumeroDe,
                ["NumeroAte"] = p.NumeroAte,
                ["LocalVaga"] = Banco.Cortar(p.LocalVaga?.Trim(), 60),
                ["Coberta"] = p.Coberta ?? true,
                ["Area"] = p.Area,
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted), conferir);
        });

    private static IResult Gravado(Linha linha) => BaixaEndpoints.ComAvisos(linha, false, new
    {
        id = linha.Long("ID"),
        pendente = linha.Bool("PENDENTE"),
        avisos = BaixaEndpoints.ComoJson(linha.Texto("AVISOS"))
    });

    /// <summary>Prévia ou inclusão de várias: os itens vêm também na recusa, com os que já existem marcados.</summary>
    private static IResult DoLote(Linha linha, bool conferir) => BaixaEndpoints.ComAvisos(linha, conferir, new
    {
        qtd = linha.Long("QTD"),
        idLote = linha.Long("ID_LOTE"),
        itens = BaixaEndpoints.ComoJson(linha.Texto("ITENS"))
    });

    /// <summary>Desativar ou reativar (a lixeira é o endpoint geral).</summary>
    private static Task<IResult> Desativar(string procedure, string chave, int id, ExcluirPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync(procedure, new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                [chave] = id,
                ["Reativar"] = p.Reativar
            }, usuario, http.RequestAborted));
        });
}
