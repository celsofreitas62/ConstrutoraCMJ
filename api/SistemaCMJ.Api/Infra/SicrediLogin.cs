// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediLogin.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b2)
//  Descrição : Login na API de Cobrança do Sicredi e renovação automática.
//              Fonte: Manual da API da Cobrança 4.0 (jun/2026), seção 7.1, e
//              developers.sicredi.com.br (autenticação em detalhe).
//                - um token por conta e ambiente, só na memória;
//                - prazos sempre os da resposta do banco, contados desde antes do
//                  pedido, com folga; relógio do Windows acertado não atrapalha;
//                - vários pedidos ao mesmo tempo fazem um login só;
//                - renova pelo refresh_token; recusado ou vencido, entra de novo;
//                - login recusado PARA: não repete sozinho (o manual não diz se o
//                  banco bloqueia). Volta quando a credencial é cadastrada de novo
//                  ou pelo EntrarDeNovoAsync ("Testar conexão", B7b3);
//                - no desenvolvimento só existe o simulador (regra 6 do B7): o
//                  pedido ao banco de verdade é recusado antes de sair. A exceção
//                  é o teste de homologação (SomenteTestes, B8a), que só alcança o
//                  ambiente de testes do Sicredi e nunca a produção;
//                - ambiente de testes: usuário, senha e conta fixos do manual; só a
//                  chave (x-api-key) é nossa, e é a da empresa do convênio (B7g1:
//                  o Sicredi exige uma aplicação, e portanto uma chave, por CNPJ).
//              Qualquer SicrediErro daqui quer dizer que a operação (registrar,
//              baixar, consultar) NÃO foi enviada: na fila, é NAO_ENVIADO, ou SEM_LOGIN
//              quando precisa de alguém (recusado, sem credencial). A única
//              exceção é a falha Incerta, que só o OperarAsync (B7c1) dá: o pedido
//              saiu e a resposta não veio; na fila, é INCERTO.
//              Nenhuma mensagem traz credencial, token ou o texto do banco.
// =============================================================================
using System.Collections.Concurrent;
using System.Globalization;
using System.Text;
using System.Text.Json;

namespace SistemaCMJ.Api.Infra;

/// <summary>De onde vêm as credenciais (no servidor, o CofreSicredi).</summary>
public interface ICredenciaisSicredi
{
    string Chave(string ambiente, string cooperativa, string beneficiario);
    string CodigoAcesso(string ambiente, string cooperativa, string beneficiario);
    DateTime? ChaveEm(string ambiente, string cooperativa, string beneficiario);
    DateTime? CodigoAcessoEm(string ambiente, string cooperativa, string beneficiario);
}

public enum SicrediFalha
{
    /// <summary>Ambiente que este computador não pode usar.</summary>
    NaoPermitido,
    /// <summary>Falta cadastrar, ou o arquivo das credenciais não abre.</summary>
    SemCredencial,
    /// <summary>O banco recusou o login: parado até alguém agir.</summary>
    Recusado,
    /// <summary>Sem internet ou o banco não respondeu a tempo.</summary>
    SemResposta,
    /// <summary>O banco respondeu, mas com erro ou algo que não se entende.</summary>
    Banco,
    /// <summary>A operação saiu e ficou sem resposta: pode ter chegado ao banco.</summary>
    Incerta
}

/// <summary>Problema na conversa com o Sicredi, com frase pronta para mostrar (nunca traz credencial).</summary>
public sealed class SicrediErro(SicrediFalha falha, string mensagem, int http = 0) : Exception(mensagem)
{
    public SicrediFalha Falha => falha;
    /// <summary>Código HTTP da resposta; 0 = não houve resposta.</summary>
    public int Http => http;

    /// <summary>Fim da frase das falhas passageiras: vale para a fila, não para o teste feito por uma pessoa.</summary>
    public const string TentaSozinho = " O sistema tenta de novo mais tarde.";
    /// <summary>A mesma frase, para quem clicou em "Testar conexão" (B7b3).</summary>
    public string MensagemDoTeste => Message.Replace(TentaSozinho, " Tente de novo daqui a pouco.");
}

/// <summary>Conta que fala com o Sicredi. Usar sempre o De: no ambiente de testes a conta é a do manual.</summary>
public sealed record SicrediConta
{
    public const string Teste = "TESTE";
    public const string Producao = "PRODUCAO";

    public string Ambiente { get; }
    public string Cooperativa { get; }
    public string Posto { get; }
    public string Beneficiario { get; }

