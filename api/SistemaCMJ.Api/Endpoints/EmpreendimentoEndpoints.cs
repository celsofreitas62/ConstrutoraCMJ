// =============================================================================
//  SistemaCMJ.Api - Endpoints/EmpreendimentoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 25/12/2026 (etapa I3a)
//  Descrição : Tela "Empreendimentos" (IMOB_EMPREENDIMENTO): a obra à venda, os
//              blocos e a conferência do cadastro. A API só repassa: permissão,
//              validação e travas estão nas procedures IMOB_Empreendimento_* e
//              IMOB_Bloco_*. Gravar a obra pode devolver tipo PENDENTE com
//              avisos a confirmar (ex.: à venda sem o registro da incorporação),
//              como no Financeiro. Excluir (lixeira), Histórico e Anexos
//              (logomarca) usam os endpoints gerais.
//              Número fora da faixa do banco é recusado aqui, com a frase certa.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record EmpreendimentoPedido(
    int? IdEmpreendimento,
    int? IdCentroCusto,
    string? Nome,
    string? Tipo,
    string? Situacao,
    string? Cep,
    string? Logradouro,
    string? Numero,
    string? Complemento,
    string? Bairro,
    string? Cidade,
    string? Uf,
    string? Matricula,
    string? Cartorio,
    string? RegistroIncorporacao,
    string? DtRegistro,
    string? Cno,
    string? DtInicio,
    string? DtEntregaPrevista,
    int? CarenciaDias,
    string? DtHabiteSe,
    string? DtEntrega,
    int? IdIndiceObra,
    int? IdIndiceApos,
    decimal? ComissaoPerc,
    string? RegimeTributacao,
    string? DtRegimeInicio,
    int? QtdUnidadesPrevista,
    decimal? AreaTerreno,
    decimal? AreaConstruida,
    string? DescricaoContrato,
    string? Observacao,
    string[]? AvisosConfirmados,
    string? Motivo);

public sealed record BlocoPedido(int? IdBloco, string? Nome, int? Ordem);

public static class EmpreendimentoEndpoints
{
    private const string Raiz = "/api/imob/empreendimentos";

    public static void Mapear(WebApplication app)
    {
        app.MapGet(Raiz, Listar);
        app.MapPost(Raiz, Gravar);
        app.MapGet(Raiz + "/{id:int}", Obter);
        app.MapPost(Raiz + "/{id:int}/excluir", (int id, ExcluirPedido p, HttpContext h, Banco b, ILogger<Program> l) =>
            Situacao("IMOB.IMOB_Empreendimento_Excluir", "IdEmpreendimento", id, p, h, b, l));
        app.MapGet(Raiz + "/{id:int}/conferencia", (int id, HttpContext h, Banco b, ILogger<Program> l) =>
            DaObra("IMOB.IMOB_Empreendimento_Conferencia_Listar", id, h, b, l));
        app.MapGet(Raiz + "/{id:int}/blocos", (int id, HttpContext h, Banco b, ILogger<Program> l) =>
            DaObra("IMOB.IMOB_Bloco_Listar", id, h, b, l));
        app.MapPost(Raiz + "/{id:int}/blocos", GravarBloco);
        app.MapPost("/api/imob/blocos/{id:int}/excluir", (int id, ExcluirPedido p, HttpContext h, Banco b, ILogger<Program> l) =>
            Situacao("IMOB.IMOB_Bloco_Excluir", "IdBloco", id, p, h, b, l));
    }

