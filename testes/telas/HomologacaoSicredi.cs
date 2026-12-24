// =============================================================================
//  SistemaCMJ - testes/telas/HomologacaoSicredi.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (B8a)
//  Descrição : Teste de envio e resposta com o ambiente de TESTES do Sicredi, no
//              notebook, com o mesmo código do sistema (SicrediLogin e
//              SicrediBoleto): login, registro, consulta, baixa e pagos do dia.
//                - só ambiente de testes: a produção é recusada (SicrediLogin,
//                  SomenteTestes), e o sistema do notebook continua só no simulador;
//                - pagador inventado: nenhum dado de cliente sai daqui e o banco de
//                  dados não é usado;
//                - a chave de testes da Opera é colada na janela na primeira vez,
//                  aparece como *** e fica cifrada pelo Windows em
//                  %LOCALAPPDATA%\SisCMJ (fora do Google Drive e do Git);
//                - resultado em API_Sicredi\Homologacao_Resultado.txt, com o que o
//                  banco respondeu, sem chave nem token.
//  Uso       : Documentos_SisCMJ\ATUAL\CELSO_03_Conferir_Sicredi.cmd, ou pelo executor
//              (saida\homologar_sicredi.pedido + entrada\testar_telas.pedido).
// =============================================================================
using System.Globalization;
using System.Runtime.Versioning;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

public static class HomologacaoSicredi
{
    // Opera, a única empresa aberta pelo Sicredi para os testes (24/12/2026)
    private const string Cooperativa = "0217", Posto = "55", Beneficiario = "77315";

    /// <summary>Anota cada pedido e cada resposta. Do login, só o código e os nomes dos campos.</summary>
    public sealed class Gravador(HttpMessageHandler saida) : DelegatingHandler(saida)
    {
        public readonly List<string> Conversa = [];
        private readonly HashSet<string> segredos = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage pedido, CancellationToken ct)
        {
            foreach (var nome in new[] { "x-api-key", "Authorization" })
                if (pedido.Headers.TryGetValues(nome, out var valores))
                    foreach (var v in valores) segredos.Add(v.Replace("Bearer ", ""));
            var entrada = pedido.RequestUri!.AbsolutePath.EndsWith("/token", StringComparison.Ordinal);
            var corpo = entrada || pedido.Content is null ? "" : await pedido.Content.ReadAsStringAsync(ct);
            var linha = pedido.Method + " " + pedido.RequestUri + (corpo.Length > 0 ? "\n    enviado : " + corpo : "");
            try
            {
                var resposta = await base.SendAsync(pedido, ct);
                await resposta.Content.LoadIntoBufferAsync(ct);
                var texto = await resposta.Content.ReadAsStringAsync(ct);
                Conversa.Add(Limpar(linha + "\n    resposta: " + (int)resposta.StatusCode + " " + (entrada && resposta.IsSuccessStatusCode ? Campos(texto) : texto)));
                return resposta;
            }
            catch (Exception erro)
            {
                Conversa.Add(Limpar(linha + "\n    sem resposta: " + erro.GetType().Name));
                throw;
            }
        }

        private static string Campos(string texto)
        {
            try
            {
                using var json = JsonDocument.Parse(texto);
                return "campos: " + string.Join(", ", json.RootElement.EnumerateObject().Select(c => c.Name.Contains("expires", StringComparison.Ordinal) ? c.Name + "=" + c.Value : c.Name));
            }
            catch (Exception) { return "(corpo que não se entende, " + texto.Length + " caracteres)"; }
        }