    /// <summary>De quem é a chave (x-api-key): a conta do convênio, mesmo no ambiente de testes, em que a operação usa a do manual.</summary>
    public (string Cooperativa, string Beneficiario) Dona { get; }

    private SicrediConta(string ambiente, string cooperativa, string posto, string beneficiario, (string, string) dona) =>
        (Ambiente, Cooperativa, Posto, Beneficiario, Dona) = (ambiente, cooperativa, posto, beneficiario, dona);

    public static SicrediConta De(string ambiente, string cooperativa, string posto, string beneficiario)
    {
        if (ambiente is not (SicrediConta.Teste or SicrediConta.Producao or SicrediSimulador.Ambiente))
            throw new SicrediErro(SicrediFalha.NaoPermitido, "Ambiente do Sicredi inválido.");
        if (!Numeros(cooperativa, 4) || !Numeros(posto, 2) || !Numeros(beneficiario, 5))
            throw new SicrediErro(SicrediFalha.SemCredencial, "Dados do convênio incompletos: a cooperativa tem 4 números, o posto tem 2 e o beneficiário tem 5.");
        return ambiente == SicrediConta.Teste
            ? new(ambiente, "6789", "03", "12345", (cooperativa, beneficiario))
            : new(ambiente, cooperativa, posto, beneficiario, (cooperativa, beneficiario));
    }

    private static bool Numeros(string texto, int tamanho) => texto.Length == tamanho && texto.All(char.IsAsciiDigit);
}

public sealed class SicrediLogin : IDisposable
{
    private const string Banco = "https://api-parceiro.sicredi.com.br";

    private sealed class Sessao
    {
        public readonly SemaphoreSlim Vez = new(1, 1);
        public string Marca = "";            // de quando é a credencial usada
        public string Acesso = "", Renovacao = "";
        public long Inicio;                  // quando o token foi pedido
        public TimeSpan AcessoVale, RenovacaoVale;
        public SicrediErro? Recusa;

        public void Esquecer() { Acesso = Renovacao = ""; AcessoVale = RenovacaoVale = TimeSpan.Zero; Recusa = null; }
    }

    private readonly ICredenciaisSicredi credenciais;
    private readonly bool desenvolvimento;
    private readonly Action<string> registrar;
    private readonly TimeProvider relogio;
    private readonly HttpClient banco, simulador;
    private readonly ConcurrentDictionary<SicrediConta, Sessao> sessoes = new();

    /// <summary>Quanto esperar pela resposta do login.</summary>
    public TimeSpan Prazo { get; init; } = TimeSpan.FromSeconds(30);

    /// <summary>B8a: só o teste de homologação liga (testes/telas/HomologacaoSicredi.cs). Alcança o ambiente de testes e nada mais.</summary>
    public bool SomenteTestes { get; init; }

    /// <summary>saidaBanco e relogio só mudam nos testes.</summary>
    public SicrediLogin(ICredenciaisSicredi credenciais, bool desenvolvimento, Action<string>? registrar = null,
        SicrediSimulador? simulador = null, HttpMessageHandler? saidaBanco = null, TimeProvider? relogio = null)
    {
        this.credenciais = credenciais;
        this.desenvolvimento = desenvolvimento;
        this.registrar = registrar ?? (_ => { });
        this.relogio = relogio ?? TimeProvider.System;
        // Sem seguir redirecionamento: a credencial só vai para o endereço do Sicredi.
        banco = Cliente(saidaBanco ?? new SocketsHttpHandler { AllowAutoRedirect = false, UseCookies = false, ConnectTimeout = TimeSpan.FromSeconds(15), PooledConnectionLifetime = TimeSpan.FromMinutes(5) });
        this.simulador = Cliente(simulador ?? new SicrediSimulador(this.relogio));
    }

    private static HttpClient Cliente(HttpMessageHandler saida) => new(saida) { Timeout = Timeout.InfiniteTimeSpan, MaxResponseContentBufferSize = 1024 * 1024 };

    // ------------------------------------------------------------------ uso
    /// <summary>Token para o cabeçalho Authorization: o que ainda vale, ou um novo.</summary>
    public async Task<string> TokenAsync(SicrediConta conta, CancellationToken ct = default)
    {
        Permitir(conta);
        var sessao = sessoes.GetOrAdd(conta, _ => new Sessao());
        await sessao.Vez.WaitAsync(ct);
        try { return await ObterAsync(conta, sessao, ct); }
        finally { sessao.Vez.Release(); }
    }

