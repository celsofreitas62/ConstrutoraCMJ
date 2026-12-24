// =============================================================================
//  SistemaCMJ - testes/telas/SicrediTestes.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b2)
//  Descrição : Confere o login na API do Sicredi (Infra/SicrediLogin.cs) e o
//              registro, a consulta (B7c1), a baixa (B7d) e os pagos (B7e) do boleto (Infra/SicrediBoleto.cs), com o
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
        public string ChaveDaOpera = "";   // B7g1: cada empresa tem a sua
        public string Chave(string ambiente, string cooperativa, string beneficiario) =>
            Problema.Length > 0 ? throw new CofreSicrediErro(Problema) : beneficiario == "77315" ? ChaveDaOpera : AChave;
        public string CodigoAcesso(string ambiente, string cooperativa, string beneficiario) => OCodigo;
        public DateTime? ChaveEm(string ambiente, string cooperativa, string beneficiario) => Em;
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
            Pedidos.Add((p.Method + " " + p.RequestUri, string.Join(",", p.Headers.GetValues("x-api-key")), p.Headers.TryGetValues(p.Method == HttpMethod.Patch ? "codigoBeneficiario" : "context", out var c) ? string.Join(",", c) : "", p.Content is null ? "" : await p.Content.ReadAsStringAsync(ct)));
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

        // 8b) homologação (B8a): alcança só o ambiente de testes, e o resultado não mostra chave nem token
        credenciais.ChaveDaOpera = "chave-inventada-opera";
        var banco = new Espiao();
        banco.Responder = () => banco.Pedidos[^1].Endereco is var alvo && alvo.EndsWith("/token") ? Espiao.Json(200, """{"access_token":"t-secreto","expires_in":300}""")
            : alvo.StartsWith("PATCH") ? Espiao.Json(202, """{"nossoNumero":"1","statusComando":"MOVIMENTO_ENVIADO"}""")
            : alvo.Contains("/liquidados/dia") ? Espiao.Json(200, """{"items":[],"hasNext":false}""")
            : alvo.StartsWith("GET") ? Espiao.Json(200, """{"nossoNumero":"1","situacao":"EM CARTEIRA","eco":"t-secreto"}""")
            : Espiao.Json(201, """{"nossoNumero":"1","linhaDigitavel":"2","qrCode":"3"}""");
        var gravador = new HomologacaoSicredi.Gravador(banco);
        using (var homologar = new SicrediLogin(credenciais, true, registro.Add, simulador, gravador, relogio) { SomenteTestes = true })
        {
            var linhas = new List<string>();
            Conferir(await HomologacaoSicredi.ConversarAsync(homologar, new DateTime(2026, 12, 24), 3, linhas.Add) == 0 && linhas.Count(l => l.StartsWith("OK ")) == 5, "homologacao: " + string.Join(" / ", linhas));
            Conferir(banco.Pedidos.Count == 9 && banco.Pedidos.All(p => p.Endereco.Contains(" https://api-parceiro.sicredi.com.br/sb/") && p.Chave == "chave-inventada-opera"), "homologacao so usa o endereco de testes");
            Conferir(!linhas.Concat(gravador.Conversa).Any(t => t.Contains("t-secreto") || t.Contains("inventada")), "homologacao nao mostra chave nem token");
            // B8c: datas como o ambiente de testes do banco mandou em 24/12/2026 (com fuso) e o dia de Brasília
            var responder = banco.Responder;
            foreach (var (veio, dia) in new[] { ("2026-12-27T03:00:00.000+0000", 27), ("2026-12-28T01:30:00.000+0000", 27), ("2026-12-28T01:30:00Z", 27), ("2026-12-27T22:30:00.000-03:00", 27), ("2026-12-28", 28), ("2026-12-28 23:16:07.8", 28) })
            {
                banco.Responder = () => Espiao.Json(200, "{\"nossoNumero\":\"1\",\"situacao\":\"LIQUIDADO\",\"dadosLiquidacao\":{\"data\":\"" + veio + "\",\"valor\":80},\"dataPrevisaoPagamento\":\"2026-12-29\"}");
                var pago = await new SicrediBoleto(homologar).LiquidacaoAsync(Conta("77315", SicrediConta.Teste), "1");
                Conferir(pago is { Pago: true, Valor: 80m } && pago.Data == new DateOnly(2026, 12, dia) && pago.Credito == new DateOnly(2026, 12, 29), "data do banco: " + veio + " virou " + pago.Data);
            }
            banco.Responder = responder;
            banco.Pedidos.RemoveRange(9, 6);
            Conferir((await Erro(() => homologar.TokenAsync(Conta("77315", SicrediConta.Producao))))?.Falha == SicrediFalha.NaoPermitido && banco.Pedidos.Count == 9, "homologacao recusa a producao");
        }
        Conferir(HomologacaoSicredi.NossoNumero("0165", "02", "00623", 2007, 3) == "072000031", "nosso numero do manual");
        credenciais.ChaveDaOpera = "";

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

        // 9b) uma chave por empresa (B7g1), também no ambiente de testes, em que a conta é a mesma do manual
        var jaForam = espiao.Pedidos.Count;
        var operaTeste = Conta("77315", SicrediConta.Teste);
        Conferir(operaTeste is { Cooperativa: "6789", Beneficiario: "12345" } && operaTeste != teste, "nos testes, a conta e a do manual e a dona da chave e a empresa");
        Conferir(await Erro(() => servidor.TokenAsync(operaTeste)) is { Falha: SicrediFalha.SemCredencial } falta && falta.Message.Contains("77315") && espiao.Pedidos.Count == jaForam, "a chave de uma empresa nao serve a outra");
        credenciais.ChaveDaOpera = "chave-inventada-opera";
        await servidor.TokenAsync(operaTeste);
        await servidor.TokenAsync(Conta("77315", SicrediConta.Producao));
        Conferir(espiao.Pedidos.Count == jaForam + 2 && espiao.Pedidos[jaForam].Chave == "chave-inventada-opera" && espiao.Pedidos[jaForam + 1].Chave == "chave-inventada-opera", "cada empresa entra com a sua chave");
        espiao.Pedidos.RemoveRange(jaForam, 2);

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

        // 13) registrar e consultar (B7c1). O corpo é o da COBR_Api_Registro_Obter (teste B7c1 do banco de dados).
        credenciais.Problema = ""; credenciais.AChave = "chave-inventada-1"; credenciais.OCodigo = "codigo inventado&=+1"; credenciais.Em = credenciais.Em!.Value.AddMinutes(1);
        static string Corpo(string nosso, string mais = "", string cep = "37701004", string vencimento = "2027-01-22") =>
            "{\"tipoCobranca\":\"HIBRIDO\",\"nossoNumero\":\"" + nosso + "\",\"seuNumero\":\"987\",\"especieDocumento\":\"DUPLICATA_MERCANTIL_INDICACAO\",\"dataVencimento\":\"" + vencimento
            + "\",\"valor\":1234.50,\"tipoJuros\":\"PERCENTUAL\",\"tipoJurosPercentual\":\"MENSAL\",\"juros\":1.00,\"tipoMulta\":\"PERCENTUAL\",\"multa\":2.00" + mais
            + ",\"pagador\":{\"tipoPessoa\":\"PESSOA_FISICA\",\"documento\":\"52998224725\",\"nome\":\"ANA\",\"endereco\":\"RUA UM, 20\",\"cidade\":\"POCOS DE CALDAS\",\"uf\":\"MG\",\"cep\":\"" + cep + "\"}}";
        // exemplo do manual, com o mesmo resultado do teste B1a do banco de dados
        Conferir(SicrediSimulador.Codigos("072000031", "0165", "02", "00623", 150.35m, new DateTime(2007, 12, 20)) == ("74891372600000150351107200003101650200623108", "74891107210000310165602006231084137260000015035"), "codigo de barras e linha digitavel do manual");
        var boleto = new SicrediBoleto(login);
        var x = await boleto.RegistrarAsync(orion, Corpo("263000011"));
        Conferir(x is { Resultado: "REGISTRADO", Http: 201, NossoNumero: "263000011" } && x.PixCopiaCola.Length > 20
              && x.LinhaDigitavel == SicrediSimulador.Codigos("263000011", "0217", "10", "73623", 1234.50m, new DateTime(2027, 1, 22)).Linha, "registrar com linha digitavel e QR Code");
        var y = await boleto.ConsultarAsync(orion, "263000011");
        Conferir(y is { Resultado: "EM_CARTEIRA", Http: 200, NossoNumero: "263000011" } && y.LinhaDigitavel == x.LinhaDigitavel && y.PixCopiaCola == x.PixCopiaCola, "consultar traz os mesmos dados");
        Conferir((await boleto.ConsultarAsync(orion, "263000029")).Resultado == "NAO_EXISTE" && (await boleto.ConsultarAsync(opera, "263000011")).Resultado == "NAO_EXISTE", "nao existe, nem na conta da outra empresa");
        x = await boleto.RegistrarAsync(orion, Corpo("263000011"));
        Conferir(x is { Resultado: "RECUSADO", Http: 422, Mensagem: "Nosso número já cadastrado." }, "recusado com a frase do banco");
        x = await boleto.RegistrarAsync(orion, Corpo("263000037", ",\"dataInicioMulta\":\"2027-01-23\""));
        Conferir(x is { Resultado: "REGISTRADO", PixCopiaCola: "" }, "com data de inicio da multa sai sem QR Code");
        Conferir((await boleto.RegistrarAsync(orion, Corpo("263000045", cep: "377"))).Resultado == "RECUSADO" && (await boleto.RegistrarAsync(orion, Corpo("263000045", vencimento: "2026-12-20"))).Resultado == "RECUSADO"
              && (await boleto.RegistrarAsync(orion, Corpo("263000045", ",\"jurosMes\":1"))).Mensagem.Contains("jurosMes"), "o simulador confere os campos");

        // situações da consulta
        foreach (var (situacao, resultado) in new[] { ("EM CARTEIRA PIX", "EM_CARTEIRA"), ("VENCIDO", "EM_CARTEIRA"), ("NEGATIVADO", "EM_CARTEIRA"), ("LIQUIDADO", "LIQUIDADO"), ("LIQUIDADO PIX", "LIQUIDADO"),
            ("BAIXADO POR SOLICITAÇÃO", "BAIXADO"), ("REJEITADO", "INCERTO"), ("", "INCERTO"), ("OUTRA COISA", "INCERTO") })
        {
            simulador.Ver("0217", "73623", "263000011")!.Situacao = situacao;
            Conferir((await boleto.ConsultarAsync(orion, "263000011")).Resultado == resultado, "situacao " + situacao);
        }

        // 14) sem resposta certa: o boleto pode estar lá
        var seq = 100;
        foreach (var (codigo, resultado, existe) in new[] { ("98504", "INCERTO", true), ("98999", "INCERTO", true), ("98200", "INCERTO", true), ("98500", "INCERTO", false), ("98429", "NAO_ENVIADO", false), ("98422", "RECUSADO", false), ("98201", "REGISTRADO", true) })
        {
            var conta = Conta(codigo);   // pelo beneficiário do convênio inventado
            var nosso = "263000" + ++seq;
            x = await boleto.RegistrarAsync(conta, Corpo(nosso));
            y = await boleto.ConsultarAsync(conta, nosso);
            Conferir(x.Resultado == resultado && y.Resultado == (existe ? "EM_CARTEIRA" : "NAO_EXISTE"), "registro com o erro " + codigo);
            frases.Add(x.Mensagem);
        }
        foreach (var (codigo, resultado) in new[] { ("98504", "INCERTO"), ("98999", "INCERTO"), ("98200", "INCERTO"), ("98500", "INCERTO"), ("98429", "NAO_ENVIADO") })
        {
            simulador.FalharBoleto(codigo);
            Conferir((await boleto.ConsultarAsync(orion, "263000037")).Resultado == resultado, "consulta com o erro " + codigo);
        }
        foreach (var codigo in new[] { "99401", "99504", "99999" })
            Conferir((await boleto.RegistrarAsync(Conta(codigo), Corpo("263000053"))).Resultado == (codigo == "99401" ? "SEM_LOGIN" : "NAO_ENVIADO") && simulador.Ver("0217", codigo, "263000053") is null, "login falhou: nada foi enviado " + codigo);

        // 15) token recusado no meio: renova e manda uma vez só
        simulador.EsquecerTokens();
        antes = simulador.Registros;
        x = await boleto.RegistrarAsync(orion, Corpo("263000061"));
        Conferir(x.Resultado == "REGISTRADO" && simulador.Registros == antes + 1, "token esquecido pelo banco: renova e registra");
        saidas = espiao.Pedidos.Count;
        Conferir((await boleto.RegistrarAsync(Conta("73623", SicrediConta.Producao), Corpo("263000070"))).Resultado == "SEM_LOGIN" && espiao.Pedidos.Count == saidas, "desenvolvimento nao registra no banco");

        // 16) no servidor: endereço, corpo e respostas do banco
        var noServidor = new SicrediBoleto(servidor);
        espiao.Responder = () => Espiao.Json(200, """{"access_token":"t-banco","expires_in":300}""");
        await servidor.EntrarDeNovoAsync(producao);
        await servidor.EntrarDeNovoAsync(teste);
        async Task<SicrediResposta> Registrar(Func<HttpResponseMessage> resposta) { espiao.Responder = resposta; return await noServidor.RegistrarAsync(producao, Corpo("263000088")); }
        async Task<SicrediResposta> Consultar(Func<HttpResponseMessage> resposta) { espiao.Responder = resposta; return await noServidor.ConsultarAsync(producao, "263000088"); }
        x = await Registrar(() => Espiao.Json(201, """{"txid":"a","qrCode":"000201","linhaDigitavel":"123","codigoBarras":"456","nossoNumero":"263000088"}"""));
        Conferir(x is { Resultado: "REGISTRADO", LinhaDigitavel: "123", PixCopiaCola: "000201" } && espiao.Pedidos[^1].Endereco == "POST https://api-parceiro.sicredi.com.br/cobranca/boleto/v1/boletos"
              && espiao.Pedidos[^1].Chave == "chave-inventada-1" && espiao.Pedidos[^1].Corpo.Contains("\"codigoBeneficiario\":\"73623\"") && espiao.Pedidos[^1].Corpo.Contains("\"valor\":1234.50"), "registro em producao");
        x = await Consultar(() => Espiao.Json(200, """{"nossoNumero":"263000088","situacao":"EM CARTEIRA","codigoQrCode":"000201"}"""));
        Conferir(x is { Resultado: "EM_CARTEIRA", PixCopiaCola: "000201" } && espiao.Pedidos[^1].Endereco == "GET https://api-parceiro.sicredi.com.br/cobranca/boleto/v1/boletos?codigoBeneficiario=73623&nossoNumero=263000088", "consulta em producao");
        Conferir((await Consultar(() => Espiao.Json(200, """{"nossoNumero":"111111111","situacao":"EM CARTEIRA"}"""))).Resultado == "INCERTO", "consulta que traz outro boleto");
        espiao.Responder = () => Espiao.Json(200, """{"nossoNumero":"666666666","situacao":"EM CARTEIRA"}""");
        Conferir((await noServidor.ConsultarAsync(teste, "263000088")).Resultado == "EM_CARTEIRA" && espiao.Pedidos[^1].Endereco.EndsWith("/sb/cobranca/boleto/v1/boletos?codigoBeneficiario=12345&nossoNumero=263000088"), "ambiente de testes devolve dados prontos");
        Conferir((await Consultar(() => Espiao.Json(404, """{"message":"Titulo não encontrado"}"""))).Resultado == "NAO_EXISTE"
              && (await Consultar(() => Espiao.Json(404, "<html>Not Found</html>"))).Resultado == "NAO_ENVIADO" && (await Consultar(() => Espiao.Json(404, """{"message":"Not Found"}"""))).Resultado == "NAO_ENVIADO", "404 so vale se o banco disser que nao achou o titulo");
        x = await Registrar(() => Espiao.Json(422, """{"errors":[{"code":"1","message":"Negócio: Campo A."},{"message":"Campo B."}]}"""));
        Conferir(x is { Resultado: "RECUSADO", Mensagem: "Campo A. Campo B." }, "varios motivos");
        x = await Registrar(() => Espiao.Json(400, "<html>erro</html>"));
        Conferir(x is { Resultado: "RECUSADO" } && !x.Mensagem.Contains('<') && x.Mensagem.Contains("400"), "recusa sem motivo que se leia");
        foreach (var codigo in new[] { 302, 409, 500, 502, 503, 504 }) Conferir((await Registrar(() => Espiao.Json(codigo, ""))).Resultado == "INCERTO", "resposta " + codigo + " no registro");
        foreach (var codigo in new[] { 403, 404, 415, 429 }) Conferir((await Registrar(() => Espiao.Json(codigo, ""))).Resultado == "NAO_ENVIADO", "resposta " + codigo + " no registro");
        Conferir((await Registrar(() => Espiao.Json(201, "{}"))).Resultado == "INCERTO", "registrado sem o nosso numero");
        Conferir((await Registrar(() => throw new HttpRequestException(HttpRequestError.ConnectionError, "x"))).Resultado == "NAO_ENVIADO"
              && (await Registrar(() => throw new HttpRequestException(HttpRequestError.ResponseEnded, "x"))).Resultado == "INCERTO", "sem conexao nao saiu; conexao que caiu no meio pode ter chegado");

        // 17) baixa (B7d): aceita não é baixada; quem confirma é a consulta
        await boleto.RegistrarAsync(orion, Corpo("263000096"));
        simulador.BaixaDemora = TimeSpan.FromMinutes(30);
        x = await boleto.BaixarAsync(orion, "263000096");
        Conferir(x is { Resultado: "ACEITO", Http: 202, NossoNumero: "263000096" } && (await boleto.ConsultarAsync(orion, "263000096")).Resultado == "EM_CARTEIRA", "baixa aceita e ainda valendo no banco");
        x = await boleto.BaixarAsync(orion, "263000096");
        Conferir(x is { Resultado: "INCERTO", Http: 422 }, "pedir de novo com a primeira em processamento");
        frases.Add(x.Mensagem);
        relogio.Andar(1801);
        Conferir((await boleto.ConsultarAsync(orion, "263000096")).Resultado == "BAIXADO", "baixa confirmada pela consulta");
        x = await boleto.BaixarAsync(orion, "263000096");
        Conferir(x is { Resultado: "RECUSADO", Mensagem: "Operação não permitida: Título já baixado." }, "ja baixado chega como recusa");
        simulador.BaixaDemora = TimeSpan.Zero;
        simulador.Ver("0217", "73623", "263000011")!.Situacao = "LIQUIDADO PIX";
        Conferir((await boleto.BaixarAsync(orion, "263000011")).Mensagem.Contains("já liquidado") && (await boleto.ConsultarAsync(orion, "263000011")).Resultado == "LIQUIDADO", "pago antes da baixa");
        x = await boleto.BaixarAsync(orion, "263999999");
        Conferir(x is { Resultado: "RECUSADO", Http: 400 } && x.Mensagem.Contains("não encontrado"), "baixar o que o banco nao tem");
        foreach (var (codigo, resultado, depois) in new[] { ("97504", "INCERTO", "BAIXADO"), ("97999", "INCERTO", "BAIXADO"), ("97200", "INCERTO", "BAIXADO"), ("97202", "ACEITO", "EM_CARTEIRA"),
            ("97500", "INCERTO", "EM_CARTEIRA"), ("97429", "NAO_ENVIADO", "EM_CARTEIRA"), ("97422", "RECUSADO", "EM_CARTEIRA") })
        {
            var conta = Conta(codigo);
            var nosso = "263000" + ++seq;
            y = await boleto.RegistrarAsync(conta, Corpo(nosso));
            x = await boleto.BaixarAsync(conta, nosso);
            Conferir(y.Resultado == "REGISTRADO" && x.Resultado == resultado && (await boleto.ConsultarAsync(conta, nosso)).Resultado == depois, "baixa com o erro " + codigo);
            frases.Add(x.Mensagem);
        }
        antes = simulador.Baixas;
        Conferir((await boleto.BaixarAsync(Conta("99401"), "263000053")).Resultado == "SEM_LOGIN" && (await boleto.BaixarAsync(Conta("99504"), "263000053")).Resultado == "NAO_ENVIADO" && simulador.Baixas == antes, "login falhou: a baixa nao saiu");

        // no servidor: endereço, cabeçalho do beneficiário, corpo vazio e respostas do banco
        espiao.Responder = () => Espiao.Json(200, """{"access_token":"t-banco","expires_in":300}""");
        await servidor.EntrarDeNovoAsync(producao);
        await servidor.EntrarDeNovoAsync(teste);
        async Task<SicrediResposta> Baixar(Func<HttpResponseMessage> resposta) { espiao.Responder = resposta; return await noServidor.BaixarAsync(producao, "263000088"); }
        x = await Baixar(() => Espiao.Json(202, """{"nossoNumero":"263000088","statusComando":"MOVIMENTO_ENVIADO","tipoMensagem":"BAIXA"}"""));
        Conferir(x.Resultado == "ACEITO" && espiao.Pedidos[^1] == ("PATCH https://api-parceiro.sicredi.com.br/cobranca/boleto/v1/boletos/263000088/baixa", "chave-inventada-1", "73623", "{}"), "baixa em producao");
        Conferir((await Baixar(() => Espiao.Json(202, """{"nossoNumero":"111111111","statusComando":"MOVIMENTO_ENVIADO"}"""))).Resultado == "INCERTO"
              && (await Baixar(() => Espiao.Json(202, """{"nossoNumero":"263000088","statusComando":"OUTRO"}"""))).Resultado == "INCERTO" && (await Baixar(() => Espiao.Json(202, ""))).Resultado == "INCERTO", "aceite que nao se entende");
        espiao.Responder = () => Espiao.Json(202, """{"nossoNumero":"666666666","statusComando":"MOVIMENTO_ENVIADO"}""");
        Conferir((await noServidor.BaixarAsync(teste, "263000088")).Resultado == "ACEITO" && espiao.Pedidos[^1].Endereco.StartsWith("PATCH https://api-parceiro.sicredi.com.br/sb/cobranca/"), "baixa no ambiente de testes");
        x = await Baixar(() => Espiao.Json(422, """{"message":"Operação não permitida: Título aguardando confirmação."}"""));
        Conferir(x.Resultado == "NAO_ENVIADO", "registro ainda sem confirmacao: tenta depois");
        frases.Add(x.Mensagem);
        Conferir((await Baixar(() => Espiao.Json(404, """{"message":"Título não encontrado"}"""))).Resultado == "RECUSADO" && (await Baixar(() => Espiao.Json(404, "<html>Not Found</html>"))).Resultado == "NAO_ENVIADO"
              && (await Baixar(() => Espiao.Json(422, ""))).Resultado == "RECUSADO", "recusas da baixa");
        foreach (var codigo in new[] { 302, 409, 500, 503, 504 }) Conferir((await Baixar(() => Espiao.Json(codigo, ""))).Resultado == "INCERTO", "resposta " + codigo + " na baixa");
        foreach (var codigo in new[] { 403, 415, 429 }) Conferir((await Baixar(() => Espiao.Json(codigo, ""))).Resultado == "NAO_ENVIADO", "resposta " + codigo + " na baixa");

        // 18) pagos (B7e): lista do dia, páginas e data do crédito
        var pagador = Conta("73623");
        var hoje = DateOnly.FromDateTime(relogio.GetLocalNow().Date);
        SicrediSimulador.Pagamento Pago(int credito, decimal multa = 0, decimal juros = 0, string tipo = "COMPE") => new(hoje, hoje.AddDays(credito), multa, juros, tipo);
        var nossos = Enumerable.Range(301, 5).Select(n => "263000" + n).ToList();
        foreach (var n in nossos) await boleto.RegistrarAsync(pagador, Corpo(n));
        var lista = await boleto.PagosDoDiaAsync(pagador, hoje);
        Conferir(lista is { Ok: true, TemMais: false, Itens.Count: 0 }, "dia sem pagamento");
        foreach (var n in nossos) simulador.Pagar("0217", "73623", n, n == nossos[0] ? Pago(1, 24.69m, 12.35m, "PIX") : Pago(0));
        lista = await boleto.PagosDoDiaAsync(pagador, hoje);
        Conferir(lista.Itens.Count == 5 && lista.Itens[0] == new SicrediPago(nossos[0], "987", "PIX", hoje, 1234.50m, 1271.54m, 12.35m, 24.69m, 0, 0), "lista do dia, com multa e juros separados");
        Conferir((await boleto.PagosDoDiaAsync(pagador, hoje.AddDays(-1))).Itens.Count == 0 && (await boleto.PagosDoDiaAsync(opera, hoje)).Itens.Count == 0, "so o dia pedido, so a conta pedida");
        foreach (var primeira in new[] { 0, 1 })
            foreach (var tamanho in new[] { 1, 2, 4, 5 })
            {
                (simulador.PaginaPrimeira, simulador.PaginaTamanho) = (primeira, tamanho);
                var (falhou, todos) = await boleto.TodosPagosDoDiaAsync(pagador, hoje);
                Conferir(falhou is null && todos.Select(t => t.NossoNumero).SequenceEqual(nossos), "paginas de " + tamanho + " contadas a partir de " + primeira);
            }
        (simulador.PaginaPrimeira, simulador.PaginaTamanho) = (0, 2);
        simulador.FalharBoleto("nada"); simulador.FalharBoleto("96500");   // a segunda página falha
        var (falha2, nenhum) = await boleto.TodosPagosDoDiaAsync(pagador, hoje);
        Conferir(falha2 is { Resultado: "INCERTO", Http: 500 } && nenhum.Count == 0, "falha em uma pagina: nada pela metade");
        simulador.PaginaTamanho = 500;

        var pg = await boleto.LiquidacaoAsync(pagador, nossos[0]);
        Conferir(pg is { Ok: true, Pago: true, Valor: 1271.54m, Multa: 24.69m, Juros: 12.35m, Nominal: 1234.50m, Documento: "52998224725", Nome: "ANA", SeuNumero: "987" } && pg.Data == hoje && pg.Credito == hoje.AddDays(1)
              && pg.Vencimento == new DateOnly(2027, 1, 22), "consulta traz a data do credito e o pagador");
        await boleto.RegistrarAsync(pagador, Corpo("263000310"));
        Conferir(await boleto.LiquidacaoAsync(pagador, "263000310") is { Ok: true, Pago: false, Credito: null } && await boleto.LiquidacaoAsync(pagador, "263000399") is { Ok: true, Pago: false }, "ainda em aberto, ou o banco nao tem");
        foreach (var (codigo, resultado) in new[] { ("96500", "INCERTO"), ("96200", "INCERTO"), ("96999", "INCERTO"), ("99401", "SEM_LOGIN"), ("99504", "NAO_ENVIADO") })
        {
            lista = await boleto.PagosDoDiaAsync(Conta(codigo), hoje);
            Conferir(!lista.Ok && lista.Resposta.Resultado == resultado && lista.Itens.Count == 0, "lista com o erro " + codigo);
            frases.Add(lista.Resposta.Mensagem);
        }
        foreach (var codigo in new[] { "98500", "98504", "98999", "98429" })
        {
            simulador.FalharBoleto(codigo);
            Conferir(!(await boleto.LiquidacaoAsync(pagador, nossos[0])).Ok, "consulta do pago com o erro " + codigo);
        }
        await boleto.RegistrarAsync(Conta("96001"), Corpo("263000311"));
        Conferir((await boleto.PagosDoDiaAsync(Conta("96001"), hoje)).Itens is [{ NossoNumero: "263000311", Tipo: "PIX" }], "beneficiario que paga sozinho");

        // no servidor: endereço e respostas do banco
        espiao.Responder = () => Espiao.Json(200, """{"access_token":"t-banco","expires_in":300}""");
        await servidor.EntrarDeNovoAsync(producao);
        async Task<SicrediPagos> Listar(string resposta, int http = 200, int? pagina = null) { espiao.Responder = () => Espiao.Json(http, resposta); return await noServidor.PagosDoDiaAsync(producao, new DateOnly(2026, 12, 4), pagina); }
        const string linha = """{"cooperativa":"0217","codigoBeneficiario":"73623","nossoNumero":"263000088","seuNumero":"987","tipoCarteira":"CARTEIRA_NORMAL","dataPagamento":"2026-12-04","valor":100.00,"valorLiquidado":"103.50","jurosLiquido":1.5,"descontoLiquido":0,"multaLiquida":2,"abatimentoLiquido":0,"tipoLiquidacao":"REDE"}""";
        lista = await Listar("{\"items\":[" + linha + "],\"hasNext\":\"true\"}");
        Conferir(lista is { Ok: true, TemMais: true, Itens: [{ ValorPago: 103.50m, Juros: 1.5m, Multa: 2m }] } && espiao.Pedidos[^1].Endereco == "GET https://api-parceiro.sicredi.com.br/cobranca/boleto/v1/boletos/liquidados/dia?codigoBeneficiario=73623&dia=04%2F12%2F2026", "pagos em producao");
        await Listar("{\"items\":[],\"hasNext\":false}", pagina: 2);
        Conferir(espiao.Pedidos[^1].Endereco.EndsWith("&dia=04%2F12%2F2026&pagina=2"), "pagina no endereco");
        foreach (var ruim in new[] { "", "[]", "{}", "{\"items\":[]}", "{\"items\":{},\"hasNext\":\"false\"}", "{\"items\":[" + linha + ",{\"nossoNumero\":\"263000096\"}],\"hasNext\":\"false\"}", "{\"items\":[" + linha.Replace("2026-12-04", "ontem") + "],\"hasNext\":\"false\"}" })
            Conferir((await Listar(ruim)) is { Ok: false, Resposta.Resultado: "INCERTO", Itens.Count: 0 }, "lista que nao se entende: " + ruim);
        Conferir((await Listar("""{"message":"O dia de pesquisa deve ter 10 caracteres"}""", 400)).Resposta is { Resultado: "NAO_ENVIADO" } m400 && m400.Mensagem.Contains("10 caracteres")
              && (await Listar("<html>Not Found</html>", 404)).Resposta.Resultado == "NAO_ENVIADO" && (await Listar("""{"message":"Nenhum título não encontrado"}""", 404)) is { Ok: true, Itens.Count: 0 }, "recusas da lista");
        espiao.Responder = () => Espiao.Json(200, "{\"items\":[" + linha + "],\"hasNext\":\"true\"}");
        Conferir((await noServidor.TodosPagosDoDiaAsync(producao, hoje)).Falha is { Resultado: "INCERTO" }, "banco que repete a mesma pagina nao prende o sistema");

        // 19) nada de credencial ou token nas frases e no registro
        var proibido = new[] { "inventad", "t-banco", "t-novo", "teste123", "acesso.", "renovacao.", SicrediSimulador.Chave, SicrediSimulador.CodigoAcesso, "Invalid" };
        Conferir(registro.Count > 5 && frases.Concat(registro).All(t => proibido.All(p => !t.Contains(p))), "frases e registro sem credencial");
        return total;
    }
}