        private string Limpar(string texto)
        {
            foreach (var s in segredos.Where(s => s.Length > 0)) texto = texto.Replace(s, "***");
            return texto.Length > 4000 ? texto[..4000] + "..." : texto;
        }
    }

    /// <summary>Nosso número com o dígito do manual: módulo 11 sobre conta, ano, byte e sequência.</summary>
    public static string NossoNumero(string cooperativa, string posto, string beneficiario, int ano, int sequencia)
    {
        var numero = (ano % 100).ToString("00") + "2" + sequencia.ToString("00000");
        int soma = 0, peso = 2;
        foreach (var c in (cooperativa + posto + beneficiario + numero).Reverse())
        {
            soma += (c - '0') * peso;
            peso = peso == 9 ? 2 : peso + 1;
        }
        var digito = 11 - soma % 11;
        return numero + (digito > 9 ? 0 : digito);
    }

    /// <summary>A sequência inteira. Devolve quantos passos essenciais não saíram como o sistema espera.</summary>
    public static async Task<int> ConversarAsync(SicrediLogin login, DateTime hoje, int sequencia, Action<string> escrever)
    {
        var conta = SicrediConta.De(SicrediConta.Teste, Cooperativa, Posto, Beneficiario);
        var boleto = new SicrediBoleto(login);
        var falhas = 0;

        try { await login.EntrarDeNovoAsync(conta); escrever("OK        login"); }
        catch (SicrediErro erro) { escrever("FALHA     login: " + erro.Message + " (resposta " + erro.Http + ")"); return 1; }

        void Ver(string passo, SicrediResposta r, bool essencial, params string[] esperados)
        {
            var certo = esperados.Contains(r.Resultado);
            if (!certo && essencial) falhas++;
            escrever((certo ? "OK        " : essencial ? "FALHA     " : "CONFERIR  ") + passo + ": " + r.Resultado + " (resposta " + r.Http + ") " + r.Mensagem
                + (r.NossoNumero.Length > 0 ? " nosso número " + r.NossoNumero : "") + (r.LinhaDigitavel.Length > 0 ? ", com linha digitável" : "") + (r.PixCopiaCola.Length > 0 ? ", com PIX" : ""));
        }

        var nosso = NossoNumero(conta.Cooperativa, conta.Posto, conta.Beneficiario, hoje.Year, sequencia);
        var outro = NossoNumero(conta.Cooperativa, conta.Posto, conta.Beneficiario, hoje.Year, sequencia % 99998 + 1);
        Ver("registrar", await boleto.RegistrarAsync(conta, Corpo(nosso, hoje.AddDays(15))), true, "REGISTRADO");
        Ver("consultar", await boleto.ConsultarAsync(conta, nosso), true, "EM_CARTEIRA", "LIQUIDADO", "BAIXADO");
        Ver("baixar", await boleto.BaixarAsync(conta, nosso), true, "ACEITO");
        var (falha, itens) = await boleto.TodosPagosDoDiaAsync(conta, DateOnly.FromDateTime(hoje));
        Ver("pagos do dia (" + itens.Count + ")", falha ?? new("OK", 200), true, "OK");

        // Só para conhecer as respostas: o ambiente de testes pode devolver dados prontos.
        Ver("registrar de novo o mesmo número", await boleto.RegistrarAsync(conta, Corpo(nosso, hoje.AddDays(15))), false, "RECUSADO");
        Ver("registrar já vencido", await boleto.RegistrarAsync(conta, Corpo(outro, hoje.AddDays(-5))), false, "RECUSADO");
        Ver("consultar o que não existe", await boleto.ConsultarAsync(conta, outro), false, "NAO_EXISTE");
        Ver("consultar depois da baixa", await boleto.ConsultarAsync(conta, nosso), false, "BAIXADO");
        return falhas;
    }

    // Os mesmos campos da COBR_Api_Registro_Obter, com pagador inventado.
    private static string Corpo(string nosso, DateTime vencimento) => JsonSerializer.Serialize(new
    {
        tipoCobranca = "HIBRIDO", nossoNumero = nosso, seuNumero = "TESTE1", especieDocumento = "DUPLICATA_MERCANTIL_INDICACAO",
        dataVencimento = vencimento.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), valor = 10.50m,
        tipoJuros = "PERCENTUAL", tipoJurosPercentual = "MENSAL", juros = 1.00m, tipoMulta = "PERCENTUAL", multa = 2.00m,
        pagador = new { tipoPessoa = "PESSOA_FISICA", documento = "52998224725", nome = "CLIENTE DE TESTE", endereco = "RUA DE TESTE, 100", cidade = "POCOS DE CALDAS", uf = "MG", cep = "37701004" }
    });

    [SupportedOSPlatform("windows")]
    public static async Task<int> RodarAsync(string pastaResultado)
    {
        using var eu = WindowsIdentity.GetCurrent();
        var cofre = new CofreSicredi(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SisCMJ", "sicredi_testes.cofre"), null, eu.User);
        var temJanela = !Console.IsInputRedirected && !Console.IsOutputRedirected;
        if (temJanela) Console.OutputEncoding = Encoding.UTF8;
        Console.WriteLine("Teste com o Sicredi (ambiente de TESTES, empresa Opera). Nenhum boleto de verdade é feito.");
        try
        {
            var em = cofre.ChaveEm(SicrediConta.Teste, Cooperativa, Beneficiario);
            if (temJanela && !PedirChave(cofre, em)) { Console.WriteLine("RESULTADO: SEM CHAVE"); return 3; }
            if (!temJanela && em is null) { Console.WriteLine("RESULTADO: SEM CHAVE (abrir o CELSO_03_Conferir_Sicredi.cmd)"); return 3; }
        }
        catch (CofreSicrediErro erro) { Console.WriteLine(erro.Message + " Arquivo: " + cofre.Arquivo); Console.WriteLine("RESULTADO: SEM CHAVE"); return 3; }

        var gravador = new Gravador(new SocketsHttpHandler { AllowAutoRedirect = false, UseCookies = false, ConnectTimeout = TimeSpan.FromSeconds(15) });
        var linhas = new List<string>();
        void Escrever(string t) { linhas.Add(t); Console.WriteLine(t); }
        using var login = new SicrediLogin(cofre, true, saidaBanco: gravador) { SomenteTestes = true };
        var falhas = await ConversarAsync(login, DateTime.Today, Random.Shared.Next(1, 99998), Escrever);
        Escrever("RESULTADO: " + (falhas == 0 ? "OK" : "FALHAS (" + falhas + ")"));

        var arquivo = Path.Combine(pastaResultado, "Homologacao_Resultado.txt");
        File.WriteAllText(arquivo, "Teste com o Sicredi, ambiente de TESTES, chave da Opera, " + DateTime.Now.ToString("dd/MM/yyyy HH:mm") + "\r\n\r\n"
            + string.Join("\r\n", linhas) + "\r\n\r\nO que foi e o que voltou (sem chave nem token):\r\n\r\n" + string.Join("\n\n", gravador.Conversa).Replace("\r\n", "\n").Replace("\n", "\r\n") + "\r\n", new UTF8Encoding(true));
        return falhas;
    }

    [SupportedOSPlatform("windows")]
    private static bool PedirChave(CofreSicredi cofre, DateTime? em)
    {
        Console.WriteLine(em is { } d ? "Já existe uma chave guardada em " + d.ToString("dd/MM/yyyy HH:mm") + ". Enter = usar essa; para trocar, cole a nova." : "Cole a chave de testes da Opera (x-api-key) e aperte Enter.");
        while (true)
        {
            Console.Write("Chave: ");
            var texto = new StringBuilder();
            for (var t = Console.ReadKey(true); t.Key != ConsoleKey.Enter; t = Console.ReadKey(true))
            {
                if (t.Key == ConsoleKey.Backspace) { if (texto.Length > 0) { texto.Length--; Console.Write("\b \b"); } }
                else if (!char.IsControl(t.KeyChar)) { texto.Append(t.KeyChar); Console.Write('*'); }
            }
            Console.WriteLine();
            var chave = texto.ToString().Trim();
            if (chave.Length == 0) return em is not null;
            if (CofreSicredi.Conferir(chave) is { Length: > 0 } recusa) { Console.WriteLine(recusa); continue; }
            cofre.GuardarChave(SicrediConta.Teste, Cooperativa, Beneficiario, chave);
            Console.WriteLine("Chave guardada neste notebook, cifrada pelo Windows.");
            return true;
        }
    }
}
