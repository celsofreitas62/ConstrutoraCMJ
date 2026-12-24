// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediBoleto.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7c1); 24/12/2026: SEM_LOGIN (B7c2), baixa (B7d)
//  Descrição : Registrar, consultar e pedir a baixa de boleto na API de Cobrança do
//              Sicredi. Fonte: Manual da API da Cobrança 4.0 (jun/2026), cadastro e
//              seções 7.4 (baixa) e 7.18 (consulta).
//              Traduz a resposta do banco para os resultados da fila
//              (COBR.COBR_Api_Pedido_Resultado_Gravar). Regra 2 do B7: na dúvida,
//              INCERTO, e a fila consulta antes de repetir.
//                - 400 e 422 no registro: RECUSADO, com o motivo do banco;
//                - 404 na consulta só é NAO_EXISTE se o banco disser que não
//                  encontrou o título: endereço errado também devolve 404;
//                - situação que o manual não explica (REJEITADO) ou desconhecida:
//                  INCERTO, para alguém conferir;
//                - baixa aceita (202) é só ACEITO: quem confirma é a consulta. Recusa
//                  da baixa também é conferida por consulta, na fila (já baixado e já
//                  pago chegam como recusa).
//              O manual não mostra o formato do erro (item a conferir na
//              homologação): a frase é procurada nos nomes de campo mais comuns.
// =============================================================================
using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SistemaCMJ.Api.Infra;

/// <summary>Resposta já traduzida. Resultado é um dos aceitos pela COBR_Api_Pedido_Resultado_Gravar.</summary>
public sealed record SicrediResposta(string Resultado, int Http = 0, string Mensagem = "", string NossoNumero = "", string LinhaDigitavel = "", string PixCopiaCola = "");

public sealed class SicrediBoleto(SicrediLogin login)
{
    public const string Caminho = "/cobranca/boleto/v1/boletos";

    /// <summary>corpo: o JSON da COBR_Api_Registro_Obter (sem o beneficiário, que é o da conta).</summary>
    public Task<SicrediResposta> RegistrarAsync(SicrediConta conta, string corpo, CancellationToken ct = default)
    {
        var pedido = JsonNode.Parse(corpo)!.AsObject();
        pedido["codigoBeneficiario"] = conta.Beneficiario;
        return FalarAsync(conta, HttpMethod.Post, Caminho, pedido.ToJsonString(), LerRegistro, ct);
    }

    public Task<SicrediResposta> ConsultarAsync(SicrediConta conta, string nossoNumero, CancellationToken ct = default) =>
        FalarAsync(conta, HttpMethod.Get, Caminho + "?codigoBeneficiario=" + conta.Beneficiario + "&nossoNumero=" + Uri.EscapeDataString(nossoNumero), null,
            (http, texto) => LerConsulta(conta, nossoNumero, http, texto), ct);

    /// <summary>Pede a baixa. Aceito não é baixado: o banco conclui depois.</summary>
    public Task<SicrediResposta> BaixarAsync(SicrediConta conta, string nossoNumero, CancellationToken ct = default) =>
        FalarAsync(conta, HttpMethod.Patch, Caminho + "/" + Uri.EscapeDataString(nossoNumero) + "/baixa", "{}",
            (http, texto) => LerBaixa(conta, nossoNumero, http, texto), ct, comBeneficiario: true);

