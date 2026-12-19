/*******************************************************************************
  Pacote      : R18 - livro caixa: contrapartida so pela conta padrao da empresa do lancamento (fn_FIN_Livro_Linhas v1.4, FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes do P44 ja rodados (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql e R18_Homologacao_Contrapartida.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Fonte única das linhas do livro caixa contábil (P33b), até
                @DtAte (todo o histórico; quem chama separa saldo anterior e
                período). VALOR positivo = entrada, negativo = saída.
                @Modo (parâmetro FIN_LIVRO_MODO, escolha do Celso 06/12/2026):
                  INTEGRADOS (padrão, como o "Extrato Movimento Contábil" do
                    Access): baixas dos lançamentos COMPLETA (e SO_CONTABIL com
                    @IncluiSoContabil = 1), da empresa DO LANÇAMENTO, só em
                    centro contábil com @SoCentroContabil = 1 (sem centro =
                    entra), em qualquer conta (as "só contábil" nem passam no
                    banco); transferências só do lado das contas "Caixa
                    contábil" (@CaixaContabil = descrição da conta: os antigos
                    créditos e débitos soltos); tarifas bancárias.
                  REAL: tudo o que passou nas contas da empresa (empresa DA
                    CONTA): baixas que geraram movimento (detalhadas: o
                    pagamento em lote vira uma linha por baixa), transferências
                    (as duas pontas), tarifas e ajustes. Soma igual à do
                    BANCO.Movimento (o saldo inicial da conta fica de fora).
                CONTA_SALDO = 0: linha antes do início do saldo (REAL: antes do
                DT_SALDO_INICIAL da conta; INTEGRADOS: antes da abertura em
                FIN.Livro_Abertura da conta, senão da empresa): aparece como
                histórico e não mexe no saldo.
                ESTORNADO = 1: faz parte de um par de estorno (o original e o
                inverso; o par soma zero).
                ORDEM: desempate dentro do dia (baixa, depois movimento).
                Linhas automáticas (só INTEGRADOS, a partir de FIN_LIVRO_AUTO_DESDE;
                vazio = desligadas; P02f3c, respostas da Renata 07/12/2026), na
                conta do banco que pagou, uma por baixa de pagamento:
                  CONTRAPARTIDA (FIN_LIVRO_CONTRAPARTIDA = S): pagamento que
                    entra no livro, feito por conta de banco: entrada do mesmo
                    valor (o livro é o caixa da empresa; o dinheiro saiu do banco).
                  SUPRIMENTO (FIN_LIVRO_SUPRIMENTO = S): pagamento não integrado
                    (sem documento fiscal) feito por conta de banco nas formas de
                    FIN_LIVRO_SUPRIMENTO_FORMAS (cheque, saque com cartão): entrada
                    "Suprimento de caixa" (com o nº do cheque, se houver).
                  Antes da data, valem os lançamentos manuais da migração (os
                  créditos e débitos soltos = transferências do "Caixa contábil").
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
    v1.1 (08/12/2026) - P02f3c: linhas automáticas CONTRAPARTIDA e SUPRIMENTO
                        (parâmetros lidos aqui; a assinatura da função não muda);
                        P02f3e: só empresas com CAD.Empresa.LIVRO_CONTABIL = 1.
    v1.3 (12/12/2026) - P02g M2b1: no modo INTEGRADOS, até FIN_LIVRO_MIGRADO_ATE
                        o livro usa as linhas trazidas do Access
                        (FIN.Livro_Linha_Migrada, ORIGEM MIGRACAO) no lugar das
                        linhas do SisCMJ (aprovado pelo Celso em 12/12/2026).
    v1.2 (12/12/2026) - P02g (teste da Renata): a linha de SUPRIMENTO entra no
                        livro da empresa da CONTA do cheque (não da empresa do
                        lançamento) e sem o parceiro.
    v1.4 (19/12/2026) - R18 (Renata): a CONTRAPARTIDA só entra quando o
                        pagamento foi pela conta padrão da empresa do
                        lançamento (CAD.Empresa.ID_CONTA_BANCARIA_PADRAO);
                        por outra conta (ex.: caixa físico de outra empresa)
                        a despesa fica no livro paga pelo caixa. Parâmetro
                        FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S; N = como antes).

  Homologação (LOCAL):
    -- SELECT TOP 50 * FROM FIN.fn_FIN_Livro_Linhas(29, '2026-10-31', 'INTEGRADOS', N'Caixa contábil', 1, 1) ORDER BY DATA DESC;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Linhas]
(
    @IdEmpresa         INT,
    @DtAte             DATE,
    @Modo              VARCHAR(10),
    @CaixaContabil     NVARCHAR(60),
    @SoCentroContabil  BIT,
    @IncluiSoContabil  BIT
)
RETURNS TABLE
AS
RETURN
    WITH Regras AS
    (
        SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_LIVRO_AUTO_DESDE'))), N''), 23) AS DESDE,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CONTRAPARTIDA'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS CONTRAPARTIDA,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SUPRIMENTO,
               CAST(N',' + REPLACE(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO_FORMAS'), N'CHEQUE,CARTAO')), N' ', N'') + N',' AS NVARCHAR(200)) AS FORMAS,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_LIVRO_CONTRAPARTIDA_TEXTO'), N''), N'Pagamento pelo banco') AS NVARCHAR(100)) AS TEXTO_CONTRAPARTIDA,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO_TEXTO'), N''), N'Suprimento de caixa') AS NVARCHAR(100)) AS TEXTO_SUPRIMENTO,
               TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_LIVRO_MIGRADO_ATE'))), N''), 23) AS MIGRADO_ATE,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SO_PADRAO
    ),
    Base AS
    (
        -- Baixas (os dois modos)
        SELECT CASE WHEN @Modo = 'REAL' THEN k.ID_EMPRESA ELSE l.ID_EMPRESA END AS ID_EMPRESA,
               b.ID_CONTA,
               b.DT_PAGAMENTO                                               AS DATA,
               CAST('BAIXA' AS VARCHAR(15))                                 AS ORIGEM,
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT)                                         AS ID_TRANSFERENCIA,
               b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1))                                      AS TIPO_LANCAMENTO,
               l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(l.DOCUMENTO, N''), ISNULL(m.DOCUMENTO, N'')) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(ISNULL(l.HISTORICO, N'') AS NVARCHAR(400))              AS HISTORICO,
               CAST(CASE WHEN l.TIPO = 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END AS DECIMAL(18,2)) AS VALOR,
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT)                          AS ESTORNADO,
               CAST(l.INTEGRACAO AS VARCHAR(12))                            AS INTEGRACAO,
               CAST(NULL AS INT)                                            AS ID_CONTA_OUTRA,
               b.ID_LOTE,
               CAST(1 AS TINYINT)                                           AS ORDEM,
               b.ID_BAIXA                                                   AS ID_ORDEM
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE b.DT_PAGAMENTO <= @DtAte
          AND (   (@Modo = 'REAL' AND b.ID_MOVIMENTO IS NOT NULL AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa))
               OR (@Modo <> 'REAL'
                   AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)))

        UNION ALL

        -- Linhas automáticas (P02f3c): contrapartida e suprimento de caixa
        -- v1.2 (P02g): suprimento vai para a empresa da conta do cheque, sem parceiro
        SELECT CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN ISNULL(k.ID_EMPRESA, l.ID_EMPRESA) ELSE l.ID_EMPRESA END,
               b.ID_CONTA, b.DT_PAGAMENTO,
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN 'SUPRIMENTO' ELSE 'CONTRAPARTIDA' END AS VARCHAR(15)),
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT), b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1)),
               CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN CAST(NULL AS INT) ELSE l.ID_PESSOA END,
               l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(m.DOCUMENTO, N''), ISNULL(l.DOCUMENTO, N'')) AS NVARCHAR(40)),
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA'
                         THEN r.TEXTO_SUPRIMENTO + N' – ' + k.DESCRICAO
                              + CASE WHEN b.FORMA = 'CHEQUE' AND ISNULL(m.DOCUMENTO, N'') <> N'' THEN N' – cheque nº ' + m.DOCUMENTO ELSE N'' END
                         ELSE r.TEXTO_CONTRAPARTIDA + N' – ' + k.DESCRICAO END AS NVARCHAR(400)),
               CAST(b.VALOR_LIQUIDO AS DECIMAL(18,2)),
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT),
               CAST(l.INTEGRACAO AS VARCHAR(12)),
               CAST(NULL AS INT),
               b.ID_LOTE,
               CAST(3 AS TINYINT),
               b.ID_BAIXA
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Regras r
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Empresa ep      WITH (NOLOCK) ON ep.ID_EMPRESA = l.ID_EMPRESA
        WHERE @Modo <> 'REAL'
          AND r.DESDE IS NOT NULL
          AND b.DT_PAGAMENTO >= r.DESDE
          AND b.DT_PAGAMENTO <= @DtAte
          AND l.TIPO = 'P'
          AND k.TIPO IN ('CORRENTE', 'POUPANCA', 'APLICACAO')
          AND (@IdEmpresa IS NULL
               OR (l.INTEGRACAO <> 'NENHUMA' AND l.ID_EMPRESA = @IdEmpresa)
               OR (l.INTEGRACAO = 'NENHUMA' AND ISNULL(k.ID_EMPRESA, l.ID_EMPRESA) = @IdEmpresa))
          AND (   (r.CONTRAPARTIDA = 1
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)
                   -- v1.4 (R18): só pela conta padrão da empresa do lançamento
                   AND (r.SO_PADRAO = 0 OR b.ID_CONTA = ep.ID_CONTA_BANCARIA_PADRAO))
               OR (r.SUPRIMENTO = 1
                   AND l.INTEGRACAO = 'NENHUMA'
                   AND CHARINDEX(N',' + b.FORMA + N',', r.FORMAS) > 0))

        UNION ALL

        -- v1.3 (P02g M2b1): linhas do livro trazidas do Access até FIN_LIVRO_MIGRADO_ATE
        SELECT g.ID_EMPRESA, g.ID_CONTA, g.DATA,
               CAST('MIGRACAO' AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               CAST(CASE WHEN g.VALOR < 0 THEN 'P' ELSE 'R' END AS CHAR(1)),
               g.ID_PESSOA, g.ID_PLANO_CONTA, g.ID_CENTRO_CUSTO,
               CAST(g.DOCUMENTO AS NVARCHAR(40)),
               CAST(g.HISTORICO_PADRAO + N' – ' + g.COMPLEMENTO AS NVARCHAR(400)),
               g.VALOR,
               CAST(0 AS BIT),
               CAST(g.INTEGRACAO AS VARCHAR(12)),
               CAST(NULL AS INT),
               CAST(NULL AS BIGINT),
               CAST(1 AS TINYINT),
               g.ID_LINHA
        FROM FIN.Livro_Linha_Migrada g WITH (NOLOCK)
        CROSS JOIN Regras r
        WHERE @Modo <> 'REAL'
          AND r.MIGRADO_ATE IS NOT NULL
          AND g.DATA <= r.MIGRADO_ATE
          AND g.DATA <= @DtAte
          AND (@IdEmpresa IS NULL OR g.ID_EMPRESA = @IdEmpresa)
          AND (g.INTEGRACAO = 'COMPLETA' OR ISNULL(@IncluiSoContabil, 1) = 1)

        UNION ALL

        -- Movimentos que não são baixa
        SELECT k.ID_EMPRESA, m.ID_CONTA, m.DT_MOVIMENTO,
               CAST(m.TIPO AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               m.ID_TRANSFERENCIA, m.ID_MOVIMENTO,
               CAST('' AS CHAR(1)),
               CAST(NULL AS INT), CAST(NULL AS INT), CAST(NULL AS INT),
               CAST(ISNULL(m.DOCUMENTO, N'') AS NVARCHAR(40)),
               CAST(ISNULL(m.HISTORICO, N'') AS NVARCHAR(400)),
               m.VALOR,
               CAST(CASE WHEN m.SITUACAO = 'ESTORNADO' THEN 1 ELSE 0 END AS BIT),
               CAST('' AS VARCHAR(12)),
               CASE WHEN t.ID_CONTA_ORIGEM = m.ID_CONTA THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END,
               m.ID_LOTE,
               CAST(2 AS TINYINT),
               m.ID_MOVIMENTO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = m.ID_CONTA
        LEFT  JOIN FIN.Transferencia t WITH (NOLOCK) ON t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA
        WHERE m.DT_MOVIMENTO <= @DtAte
          AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
          AND (   (@Modo = 'REAL' AND m.TIPO IN ('TRANSFERENCIA', 'TARIFA', 'AJUSTE'))
               OR (@Modo <> 'REAL' AND (m.TIPO = 'TARIFA'
                                        OR (m.TIPO = 'TRANSFERENCIA' AND k.DESCRICAO = ISNULL(@CaixaContabil, N'')))))
    )
    SELECT x.ID_EMPRESA, x.ID_CONTA, x.DATA, x.ORIGEM, x.ID_BAIXA, x.ID_LANCAMENTO, x.ID_PARCELA, x.ID_TRANSFERENCIA,
           x.ID_MOVIMENTO, x.TIPO_LANCAMENTO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.DOCUMENTO, x.HISTORICO,
           x.VALOR, x.ESTORNADO, x.INTEGRACAO, x.ID_CONTA_OUTRA, x.ID_LOTE, x.ORDEM, x.ID_ORDEM,
           CAST(CASE WHEN @Modo = 'REAL'
                     THEN CASE WHEN k.DT_SALDO_INICIAL IS NULL OR x.DATA >= k.DT_SALDO_INICIAL THEN 1 ELSE 0 END
                     ELSE CASE WHEN ab.DT_ABERTURA IS NULL OR x.DATA >= ab.DT_ABERTURA THEN 1 ELSE 0 END
                END AS BIT) AS CONTA_SALDO
    FROM Base x
    CROSS JOIN Regras rg
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = x.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = x.ID_CONTA
    OUTER APPLY (SELECT TOP 1 a.DT_ABERTURA
                 FROM FIN.Livro_Abertura a WITH (NOLOCK)
                 WHERE a.ID_EMPRESA = x.ID_EMPRESA AND (a.ID_CONTA = x.ID_CONTA OR a.ID_CONTA IS NULL)
                 ORDER BY CASE WHEN a.ID_CONTA IS NULL THEN 1 ELSE 0 END) ab
    -- v1.3: no período migrado (até FIN_LIVRO_MIGRADO_ATE) valem só as linhas do Access
    WHERE NOT (@Modo <> 'REAL' AND rg.MIGRADO_ATE IS NOT NULL AND x.ORIGEM <> 'MIGRACAO' AND x.DATA <= rg.MIGRADO_ATE);
GO

PRINT N'Pacote r18 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
