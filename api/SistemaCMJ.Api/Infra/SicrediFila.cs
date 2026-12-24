// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediFila.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (B7c2; baixa no B7d)
//  Descrição : Serviço da fila de pedidos à API do Sicredi (COBR.Api_Pedido).
//              Separado do Agendador: demora do banco não atrasa e-mails nem
//              rotinas. Mesmas travas dele: Agendador:Ligado, versão do banco e
//              licença. Roda a cada minuto e logo depois de emitir (Acordar).
//              Em cada volta, um pedido por vez até a fila esvaziar:
//                1) COBR_Api_Pedido_Capturar (com o parâmetro COBR_API_LIGADA em N
//                   não entrega nada, mas resolve o cancelado que nunca saiu);
//                2) REGISTRAR: COBR_Api_Registro_Obter e o envio. CONSULTAR: a consulta.
//                   BAIXAR: o pedido de baixa, confirmado depois por consulta;
//                3) COBR_Api_Pedido_Resultado_Gravar, que decide o próximo passo.
//              Um por vez, porque cada operação pode levar mais de 30 segundos e
//              pedido capturado e parado seria dado como preso (COBR_API_MINUTOS_PRESO).
//              Três falhas seguidas encerram a volta: o resto espera o próximo minuto.
//              Na dúvida (erro ou desligamento no meio do envio), INCERTO: a fila
//              consulta o banco antes de repetir (regra 2 do B7).
// =============================================================================
namespace SistemaCMJ.Api.Infra;

public sealed class SicrediFila(Banco banco, SicrediBoleto boleto, VersaoBanco versao, LicencaServico licenca, IConfiguration configuracao, ILogger<SicrediFila> logger) : BackgroundService
{
    private const int FalhasSeguidas = 3;
    private readonly SemaphoreSlim sinal = new(0, 1);

    /// <summary>Há boleto novo na fila: não espera o próximo minuto.</summary>
    public void Acordar()
    {
        try { sinal.Release(); }
        catch (SemaphoreFullException) { }   // já foi chamado
    }

    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        if (string.Equals(configuracao["Agendador:Ligado"], "false", StringComparison.OrdinalIgnoreCase)) return;

        await Task.Delay(TimeSpan.FromSeconds(10), ct);   // deixa o sistema terminar de subir
        do
        {
            try
            {
                if (await versao.ConferirAsync(ct) && await licenca.ConferirAsync(ct)) await VoltaAsync(ct);
            }
            catch (Exception erro) when (!ct.IsCancellationRequested)
            {
                logger.LogError(erro, "Falha na fila da API do Sicredi");
                await banco.RegistrarErroAsync("API Sicredi", "Fila", erro);
            }
            await sinal.WaitAsync(TimeSpan.FromMinutes(1), ct);
        }
        while (!ct.IsCancellationRequested);
    }

    private async Task VoltaAsync(CancellationToken ct)
    {
        for (var falhas = 0; falhas < FalhasSeguidas && !ct.IsCancellationRequested;)
        {
            // Sem o ct: capturado e não atendido só voltaria depois de dado como preso.
            var pedido = (await banco.ExecutarAsync("COBR.COBR_Api_Pedido_Capturar",
                new Dictionary<string, object?> { ["Servidor"] = Environment.MachineName, ["Quantidade"] = 1 }, null, CancellationToken.None)).FirstOrDefault();
            if (pedido is null) return;

            var resposta = await AtenderAsync(pedido, ct);
            if (resposta is null) continue;   // o pedido deixou de valer

            var gravado = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Api_Pedido_Resultado_Gravar", new Dictionary<string, object?>
            {
                ["IdPedido"] = pedido["ID_API_PEDIDO"], ["IdRequisicao"] = pedido["ID_REQUISICAO"], ["Resultado"] = resposta.Resultado, ["HttpStatus"] = resposta.Http,
                ["Mensagem"] = Banco.Cortar(resposta.Mensagem, 400), ["NossoNumero"] = Banco.Cortar(resposta.NossoNumero, 20),
                ["LinhaDigitavel"] = Banco.Cortar(resposta.LinhaDigitavel, 60), ["PixCopiaCola"] = Pix(resposta.PixCopiaCola)
            }, null, CancellationToken.None);
            logger.LogInformation("Sicredi: boleto {Boleto}, {Acao}: {Resultado} (resposta {Http}); pedido {Situacao}.",
                pedido.Texto("NOSSO_NUMERO"), pedido.Texto("ACAO"), resposta.Resultado, resposta.Http, gravado.Texto("STATUS"));

            falhas = resposta.Resultado switch
            {
                "INCERTO" or "NAO_ENVIADO" => falhas + 1,
                "SEM_LOGIN" => falhas,   // problema de uma empresa só, e nem falou com o banco
                _ => 0
            };
        }
    }

    private async Task<SicrediResposta?> AtenderAsync(Linha pedido, CancellationToken ct)
    {
        var saiu = false;
        try
        {
            var conta = SicrediConta.De(pedido.Texto("AMBIENTE"), pedido.Texto("COOPERATIVA"), pedido.Texto("POSTO"), pedido.Texto("BENEFICIARIO"));
            switch (pedido.Texto("ACAO"))
            {
                case "CONSULTAR":
                    return await boleto.ConsultarAsync(conta, pedido.Texto("NOSSO_NUMERO"), ct);
                case "REGISTRAR":
                    var registro = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Api_Registro_Obter",
                        new Dictionary<string, object?> { ["IdPedido"] = pedido["ID_API_PEDIDO"], ["IdRequisicao"] = pedido["ID_REQUISICAO"] }, null, ct);
                    if (registro.Texto("CODIGO") == "RECUSA") return new("RECUSADO", 0, registro.Texto("MENSAGEM"));
                    if (registro.Texto("CODIGO").Length > 0) return null;
                    saiu = true;
                    return await boleto.RegistrarAsync(conta, registro.Texto("CORPO"), ct);
                case "BAIXAR":
                    saiu = true;
                    return await boleto.BaixarAsync(conta, pedido.Texto("NOSSO_NUMERO"), ct);
                default:
                    return new("NAO_ENVIADO", 0, "O sistema ainda não sabe fazer este pedido pela API.");
            }
        }
        catch (SicrediErro erro) { return new("NAO_ENVIADO", erro.Http, erro.Message); }   // dados da conta incompletos
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            return new(saiu ? "INCERTO" : "NAO_ENVIADO", 0, "O sistema foi desligado no meio do pedido.");
        }
        catch (Exception erro)
        {
            logger.LogError(erro, "Falha no pedido {Pedido} à API do Sicredi", pedido["ID_API_PEDIDO"]);
            await banco.RegistrarErroAsync("API Sicredi", "Pedido " + pedido["ID_API_PEDIDO"], erro);
            return new(saiu ? "INCERTO" : "NAO_ENVIADO", 0, "Erro no sistema ao falar com o Sicredi. O detalhe está no registro de erros.");
        }
    }

    /// <summary>Código PIX cortado não paga: maior que a coluna, melhor sem ele (o boleto avisa que veio sem QR Code).</summary>
    private static string Pix(string codigo) => codigo.Length <= 500 ? codigo : "";
}