    private async Task<SicrediResposta> FalarAsync(SicrediConta conta, HttpMethod metodo, string caminho, string? corpo, Func<int, string, SicrediResposta> ler, CancellationToken ct, bool comBeneficiario = false)
    {
        try
        {
            var (http, texto) = await login.OperarAsync(conta, metodo, caminho, corpo, ct, comBeneficiario);
            return http switch
            {
                401 or 403 => new("NAO_ENVIADO", http, "O Sicredi não autorizou este pedido (resposta " + http + "). Confira se a cooperativa, o posto e o beneficiário do convênio são os mesmos do código de acesso."),
                404 when !DizQueNaoAchou(texto) => new("NAO_ENVIADO", http, "O endereço da API do Sicredi não foi encontrado (resposta 404)."),
                415 => new("NAO_ENVIADO", http, "O Sicredi não aceitou o formato do pedido (resposta 415)."),
                429 => new("NAO_ENVIADO", http, "O Sicredi pediu para esperar: muitos pedidos ao mesmo tempo."),
                _ => ler(http, texto)
            };
        }
        catch (SicrediErro erro)
        {
            return new(erro.Falha switch
            {
                SicrediFalha.Incerta => "INCERTO",
                SicrediFalha.Recusado or SicrediFalha.SemCredencial or SicrediFalha.NaoPermitido => "SEM_LOGIN",   // espera alguém agir, sem gastar tentativa
                _ => "NAO_ENVIADO"
            }, erro.Http, erro.Message);
        }
    }

    private static SicrediResposta LerRegistro(int http, string texto)
    {
        if (http is 400 or 422) return new("RECUSADO", http, Motivo(texto) is { Length: > 0 } motivo ? motivo : "Recusado, sem dizer o motivo (resposta " + http + ").");
        if (http is not (200 or 201)) return Estranha(http);
        if (Objeto(texto) is not { } r || Texto(r, "nossoNumero") is not { Length: > 0 } nosso) return Estranha(http);
        return new("REGISTRADO", http, "", nosso, Texto(r, "linhaDigitavel"), Texto(r, "qrCode"));
    }

    private static SicrediResposta LerConsulta(SicrediConta conta, string pedido, int http, string texto)
    {
        if (http == 404) return new("NAO_EXISTE", http, "O Sicredi não tem este boleto.");
        if (http is 400 or 422) return new("NAO_ENVIADO", http, "O Sicredi não aceitou a consulta: " + (Motivo(texto) is { Length: > 0 } motivo ? motivo : "resposta " + http + "."));
        if (http != 200 || Objeto(texto) is not { } r || Texto(r, "nossoNumero") is not { Length: > 0 } nosso) return Estranha(http);
        // O ambiente de testes devolve dados prontos, de outro boleto.
        if (nosso != pedido && conta.Ambiente != SicrediConta.Teste) return new("INCERTO", http, "O Sicredi respondeu com outro boleto (nosso número " + Limpar(nosso, 20) + ").");

        var situacao = SemAcento(Texto(r, "situacao")).Trim().ToUpperInvariant();
        var resultado = situacao switch
        {
            "EM CARTEIRA" or "EM CARTEIRA PIX" or "VENCIDO" or "PROTESTADO" or "EM CARTORIO" or "NEGATIVADO"
                or "AGUARDANDO ENTRADA EM CARTORIO" or "AGUARDANDO SUSTACAO DE CARTORIO" => "EM_CARTEIRA",
            _ when situacao == "LIQUIDADO" || situacao.StartsWith("LIQUIDADO ", StringComparison.Ordinal) => "LIQUIDADO",
            _ when situacao.StartsWith("BAIXADO", StringComparison.Ordinal) => "BAIXADO",
            _ => "INCERTO"
        };
        return resultado == "INCERTO"
            ? new(resultado, http, "O Sicredi mostra este boleto numa situação que o sistema não trata (" + (situacao.Length == 0 ? "vazia" : Limpar(situacao, 60)) + "). Confira com o banco.")
            : new(resultado, http, "Situação no Sicredi: " + situacao + ".", nosso, Texto(r, "linhaDigitavel"), Texto(r, "codigoQrCode"));
    }

