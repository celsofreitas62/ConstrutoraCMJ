// =============================================================================
//  SistemaCMJ - testes/telas/SicrediTestes.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b2)
//  Descrição : Confere o login na API do Sicredi (Infra/SicrediLogin.cs) com o
//              simulador (Infra/SicrediSimulador.cs) e com um relógio que anda
//              quando o teste manda. Os pedidos ao "banco de verdade" param num
//              espião: nada sai do computador, nenhuma credencial é real.
//              Devolve quantas conferências passaram; a primeira falha para tudo.
// =============================================================================
using System.Net;
using System.Text;
using SistemaCMJ.Api.Infra;

public static class SicrediTestes
{
    private sealed class Relogio : TimeProvider
    {
        private long ticks = new DateTime(2026, 12, 23, 12, 0, 0, DateTimeKind.Utc).Ticks;
        public void Andar(int segundos) => ticks += TimeSpan.FromSeconds(segundos).Ticks;
        public override long TimestampFrequency => TimeSpan.TicksPerSecond;
        public override long GetTimestamp() => ticks;
        public override DateTimeOffset GetUtcNow() => new(ticks, TimeSpan.Zero);
    }

    private sealed class Credenciais : ICredenciaisSicredi
    {
        public string AChave = "", OCodigo = "", Problema = "";
        public DateTime? Em = new DateTime(2026, 12, 23);
        public string Chave(string ambiente) => Problema.Length > 0 ? throw new CofreSicrediErro(Problema) : AChave;
        public string CodigoAcesso(string ambiente, string cooperativa, string beneficiario) => OCodigo;
        public DateTime? ChaveEm(string ambiente) => Em;
        public DateTime? CodigoAcessoEm(string ambiente, string cooperativa, string beneficiario) => Em;
    }

