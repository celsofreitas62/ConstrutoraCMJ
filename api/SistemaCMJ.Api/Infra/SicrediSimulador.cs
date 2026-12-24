// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediSimulador.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b2)
//  Descrição : Faz o papel do Sicredi no desenvolvimento e nos testes, dentro do
//              próprio programa: nada sai do computador. Confere o pedido como o
//              manual manda (endereço, cabeçalhos e campos) e devolve os mesmos
//              códigos de resposta. Por enquanto só o login; o boleto entra no B7c.
//              Erros de propósito, de dois jeitos:
//                1) pelo beneficiário da conta (serve para as telas, com uma
//                   empresa inventada): 99401 código de acesso recusado, 99403
//                   chave recusada, 99429 muitos pedidos, 99500 erro do banco,
//                   99504 demora no banco, 99200 resposta que não se entende,
//                   99999 nunca responde;
//                2) Falhar(...): só o próximo pedido (serve para os testes).
// =============================================================================
using System.Net;
using System.Text;
using System.Text.Json;

namespace SistemaCMJ.Api.Infra;

public sealed class SicrediSimulador(TimeProvider? relogio = null) : HttpMessageHandler
{
    public const string Ambiente = "SIMULADOR";
    /// <summary>".invalid" não existe na internet: se um dia escapar daqui, não chega a lugar nenhum.</summary>
    public const string Endereco = "https://sicredi.simulador.invalid";
    // Valores inventados, só do simulador: não abrem nada.
    public const string Chave = "00000000-0000-0000-0000-51c0517ad012";
    public const string CodigoAcesso = "codigo-de-acesso-do-simulador";

    private readonly TimeProvider relogio = relogio ?? TimeProvider.System;
    private readonly object trava = new();
    private readonly Queue<string> falhas = new();
    private readonly Dictionary<string, (string Usuario, DateTimeOffset Ate)> acessos = [], renovacoes = [];

    /// <summary>Prazos devolvidos, em segundos (os do exemplo do manual).</summary>
    public int AcessoSegundos { get; set; } = 300;
    public int RenovacaoSegundos { get; set; } = 1800;
    /// <summary>Quantos pedidos de cada tipo chegaram, aceitos ou não.</summary>
    public int Logins { get; private set; }
    public int Renovacoes { get; private set; }

    /// <summary>O próximo pedido falha assim: os mesmos números do beneficiário (ex.: "99504").</summary>
    public void Falhar(string codigo) { lock (trava) falhas.Enqueue(codigo); }

    /// <summary>O banco "esquece" os tokens dados (como numa queda do lado dele).</summary>
    public void EsquecerTokens() { lock (trava) { acessos.Clear(); renovacoes.Clear(); } }