    private static SicrediResposta LerBaixa(SicrediConta conta, string pedido, int http, string texto)
    {
        if (http is 400 or 404 or 422)
        {
            var motivo = Motivo(texto);
            bool Diz(string frase) => SemAcento(motivo).Contains(frase, StringComparison.OrdinalIgnoreCase);
            if (Diz("aguardando confirmacao")) return new("NAO_ENVIADO", http, "O Sicredi ainda está confirmando o registro deste boleto: a baixa vai depois.");
            if (Diz("em processamento")) return new("INCERTO", http, "O Sicredi ainda está processando um pedido anterior deste boleto.");
            return new("RECUSADO", http, motivo.Length > 0 ? motivo : "Baixa recusada, sem dizer o motivo (resposta " + http + ").");
        }
        if (http is not (200 or 202) || Objeto(texto) is not { } r) return Estranha(http);
        var nosso = Texto(r, "nossoNumero");
        // O ambiente de testes devolve dados prontos, de outro boleto.
        if (nosso.Length > 0 && nosso != pedido && conta.Ambiente != SicrediConta.Teste) return new("INCERTO", http, "O Sicredi respondeu à baixa com outro boleto (nosso número " + Limpar(nosso, 20) + ").");
        return Texto(r, "statusComando").Equals("MOVIMENTO_ENVIADO", StringComparison.OrdinalIgnoreCase)
            ? new("ACEITO", http, "Baixa aceita: falta o Sicredi concluir.", nosso)
            : Estranha(http);
    }

    private static SicrediResposta Estranha(int http) => new("INCERTO", http, http is 200 or 201 or 202
        ? "O Sicredi respondeu de um jeito que o sistema não entende."
        : "O Sicredi está com problema (resposta " + http + "). O pedido pode ter chegado.");

    // ---------------------------------------------------------------- leitura
    private static JsonElement? Objeto(string texto)
    {
        try
        {
            using var json = JsonDocument.Parse(texto);
            return json.RootElement.ValueKind == JsonValueKind.Object ? json.RootElement.Clone() : null;
        }
        catch (JsonException) { return null; }
    }

    private static string Texto(JsonElement r, string nome) => r.TryGetProperty(nome, out var v) ? v.ValueKind switch
    {
        JsonValueKind.String => v.GetString()!.Trim(),
        JsonValueKind.Number => v.GetRawText(),
        _ => ""
    } : "";

    /// <summary>A frase do banco, sem o "Negócio:" da frente. Vazio = não achou (página de erro, por exemplo).</summary>
    private static string Motivo(string texto)
    {
        try
        {
            using var json = JsonDocument.Parse(texto);
            var frases = new List<string>();
            Juntar(json.RootElement, frases, 0);
            return Limpar(string.Join(" ", frases.Distinct()), 380);
        }
        catch (JsonException) { return ""; }
    }

    private static void Juntar(JsonElement e, List<string> frases, int nivel)
    {
        if (nivel > 4 || frases.Count >= 5) return;
        if (e.ValueKind == JsonValueKind.Array) { foreach (var item in e.EnumerateArray()) Juntar(item, frases, nivel + 1); return; }
        if (e.ValueKind != JsonValueKind.Object) return;
        foreach (var campo in e.EnumerateObject())
        {
            if (campo.Value.ValueKind is JsonValueKind.Object or JsonValueKind.Array) { Juntar(campo.Value, frases, nivel + 1); continue; }
            if (campo.Value.ValueKind != JsonValueKind.String || campo.Name.ToLowerInvariant() is not ("message" or "mensagem" or "detail" or "descricao" or "error_description")) continue;
            var frase = campo.Value.GetString()!.Trim();
            if (frase.StartsWith("Negócio:", StringComparison.OrdinalIgnoreCase)) frase = frase[8..].Trim();
            if (frase.Length > 0) frases.Add(frase);
        }
    }

    private static bool DizQueNaoAchou(string texto) => SemAcento(Motivo(texto)).Contains("nao encontrado", StringComparison.OrdinalIgnoreCase);

    private static string Limpar(string texto, int tamanho)
    {
        var limpo = new string(texto.Select(c => char.IsControl(c) ? ' ' : c).ToArray()).Trim();
        return limpo.Length <= tamanho ? limpo : limpo[..tamanho].TrimEnd();
    }

    private static string SemAcento(string texto) => new(texto.Normalize(NormalizationForm.FormD)
        .Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark).ToArray());
}