    /// <summary>No lugar da internet: guarda o pedido e responde o que o teste mandar.</summary>
    private sealed class Espiao : HttpMessageHandler
    {
        public readonly List<(string Endereco, string Chave, string Contexto, string Corpo)> Pedidos = [];
        public Func<HttpResponseMessage> Responder = () => Json(200, """{"access_token":"t-banco","expires_in":"300","refresh_token":"r-banco","refresh_expires_in":"1800"}""");
        public static HttpResponseMessage Json(int codigo, string corpo) => new((HttpStatusCode)codigo) { Content = new StringContent(corpo, Encoding.UTF8, "application/json") };
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage p, CancellationToken ct)
        {
            Pedidos.Add((p.Method + " " + p.RequestUri, string.Join(",", p.Headers.GetValues("x-api-key")), string.Join(",", p.Headers.GetValues("context")), await p.Content!.ReadAsStringAsync(ct)));
            return Responder();
        }
    }

    public static async Task<int> RodarAsync()
    {
        var total = 0;
        void Conferir(bool ok, string oque) { if (!ok) throw new Exception("falhou: " + oque); total++; }
        async Task<SicrediErro?> Erro(Func<Task> acao) { try { await acao(); return null; } catch (SicrediErro erro) { return erro; } }
        static SicrediConta Conta(string beneficiario, string ambiente = SicrediSimulador.Ambiente) => SicrediConta.De(ambiente, "0217", "10", beneficiario);

        var frases = new List<string>();
        var registro = new List<string>();
        var relogio = new Relogio();
        var simulador = new SicrediSimulador(relogio);
        var espiao = new Espiao();
        var credenciais = new Credenciais();
        using var login = new SicrediLogin(credenciais, true, registro.Add, simulador, espiao, relogio) { Prazo = TimeSpan.FromMilliseconds(300) };
        var orion = Conta("73623");

        // 1) entrar uma vez e reaproveitar
        var primeiro = await login.TokenAsync(orion);
        Conferir(simulador.TokenVale(primeiro) && simulador.Logins == 1, "entrar");
        relogio.Andar(200);
        Conferir(await login.TokenAsync(orion) == primeiro && simulador.Logins == 1, "reaproveitar o token que vale");

        // 2) renovar antes de vencer; vencida a renovação, entrar de novo
        relogio.Andar(75);   // 275 s de 300: dentro da folga
        var segundo = await login.TokenAsync(orion);
        Conferir(segundo != primeiro && simulador is { Logins: 1, Renovacoes: 1 }, "renovar antes de vencer, sem a senha");
        relogio.Andar(1900);
        await login.TokenAsync(orion);
        Conferir(simulador is { Logins: 2, Renovacoes: 1 }, "renovacao vencida: login do comeco");
        simulador.AcessoSegundos = 10;
        await login.EntrarDeNovoAsync(orion);
        relogio.Andar(7);    // 7 s de 10: ainda vale
        await login.TokenAsync(orion);
        Conferir(simulador is { Logins: 3, Renovacoes: 1 }, "prazo curto da resposta: ainda vale");
        relogio.Andar(2);    // 9 s de 10: dentro da folga
        await login.TokenAsync(orion);
        Conferir(simulador is { Logins: 3, Renovacoes: 2 }, "prazo curto da resposta: renova");
        simulador.AcessoSegundos = 300;

        // 3) muitos ao mesmo tempo = um login; uma conta não usa o token da outra
        var opera = Conta("77315");
        var antes = simulador.Logins;
        var varios = await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => Task.Run(() => login.TokenAsync(opera))));
        Conferir(varios.Distinct().Count() == 1 && simulador.Logins == antes + 1, "vinte pedidos, um login");
        Conferir(varios[0] != await login.TokenAsync(orion), "um token por conta");

        // 4) o banco esqueceu os tokens: a operação volta 401, descarta, renovação recusada, entra de novo
        simulador.EsquecerTokens();
        antes = simulador.Logins;
        await login.DescartarAsync(opera, "outro-token");
        Conferir(await login.TokenAsync(opera) == varios[0], "descartar so o token recusado");
        await login.DescartarAsync(opera, varios[0]);
        var novo = await login.TokenAsync(opera);
        Conferir(novo != varios[0] && simulador.TokenVale(novo) && simulador.Logins == antes + 1, "renovacao recusada vira login");

        // 5) falha passageira na renovação: avisa, e a próxima tentativa resolve
        await login.DescartarAsync(opera, novo);
        simulador.Falhar("99999");
        var e = await Erro(() => login.TokenAsync(opera));
        Conferir(e is { Falha: SicrediFalha.SemResposta, Http: 0 }, "sem resposta na renovacao");
        frases.Add(e!.Message);
        antes = simulador.Logins;
        Conferir(simulador.TokenVale(await login.TokenAsync(opera)) && simulador.Logins == antes, "depois da falta de resposta, renova");

        // 6) erros de propósito pelo beneficiário
        foreach (var (codigo, falha, http) in new[] { ("99401", SicrediFalha.Recusado, 401), ("99403", SicrediFalha.Recusado, 401), ("99429", SicrediFalha.Banco, 429),
            ("99500", SicrediFalha.Banco, 500), ("99504", SicrediFalha.Banco, 504), ("99200", SicrediFalha.Banco, 200), ("99999", SicrediFalha.SemResposta, 0) })
        {
            antes = simulador.Logins;
            e = await Erro(() => login.TokenAsync(Conta(codigo)));
            Conferir(e is not null && e.Falha == falha && e.Http == http, "erro de proposito " + codigo);
            frases.Add(e!.Message);
            await Erro(() => login.TokenAsync(Conta(codigo)));
            // recusado não bate de novo no banco; os outros tentam outra vez
            Conferir(simulador.Logins == antes + (falha == SicrediFalha.Recusado ? 1 : 2), "repeticao depois do " + codigo);
        }
        Conferir(frases[^7].Contains("código de acesso") && frases[^6].Contains("chave"), "diz qual credencial conferir");
        antes = simulador.Logins;
        await Erro(() => login.EntrarDeNovoAsync(Conta("99401")));
        Conferir(simulador.Logins == antes + 1, "testar conexao tenta de novo");
        e = await Erro(() => login.EntrarDeNovoAsync(Conta("99504")));
        Conferir(e!.Message.EndsWith(SicrediErro.TentaSozinho) && !e.MensagemDoTeste.Contains("O sistema tenta") && e.MensagemDoTeste.EndsWith("Tente de novo daqui a pouco."), "frase do teste feito por uma pessoa");

        // 7) quem pede desiste: não vira erro do banco
        using (var desistir = new CancellationTokenSource(50))
        {
            var cancelado = false;
            try { await login.EntrarDeNovoAsync(Conta("99999"), desistir.Token); } catch (OperationCanceledException) { cancelado = true; }
            Conferir(cancelado, "desistir nao e falha do banco");
        }

        // 8) desenvolvimento: só o simulador, mesmo com credencial cadastrada
        credenciais.AChave = "chave-inventada-1"; credenciais.OCodigo = "codigo inventado&=+1";
        foreach (var ambiente in new[] { SicrediConta.Producao, SicrediConta.Teste })
        {
            Conferir((await Erro(() => login.TokenAsync(Conta("73623", ambiente))))?.Falha == SicrediFalha.NaoPermitido
                  && (await Erro(() => login.EntrarDeNovoAsync(Conta("73623", ambiente))))?.Falha == SicrediFalha.NaoPermitido, "desenvolvimento recusa " + ambiente);
        }
        Conferir(espiao.Pedidos.Count == 0, "nada saiu para o banco");

        // 9) no servidor: endereço, cabeçalhos e campos do manual
        using var servidor = new SicrediLogin(credenciais, false, registro.Add, simulador, espiao, relogio) { Prazo = TimeSpan.FromMilliseconds(300) };
        var producao = Conta("73623", SicrediConta.Producao);
        Conferir(await servidor.TokenAsync(producao) == "t-banco" && await servidor.TokenAsync(producao) == "t-banco" && espiao.Pedidos.Count == 1, "producao entra uma vez (prazo em texto)");
        Conferir(espiao.Pedidos[0] == ("POST https://api-parceiro.sicredi.com.br/auth/openapi/token", "chave-inventada-1", "COBRANCA",
            "grant_type=password&username=736230217&password=codigo+inventado%26%3D%2B1&scope=cobranca"), "pedido de producao");
        relogio.Andar(280);
        await servidor.TokenAsync(producao);
        Conferir(espiao.Pedidos[1].Corpo == "grant_type=refresh_token&refresh_token=r-banco" && espiao.Pedidos[1].Chave == "chave-inventada-1", "pedido de renovacao, sem usuario e senha");
        var teste = Conta("73623", SicrediConta.Teste);
        await servidor.TokenAsync(teste);
        Conferir(teste is { Cooperativa: "6789", Posto: "03", Beneficiario: "12345" } && espiao.Pedidos[2].Endereco == "POST https://api-parceiro.sicredi.com.br/sb/auth/openapi/token"
            && espiao.Pedidos[2].Corpo == "grant_type=password&username=123456789&password=teste123&scope=cobranca", "ambiente de testes com a conta do manual");

        // 10) recusa no servidor: para, e volta quando a credencial é cadastrada de novo
        espiao.Responder = () => Espiao.Json(401, """{"error":"Invalid user credentials"}""");
        credenciais.Em = credenciais.Em!.Value.AddMinutes(1);
        Conferir((await Erro(() => servidor.TokenAsync(producao)))?.Falha == SicrediFalha.Recusado && espiao.Pedidos.Count == 4 && espiao.Pedidos[3].Corpo.StartsWith("grant_type=password"), "credencial nova descarta o token antigo");
        Conferir((await Erro(() => servidor.TokenAsync(producao)))?.Falha == SicrediFalha.Recusado && espiao.Pedidos.Count == 4, "recusado para");
        espiao.Responder = () => Espiao.Json(200, """{"access_token":"t-novo","expires_in":300}""");
        credenciais.Em = credenciais.Em!.Value.AddMinutes(1);
        Conferir(await servidor.TokenAsync(producao) == "t-novo" && espiao.Pedidos.Count == 5, "cadastrar de novo libera");
        relogio.Andar(290);
        await servidor.TokenAsync(producao);
        Conferir(espiao.Pedidos[^1].Corpo.StartsWith("grant_type=password"), "sem token de renovacao, login do comeco");

        // 11) respostas estranhas e falta de internet
        foreach (var corpo in new[] { "", "[]", "{}", """{"access_token":"t"}""", """{"access_token":"t","expires_in":0}""", """{"access_token":"a b","expires_in":300}""" })
        {
            espiao.Responder = () => Espiao.Json(200, corpo);
            Conferir((await Erro(() => servidor.EntrarDeNovoAsync(producao)))?.Falha == SicrediFalha.Banco, "resposta que nao se entende: " + corpo);
        }
        espiao.Responder = () => Espiao.Json(302, "");
        Conferir((await Erro(() => servidor.EntrarDeNovoAsync(producao)))?.Falha == SicrediFalha.Banco, "desvio de endereco nao e seguido");
        espiao.Responder = () => throw new HttpRequestException(HttpRequestError.NameResolutionError, "x");
        e = await Erro(() => servidor.EntrarDeNovoAsync(producao));
        Conferir(e is { Falha: SicrediFalha.SemResposta }, "sem internet");
        frases.Add(e!.Message);

        // 12) sem credencial, ou cofre que não abre: nem tenta
        var saidas = espiao.Pedidos.Count;
        credenciais.OCodigo = "";
        e = await Erro(() => servidor.TokenAsync(producao));
        Conferir(e is { Falha: SicrediFalha.SemCredencial } && e.Message.Contains("73623"), "falta o codigo da conta");
        credenciais.AChave = "";
        Conferir((await Erro(() => servidor.TokenAsync(teste)))?.Falha == SicrediFalha.SemCredencial, "falta a chave");
        credenciais.Problema = "O arquivo não abre.";
        Conferir(await Erro(() => servidor.TokenAsync(producao)) is { Falha: SicrediFalha.SemCredencial, Message: "O arquivo não abre." }, "cofre que nao abre");
        Conferir(espiao.Pedidos.Count == saidas, "sem credencial, nada sai");
        Conferir((await Erro(() => { SicrediConta.De(SicrediConta.Producao, "217", "10", "73623"); return Task.CompletedTask; }))?.Falha == SicrediFalha.SemCredencial
              && (await Erro(() => { SicrediConta.De("OUTRO", "0217", "10", "73623"); return Task.CompletedTask; }))?.Falha == SicrediFalha.NaoPermitido, "convenio incompleto e ambiente desconhecido");

        // 13) nada de credencial ou token nas frases e no registro
        var proibido = new[] { "inventad", "t-banco", "t-novo", "teste123", "acesso.", "renovacao.", SicrediSimulador.Chave, SicrediSimulador.CodigoAcesso, "Invalid" };
        Conferir(registro.Count > 5 && frases.Concat(registro).All(t => proibido.All(p => !t.Contains(p))), "frases e registro sem credencial");
        return total;
    }
}
