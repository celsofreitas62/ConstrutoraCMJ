/*******************************************************************************
  Pacote      : R06 - baixar pela linha do extrato a conta em aberto (fn_BANCO_Linha_Parcelas, BANCO_Conciliacao_Parcelas_Listar, BANCO_Conciliacao_Baixar, BANCO_CONCILIA_BAIXA_DIAS); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes r05a e r05b ja rodados (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
    v3.0 (13/12/2026) - P39b (custo por empresa/obra): FIN_CUSTO_MIGRADO_ATE
                        (período trazido do Access, preenchido pela migração)
                        e FIN_CUSTO_MAX_DIAS (3700, cerca de 10 anos).
    v3.1 (13/12/2026) - P44a1 (custo por plano com receitas e saldo):
                        FIN_CUSTO_PERMUTA_CONTAS (contas de permuta, para o
                        "total sem permuta"; preenchido pela migração).
    v3.2 (13/12/2026) - P44b (relação das notas fiscais recebidas):
                        FIN_NF_MIGRADO_ATE (preenchido pela migração) e
                        FIN_NF_MAX_DIAS (400).
    v3.3 (14/12/2026) - P44 (achado 01 da Renata): FIN_LISTA_OCULTA_SO_CONTABIL
                        (S: os "só contábil" ficam fora das listas de contas
                        a pagar/receber e da movimentação do parceiro).
    v3.4 (19/12/2026) - R18 (Renata): FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S).
    v3.5 (19/12/2026) - R11 (Renata): BANCO_OFX_PREFERE_CORRENTE (S).
    v3.6 (19/12/2026) - R16 (Renata): FIN_RECEITAS_INTEGRACOES.
    v3.7 (19/12/2026) - R05 (Renata): FIN_BAIXA_MOVIMENTO_POR_PARCELA (S) e
                        FIN_BAIXA_MOVIMENTO_UNICO_FORMAS (CHEQUE).
    v3.8 (19/12/2026) - R06 (Renata): BANCO_CONCILIA_BAIXA_DIAS (10) e
                        BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL (N).
    v2.9 (12/12/2026) - P02g M2b1: FIN_LIVRO_INCLUI_SO_CONTABIL = S (como o
                        Access; troca o N antigo) e FIN_LIVRO_MIGRADO_ATE
                        (período do livro trazido do Access).
    v2.8 (12/12/2026) - P02g: FIN_REAJUSTE_MESES_APOS_INDICE = 1 (índice de
                        novembro vale a partir das parcelas de dezembro; decisão
                        do Celso, teste da Renata); troca o valor antigo 2.
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', N'S', 'SN',
         N'Baixa de várias parcelas de uma vez: S = uma saída (ou entrada) no banco para cada parcela, como o banco mostra no extrato, para conciliar cada uma; N = um movimento só pelo total.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', N'CHEQUE', 'TEXTO',
         N'Baixa de várias parcelas: formas que continuam com um movimento só pelo total (ex.: um cheque que paga várias parcelas), separadas por vírgula.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_CONCILIA_BAIXA_DIAS', N'10', 'INTEIRO',
         N'Conciliação, baixar pela linha do extrato: contas em aberto com vencimento até estes dias antes ou depois da data da linha.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', N'N', 'SN',
         N'Conciliação, baixar pela linha do extrato: S = mostrar só as contas com o saldo igual ao valor da linha; N = também as outras (para juntar várias).', 1, N''),
        ('BANCO_OFX_PREFERE_CORRENTE', N'S', 'SN',
         N'Importação do OFX: S = quando mais de uma conta tem o número do arquivo (aplicação com o mesmo número da corrente), usar a que tem "Concilia pelo extrato" e, entre elas, a conta corrente; N = pedir para escolher a conta.', 1, N''),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'1', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (1 = o INCC-M de novembro vale para os vencimentos a partir de dezembro; 2 = a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" pagos também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MIGRADO_ATE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): até esta data (AAAA-MM-DD) o livro mostra as linhas trazidas do Access na migração, iguais ao Access; depois dela, as do SisCMJ. Preenchido pela migração. Vazio = não há período migrado.', 2, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', N'S', 'SN',
         N'Livro caixa contábil: S = a contrapartida só entra quando o pagamento foi feito pela conta bancária padrão da empresa do lançamento (por outra conta, a despesa fica no livro paga pelo caixa); N = por qualquer conta de banco.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N''),
        ('FIN_CUSTO_MIGRADO_ATE', N'', 'TEXTO',
         N'Custo por empresa/obra: até esta data (AAAA-MM-DD) o relatório usa as despesas pagas trazidas do Access na migração (iguais ao "Custo empresa fornec." do Access); depois dela, as baixas do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_CUSTO_MAX_DIAS', N'3700', 'INTEIRO',
         N'Custo por empresa/obra: maior período (em dias) aceito no relatório.', 1, N''),
        ('FIN_CUSTO_PERMUTA_CONTAS', N'', 'TEXTO',
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N''),
        ('FIN_NF_MIGRADO_ATE', N'', 'TEXTO',
         N'Notas fiscais recebidas: até esta data (AAAA-MM-DD, pela data do movimento) a relação usa as notas trazidas do Access na migração (iguais ao relatório "Notas Fiscais Periodo" do Access); depois dela, os lançamentos a pagar do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_RECEITAS_INTEGRACOES', N'COMPLETA,SO_CONTABIL', 'TEXTO',
         N'Receitas recebidas (relatório do mês para o contador): integrações dos lançamentos a receber que entram, separadas por vírgula (COMPLETA, SO_CONTABIL, NENHUMA).', 1, N''),
        ('FIN_NF_MAX_DIAS', N'400', 'INTEIRO',
         N'Notas fiscais recebidas: maior período (em dias) aceito na relação.', 1, N''),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', N'S', 'SN',
         N'Contas a pagar e a receber e movimentação do parceiro: S = os lançamentos "só contábil" (registro só para a contabilidade, que não é conta do cliente nem do fornecedor) ficam fora da lista e dos totais; aparecem pelo filtro "Só contábil". Continuam no livro caixa contábil.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- v2.8 (P02g, decisão do Celso 12/12/2026): o índice de novembro reajusta a partir de dezembro.
-- Troca só o valor antigo de fábrica (2); se a CMJ já escolheu outro, fica.
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE' AND VALOR = N'2';
-- v2.9 (P02g M2b, aprovado pelo Celso 12/12/2026): o livro do Access inclui os "só contábil" pagos.
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL' AND VALOR = N'N';

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Linha_Parcelas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Linha_Parcelas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Contas em aberto que podem ser baixadas por uma linha do
                extrato (R06 da Renata, M7): parcelas a pagar (linha de
                saída) ou a receber (linha de entrada) em aberto ou pagas em
                parte, de lançamento ativo, fora da lixeira e que não é
                previsão, com vencimento até @Dias dias antes ou depois da
                data da linha. VALOR_IGUAL = 1 quando o saldo é o valor da
                linha. Ordem sugerida (ORDEM): valor igual, mesma empresa da
                conta, menos dias de diferença.
                Em linha (inline).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Linha_Parcelas] (@IdExtratoLinha BIGINT, @Dias INT)
RETURNS TABLE
AS
RETURN
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO,
           l.DOCUMENTO, l.HISTORICO, l.ID_PESSOA,
           CAST(ABS(DATEDIFF(DAY, x.DT_LANCAMENTO, p.DT_VENCIMENTO)) AS INT) AS DIAS,
           CAST(CASE WHEN p.SALDO = ABS(x.VALOR) THEN 1 ELSE 0 END AS BIT) AS VALOR_IGUAL,
           CAST(CASE WHEN l.ID_EMPRESA = c.ID_EMPRESA THEN 1 ELSE 0 END AS BIT) AS MESMA_EMPRESA,
           ROW_NUMBER() OVER (ORDER BY CASE WHEN p.SALDO = ABS(x.VALOR) THEN 0 ELSE 1 END,
                                       CASE WHEN l.ID_EMPRESA = c.ID_EMPRESA THEN 0 ELSE 1 END,
                                       ABS(DATEDIFF(DAY, x.DT_LANCAMENTO, p.DT_VENCIMENTO)), p.DT_VENCIMENTO, p.ID_PARCELA) AS ORDEM
    FROM BANCO.Extrato_Linha x WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK)     ON c.ID_CONTA = x.ID_CONTA
    INNER JOIN FIN.Lancamento l WITH (NOLOCK)  ON l.TIPO = CASE WHEN x.VALOR < 0 THEN 'P' ELSE 'R' END
    INNER JOIN FIN.Parcela p WITH (NOLOCK)     ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
    WHERE x.ID_EXTRATO_LINHA = @IdExtratoLinha
      AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
      AND p.SALDO > 0
      AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
      AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -ISNULL(@Dias, 10), x.DT_LANCAMENTO) AND DATEADD(DAY, ISNULL(@Dias, 10), x.DT_LANCAMENTO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Parcelas_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Parcelas_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Contas em aberto para baixar pela linha do extrato (R06 da
                Renata, M7; tela Bancos › Conciliação): as de
                fn_BANCO_Linha_Parcelas, com o vencimento até
                BANCO_CONCILIA_BAIXA_DIAS dias da data da linha. Só valor
                igual ao da linha quando BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL
                = S; senão, também as de valor diferente (para juntar várias
                ou baixar com juros/desconto pela ficha).
                Permissão: VER em BANCO_CONCILIACAO; só os tipos (pagar ou
                receber) que o usuário pode ver.
                Devolve: ID_PARCELA, ID_LANCAMENTO, TIPO, EMPRESA, PARCEIRO,
                PARCELA (n/q), DT_VENCIMENTO, SALDO, DOCUMENTO, HISTORICO,
                DIAS, VALOR_IGUAL, MESMA_EMPRESA, na ordem sugerida (no
                máximo 100).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Parcelas_Listar]
    @IdUsuario       INT,
    @IdExtratoLinha  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Parcelas_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Dias       INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_BAIXA_DIAS'), 10);
    DECLARE @SoIgual    BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL'), N'N')) = N'S' THEN 1 ELSE 0 END;
    DECLARE @VerP BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
    DECLARE @VerR BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @IdExtratoLinha)
            THROW 50001, N'Linha do extrato não encontrada.', 1;
        IF @Dias < 0 SET @Dias = 0;

        SET @EtapaAtual = 'Lista';
        SELECT TOP 100 f.ID_PARCELA, f.ID_LANCAMENTO, f.TIPO,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA,
               CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(150)) AS PARCEIRO,
               CAST(CONVERT(NVARCHAR(5), f.NUMERO) + N'/' + CONVERT(NVARCHAR(5), f.QTD_PARCELAS) AS NVARCHAR(12)) AS PARCELA,
               CONVERT(VARCHAR(10), f.DT_VENCIMENTO, 23) AS DT_VENCIMENTO, f.SALDO, f.DOCUMENTO, f.HISTORICO,
               f.DIAS, f.VALOR_IGUAL, f.MESMA_EMPRESA
        FROM BANCO.fn_BANCO_Linha_Parcelas(@IdExtratoLinha, @Dias) f
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = f.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = f.ID_PESSOA
        WHERE (@SoIgual = 0 OR f.VALOR_IGUAL = 1)
          AND ((f.TIPO = 'P' AND @VerP = 1) OR (f.TIPO = 'R' AND @VerR = 1))
        ORDER BY f.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Baixa pela linha do extrato uma ou mais contas em aberto (R06
                da Renata, M7): o banco mostra o pagamento ou o recebimento e
                a conta já existe no sistema. Numa só transação:
                  1) baixa as parcelas pelo saldo, na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar, um movimento só pelo total:
                     @MovimentoPorParcela = 0), forma pela linha do extrato
                     (BANCO.fn_BANCO_Linha_Sugestao) se não vier;
                  2) concilia a linha com esse movimento.
                As regras da baixa são as da própria FIN_Baixa_Gravar (avisos e
                motivo pelos mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL); parcela fora
                            das que podem ser baixadas pela linha
                            (PARCELA_INVALIDA: inexistente, tipo diferente,
                            sem saldo, cancelada, previsão); soma dos saldos
                            diferente do valor da linha (SOMA_DIFERENTE: com
                            juros ou desconto, baixe pela ficha e concilie).
                @SomenteConferir = 1: prévia (regras daqui + prévia da baixa).
                Chama a baixa por INSERT ... EXEC (tabelas #Cb* com nome
                próprio); dentro de transação aberta por quem chama, desfaz
                só o que fez (SAVE TRANSACTION, regra 17). Testes chamam com
                @SemResultado = 1 e as saídas.
                Permissão: ALTERAR em BANCO_CONCILIACAO (e BAIXAR em Contas a
                pagar ou a receber, conferida pela baixa).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_MOVIMENTO,
                QTD_PARCELAS, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdMovimentoSaida    BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Soma         DECIMAL(18,2) = 0;
    DECLARE @Qtd          INT = 0;
    DECLARE @Itens        NVARCHAR(MAX);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    CREATE TABLE #CbRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #CbP (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, SALDO DECIMAL(18,2) NULL, OK BIT NOT NULL DEFAULT (0));
    CREATE TABLE #CbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @DtSaldoIni = c.DT_SALDO_INICIAL, @DocLinha = LEFT(l.DOCUMENTO, 40)
        FROM BANCO.Extrato_Linha l INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Tipo = s.TIPO, @Forma = ISNULL(NULLIF(UPPER(LTRIM(RTRIM(@Forma))), ''), s.FORMA)
        FROM BANCO.fn_BANCO_Linha_Sugestao(@IdExtratoLinha) s;

        INSERT INTO #CbP (ID_PARCELA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Parcelas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0;
        IF NOT EXISTS (SELECT 1 FROM #CbP)
        BEGIN
            SET @Mensagem = N'Escolha pelo menos uma conta em aberto.';
            GOTO Fim;
        END;

        UPDATE x SET x.SALDO = p.SALDO, x.OK = 1
        FROM #CbP x
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = x.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE l.TIPO = @Tipo AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
          AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0;
        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(SALDO), 0) FROM #CbP;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Linha anterior ao saldo inicial da conta (só histórico).');
        INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'PARCELA_INVALIDA', 'BLOQUEIO',
               N'Há conta escolhida que não pode ser baixada por esta linha (já paga, cancelada, de previsão ou do tipo '
               + CASE @Tipo WHEN 'P' THEN N'a receber' ELSE N'a pagar' END + N').', x.ID_PARCELA
        FROM #CbP x WHERE x.OK = 0;
        IF NOT EXISTS (SELECT 1 FROM #CbRegra) AND @Soma <> ABS(@ValorLinha)
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'O saldo das contas escolhidas (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor da linha do extrato ('
                    + FORMAT(ABS(@ValorLinha), 'N2', 'pt-BR') + N'). Com juros, multa ou desconto, baixe pela ficha do lançamento e depois concilie.');

        IF EXISTS (SELECT 1 FROM #CbRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #CbRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #CbRegra r ORDER BY r.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            GOTO Fim;
        END;

        SET @Itens = (SELECT x.ID_PARCELA AS idParcela, x.SALDO AS principal FROM #CbP x ORDER BY x.ID_PARCELA FOR JSON PATH);

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia da baixa';
            INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
                 @Itens = @Itens, @Documento = @DocLinha, @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo,
                 @SomenteConferir = 1, @MovimentoPorParcela = 0;
            SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]'),
                         @Mensagem = CASE WHEN ISNULL(x.SUCESSO, 0) = 0 THEN ISNULL(x.MENSAGEM, N'A baixa foi recusada.')
                                          WHEN ISNULL(x.PENDENTE, 0) = 1 THEN x.MENSAGEM
                                          ELSE N'Pronto para baixar e conciliar.' END
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CbBaixar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @DocLinha, @Observacao = N'Baixada pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0, @MovimentoPorParcela = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #CbBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]')
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Baixada pela conciliação (' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' conta).' ELSE N' contas).' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'O movimento da baixa não bate com a linha do extrato. Nada foi gravado.';
            SET @IdMovimento = NULL;
            GOTO Fim;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 1 THEN N'Conta baixada e linha conciliada.' ELSE CONVERT(NVARCHAR(10), @Qtd) + N' contas baixadas e linha conciliada.' END;

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdMovimentoSaida = @IdMovimento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO, CAST(@Qtd AS INT) AS QTD_PARCELAS,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível baixar pela linha. O erro foi registrado para análise.', @IdMovimentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível baixar pela linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(0 AS INT) AS QTD_PARCELAS,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

PRINT N'Pacote r06 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
