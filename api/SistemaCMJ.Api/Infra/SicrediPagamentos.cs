// =============================================================================
//  SistemaCMJ.Api - Infra/SicrediPagamentos.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (B7e)
//  Descrição : Pergunta ao Sicredi quais boletos foram pagos e baixa no contas a receber
//              (regra 3 do B7). Serviço separado da fila (SicrediFila): uma lista demorada não
//              atrasa o registro de boleto novo. Mesmas travas: Agendador:Ligado, versão
//              do banco e licença. Olha a cada minuto se algum convênio está na hora
//              (COBR_Api_Pagos_Capturar: horário, intervalo e dias em parâmetros).
//              Para cada convênio:
//                1) lista dos pagos de cada dia (TodosPagosDoDiaAsync);
//                2) COBR_Api_Pagos_Novos diz quais ainda não estão gravados; só esses são
//                   consultados um a um, para saber a data do crédito;
//                3) COBR_Api_Pagos_Gravar, dia a dia: o que já entrou não se perde se o
//                   resto falhar;
//                4) COBR_Retorno_Credito_Processar baixa os que têm o crédito na data (a
//                   mesma rotina das 05h50);
//                5) COBR_Api_Pagos_Concluir marca a próxima consulta, ou a falha e o aviso.
//              Só pergunta: nada muda no banco. Repetir não faz mal.
//              "Consultar agora" (B7f): COBR_Api_Pagos_Agora adianta a hora e Acordar() não espera o minuto.
// =============================================================================
using System.Globalization;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace SistemaCMJ.Api.Infra;

public sealed class SicrediPagamentos(Banco banco, SicrediBoleto boleto, VersaoBanco versao, LicencaServico licenca, IConfiguration configuracao, ILogger<SicrediPagamentos> logger) : BackgroundService
{
    private static readonly JsonSerializerOptions json = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    private readonly SemaphoreSlim sinal = new(0, 1);

    /// <summary>Alguém pediu a consulta: não espera o próximo minuto.</summary>
    public void Acordar()
    {
        try { sinal.Release(); }
        catch (SemaphoreFullException) { }   // já foi chamado
    }

    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        if (string.Equals(configuracao["Agendador:Ligado"], "false", StringComparison.OrdinalIgnoreCase)) return;