    /// <summary>A operação voltou com 401: descarta esse token. A próxima chamada do TokenAsync renova.</summary>
    public async Task DescartarAsync(SicrediConta conta, string token, CancellationToken ct = default)
    {
        if (!sessoes.TryGetValue(conta, out var sessao)) return;
        await sessao.Vez.WaitAsync(ct);
        try { if (sessao.Acesso == token) sessao.Acesso = ""; }   // outro pedido pode já ter renovado
        finally { sessao.Vez.Release(); }
    }

    /// <summary>Pedido de uma pessoa: esquece o token e a recusa e faz um login do começo.</summary>
    public async Task EntrarDeNovoAsync(SicrediConta conta, CancellationToken ct = default)
    {
        Permitir(conta);
        var sessao = sessoes.GetOrAdd(conta, _ => new Sessao());
        await sessao.Vez.WaitAsync(ct);
        try { sessao.Esquecer(); await ObterAsync(conta, sessao, ct); }
        finally { sessao.Vez.Release(); }
    }

    /// <summary>
    /// Uma operação de cobrança, já com o token e os cabeçalhos da conta. Devolve a resposta do banco como veio.
    /// Com 401, renova o token e tenta mais uma vez (401 = o banco não fez nada).
    /// comBeneficiario: o beneficiário vai no cabeçalho (instruções, como a baixa).
    /// </summary>
    public async Task<(int Http, string Texto)> OperarAsync(SicrediConta conta, HttpMethod metodo, string caminho, string? corpo, CancellationToken ct = default, bool comBeneficiario = false)
    {
        for (var vez = 1; ; vez++)
        {
            var token = await TokenAsync(conta, ct);
            using var pedido = new HttpRequestMessage(metodo, Endereco(conta, caminho));
            if (corpo is not null) pedido.Content = new StringContent(corpo, Encoding.UTF8, "application/json");
            pedido.Headers.TryAddWithoutValidation("Authorization", "Bearer " + token);
            pedido.Headers.TryAddWithoutValidation("x-api-key", Credencial(conta).Chave);
            pedido.Headers.TryAddWithoutValidation("cooperativa", conta.Cooperativa);
            pedido.Headers.TryAddWithoutValidation("posto", conta.Posto);
            if (comBeneficiario) pedido.Headers.TryAddWithoutValidation("codigoBeneficiario", conta.Beneficiario);
            var resposta = await EnviarAsync(conta, pedido, true, ct);
            if (resposta.Http != 401 || vez == 2) return resposta;
            await DescartarAsync(conta, token, ct);
        }
    }

    /// <summary>Endereço do Sicredi para o caminho, no ambiente da conta.</summary>
    public static Uri Endereco(SicrediConta conta, string caminho) => new((conta.Ambiente switch
    {
        SicrediConta.Producao => Banco,
        SicrediConta.Teste => Banco + "/sb",
        _ => SicrediSimulador.Endereco
    }) + caminho);

    public void Dispose() { banco.Dispose(); simulador.Dispose(); }

    // -------------------------------------------------------------- interno
    private void Permitir(SicrediConta conta)
    {
        if (SomenteTestes)
        {
            if (conta.Ambiente != SicrediConta.Teste) throw new SicrediErro(SicrediFalha.NaoPermitido, "Este teste só fala com o ambiente de testes do Sicredi.");
            return;
        }
        if (desenvolvimento && conta.Ambiente != SicrediSimulador.Ambiente)
            throw new SicrediErro(SicrediFalha.NaoPermitido, "Este é o sistema de desenvolvimento: ele só fala com o simulador do Sicredi.");
    }

