// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediSimulador.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b2)
//  Descrição : Faz o papel do Sicredi no desenvolvimento e nos testes, dentro do
//              próprio programa: nada sai do computador. Confere o pedido como o
//              manual manda (endereço, cabeçalhos e campos) e devolve os mesmos
//              códigos de resposta. Login (B7b2), registro e consulta de boleto (B7c1),
//              pedido de baixa (B7d) e lista dos pagos no dia (B7e).
//              Erros de propósito, de dois jeitos:
//                1) pelo beneficiário da conta (serve para as telas, com uma
//                   empresa inventada): 99401 código de acesso recusado, 99403
//                   chave recusada, 99429 muitos pedidos, 99500 erro do banco,
//                   99504 demora no banco, 99200 resposta que não se entende,
//                   99999 nunca responde;
//                2) Falhar(...): só o próximo login; FalharBoleto(...): só a próxima
//                   operação de boleto (servem para os testes).
//              No boleto, os beneficiários que entram bem e falham no registro:
//              98422 recusa com motivo, 98201 registra sem o QR Code, 98200 registra
//              e responde o que não se entende, 98504 registra e demora, 98999
//              registra e nunca responde, 98500 erro sem registrar, 98429 muitos
//              pedidos. Na baixa: 97422 recusa com motivo, 97202 aceita e nunca conclui,
//              97200 aceita e responde o que não se entende, 97504 aceita e demora,
//              97999 aceita e nunca responde, 97500 erro sem baixar, 97429 muitos
//              pedidos. Nos pagos: 96001 paga sozinho, no dia, todo boleto registrado (com
//              centavos ,02 o crédito cai no dia seguinte); 96500 erro do banco, 96200 lista que
//              não se entende, 96999 nunca responde. Pagar(...) serve para os testes.
//              Os boletos ficam só na memória: reiniciar o programa esquece.
// =============================================================================
using System.Globalization;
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
    private readonly Queue<string> falhasBoleto = new();
    private readonly Dictionary<string, Boleto> boletos = [];

    public sealed class Boleto
    {
        public required string NossoNumero { get; init; }
        public required string SeuNumero { get; init; }
        public required string Linha { get; init; }
        public required string Barras { get; init; }
        public required string Vencimento { get; init; }
        public required decimal Valor { get; init; }
        public string Pix { get; init; } = "";
        public string PagadorDocumento { get; init; } = "";
        public string PagadorNome { get; init; } = "";
        public string Situacao { get; set; } = "EM CARTEIRA";
        /// <summary>Baixa aceita: quando o banco conclui. Nulo = não pedida.</summary>
        public DateTimeOffset? BaixaEm { get; set; }
        public Pagamento? Pago { get; set; }
    }

    /// <summary>Credito nulo = o banco ainda não informa a previsão.</summary>
    public sealed record Pagamento(DateOnly Dia, DateOnly? Credito, decimal Multa = 0, decimal Juros = 0, string Tipo = "COMPE");

    /// <summary>Prazos devolvidos, em segundos (os do exemplo do manual).</summary>
    public int AcessoSegundos { get; set; } = 300;
    public int RenovacaoSegundos { get; set; } = 1800;
    /// <summary>Quantos pedidos de cada tipo chegaram, aceitos ou não.</summary>
    public int Logins { get; private set; }
    public int Renovacoes { get; private set; }
    public int Registros { get; private set; }
    public int Consultas { get; private set; }
    public int Baixas { get; private set; }
    public int Listas { get; private set; }
    /// <summary>Boletos por página na lista dos pagos, e o número da primeira página (o manual não diz qual é).</summary>
    public int PaginaTamanho { get; set; } = 500;
    public int PaginaPrimeira { get; set; }
    /// <summary>Quanto o "banco" leva para concluir a baixa aceita.</summary>
    public TimeSpan BaixaDemora { get; set; } = TimeSpan.Zero;

    /// <summary>O próximo pedido falha assim: os mesmos números do beneficiário (ex.: "99504").</summary>
    public void Falhar(string codigo) { lock (trava) falhas.Enqueue(codigo); }

    /// <summary>A próxima operação de boleto falha assim (ex.: "98504").</summary>
    public void FalharBoleto(string codigo) { lock (trava) falhasBoleto.Enqueue(codigo); }

    /// <summary>O boleto guardado, ou nulo (para o teste mudar a situação).</summary>
    public Boleto? Ver(string cooperativa, string beneficiario, string nossoNumero) { lock (trava) return boletos.GetValueOrDefault(cooperativa + beneficiario + nossoNumero); }

    /// <summary>O cliente pagou.</summary>
    public void Pagar(string cooperativa, string beneficiario, string nossoNumero, Pagamento pagamento)
    {
        lock (trava)
        {
            var b = boletos[cooperativa + beneficiario + nossoNumero];
            b.Pago = pagamento;
            b.Situacao = pagamento.Tipo == "PIX" ? "LIQUIDADO PIX" : "LIQUIDADO";
        }
    }

    /// <summary>O banco "esquece" os tokens dados (como numa queda do lado dele).</summary>
    public void EsquecerTokens() { lock (trava) { acessos.Clear(); renovacoes.Clear(); } }

    /// <summary>Token dado aqui e ainda no prazo (o boleto do B7c confere por aqui).</summary>
    public bool TokenVale(string token) { lock (trava) return acessos.TryGetValue(token, out var a) && a.Ate > relogio.GetUtcNow(); }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage pedido, CancellationToken ct)
    {
        if (pedido.RequestUri is not { } endereco || endereco.GetLeftPart(UriPartial.Authority) != Endereco)
            throw new InvalidOperationException("O simulador do Sicredi recebeu um pedido de outro endereço.");
        var corpo = pedido.Content is null ? "" : await pedido.Content.ReadAsStringAsync(ct);
        var resposta = (pedido.Method.Method, endereco.AbsolutePath) switch
        {
            ("POST", "/auth/openapi/token") => Login(pedido, corpo),
            ("POST", SicrediBoleto.Caminho) => Operacao(pedido, usuario => Registrar(usuario, pedido, corpo)),
            ("GET", SicrediBoleto.Caminho) => Operacao(pedido, usuario => Consultar(usuario, endereco.Query)),
            ("GET", SicrediBoleto.Caminho + "/liquidados/dia") => Operacao(pedido, usuario => Pagos(usuario, endereco.Query)),
            ("PATCH", var caminho) when caminho.StartsWith(SicrediBoleto.Caminho + "/", StringComparison.Ordinal) && caminho.EndsWith("/baixa", StringComparison.Ordinal)
                => Operacao(pedido, usuario => Baixar(usuario, pedido, caminho[(SicrediBoleto.Caminho.Length + 1)..^"/baixa".Length], corpo)),
            _ => Erro(404, "Not Found")
        };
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

    // ---------------------------------------------------------------- boleto
    private static string Cabecalho(HttpRequestMessage pedido, string nome) => pedido.Headers.TryGetValues(nome, out var v) ? string.Join(",", v) : "";

    /// <summary>O que toda operação confere antes: chave, token e a conta do token.</summary>
    private HttpResponseMessage? Operacao(HttpRequestMessage pedido, Func<string, HttpResponseMessage?> fazer)
    {
        lock (trava)
        {
            if (Cabecalho(pedido, "x-api-key") != Chave) return SemChave();
            var autorizacao = Cabecalho(pedido, "Authorization");
            if (!autorizacao.StartsWith("Bearer ", StringComparison.Ordinal) || !acessos.TryGetValue(autorizacao[7..], out var acesso) || acesso.Ate <= relogio.GetUtcNow())
                return Critica(401, "UNAUTHORIZED");
            if (Cabecalho(pedido, "cooperativa") != acesso.Usuario[5..]) return Critica(401, "Cooperativa diferente do usuário do token.");
            if (Cabecalho(pedido, "posto").Length != 2) return Critica(400, "O posto deve ter 2 caracteres.");
            return fazer(acesso.Usuario);
        }
    }

    private static readonly string[] camposAceitos = ["tipoCobranca", "codigoBeneficiario", "pagador", "especieDocumento", "nossoNumero", "seuNumero", "dataVencimento", "validadeAposVencimento",
        "valor", "tipoJuros", "tipoJurosPercentual", "juros", "tipoMulta", "multa", "dataInicioJuros", "dataInicioMulta"];
    private static readonly string[] especies = ["DUPLICATA_MERCANTIL_INDICACAO", "DUPLICATA_SERVICO_INDICACAO", "NOTA_PROMISSORIA", "RECIBO", "NOTA_DEBITO", "OUTROS"];

    private HttpResponseMessage? Registrar(string usuario, HttpRequestMessage pedido, string corpo)
    {
        Registros++;
        if (pedido.Content?.Headers.ContentType?.MediaType != "application/json") return Erro(415, "Unsupported Media Type");
        JsonElement r;
        try { using var json = JsonDocument.Parse(corpo); r = json.RootElement.Clone(); } catch (JsonException) { return Critica(400, "JSON inválido."); }
        string Campo(string nome) => r.TryGetProperty(nome, out var v) ? v.ValueKind == JsonValueKind.String ? v.GetString()! : v.GetRawText() : "";
        decimal Numero(string nome) => r.TryGetProperty(nome, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDecimal() : 0;
        string DoPagador(string nome) => r.TryGetProperty("pagador", out var p) && p.ValueKind == JsonValueKind.Object && p.TryGetProperty(nome, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : "";

        // campo com nome errado pode sumir calado no banco de verdade: aqui aparece
        var estranho = r.EnumerateObject().Select(c => c.Name).FirstOrDefault(n => !camposAceitos.Contains(n));
        if (estranho is not null) return Critica(400, "Campo desconhecido: " + estranho);
        if (Campo("codigoBeneficiario") != usuario[..5]) return Critica(401, "Código de beneficiário diferente do usuário do token.");
        if (Campo("tipoCobranca") is not ("NORMAL" or "HIBRIDO")) return Critica(400, "O tipo de cobrança é obrigatório.");
        if (!especies.Contains(Campo("especieDocumento"))) return Critica(400, "A espécie do documento é obrigatória.");
        if (Campo("seuNumero").Length is 0 or > 10) return Critica(400, "O seu número é obrigatório e deve ter até 10 caracteres.");
        if (!DateTime.TryParseExact(Campo("dataVencimento"), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var vencimento)) return Critica(400, "A data de vencimento é obrigatória.");
        if (Numero("valor") <= 0 || Numero("valor") != Math.Round(Numero("valor"), 2)) return Critica(400, "O valor do título é obrigatório.");
        if (DoPagador("documento").Length is not (11 or 14) || DoPagador("tipoPessoa") != (DoPagador("documento").Length == 11 ? "PESSOA_FISICA" : "PESSOA_JURIDICA")) return Critica(400, "O documento do pagador deve ter entre 11 e 14 posições.");
        if (DoPagador("nome").Length is 0 or > 40) return Critica(400, "O nome do pagador é obrigatório.");
        if (DoPagador("endereco").Length > 40 || DoPagador("cidade").Length > 40 || DoPagador("uf").Length != 2) return Critica(400, "Endereço do pagador inválido.");
        if (DoPagador("cep").Length != 8) return Critica(422, "Negócio: CEP inválido.");
        if (vencimento.Date < relogio.GetLocalNow().Date) return Critica(422, "Negócio: Data de vencimento tem que ser posterior ou igual a data atual.");
        if ((Campo("tipoJuros").Length > 0) != (Numero("juros") > 0) || (Campo("tipoMulta").Length > 0) != (Numero("multa") > 0)) return Critica(400, "Juros e multa devem ser maiores que zero.");
        if (Campo("tipoJuros") == "PERCENTUAL" && Campo("tipoJurosPercentual") is not ("MENSAL" or "DIARIO")) return Critica(400, "O tipo do percentual de juros é obrigatório.");

        var nosso = Campo("nossoNumero");
        if (nosso.Length != 9 || !nosso.All(char.IsAsciiDigit)) return Critica(400, "O campo nosso numero deve ter apenas 9 (nove) caracteres numéricos.");
        var chave = usuario[5..] + usuario[..5] + nosso;
        if (boletos.ContainsKey(chave)) return Critica(422, "Negócio: Nosso número já cadastrado.");   // suposição: o manual não diz

        var falha = falhasBoleto.TryDequeue(out var f) ? f : usuario[..5];
        switch (falha)
        {
            case "98422": return Critica(422, "Negócio: CEP do pagador não localizado.");
            case "98500": return Erro(500, "Internal Server Error");
            case "98429": return Erro(429, "Too many requests");
        }

        // Como o manual diz: com data de início de multa ou juros, sai sem QR Code e sem avisar.
        var comPix = Campo("tipoCobranca") == "HIBRIDO" && Campo("dataInicioJuros").Length == 0 && Campo("dataInicioMulta").Length == 0 && falha != "98201";
        var posto = Cabecalho(pedido, "posto");
        var (barras, linha) = Codigos(nosso, usuario[5..], posto, usuario[..5], Numero("valor"), vencimento);
        var boleto = boletos[chave] = new Boleto
        {
            NossoNumero = nosso, SeuNumero = Campo("seuNumero"), Barras = barras, Linha = linha, Vencimento = Campo("dataVencimento"), Valor = Numero("valor"),
            PagadorDocumento = DoPagador("documento"), PagadorNome = DoPagador("nome"),
            Pix = comPix ? "00020101021226SIMULADOR-SEM-VALOR-NAO-PAGAR-" + nosso : ""
        };
        if (usuario[..5] == "96001")
        {
            var hoje = DateOnly.FromDateTime(relogio.GetLocalNow().Date);
            boleto.Pago = new(hoje, boleto.Valor % 1 == 0.02m ? hoje.AddDays(1) : hoje, Tipo: "PIX");
            boleto.Situacao = "LIQUIDADO PIX";
        }
        switch (falha)
        {
            case "98504": return Erro(504, "Gateway Timeout");
            case "98200": return Resposta(201, "<html><body>Em manutenção</body></html>", "text/html");
            case "98999": return null;
        }
        var dados = new Dictionary<string, object> { ["linhaDigitavel"] = linha, ["codigoBarras"] = barras, ["cooperativa"] = usuario[5..], ["posto"] = posto, ["nossoNumero"] = nosso };
        if (comPix) { dados["txid"] = Guid.NewGuid().ToString("N"); dados["qrCode"] = boleto.Pix; }
        return Resposta(201, JsonSerializer.Serialize(dados));
    }

    private HttpResponseMessage? Consultar(string usuario, string consulta)
    {
        Consultas++;
        var campos = consulta.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries).Select(c => c.Split('=', 2)).ToDictionary(c => c[0], c => c.Length > 1 ? WebUtility.UrlDecode(c[1]) : "");
        var nosso = campos.GetValueOrDefault("nossoNumero", "");
        if (campos.GetValueOrDefault("codigoBeneficiario", "") != usuario[..5]) return Critica(401, "Código de beneficiário diferente do usuário do token.");
        if (nosso.Length != 9 || !nosso.All(char.IsAsciiDigit)) return Critica(400, "O campo nosso numero deve ter apenas 9 (nove) caracteres numéricos.");
        if (falhasBoleto.TryDequeue(out var falha))
            switch (falha)
            {
                case "98500": return Erro(500, "Internal Server Error");
                case "98504": return Erro(504, "Gateway Timeout");
                case "98429": return Erro(429, "Too many requests");
                case "98200": return Resposta(200, "<html><body>Em manutenção</body></html>", "text/html");
                case "98999": return null;
            }
        if (!boletos.TryGetValue(usuario[5..] + usuario[..5] + nosso, out var b)) return Critica(404, "Titulo não encontrado");
        Concluir(b);
        var dados = new Dictionary<string, object>
        {
            ["linhaDigitavel"] = b.Linha, ["codigoBarras"] = b.Barras, ["carteira"] = "SIMPLES", ["seuNumero"] = b.SeuNumero, ["nossoNumero"] = b.NossoNumero,
            ["dataVencimento"] = b.Vencimento, ["valorNominal"] = b.Valor, ["situacao"] = b.Situacao
        };
        if (b.Pix.Length > 0) dados["codigoQrCode"] = b.Pix;
        dados["pagador"] = new Dictionary<string, object> { ["codigo"] = "00001", ["documento"] = b.PagadorDocumento, ["nome"] = b.PagadorNome };
        if (b.Pago is { } pago)
        {
            dados["dadosLiquidacao"] = new Dictionary<string, object>
            {
                ["data"] = pago.Dia.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) + "T10:00:00.000", ["valor"] = b.Valor + pago.Multa + pago.Juros, ["multa"] = pago.Multa,
                ["abatimento"] = 0, ["juros"] = pago.Juros, ["desconto"] = 0
            };
            if (pago.Credito is { } credito) dados["dataPrevisaoPagamento"] = credito.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        }
        return Resposta(200, JsonSerializer.Serialize(dados));
    }

    private HttpResponseMessage? Pagos(string usuario, string consulta)
    {
        Listas++;
        var campos = consulta.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries).Select(c => c.Split('=', 2)).ToDictionary(c => c[0], c => c.Length > 1 ? WebUtility.UrlDecode(c[1]) : "");
        if (campos.GetValueOrDefault("codigoBeneficiario", "") != usuario[..5]) return Critica(401, "Código de beneficiário diferente do usuário do token.");
        if (!DateOnly.TryParseExact(campos.GetValueOrDefault("dia", ""), "dd/MM/yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dia))
            return Critica(400, "O dia de pesquisa deve ter 10 caracteres e seguir o padrão: DD/MM/YYYY.");
        switch (falhasBoleto.TryDequeue(out var f) ? f : usuario[..5])
        {
            case "96500": return Erro(500, "Internal Server Error");
            case "96200": return Resposta(200, "<html><body>Em manutenção</body></html>", "text/html");
            case "96999": return null;
        }
        var pagina = (campos.TryGetValue("pagina", out var p) ? int.Parse(p, CultureInfo.InvariantCulture) : PaginaPrimeira) - PaginaPrimeira;
        var todos = boletos.Where(b => b.Key.StartsWith(usuario[5..] + usuario[..5], StringComparison.Ordinal) && b.Value.Pago?.Dia == dia).Select(b => b.Value).OrderBy(b => b.NossoNumero, StringComparer.Ordinal).ToList();
        return Resposta(200, JsonSerializer.Serialize(new Dictionary<string, object>
        {
            ["items"] = todos.Skip(pagina * PaginaTamanho).Take(PaginaTamanho).Select(b => new Dictionary<string, object>
            {
                ["cooperativa"] = usuario[5..], ["codigoBeneficiario"] = usuario[..5], ["nossoNumero"] = b.NossoNumero, ["seuNumero"] = b.SeuNumero, ["tipoCarteira"] = "CARTEIRA_SIMPLES",
                ["dataPagamento"] = b.Pago!.Dia.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), ["valor"] = b.Valor, ["valorLiquidado"] = b.Valor + b.Pago.Multa + b.Pago.Juros,
                ["jurosLiquido"] = b.Pago.Juros, ["descontoLiquido"] = 0, ["multaLiquida"] = b.Pago.Multa, ["abatimentoLiquido"] = 0, ["tipoLiquidacao"] = b.Pago.Tipo
            }).ToList(),
            ["hasNext"] = todos.Count > (pagina + 1) * PaginaTamanho ? "true" : "false"
        }));
    }

    private void Concluir(Boleto b)
    {
        if (b.BaixaEm is { } em && em <= relogio.GetUtcNow()) { b.Situacao = "BAIXADO POR SOLICITACAO"; b.BaixaEm = null; }
    }

    private HttpResponseMessage? Baixar(string usuario, HttpRequestMessage pedido, string nosso, string corpo)
    {
        Baixas++;
        if (pedido.Content?.Headers.ContentType?.MediaType != "application/json") return Erro(415, "Unsupported Media Type");
        if (Cabecalho(pedido, "codigoBeneficiario") != usuario[..5]) return Critica(401, "Código de beneficiário diferente do usuário do token.");
        if (corpo.Replace(" ", "") != "{}") return Critica(400, "O corpo da baixa vai vazio.");
        if (nosso.Length != 9 || !nosso.All(char.IsAsciiDigit)) return Critica(400, "O campo nosso numero deve ter apenas 9 (nove) caracteres numéricos.");

        var falha = falhasBoleto.TryDequeue(out var f) ? f : usuario[..5];
        switch (falha)
        {
            case "97422": return Critica(422, "Operação não permitida: Título em fluxo de negativação ou protesto.");
            case "97500": return Erro(500, "Internal Server Error");
            case "97429": return Erro(429, "Too many requests");
        }

        if (!boletos.TryGetValue(usuario[5..] + usuario[..5] + nosso, out var b)) return Critica(400, "Título não encontrado");
        Concluir(b);
        if (b.BaixaEm is not null) return Critica(422, "Sua solicitação anterior está em processamento, aguarde alguns instantes.");
        if (b.Situacao.StartsWith("BAIXADO", StringComparison.Ordinal)) return Critica(422, "Operação não permitida: Título já baixado.");
        if (b.Situacao.StartsWith("LIQUIDADO", StringComparison.Ordinal)) return Critica(422, "Operação não permitida: Título já liquidado.");
        if (b.Situacao == "REJEITADO") return Critica(422, "Operação não permitida: Título rejeitado.");

        b.BaixaEm = falha == "97202" ? DateTimeOffset.MaxValue : relogio.GetUtcNow() + BaixaDemora;
        switch (falha)
        {
            case "97504": return Erro(504, "Gateway Timeout");
            case "97200": return Resposta(202, "<html><body>Em manutenção</body></html>", "text/html");
            case "97999": return null;
        }
        return Resposta(202, JsonSerializer.Serialize(new Dictionary<string, object>
        {
            ["transactionId"] = Guid.NewGuid().ToString(), ["dataMovimento"] = relogio.GetLocalNow().ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), ["codigoBeneficiario"] = usuario[..5],
            ["nossoNumero"] = nosso, ["cooperativa"] = usuario[5..], ["posto"] = Cabecalho(pedido, "posto"), ["statusComando"] = "MOVIMENTO_ENVIADO",
            ["dataHoraRegistro"] = relogio.GetLocalNow().ToString("yyyy-MM-ddTHH:mm:ss.ffffff", CultureInfo.InvariantCulture), ["tipoMensagem"] = "BAIXA"
        }));
    }

    /// <summary>Código de barras e linha digitável, por conta própria: confere também a conta do banco de dados (fn_COBR_Boleto_Codigo).</summary>
    public static (string Barras, string Linha) Codigos(string nosso, string cooperativa, string posto, string beneficiario, decimal valor, DateTime vencimento)
    {
        static int Onze(string digitos, int acima)
        {
            int soma = 0, peso = 2;
            for (var i = digitos.Length - 1; i >= 0; i--) { soma += (digitos[i] - '0') * peso; peso = peso == 9 ? 2 : peso + 1; }
            var digito = 11 - soma % 11;
            return digito > 9 ? acima : digito;
        }
        static string ComDez(string digitos)
        {
            int soma = 0, peso = 2;
            for (var i = digitos.Length - 1; i >= 0; i--) { var n = (digitos[i] - '0') * peso; soma += n / 10 + n % 10; peso = 3 - peso; }
            return digitos + (10 - soma % 10) % 10;
        }
        var livre = "11" + nosso + cooperativa + posto + beneficiario + "10";
        livre += Onze(livre, 0);
        var dias = (vencimento.Date - new DateTime(1997, 10, 7)).Days;
        var fatorValor = (dias <= 9999 ? dias : (dias - 1000) % 9000 + 1000).ToString("0000", CultureInfo.InvariantCulture) + ((long)(valor * 100)).ToString("0000000000", CultureInfo.InvariantCulture);
        var geral = Onze("7489" + fatorValor + livre, 1).ToString(CultureInfo.InvariantCulture);
        return ("7489" + geral + fatorValor + livre, ComDez("7489" + livre[..5]) + ComDez(livre[5..15]) + ComDez(livre[15..]) + geral + fatorValor);
    }

    // Formato suposto: o manual só lista as frases, sem o nome dos campos.
    private static HttpResponseMessage Critica(int codigo, string frase) => Resposta(codigo, JsonSerializer.Serialize(new { code = codigo.ToString(CultureInfo.InvariantCulture), message = frase }));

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
