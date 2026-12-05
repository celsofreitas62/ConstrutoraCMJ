// =============================================================================
//  SistemaCMJ.Api - Endpoints/ModuloEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 05/12/2026 (P30)
//  Descrição : Tela Sistema › Módulos e telas (SIS_MODULO, só o administrador
//              geral). A API só repassa: permissão, licença, dependências,
//              "só para teste", motivo e histórico estão nas procedures da P30a:
//                lista            SIS_Modulo_Listar (+ PRONTA: a tela existe
//                                 neste programa; as em construção não ligam;
//                                 + motivoObrigatorio do parâmetro)
//                ligar/desligar   SIS_Habilitacao_Gravar (/conferir = prévia)
//                histórico        SIS_Habilitacao_Historico_Listar
//                usuários de teste SIS_Testador_Listar / SIS_Testador_Gravar
//                telas novas      SIS_Habilitacao_Pendentes_Listar (aviso ao
//                                 nível 2; só as telas que existem no programa)
//              O menu (/api/menu) lê o banco a cada pedido: o que for ligado ou
//              desligado aparece na próxima tela aberta, sem reiniciar o serviço.
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record HabilitacaoPedido(string? Tipo, string? Codigo, bool Habilitado, bool SoTeste, string? Motivo, bool Cascata);
public sealed record TestadorPedido(bool Testador);

public static class ModuloEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/sis/modulos", Listar);
        app.MapPost("/api/sis/modulos/gravar/conferir", (HabilitacaoPedido p, HttpContext h, Banco b, ILogger<Program> l) => Gravar(p, h, b, l, conferir: true));
        app.MapPost("/api/sis/modulos/gravar", (HabilitacaoPedido p, HttpContext h, Banco b, ILogger<Program> l) => Gravar(p, h, b, l, conferir: false));
        app.MapGet("/api/sis/modulos/historico", Historico);
        app.MapGet("/api/sis/modulos/testadores", Testadores);
        app.MapPost("/api/sis/modulos/testadores/{id:int}", GravarTestador);
        app.MapGet("/api/sis/modulos/pendentes", Pendentes);
    }

    private static Task<IResult> Listar(HttpContext http, Banco banco, IWebHostEnvironment ambiente, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Modulo_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            foreach (var l in linhas)
                l["PRONTA"] = l.Texto("TIPO") != "TELA" || SistemaEndpoints.TelaExiste(l.Texto("ARQUIVO"), ambiente);
            var motivo = (await banco.ParametroAsync("MODULOS_MOTIVO_OBRIGATORIO", http.RequestAborted)).Trim().ToUpperInvariant();
            return Resposta.Ok(new { itens = linhas, motivoObrigatorio = motivo != "N" });
        });

    private static Task<IResult> Gravar(HabilitacaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var tipo = (p.Tipo ?? "").Trim().ToUpperInvariant();
            if (tipo is not ("MODULO" or "TELA"))
                return Resposta.Atencao("Informe se é módulo ou tela.");
            if (string.IsNullOrWhiteSpace(p.Codigo))
                return Resposta.Atencao("Escolha o módulo ou a tela.");
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Habilitacao_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tipo"] = tipo,
                ["Codigo"] = Banco.Cortar(p.Codigo.Trim().ToUpperInvariant(), 40),
                ["Habilitado"] = p.Habilitado,
                ["SoTeste"] = p.SoTeste,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["Cascata"] = p.Cascata,
                ["Conferir"] = conferir
            }, usuario, http.RequestAborted);
            var precisaConfirmar = linha.Bool("PRECISA_CONFIRMAR");
            var dados = new
            {
                precisaConfirmar,
                qtdUsuarios = linha.Int("QTD_USUARIOS"),
                afetados = ComoJson(linha.Texto("AFETADOS"))
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = precisaConfirmar ? "PENDENTE" : "ATENCAO", mensagem, dados });
            return Results.Json(new { sucesso = true, tipo = conferir && precisaConfirmar ? "PENDENTE" : "OK", mensagem, dados });
        });

    private static Task<IResult> Historico(int? dias, string? busca, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("SIS.SIS_Habilitacao_Historico_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Dias"] = Math.Clamp(dias ?? 0, 0, 3650),
                ["Busca"] = Banco.Cortar(busca?.Trim(), 100) ?? ""
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Testadores(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("SIS.SIS_Testador_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted));
        });

    private static Task<IResult> GravarTestador(int id, TestadorPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Testador_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdUsuarioAlvo"] = id,
                ["Testador"] = p.Testador
            }, usuario, http.RequestAborted);
            return linha.Bool("SUCESSO") ? Resposta.Ok(null, linha.Texto("MENSAGEM")) : Resposta.Atencao(linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> Pendentes(HttpContext http, Banco banco, IWebHostEnvironment ambiente, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Habilitacao_Pendentes_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas.Where(l => SistemaEndpoints.TelaExiste(l.Texto("CAMINHO"), ambiente)).ToList());
        });

    private static JsonElement? ComoJson(string texto)
    {
        if (string.IsNullOrWhiteSpace(texto))
            return null;
        try { return JsonDocument.Parse(texto).RootElement.Clone(); }
        catch (JsonException) { return null; }
    }
}