    private async Task<string> ObterAsync(SicrediConta conta, Sessao sessao, CancellationToken ct)
    {
        var (chave, usuario, senha, marca) = Credencial(conta);
        if (sessao.Marca != marca) { sessao.Esquecer(); sessao.Marca = marca; }   // credencial cadastrada de novo
        if (sessao.Recusa is { } recusa) throw new SicrediErro(recusa.Falha, recusa.Message, recusa.Http);

        if (sessao.Acesso.Length > 0 && AindaVale(sessao, sessao.AcessoVale)) return sessao.Acesso;

        if (sessao.Renovacao.Length > 0 && AindaVale(sessao, sessao.RenovacaoVale))
        {
            try
            {
                return await PedirAsync(conta, sessao, chave, new() { ["grant_type"] = "refresh_token", ["refresh_token"] = sessao.Renovacao }, ct);
            }
            catch (SicrediErro erro) when (erro.Http != 0)
            {
                sessao.Esquecer();   // o banco respondeu que não: o próximo é um login do começo
                if (erro.Falha != SicrediFalha.Recusado) throw;
            }
        }

        try
        {
            var token = await PedirAsync(conta, sessao, chave,
                new() { ["grant_type"] = "password", ["username"] = usuario, ["password"] = senha, ["scope"] = "cobranca" }, ct);
            registrar("Sicredi: login feito (" + Nome(conta) + ").");
            return token;
        }
        catch (SicrediErro erro) when (erro.Falha == SicrediFalha.Recusado)
        {
            sessao.Esquecer();
            sessao.Recusa = erro;
            registrar("Sicredi: login RECUSADO (" + Nome(conta) + ", resposta " + erro.Http + "). Não será repetido sozinho.");
            throw;
        }
    }

    private bool AindaVale(Sessao sessao, TimeSpan vale)
    {
        var folga = vale / 5 < TimeSpan.FromSeconds(30) ? vale / 5 : TimeSpan.FromSeconds(30);
        return relogio.GetElapsedTime(sessao.Inicio) < vale - folga;
    }

    private (string Chave, string Usuario, string Senha, string Marca) Credencial(SicrediConta conta)
    {
        if (conta.Ambiente == SicrediSimulador.Ambiente)
            return (SicrediSimulador.Chave, conta.Beneficiario + conta.Cooperativa, SicrediSimulador.CodigoAcesso, "SIMULADOR");
        try
        {
            var teste = conta.Ambiente == SicrediConta.Teste;
            var chave = credenciais.Chave(conta.Ambiente, conta.Dona.Cooperativa, conta.Dona.Beneficiario);
            var senha = teste ? "teste123" : credenciais.CodigoAcesso(conta.Ambiente, conta.Cooperativa, conta.Beneficiario);
            if (chave.Length == 0 || senha.Length == 0)
                throw new SicrediErro(SicrediFalha.SemCredencial, (chave.Length == 0
                    ? "Falta cadastrar a chave do Sicredi (" + (teste ? "ambiente de testes" : "produção") + ")"
                    : "Falta cadastrar o código de acesso") + " da cooperativa " + conta.Dona.Cooperativa + ", beneficiário " + conta.Dona.Beneficiario
                    + ": no servidor, pelo configurar_sicredi.cmd.");
            var marca = credenciais.ChaveEm(conta.Ambiente, conta.Dona.Cooperativa, conta.Dona.Beneficiario)?.Ticks + "|" + (teste ? null : credenciais.CodigoAcessoEm(conta.Ambiente, conta.Cooperativa, conta.Beneficiario)?.Ticks);
            return (chave, teste ? "123456789" : conta.Beneficiario + conta.Cooperativa, senha, marca);
        }
        catch (CofreSicrediErro erro) { throw new SicrediErro(SicrediFalha.SemCredencial, erro.Message); }
    }

    private async Task<string> PedirAsync(SicrediConta conta, Sessao sessao, string chave, Dictionary<string, string> corpo, CancellationToken ct)
    {
        using var pedido = new HttpRequestMessage(HttpMethod.Post, Endereco(conta, "/auth/openapi/token")) { Content = new FormUrlEncodedContent(corpo) };
        pedido.Headers.TryAddWithoutValidation("x-api-key", chave);
        pedido.Headers.TryAddWithoutValidation("context", "COBRANCA");

        var inicio = relogio.GetTimestamp();
        var (http, texto) = await EnviarAsync(conta, pedido, false, ct);

        if (http != 200) throw Recusar(http, texto);
        if (!Ler(texto, out var acesso, out var vale, out var renovacao, out var renovacaoVale))
            throw new SicrediErro(SicrediFalha.Banco, "O Sicredi respondeu ao login de um jeito que o sistema não entende.", http);

        (sessao.Acesso, sessao.AcessoVale, sessao.Renovacao, sessao.RenovacaoVale, sessao.Inicio) = (acesso, vale, renovacao, renovacaoVale, inicio);
        return acesso;
    }