    /// <summary>Token dado aqui e ainda no prazo (o boleto do B7c confere por aqui).</summary>
    public bool TokenVale(string token) { lock (trava) return acessos.TryGetValue(token, out var a) && a.Ate > relogio.GetUtcNow(); }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage pedido, CancellationToken ct)
    {
        if (pedido.RequestUri is not { } endereco || endereco.GetLeftPart(UriPartial.Authority) != Endereco)
            throw new InvalidOperationException("O simulador do Sicredi recebeu um pedido de outro endereço.");
        var corpo = pedido.Content is null ? "" : await pedido.Content.ReadAsStringAsync(ct);
        var resposta = pedido.Method == HttpMethod.Post && endereco.AbsolutePath == "/auth/openapi/token" ? Login(pedido, corpo) : Erro(404, "Not Found");
        if (resposta is null) await Task.Delay(Timeout.Infinite, ct);   // nunca responde
        return resposta!;
    }

    private HttpResponseMessage? Login(HttpRequestMessage pedido, string corpo)
    {
        var campos = corpo.Split('&', StringSplitOptions.RemoveEmptyEntries).Select(c => c.Split('=', 2))
            .ToDictionary(c => WebUtility.UrlDecode(c[0]), c => c.Length > 1 ? WebUtility.UrlDecode(c[1]) : "");
        string Campo(string nome) => campos.GetValueOrDefault(nome, "");
        string Cabecalho(string nome) => pedido.Headers.TryGetValues(nome, out var v) ? string.Join(",", v) : "";

        lock (trava)
        {
            var renovar = Campo("grant_type") == "refresh_token";
            if (renovar) Renovacoes++; else Logins++;

            if (falhas.TryDequeue(out var falha) && Provocar(falha, out var provocada)) return provocada;

            if (pedido.Content?.Headers.ContentType?.MediaType != "application/x-www-form-urlencoded") return Erro(415, "Unsupported Media Type");
            if (Cabecalho("x-api-key") != Chave) return SemChave();
            if (Cabecalho("context") != "COBRANCA") return Erro(401, "Invalid user credentials");

            string usuario;
            if (renovar)
            {
                // O token de renovação serve uma vez só: cada resposta traz outro.
                if (!renovacoes.Remove(Campo("refresh_token"), out var dada) || dada.Ate <= relogio.GetUtcNow()) return Erro(400, "Invalid refresh token");
                usuario = dada.Usuario;
            }
            else if (Campo("grant_type") == "password")
            {
                usuario = Campo("username");
                if (usuario.Length == 0) return Erro(401, "Missing parameter: username");
                if (usuario.Length != 9 || !usuario.All(char.IsAsciiDigit) || Campo("scope") != "cobranca") return Erro(401, "Invalid user credentials");
                if (Provocar(usuario[..5], out provocada)) return provocada;
                if (Campo("password") != CodigoAcesso) return Erro(401, "Invalid user credentials");
            }
            else return Erro(400, "Missing form parameter: grant_type");

            var agora = relogio.GetUtcNow();
            foreach (var guardados in new[] { acessos, renovacoes })
                foreach (var vencido in guardados.Where(g => g.Value.Ate <= agora).Select(g => g.Key).ToList()) guardados.Remove(vencido);
            string acesso = "acesso." + Guid.NewGuid().ToString("N"), renovacao = "renovacao." + Guid.NewGuid().ToString("N");
            acessos[acesso] = (usuario, agora.AddSeconds(AcessoSegundos));
            renovacoes[renovacao] = (usuario, agora.AddSeconds(RenovacaoSegundos));
            return Resposta(200, JsonSerializer.Serialize(new Dictionary<string, object>
            {
                ["access_token"] = acesso, ["expires_in"] = AcessoSegundos, ["refresh_expires_in"] = RenovacaoSegundos, ["refresh_token"] = renovacao,
                ["token_type"] = "Bearer", ["not-before-policy"] = 0, ["session_state"] = Guid.NewGuid().ToString(), ["scope"] = "cobranca profile email"
            }));
        }
    }

    /// <summary>Verdadeiro = o código é de erro de propósito. Resposta nula = nunca responde.</summary>
    private static bool Provocar(string codigo, out HttpResponseMessage? resposta)
    {
        resposta = codigo switch
        {
            "99401" => Erro(401, "Invalid user credentials"),
            "99403" => SemChave(),
            "99429" => Erro(429, "Too Many Requests"),
            "99500" => Erro(500, "Internal Server Error"),
            "99504" => Erro(504, "Gateway Timeout"),
            "99200" => Resposta(200, "<html><body>Em manutenção</body></html>", "text/html"),
            _ => null
        };
        return resposta is not null || codigo == "99999";
    }

    private static HttpResponseMessage SemChave() => Erro(401, "Could not find a required Access Token in the request, identified by HEADER x-api-key");

    // O manual só mostra os erros do login em figura: o formato aqui é suposição, e o programa não depende dele.
    private static HttpResponseMessage Erro(int codigo, string texto) => Resposta(codigo, JsonSerializer.Serialize(new { error = texto }));

    private static HttpResponseMessage Resposta(int codigo, string corpo, string tipo = "application/json") =>
        new((HttpStatusCode)codigo) { Content = new StringContent(corpo, Encoding.UTF8, tipo) };
}