    private static Task<IResult> Listar(bool? somenteAtivos, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Empreendimento_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["SomenteAtivos"] = somenteAtivos == true
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Obter(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Empreendimento_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = id
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> DaObra(string procedure, int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync(procedure, new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = id
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Gravar(EmpreendimentoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var datas = new Dictionary<string, DateOnly?>();
            foreach (var (chave, nome, texto) in new[]
                     {
                         ("DtRegistro", "Data do registro", p.DtRegistro), ("DtInicio", "Início da obra", p.DtInicio),
                         ("DtEntregaPrevista", "Entrega prevista", p.DtEntregaPrevista), ("DtHabiteSe", "Data do habite-se", p.DtHabiteSe),
                         ("DtEntrega", "Entrega das chaves", p.DtEntrega), ("DtRegimeInicio", "Início do regime de tributação", p.DtRegimeInicio)
                     })
            {
                if (!BaixaEndpoints.LerData(texto, out var dia) || dia is { Year: < 1900 })
                    return Resposta.Atencao(nome + ": data inválida.");
                datas[chave] = dia;
            }
            if (p.CarenciaDias is < 0 or > short.MaxValue) return Resposta.Atencao("Carência: informe um número de dias válido.");
            if (p.QtdUnidadesPrevista is < 1 or > short.MaxValue) return Resposta.Atencao("Total de unidades: informe um número válido, maior que zero.");
            if (p.ComissaoPerc is < 0 or > 100) return Resposta.Atencao("A comissão é um percentual de 0 a 100.");
            if (p.AreaTerreno is <= 0 or >= 100_000_000 || p.AreaConstruida is <= 0 or >= 100_000_000)
                return Resposta.Atencao("Área: informe um valor em m² maior que zero.");

            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Empreendimento_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = p.IdEmpreendimento is > 0 ? p.IdEmpreendimento : null,
                ["IdCentroCusto"] = p.IdCentroCusto is > 0 ? p.IdCentroCusto : null,
                ["Nome"] = Banco.Cortar(p.Nome?.Trim(), 100),
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim(), 12),
                ["Situacao"] = Banco.Cortar(p.Situacao?.Trim(), 12),
                ["Cep"] = Banco.Cortar(p.Cep?.Trim(), 20),
                ["Logradouro"] = Banco.Cortar(p.Logradouro?.Trim(), 150),
                ["Numero"] = Banco.Cortar(p.Numero?.Trim(), 20),
                ["Complemento"] = Banco.Cortar(p.Complemento?.Trim(), 60),
                ["Bairro"] = Banco.Cortar(p.Bairro?.Trim(), 60),
                ["Cidade"] = Banco.Cortar(p.Cidade?.Trim(), 60),
                ["Uf"] = Banco.Cortar(p.Uf?.Trim(), 2),
                ["Matricula"] = Banco.Cortar(p.Matricula?.Trim(), 40),
                ["Cartorio"] = Banco.Cortar(p.Cartorio?.Trim(), 100),
                ["RegistroIncorporacao"] = Banco.Cortar(p.RegistroIncorporacao?.Trim(), 40),
                ["DtRegistro"] = datas["DtRegistro"],
                ["Cno"] = Banco.Cortar(p.Cno?.Trim(), 20),
                ["DtInicio"] = datas["DtInicio"],
                ["DtEntregaPrevista"] = datas["DtEntregaPrevista"],
                ["CarenciaDias"] = p.CarenciaDias,
                ["DtHabiteSe"] = datas["DtHabiteSe"],
                ["DtEntrega"] = datas["DtEntrega"],
                ["IdIndiceObra"] = p.IdIndiceObra is > 0 ? p.IdIndiceObra : null,
                ["IdIndiceApos"] = p.IdIndiceApos is > 0 ? p.IdIndiceApos : null,
                ["ComissaoPerc"] = p.ComissaoPerc,
                ["RegimeTributacao"] = Banco.Cortar(p.RegimeTributacao?.Trim(), 20),
                ["DtRegimeInicio"] = datas["DtRegimeInicio"],
                ["QtdUnidadesPrevista"] = p.QtdUnidadesPrevista,
                ["AreaTerreno"] = p.AreaTerreno,
                ["AreaConstruida"] = p.AreaConstruida,
                ["DescricaoContrato"] = Banco.Cortar(p.DescricaoContrato?.Trim(), 4000),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 1000),
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return BaixaEndpoints.ComAvisos(linha, false, new
            {
                id = linha.Long("ID"),
                pendente = linha.Bool("PENDENTE"),
                avisos = BaixaEndpoints.ComoJson(linha.Texto("AVISOS"))
            });
        });

    private static Task<IResult> GravarBloco(int id, BlocoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Ordem is < 0 or > short.MaxValue) return Resposta.Atencao("Ordem: informe um número válido.");
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Bloco_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdBloco"] = p.IdBloco is > 0 ? p.IdBloco : null,
                ["IdEmpreendimento"] = id,
                ["Nome"] = Banco.Cortar(p.Nome?.Trim(), 40),
                ["Ordem"] = p.Ordem ?? 0
            }, usuario, http.RequestAborted));
        });

    /// <summary>Desativar ou reativar (a lixeira é o endpoint geral).</summary>
    private static Task<IResult> Situacao(string procedure, string chave, int id, ExcluirPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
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