        await Task.Delay(TimeSpan.FromSeconds(20), ct);   // deixa o sistema terminar de subir
        do
        {
            try
            {
                if (await versao.ConferirAsync(ct) && await licenca.ConferirAsync(ct))
                    while (await ConvenioAsync(ct)) { }
            }
            catch (Exception erro) when (!ct.IsCancellationRequested)
            {
                logger.LogError(erro, "Falha na consulta dos boletos pagos no Sicredi");
                await banco.RegistrarErroAsync("API Sicredi", "Pagos", erro);
            }
            await sinal.WaitAsync(TimeSpan.FromMinutes(1), ct);
        }
        while (!ct.IsCancellationRequested);
    }

    /// <summary>Um convênio que está na hora. Falso = nenhum.</summary>
    private async Task<bool> ConvenioAsync(CancellationToken ct)
    {
        var c = (await banco.ExecutarAsync("COBR.COBR_Api_Pagos_Capturar", new Dictionary<string, object?> { ["Servidor"] = Environment.MachineName }, null, ct)).FirstOrDefault();
        if (c is null) return false;

        SicrediResposta fim;
        try { fim = await ConsultarAsync(c, ct); }
        catch (SicrediErro erro) { fim = new("NAO_ENVIADO", erro.Http, erro.Message); }   // dados da conta incompletos
        catch (Exception erro) when (!ct.IsCancellationRequested)
        {
            logger.LogError(erro, "Falha ao consultar os pagos do convênio {Convenio}", c["ID_CONVENIO"]);
            await banco.RegistrarErroAsync("API Sicredi", "Pagos do convênio " + c["ID_CONVENIO"], erro);
            fim = new("NAO_ENVIADO", 0, "Erro no sistema ao consultar os boletos pagos. O detalhe está no registro de erros.");
        }

        // Mesmo com falha no meio: os dias que entraram já podem baixar.
        try { await banco.ExecutarAsync("COBR.COBR_Retorno_Credito_Processar", null, null, CancellationToken.None); }
        catch (Exception erro)
        {
            // Os pagamentos continuam pendentes: a próxima consulta e a rotina das 05h50 tentam de novo.
            logger.LogError(erro, "Falha ao baixar os boletos pagos do convênio {Convenio}", c["ID_CONVENIO"]);
            await banco.RegistrarErroAsync("API Sicredi", "Baixa dos pagos", erro);
        }

        if (fim.Resultado != "OK") logger.LogWarning("Sicredi: pagos do convênio {Convenio}: {Resultado} (resposta {Http}). {Mensagem}", c["ID_CONVENIO"], fim.Resultado, fim.Http, fim.Mensagem);
        await banco.ExecutarAsync("COBR.COBR_Api_Pagos_Concluir", new Dictionary<string, object?>
        {
            ["IdConvenio"] = c["ID_CONVENIO"], ["IdRequisicao"] = c["ID_REQUISICAO"], ["Resultado"] = fim.Resultado, ["Mensagem"] = Banco.Cortar(fim.Mensagem, 400)
        }, null, CancellationToken.None);
        return true;
    }

    private async Task<SicrediResposta> ConsultarAsync(Linha c, CancellationToken ct)
    {
        var conta = SicrediConta.De(c.Texto("AMBIENTE"), c.Texto("COOPERATIVA"), c.Texto("POSTO"), c.Texto("BENEFICIARIO"));
        var ate = Dia(c["DIA_FINAL"]);
        for (var dia = Dia(c["DIA_INICIAL"]); dia <= ate; dia = dia.AddDays(1))
        {
            var (falha, pagos) = await boleto.TodosPagosDoDiaAsync(conta, dia, ct);
            if (falha is not null) return falha;
            if (pagos.Count == 0) continue;

            var novos = (await banco.ExecutarAsync("COBR.COBR_Api_Pagos_Novos", new Dictionary<string, object?>
            {
                ["IdConvenio"] = c["ID_CONVENIO"], ["Itens"] = JsonSerializer.Serialize(pagos.Select(p => Item(p, null)), json)
            }, null, ct)).Select(l => l.Texto("NOSSO_NUMERO")).ToHashSet();
            if (novos.Count == 0) continue;

            var detalhes = new Dictionary<string, SicrediLiquidacao>();
            foreach (var nosso in novos)
            {
                var d = await boleto.LiquidacaoAsync(conta, nosso, ct);
                if (!d.Ok) return d.Resposta;
                detalhes[nosso] = d;
            }
            // vai a lista inteira do dia: é ela que diz se são dois pagamentos iguais do mesmo boleto
            await GravarAsync(c, pagos.Select(p => Item(p, detalhes.GetValueOrDefault(p.NossoNumero))));
        }

        // pagos que outra consulta já mostrou e a lista do dia nunca trouxe
        foreach (var nosso in c.Texto("DIRETOS").Split(',', StringSplitOptions.RemoveEmptyEntries))
        {
            var d = await boleto.LiquidacaoAsync(conta, nosso, ct);
            if (!d.Ok) return d.Resposta;
            if (d.Pago && d.Valor is { } valor)
                await GravarAsync(c, [Item(new(nosso, d.SeuNumero, "", d.Data ?? DateOnly.MinValue, d.Nominal, valor, d.Juros, d.Multa, d.Desconto, d.Abatimento), d, true)]);
        }
        return new("OK");
    }

    private async Task GravarAsync(Linha c, IEnumerable<object> itens)
    {
        // Sem o ct: gravação começada termina.
        var g = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Api_Pagos_Gravar", new Dictionary<string, object?>
        {
            ["IdConvenio"] = c["ID_CONVENIO"], ["IdRequisicao"] = c["ID_REQUISICAO"], ["Itens"] = JsonSerializer.Serialize(itens, json)
        }, null, CancellationToken.None);
        if (g.Int("QTD_NOVOS") > 0)
            logger.LogInformation("Sicredi: convênio {Convenio}, {Novos} pagamento(s) novo(s): {Pagos} para baixar, {Conferir} para conferir, {DeFora} de fora.",
                c["ID_CONVENIO"], g.Int("QTD_NOVOS"), g.Int("QTD_PAGOS"), g.Int("QTD_CONFERIR"), g.Int("QTD_DE_FORA"));
    }

    /// <summary>No formato da fn_COBR_Api_Pagos_Ler.</summary>
    private static object Item(SicrediPago p, SicrediLiquidacao? d, bool direto = false) => new
    {
        nossoNumero = p.NossoNumero, seuNumero = p.SeuNumero, tipo = p.Tipo, pago = p.Pago == DateOnly.MinValue ? null : (DateOnly?)p.Pago, valor = p.Valor, valorPago = p.ValorPago, juros = p.Juros, multa = p.Multa,
        desconto = p.Desconto, abatimento = p.Abatimento, credito = d?.Credito, valorDetalhe = d?.Valor, vencimento = d?.Vencimento, documento = d?.Documento ?? "", nome = d?.Nome ?? "", direto
    };

    private static DateOnly Dia(object? valor) => valor is DateOnly d ? d : DateOnly.FromDateTime(Convert.ToDateTime(valor, CultureInfo.InvariantCulture));
}