    /// <summary>operacao: falha depois que o pedido saiu é Incerta (no login não faz diferença: nada foi feito).</summary>
    private async Task<(int Http, string Texto)> EnviarAsync(SicrediConta conta, HttpRequestMessage pedido, bool operacao, CancellationToken ct)
    {
        using var prazo = CancellationTokenSource.CreateLinkedTokenSource(ct);
        prazo.CancelAfter(Prazo);
        try
        {
            using var resposta = await (conta.Ambiente == SicrediSimulador.Ambiente ? simulador : banco).SendAsync(pedido, prazo.Token);
            return ((int)resposta.StatusCode, await resposta.Content.ReadAsStringAsync(prazo.Token));
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            throw operacao
                ? new SicrediErro(SicrediFalha.Incerta, "O Sicredi não respondeu a tempo: o pedido pode ter chegado.")
                : new SicrediErro(SicrediFalha.SemResposta, "O Sicredi não respondeu a tempo." + SicrediErro.TentaSozinho);
        }
        catch (HttpRequestException erro) when (operacao && erro.HttpRequestError is not
            (HttpRequestError.NameResolutionError or HttpRequestError.ConnectionError or HttpRequestError.SecureConnectionError or HttpRequestError.ProxyTunnelError))
        {
            throw new SicrediErro(SicrediFalha.Incerta, "A conexão com o Sicredi caiu no meio (" + erro.HttpRequestError + "): o pedido pode ter chegado.");
        }
        catch (HttpRequestException erro)
        {
            throw new SicrediErro(SicrediFalha.SemResposta, "Sem conexão com o Sicredi (" + erro.HttpRequestError + "). Confira a internet do servidor.");
        }
    }

    private static SicrediErro Recusar(int http, string texto) => http switch
    {
        // O texto do banco só serve para escolher a frase; nunca é mostrado nem registrado.
        401 when texto.Contains("x-api-key", StringComparison.OrdinalIgnoreCase) =>
            new(SicrediFalha.Recusado, "O Sicredi não aceitou a chave desta empresa. Confira a chave no configurar_sicredi.cmd, no servidor; até lá o sistema não tenta de novo sozinho.", http),
        401 => new(SicrediFalha.Recusado, "O Sicredi não aceitou o código de acesso desta conta. Gere outro no Internet Banking e cadastre pelo configurar_sicredi.cmd, no servidor; até lá o sistema não tenta de novo sozinho.", http),
        400 or 403 => new(SicrediFalha.Recusado, "O Sicredi recusou o login (resposta " + http + "). Até alguém conferir, o sistema não tenta de novo sozinho.", http),
        429 => new(SicrediFalha.Banco, "O Sicredi pediu para esperar: muitos pedidos ao mesmo tempo.", http),
        _ => new(SicrediFalha.Banco, "O Sicredi está com problema no login (resposta " + http + ")." + SicrediErro.TentaSozinho, http)
    };

    private static bool Ler(string texto, out string acesso, out TimeSpan vale, out string renovacao, out TimeSpan renovacaoVale)
    {
        (acesso, vale, renovacao, renovacaoVale) = ("", TimeSpan.Zero, "", TimeSpan.Zero);
        try
        {
            using var json = JsonDocument.Parse(texto);
            var raiz = json.RootElement;
            if (raiz.ValueKind != JsonValueKind.Object) return false;
            acesso = Texto(raiz, "access_token");
            vale = Segundos(raiz, "expires_in");
            renovacao = Texto(raiz, "refresh_token");
            renovacaoVale = Segundos(raiz, "refresh_expires_in");
            return acesso.Length > 0 && acesso.All(c => c is > ' ' and <= '~') && vale > TimeSpan.Zero;
        }
        catch (JsonException) { return false; }
    }

    private static string Texto(JsonElement raiz, string nome) =>
        raiz.TryGetProperty(nome, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : "";

    /// <summary>O manual mostra os prazos ora como número, ora como texto: aceita os dois. Teto de um dia.</summary>
    private static TimeSpan Segundos(JsonElement raiz, string nome)
    {
        if (!raiz.TryGetProperty(nome, out var v)) return TimeSpan.Zero;
        var texto = v.ValueKind == JsonValueKind.Number ? v.GetRawText() : v.ValueKind == JsonValueKind.String ? v.GetString() : "";
        return long.TryParse(texto, NumberStyles.None, CultureInfo.InvariantCulture, out var s) ? TimeSpan.FromSeconds(Math.Min(s, 86400)) : TimeSpan.Zero;
    }

    private static string Nome(SicrediConta conta) => conta.Ambiente + ", cooperativa " + conta.Dona.Cooperativa + ", beneficiário " + conta.Dona.Beneficiario;
}
