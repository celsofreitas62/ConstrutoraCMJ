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
// =============================================================================
using System.Security.Cryptography;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class ConciliacaoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapPost("/api/banco/conciliacao/importar", Importar);
    }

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

            if (!conferir && linha.Bool("SUCESSO"))
                await GuardarCopia(banco, logger, conteudo, hash, http.RequestAborted);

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
