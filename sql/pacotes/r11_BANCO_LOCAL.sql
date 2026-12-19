/*******************************************************************************
  Pacote      : R11 - importacao do OFX prefere a conta corrente quando a aplicacao tem o mesmo numero (BANCO_Extrato_Importar v1.3, BANCO_OFX_PREFERE_CORRENTE); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes do P44 e r18 ja rodados (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R11_Homologacao_OFX_Conta_Preferida.sql e 04i1_Homologacao_Importar_OFX.sql.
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
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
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
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Importar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Importa um extrato OFX já lido pelo programa (etapa 04i1,
                desenho aprovado em 30/11/2026). O programa lê o arquivo,
                calcula o hash SHA-256 e manda o cabeçalho e as linhas em
                JSON: [{fitid, data, valor, tipo, documento, historico}].
                Grava BANCO.Extrato_Arquivo e as linhas novas em
                BANCO.Extrato_Linha (situação PENDENTE). Tudo-ou-nada.
                Conta: pela BANCO.fn_BANCO_Conta_Identificar (banco/agência/
                conta de dentro do arquivo); @IdConta = conta escolhida pelo
                usuário quando o sistema não achou ou achou mais de uma.
                FITID: vazio vira "SEM_ID-aaaammdd-valor"; repetido dentro
                do mesmo arquivo ganha "#2", "#3"... (cada linha do arquivo
                é um lançamento do banco); já importado por outro arquivo da
                mesma conta (períodos que se cruzam) é pulado.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  arquivo já importado (hash); conta não achada ou
                            achada mais de uma (CONTAS traz as candidatas);
                            conta inativa, na lixeira ou sem banco; todas as
                            linhas já importadas;
                  AVISO     linhas já importadas puladas (LINHAS_REPETIDAS);
                            linhas antes do saldo inicial da conta, que
                            entram IGNORADAS (ANTES_SALDO_INICIAL); conta
                            marcada para não conciliar (CONTA_NAO_CONCILIA);
                            conta escolhida diferente da do arquivo
                            (CONTA_DIFERENTE).
                Saldo: devolve o saldo do banco (LEDGERBAL) e o do sistema na
                mesma data (BANCO.fn_BANCO_Conta_Saldo), só para conferência
                (diferença antes de conciliar é normal).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Arquivo).
                Permissão: IMPORTAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_CONTA,
                CONTA_DESCRICAO, QTD_LINHAS, QTD_NOVAS, QTD_REPETIDAS,
                QTD_ANTES_SALDO, SALDO_BANCO, DT_SALDO, SALDO_SISTEMA,
                PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo), CONTAS (JSON: idConta, descricao),
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2a: com BANCO_CONCILIA_AUTOMATICA = S, as
                        linhas novas passam pela conciliação automática na
                        mesma transação (BANCO_Conciliacao_Auto_Aplicar:
                        só o par único dos dois lados); trava por conta
                        (sp_getapplock); devolve também QTD_CONCILIADAS,
                        QTD_SUGESTOES e QTD_SEM_PAR.
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R11 (Renata): conta de aplicação com o mesmo número da
                        corrente. Com BANCO_OFX_PREFERE_CORRENTE = S, quando
                        mais de uma conta confere, o sistema fica com a que
                        tem "Concilia pelo extrato" e, entre elas, a corrente
                        (depois poupança, depois aplicação), se só uma ficar
                        na frente. Conta escolhida que não é a preferida e
                        confere igual com o arquivo: aviso CONTA_PREFERIDA.

  Homologação (LOCAL): ver sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Importar]
    @IdUsuario          INT,
    @NomeArquivo        NVARCHAR(260)   = NULL,
    @Hash               VARCHAR(64)     = NULL,
    @Origem             VARCHAR(10)     = 'ENVIO',
    @BancoOfx           VARCHAR(10)     = NULL,
    @AgenciaOfx         VARCHAR(20)     = NULL,
    @ContaOfx           VARCHAR(30)     = NULL,
    @DtInicio           DATE            = NULL,
    @DtFim              DATE            = NULL,
    @SaldoFinal         DECIMAL(18,2)   = NULL,
    @DtSaldoFinal       DATE            = NULL,
    @Linhas             NVARCHAR(MAX)   = NULL,
    @IdConta            INT             = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Importar]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso       BIT           = 0;
    DECLARE @Mensagem      NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @Avisos        NVARCHAR(MAX) = N'[]';
    DECLARE @Contas        NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente      BIT = 0;
    DECLARE @Id            BIGINT;
    DECLARE @IdContaUsada  INT;
    DECLARE @Descricao     NVARCHAR(60)  = N'';
    DECLARE @Concilia      BIT;
    DECLARE @DtSaldoIni    DATE;
    DECLARE @TemBanco      BIT;
    DECLARE @Ativa         BIT;
    DECLARE @QtdLinhas     INT = 0;
    DECLARE @QtdNovas      INT = 0;
    DECLARE @QtdRepetidas  INT = 0;
    DECLARE @QtdAntes      INT = 0;
    DECLARE @SaldoSistema  DECIMAL(18,2);
    DECLARE @TemSaldo      BIT;
    DECLARE @Prioridade    TINYINT;
    DECLARE @QtdCand       INT;
    DECLARE @PrefereCorr   BIT;
    DECLARE @OrdemMin      TINYINT;
    DECLARE @Preferida     NVARCHAR(60);
    DECLARE @DadosArquivo  NVARCHAR(200);
    DECLARE @Quando        NVARCHAR(200);
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes  INT = 0;
    DECLARE @QtdSemPar     INT = 0;
    DECLARE @Trava         INT;
    DECLARE @NomeTrava     NVARCHAR(255);

    CREATE TABLE #L (SEQ INT IDENTITY(1,1) PRIMARY KEY, FITID VARCHAR(100) NOT NULL, DT DATE NULL, VALOR DECIMAL(18,2) NULL,
                     TIPO_OFX VARCHAR(20) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(255) NOT NULL,
                     REPETIDA BIT NOT NULL DEFAULT (0), ANTES BIT NOT NULL DEFAULT (0));
    CREATE TABLE #Cand (ID_CONTA INT NOT NULL PRIMARY KEY, DESCRICAO NVARCHAR(60) NOT NULL, PRIORIDADE TINYINT NOT NULL, ORDEM TINYINT NOT NULL DEFAULT (0));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @NomeArquivo       = LTRIM(RTRIM(ISNULL(@NomeArquivo, N'')));
        SET @Hash              = LOWER(LTRIM(RTRIM(ISNULL(@Hash, ''))));
        SET @Origem            = CASE WHEN UPPER(ISNULL(@Origem, '')) = 'PASTA' THEN 'PASTA' ELSE 'ENVIO' END;
        SET @BancoOfx          = LTRIM(RTRIM(ISNULL(@BancoOfx, '')));
        SET @AgenciaOfx        = LTRIM(RTRIM(ISNULL(@AgenciaOfx, '')));
        SET @ContaOfx          = LTRIM(RTRIM(ISNULL(@ContaOfx, '')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @DadosArquivo      = N'banco ' + CASE WHEN @BancoOfx = '' THEN N'(vazio)' ELSE CONVERT(NVARCHAR(10), @BancoOfx) END
                                 + N', agência ' + CASE WHEN @AgenciaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(20), @AgenciaOfx) END
                                 + N', conta ' + CASE WHEN @ContaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(30), @ContaOfx) END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar extratos.';
        IF @Mensagem = N'' AND (@NomeArquivo = N'' OR LEN(@Hash) <> 64)
            SET @Mensagem = N'Arquivo inválido (sem nome ou sem a identificação do conteúdo).';
        IF @Mensagem = N'' AND ISJSON(ISNULL(@Linhas, N'')) = 0
            SET @Mensagem = N'Não foi possível ler os lançamentos do arquivo.';
        IF @Mensagem <> N'' GOTO Fim;

        ---------------------------------------------------------------------
        -- Linhas do arquivo
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Leitura das linhas';
        INSERT INTO #L (FITID, DT, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO)
        SELECT LEFT(LTRIM(RTRIM(ISNULL(j.fitid, ''))), 90), TRY_CONVERT(DATE, j.data, 23), TRY_CONVERT(DECIMAL(18,2), j.valor),
               LEFT(UPPER(LTRIM(RTRIM(ISNULL(j.tipo, '')))), 20), LEFT(LTRIM(RTRIM(ISNULL(j.documento, N''))), 40),
               LEFT(LTRIM(RTRIM(ISNULL(j.historico, N''))), 255)
        FROM OPENJSON(@Linhas) WITH (fitid VARCHAR(200) '$.fitid', data VARCHAR(30) '$.data', valor VARCHAR(40) '$.valor',
                                     tipo VARCHAR(40) '$.tipo', documento NVARCHAR(100) '$.documento', historico NVARCHAR(400) '$.historico') j;
        SET @QtdLinhas = @@ROWCOUNT;

        IF @QtdLinhas = 0
            SET @Mensagem = N'O arquivo não tem lançamentos (mês sem movimento não gera extrato; nada a importar).';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #L WHERE DT IS NULL OR VALOR IS NULL)
            SET @Mensagem = N'O arquivo tem lançamento sem data ou sem valor válido. Confira se é um extrato OFX do banco.';
        IF @Mensagem <> N'' GOTO Fim;

        -- FITID vazio: identificação montada pela data e valor; repetido no mesmo arquivo ganha #2, #3...
        UPDATE #L SET FITID = 'SEM_ID-' + CONVERT(VARCHAR(8), DT, 112) + '-' + CONVERT(VARCHAR(30), VALOR) WHERE FITID = '';
        WITH r AS (SELECT FITID, ROW_NUMBER() OVER (PARTITION BY FITID ORDER BY SEQ) AS RN FROM #L)
        UPDATE r SET FITID = FITID + '#' + CONVERT(VARCHAR(10), RN) WHERE RN > 1;

        IF @DtInicio IS NULL SELECT @DtInicio = MIN(DT) FROM #L;
        IF @DtFim    IS NULL SELECT @DtFim    = MAX(DT) FROM #L;

        ---------------------------------------------------------------------
        -- Arquivo repetido e conta
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Conta';
        SELECT TOP 1 @Quando = N'Este arquivo já foi importado em ' + CONVERT(NVARCHAR(10), a.DT_CRIACAO, 103) + N' por '
                               + a.USUARIO_CRIACAO + N' (conta ' + c.DESCRICAO + N').'
        FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = a.ID_CONTA
        WHERE a.HASH_SHA256 = @Hash
        ORDER BY a.ID_EXTRATO_ARQUIVO;
        IF @Quando IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM) VALUES ('ARQUIVO_REPETIDO', 'BLOQUEIO', @Quando);

        -- ORDEM (R11): 0 = concilia pelo extrato e corrente ... 12 = não concilia e aplicação
        INSERT INTO #Cand (ID_CONTA, DESCRICAO, PRIORIDADE, ORDEM)
        SELECT f.ID_CONTA, f.DESCRICAO, MIN(f.PRIORIDADE),
               MIN(CASE WHEN f.CONCILIA = 1 THEN 0 ELSE 10 END
                   + CASE f.TIPO WHEN 'CORRENTE' THEN 0 WHEN 'POUPANCA' THEN 1 ELSE 2 END)
        FROM BANCO.fn_BANCO_Conta_Identificar(@BancoOfx, @AgenciaOfx, @ContaOfx) f
        GROUP BY f.ID_CONTA, f.DESCRICAO;

        SELECT @Prioridade = MIN(PRIORIDADE) FROM #Cand;
        SELECT @QtdCand = COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade;

        -- R11: mais de uma conta confere (aplicação com o número da corrente): fica com a preferida, se for uma só
        SET @PrefereCorr = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_OFX_PREFERE_CORRENTE'), N'S')) = N'S' THEN 1 ELSE 0 END;
        SELECT @OrdemMin = MIN(ORDEM) FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @PrefereCorr = 1 AND ISNULL(@QtdCand, 0) > 1
           AND (SELECT COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin) = 1
        BEGIN
            SELECT @Preferida = DESCRICAO FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin;
            IF @IdConta IS NULL
                SELECT @IdContaUsada = ID_CONTA, @QtdCand = 1 FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin;
            ELSE IF EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta AND PRIORIDADE = @Prioridade AND ORDEM > @OrdemMin)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                SELECT 'CONTA_PREFERIDA', 'AVISO',
                       N'A conta escolhida (' + c.DESCRICAO + N') tem o mesmo número da conta ' + @Preferida
                       + N', que é a usada para o extrato. Confirme que o arquivo é mesmo desta conta.', @IdConta, 'idConta'
                FROM #Cand c WHERE c.ID_CONTA = @IdConta;
        END;
        SET @Contas = ISNULL((SELECT c.ID_CONTA AS idConta, c.DESCRICAO AS descricao FROM #Cand c ORDER BY c.PRIORIDADE, c.DESCRICAO FOR JSON PATH), N'[]');

        IF @IdConta IS NULL AND @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 1
            SELECT @IdContaUsada = ID_CONTA FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @IdConta IS NOT NULL
            SET @IdContaUsada = @IdConta;

        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_NAO_ENCONTRADA', 'BLOQUEIO',
                    N'Nenhuma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Confira o cadastro da conta ou escolha a conta.', 'idConta');
        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_AMBIGUA', 'BLOQUEIO',
                    N'Mais de uma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Escolha a conta.', 'idConta');

        IF @IdContaUsada IS NOT NULL
        BEGIN
            SELECT @Descricao = c.DESCRICAO, @Concilia = c.CONCILIA, @DtSaldoIni = c.DT_SALDO_INICIAL,
                   @TemBanco = CAST(CASE WHEN c.ID_BANCO IS NULL THEN 0 ELSE 1 END AS BIT),
                   @Ativa = CAST(CASE WHEN c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END AS BIT)
            FROM BANCO.Conta c
            WHERE c.ID_CONTA = @IdContaUsada;

            IF @Ativa IS NULL
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INVALIDA', 'BLOQUEIO', N'Conta não encontrada.', 'idConta');
            IF @Ativa = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta ' + @Descricao + N' está desativada ou na lixeira.', @IdContaUsada, 'idConta');
            IF @TemBanco = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_SEM_BANCO', 'BLOQUEIO', N'A conta ' + @Descricao + N' não é de banco (caixa ou permuta não têm extrato).', @IdContaUsada, 'idConta');
            IF @IdConta IS NOT NULL AND EXISTS (SELECT 1 FROM #Cand) AND NOT EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_DIFERENTE', 'AVISO',
                        N'O arquivo é de outra conta (' + @DadosArquivo + N'), diferente de ' + @Descricao + N'. Confirme que é a conta certa.', @IdContaUsada, 'idConta');
            IF @Concilia = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
                VALUES ('CONTA_NAO_CONCILIA', 'AVISO',
                        N'A conta ' + @Descricao + N' está marcada para não conciliar. O extrato será importado mesmo assim.', @IdContaUsada);

            -- Linhas já importadas (outro arquivo da mesma conta) e anteriores ao saldo inicial
            UPDATE l SET REPETIDA = 1
            FROM #L l
            WHERE EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID);
            SET @QtdRepetidas = @@ROWCOUNT;

            IF @DtSaldoIni IS NOT NULL
                UPDATE #L SET ANTES = 1 WHERE REPETIDA = 0 AND DT < @DtSaldoIni;
            SELECT @QtdAntes = COUNT(*) FROM #L WHERE ANTES = 1;
            SET @QtdNovas = @QtdLinhas - @QtdRepetidas;

            IF @QtdNovas = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('NADA_NOVO', 'BLOQUEIO', N'Todas as ' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linhas deste arquivo já foram importadas antes (conta ' + @Descricao + N').');
            IF @QtdNovas > 0 AND @QtdRepetidas > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('LINHAS_REPETIDAS', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdRepetidas) + N' das ' + CONVERT(NVARCHAR(10), @QtdLinhas)
                        + N' linhas já foram importadas por outro arquivo da mesma conta e serão puladas.');
            IF @QtdAntes > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('ANTES_SALDO_INICIAL', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdAntes) + N' linhas são anteriores ao saldo inicial da conta ('
                        + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N') e entram como ignoradas.');

            IF @DtSaldoFinal IS NOT NULL
                SELECT @SaldoSistema = CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END
                FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaUsada, @DtSaldoFinal) s;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de importar.' ELSE N'Pronto para importar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaUsada);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está importando ou conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM BANCO.Extrato_Arquivo a WITH (UPDLOCK, HOLDLOCK) WHERE a.HASH_SHA256 = @Hash)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Este arquivo acabou de ser importado por outra pessoa.';
            GOTO Fim;
        END;

        INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256, DT_INICIO, DT_FIM, SALDO_FINAL, QTD_LINHAS,
                                           BANCO_OFX, AGENCIA_OFX, CONTA_OFX, DT_SALDO_FINAL, SALDO_SISTEMA, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdContaUsada, LEFT(@NomeArquivo, 260), @Hash, @DtInicio, @DtFim, @SaldoFinal, 0,
                ISNULL(@BancoOfx, ''), ISNULL(@AgenciaOfx, ''), ISNULL(@ContaOfx, ''), @DtSaldoFinal, @SaldoSistema, @Origem, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO,
                                         SITUACAO, MOTIVO, DT_SITUACAO, USUARIO_SITUACAO, USUARIO_CRIACAO)
        SELECT @Id, @IdContaUsada, l.FITID, l.DT, l.VALOR, ISNULL(l.TIPO_OFX, ''), ISNULL(l.DOCUMENTO, N''), ISNULL(l.HISTORICO, N''),
               CASE WHEN l.ANTES = 1 THEN 'IGNORADA' ELSE 'PENDENTE' END,
               CASE WHEN l.ANTES = 1 THEN N'Anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N').' ELSE N'' END,
               CASE WHEN l.ANTES = 1 THEN SYSDATETIME() END,
               CASE WHEN l.ANTES = 1 THEN @Usuario END,
               @Usuario
        FROM #L l
        WHERE l.REPETIDA = 0
          AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID)
        ORDER BY l.SEQ;
        SET @QtdNovas = @@ROWCOUNT;

        UPDATE BANCO.Extrato_Arquivo SET QTD_LINHAS = @QtdNovas WHERE ID_EXTRATO_ARQUIVO = @Id;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Arquivo', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL = 'AVISO';

        -- conciliação automática das linhas novas (04i2a)
        IF UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' AND @QtdNovas > 0
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdContaUsada, @IdExtratoArquivo = @Id, @Usuario = @Usuario, @Gravar = 1,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Extrato importado: ' + CONVERT(NVARCHAR(10), @QtdNovas) + N' linhas na conta ' + @Descricao + N'.'
                        + CASE WHEN @QtdConciliadas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdConciliadas) + N' conciliadas automaticamente.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Id AS BIGINT) AS ID,
               CAST(@IdContaUsada AS INT) AS ID_CONTA, CAST(ISNULL(@Descricao, N'') AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(@QtdLinhas AS INT) AS QTD_LINHAS, CAST(@QtdNovas AS INT) AS QTD_NOVAS, CAST(@QtdRepetidas AS INT) AS QTD_REPETIDAS,
               CAST(@QtdAntes AS INT) AS QTD_ANTES_SALDO, CAST(@SaldoFinal AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(@DtSaldoFinal AS DATE) AS DT_SALDO,
               CAST(@SaldoSistema AS DECIMAL(18,2)) AS SALDO_SISTEMA, @Pendente AS PENDENTE,
               CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS, CAST(@Contas AS NVARCHAR(MAX)) AS CONTAS,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;

        DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível importar o extrato. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS ID_CONTA, CAST(N'' AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_NOVAS, CAST(0 AS INT) AS QTD_REPETIDAS, CAST(0 AS INT) AS QTD_ANTES_SALDO,
               CAST(NULL AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(NULL AS DATE) AS DT_SALDO, CAST(NULL AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(N'[]' AS NVARCHAR(MAX)) AS CONTAS,
               CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO

PRINT N'Pacote r11 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
