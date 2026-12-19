/*******************************************************************************
  Pacote      : BA-a - baixa automatica na conciliacao: Extrato_Linha v1.3 (BAIXA_AUTO), fn_BANCO_Baixa_Auto_Candidatas, BANCO_Conciliacao_Baixa_Auto, BANCO_CONCILIA_BAIXA_AUTO*; banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes r05a a r10a ja rodados (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql, R06_Homologacao_Baixar_Pela_Linha.sql e 04i2_Homologacao_Conciliacao.sql.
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
    v3.9 (19/12/2026) - R10 (Renata): FIN_APLIC_PLANO_RENDIMENTO (20.4.01),
                        FIN_APLIC_PLANO_IRRF (14.1.11) e FIN_APLIC_INTEGRACAO
                        (NENHUMA).
    v4.0 (19/12/2026) - BA-a (baixa automática na conciliação):
                        BANCO_CONCILIA_BAIXA_AUTO (S), BANCO_CONCILIA_BAIXA_AUTO_DIAS
                        (5) e BANCO_CONCILIA_BAIXA_AUTO_TIPOS (R).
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
        ('BANCO_CONCILIA_BAIXA_AUTO', N'S', 'SN',
         N'Conciliação, baixa automática: S = ao importar o OFX, o sistema separa as linhas que têm uma única conta em aberto com o mesmo valor, da mesma empresa e com vencimento próximo, para baixar com um clique (sempre com prévia); N = não separa.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', N'5', 'INTEIRO',
         N'Conciliação, baixa automática: diferença máxima de dias entre a data da linha do extrato e o vencimento da conta em aberto.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', N'R', 'TEXTO',
         N'Conciliação, baixa automática: tipos de conta que entram, separados por vírgula (R = a receber; P = a pagar).', 1, N''),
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
        ('FIN_APLIC_PLANO_RENDIMENTO', N'20.4.01', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do rendimento (receita) lançado em cada resgate.', 1, N''),
        ('FIN_APLIC_PLANO_IRRF', N'14.1.11', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do IR retido pelo banco no resgate ("IRRF sobre aplicações financeiras").', 1, N''),
        ('FIN_APLIC_INTEGRACAO', N'NENHUMA', 'TEXTO',
         N'Aplicações financeiras: integração contábil do rendimento e do IR lançados no resgate (NENHUMA = controle só para o imposto, fora do livro caixa).', 1, N'COMPLETA;SO_CONTABIL;NENHUMA'),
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
-- Arquivo: sql/objetos/BANCO/BANCO.Extrato_Linha.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Linha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Linhas do extrato OFX. FITID (identificador do banco) é único
                por conta. VALOR: positivo entrou, negativo saiu. SITUACAO: PENDENTE
                (sem par no sistema), CONCILIADA (ligada a um BANCO.Movimento) ou
                IGNORADA (decisão do usuário).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: MOTIVO, DT_SITUACAO e USUARIO_SITUACAO
                        (quem e por que conciliou, desfez ou ignorou; a
                        tabela não tem trigger de auditoria porque as
                        linhas vêm do arquivo do banco). Linha anterior ao
                        saldo inicial da conta já entra IGNORADA, com o
                        motivo.
    v1.2 (19/12/2026) - R05 parte 2 (Renata, M6): ID_LINHA_PRINCIPAL. Várias
                        linhas do extrato conciliadas com um movimento só
                        (ex.: pagamento em lote antigo, uma saída pelo total
                        no sistema e uma linha por pagamento no banco): os
                        movimentos ficam ligados à linha principal; as outras
                        linhas do grupo apontam para ela.
    v1.3 (19/12/2026) - BA-a (baixa automática na conciliação): BAIXA_AUTO
                        = 1 na linha conciliada pela baixa automática (lista
                        das baixas automáticas e estorno).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Linha]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Linha]
    (
        ID_EXTRATO_LINHA    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EXTRATO_ARQUIVO  BIGINT         NOT NULL,
        ID_CONTA            INT            NOT NULL,
        FITID               VARCHAR(100)   NOT NULL,
        DT_LANCAMENTO       DATE           NOT NULL,
        VALOR               DECIMAL(18,2)  NOT NULL,
        TIPO_OFX            VARCHAR(20)    NOT NULL CONSTRAINT DF_Extrato_Linha_TIPO_OFX  DEFAULT (''),
        DOCUMENTO           NVARCHAR(40)   NOT NULL CONSTRAINT DF_Extrato_Linha_DOCUMENTO DEFAULT (N''),
        HISTORICO           NVARCHAR(255)  NOT NULL CONSTRAINT DF_Extrato_Linha_HISTORICO DEFAULT (N''),
        SITUACAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Extrato_Linha_SITUACAO  DEFAULT ('PENDENTE'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Linha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Linha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Linha          PRIMARY KEY CLUSTERED (ID_EXTRATO_LINHA),
        CONSTRAINT UQ_Extrato_Linha_FITID    UNIQUE (ID_CONTA, FITID),
        CONSTRAINT FK_Extrato_Linha_Arquivo  FOREIGN KEY (ID_EXTRATO_ARQUIVO) REFERENCES [BANCO].[Extrato_Arquivo] (ID_EXTRATO_ARQUIVO),
        CONSTRAINT FK_Extrato_Linha_Conta    FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Extrato_Linha_SITUACAO CHECK (SITUACAO IN ('PENDENTE', 'CONCILIADA', 'IGNORADA'))
    );
    CREATE INDEX IX_Extrato_Linha_CONTA_DATA ON [BANCO].[Extrato_Linha] (ID_CONTA, DT_LANCAMENTO, SITUACAO);
END;
GO

-- v1.1 (04i1): decisão sobre a linha
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'MOTIVO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD MOTIVO NVARCHAR(400) NOT NULL CONSTRAINT DF_Extrato_Linha_MOTIVO DEFAULT (N'');
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'DT_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD DT_SITUACAO DATETIME2(0) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'USUARIO_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD USUARIO_SITUACAO NVARCHAR(100) NULL;
GO

-- v1.2 (R05 parte 2): grupo de linhas conciliadas juntas
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'ID_LINHA_PRINCIPAL') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD ID_LINHA_PRINCIPAL BIGINT NULL
        CONSTRAINT FK_Extrato_Linha_Principal FOREIGN KEY REFERENCES [BANCO].[Extrato_Linha] (ID_EXTRATO_LINHA);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Extrato_Linha_PRINCIPAL' AND object_id = OBJECT_ID(N'BANCO.Extrato_Linha'))
    CREATE INDEX IX_Extrato_Linha_PRINCIPAL ON [BANCO].[Extrato_Linha] (ID_LINHA_PRINCIPAL) WHERE ID_LINHA_PRINCIPAL IS NOT NULL;
GO

-- v1.3 (BA-a): linha conciliada pela baixa automática
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'BAIXA_AUTO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD BAIXA_AUTO BIT NOT NULL CONSTRAINT DF_Extrato_Linha_BAIXA_AUTO DEFAULT (0);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Baixa_Auto_Candidatas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Baixa_Auto_Candidatas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Pares para a baixa automática na conciliação (BA-a, pedido
                da Renata, decisão do Celso de 19/12/2026). Fonte única: a
                prévia da importação, o botão da tela e a gravação usam esta
                função. Linha do extrato PENDENTE da conta, não anterior ao saldo inicial,
                fora de grupo (ID_LINHA_PRINCIPAL), e conta em aberto da
                BANCO.fn_BANCO_Linha_Parcelas (fonte única das contas que uma
                linha pode baixar) com:
                  - tipo em @Tipos (R, P; lista separada por vírgula);
                  - saldo IGUAL ao valor da linha;
                  - MESMA empresa da conta do banco;
                  - vencimento até @Dias dias da data da linha.
                Só o PAR ÚNICO DOS DOIS LADOS: a linha tem uma só conta assim
                e essa conta só serve para essa linha (nunca com duas
                candidatas; a conta é comparada com todas as linhas
                pendentes da conta, e só no fim fica o arquivo
                @IdExtratoArquivo, se vier). Linha que já casa com movimento do sistema
                (BANCO.fn_BANCO_Conciliacao_Candidatos, tolerância
                BANCO_CONCILIA_DIAS_TOLERANCIA) fica fora: a baixa já foi
                feita e só falta conciliar.
                Em linha (inline). Não confere parâmetro nem permissão (quem
                chama confere).
  Changelog:
    v1.0 (19/12/2026) - Criação (BA-a).
  Homologação (LOCAL): ver sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Baixa_Auto_Candidatas]
    (@IdConta INT, @IdExtratoArquivo BIGINT, @Dias INT, @Tipos VARCHAR(20), @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Par AS
    (
        SELECT x.ID_EXTRATO_LINHA, x.ID_EXTRATO_ARQUIVO, x.DT_LANCAMENTO, x.VALOR, x.HISTORICO AS HISTORICO_LINHA, x.DOCUMENTO AS DOCUMENTO_LINHA,
               p.ID_PARCELA, p.ID_LANCAMENTO, p.TIPO, p.ID_EMPRESA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO,
               p.DOCUMENTO, p.HISTORICO, p.ID_PESSOA, p.DIAS
        FROM BANCO.Extrato_Linha x WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = x.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Parcelas(x.ID_EXTRATO_LINHA, ISNULL(@Dias, 5)) p
        WHERE x.ID_CONTA = @IdConta
          AND x.SITUACAO = 'PENDENTE'
          AND x.ID_LINHA_PRINCIPAL IS NULL
          AND (c.DT_SALDO_INICIAL IS NULL OR x.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND p.VALOR_IGUAL = 1 AND p.MESMA_EMPRESA = 1
          AND p.TIPO IN (SELECT LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(UPPER(ISNULL(@Tipos, 'R')), ',') s)
          AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, ISNULL(@Tolerancia, 3)) k
                          WHERE k.ID_EXTRATO_LINHA = x.ID_EXTRATO_LINHA)
    ),
    Cont AS
    (
        SELECT pr.*, COUNT(*) OVER (PARTITION BY pr.ID_EXTRATO_LINHA) AS QTD_LINHA,
                     COUNT(*) OVER (PARTITION BY pr.ID_PARCELA) AS QTD_PARCELA
        FROM Par pr
    )
    SELECT ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, HISTORICO_LINHA, DOCUMENTO_LINHA,
           ID_PARCELA, ID_LANCAMENTO, TIPO, ID_EMPRESA, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, SALDO,
           DOCUMENTO, HISTORICO, ID_PESSOA, DIAS
    FROM Cont
    WHERE QTD_LINHA = 1 AND QTD_PARCELA = 1
      AND (@IdExtratoArquivo IS NULL OR ID_EXTRATO_ARQUIVO = @IdExtratoArquivo);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Baixa_Auto.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixa_Auto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Baixa automática na conciliação (BA-a; pedido da Renata,
                decisão do Celso de 19/12/2026). Linhas do extrato que têm
                uma única conta em aberto com o mesmo valor, da mesma empresa
                e com vencimento próximo (BANCO.fn_BANCO_Baixa_Auto_Candidatas,
                fonte única) são baixadas e conciliadas pela
                BANCO_Conciliacao_Baixar, com as regras dela e da baixa.
                Parâmetros: BANCO_CONCILIA_BAIXA_AUTO (liga/desliga),
                BANCO_CONCILIA_BAIXA_AUTO_DIAS, BANCO_CONCILIA_BAIXA_AUTO_TIPOS
                (no início só R) e BANCO_CONCILIA_DIAS_TOLERANCIA.
                @SomenteConferir = 1 (padrão): só a prévia. Cada par passa pela
                prévia da BANCO_Conciliacao_Baixar; par com aviso (ex.: juros
                do atraso calculados e não pagos, recebido antes da emissão)
                ou recusa fica FORA da baixa automática, com o motivo, para a
                pessoa baixar pela linha (nada é confirmado por ela).
                @SomenteConferir = 0: grava as linhas aptas (todas, ou só as
                de @Linhas, ids separados por vírgula: o que a Renata
                confirmou). Cada linha é uma unidade própria (fila isolada,
                regra 13): baixa + conciliação + BAIXA_AUTO = 1 numa
                transação; se uma falhar, desfaz só ela e segue.
                @IdExtratoArquivo: só as linhas desse arquivo (prévia da
                importação).
                Permissão: ALTERAR em BANCO_CONCILIACAO (e BAIXAR em Contas a
                receber/pagar, conferida pela baixa).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_APTAS, QTD_FORA,
                QTD_BAIXADAS, ITENS (JSON por linha: idExtratoLinha, data,
                valor, historicoLinha, idParcela, idLancamento, tipo,
                parceiro, parcela, vencimento, saldo, documento, historico,
                dias, apta, baixada, motivo, idMovimento).
                Usa INSERT ... EXEC por dentro (pela BANCO_Conciliacao_Baixar):
                quem chama de outra procedure ou de teste usa @SemResultado = 1
                e as saídas (@ItensSaida), nunca INSERT ... EXEC.
  Changelog:
    v1.0 (19/12/2026) - Criação (BA-a).
  Homologação (LOCAL): ver sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixa_Auto]
    @IdUsuario           INT,
    @IdConta             INT,
    @IdExtratoArquivo    BIGINT          = NULL,
    @Linhas              NVARCHAR(MAX)   = NULL,
    @SomenteConferir     BIT             = 1,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @QtdAptasSaida       INT             = NULL OUTPUT,
    @QtdBaixadasSaida    INT             = NULL OUTPUT,
    @ItensSaida          NVARCHAR(MAX)   = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixa_Auto]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Ligado       BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_AUTO'), N'N')) = N'S' THEN 1 ELSE 0 END;
    DECLARE @Dias         INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_BAIXA_AUTO_DIAS'), 5);
    DECLARE @Tipos        VARCHAR(20) = LEFT(UPPER(REPLACE(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_AUTO_TIPOS'), N'R'), N' ', N'')), 20);
    DECLARE @Tolerancia   INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @Ordem        INT = 0;
    DECLARE @IdLinha      BIGINT;
    DECLARE @Parcela      NVARCHAR(20);
    DECLARE @Ok           BIT;
    DECLARE @Pend         BIT;
    DECLARE @Msg          NVARCHAR(400);
    DECLARE @Mov          BIGINT;
    DECLARE @Itens        NVARCHAR(MAX) = N'[]';
    DECLARE @QtdAptas     INT = 0;
    DECLARE @QtdFora      INT = 0;
    DECLARE @QtdBaixadas  INT = 0;

    DROP TABLE IF EXISTS #BaC;
    CREATE TABLE #BaC (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE, DT_LANCAMENTO DATE NOT NULL,
                       VALOR DECIMAL(18,2) NOT NULL, HISTORICO_LINHA NVARCHAR(255) NOT NULL, ID_PARCELA BIGINT NOT NULL,
                       ID_LANCAMENTO BIGINT NOT NULL, TIPO CHAR(1) NOT NULL, PARCEIRO NVARCHAR(150) NOT NULL, PARCELA NVARCHAR(12) NOT NULL,
                       DT_VENCIMENTO DATE NOT NULL, SALDO DECIMAL(18,2) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(200) NOT NULL,
                       DIAS INT NOT NULL, ESCOLHIDA BIT NOT NULL DEFAULT (1), APTA BIT NOT NULL DEFAULT (0), BAIXADA BIT NOT NULL DEFAULT (0),
                       MOTIVO NVARCHAR(400) NOT NULL DEFAULT (N''), ID_MOVIMENTO BIGINT NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND @Ligado = 0
            SET @Mensagem = N'A baixa automática na conciliação está desligada (parâmetro BANCO_CONCILIA_BAIXA_AUTO).';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WITH (NOLOCK) WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @EtapaAtual = 'Candidatas';
        INSERT INTO #BaC (ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, HISTORICO_LINHA, ID_PARCELA, ID_LANCAMENTO, TIPO, PARCEIRO, PARCELA,
                          DT_VENCIMENTO, SALDO, DOCUMENTO, HISTORICO, DIAS)
        SELECT b.ID_EXTRATO_LINHA, b.DT_LANCAMENTO, b.VALOR, ISNULL(b.HISTORICO_LINHA, N''), b.ID_PARCELA, b.ID_LANCAMENTO, b.TIPO,
               ISNULL(LEFT(pe.NOME, 150), N''), CONCAT(b.NUMERO, N'/', b.QTD_PARCELAS), b.DT_VENCIMENTO, b.SALDO,
               ISNULL(LEFT(b.DOCUMENTO, 40), N''), ISNULL(LEFT(b.HISTORICO, 200), N''), ISNULL(b.DIAS, 0)
        FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@IdConta, @IdExtratoArquivo, @Dias, @Tipos, @Tolerancia) b
        LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = b.ID_PESSOA
        ORDER BY b.DT_LANCAMENTO, b.ID_EXTRATO_LINHA;

        IF @SomenteConferir = 0 AND NULLIF(LTRIM(RTRIM(ISNULL(@Linhas, N''))), N'') IS NOT NULL
            UPDATE c SET c.ESCOLHIDA = 0
            FROM #BaC c
            WHERE c.ID_EXTRATO_LINHA NOT IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) FROM STRING_SPLIT(@Linhas, N',') s
                                             WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0);

        ---------------------------------------------------------------------
        -- Prévia de cada par pelas regras da baixa pela linha
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Prévia';
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = c.ORDEM, @IdLinha = c.ID_EXTRATO_LINHA, @Parcela = CONVERT(NVARCHAR(20), c.ID_PARCELA)
            FROM #BaC c WHERE c.ORDEM > @Ordem AND c.ESCOLHIDA = 1 ORDER BY c.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SELECT @Ok = 0, @Pend = 0, @Msg = N'';
            EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @Parcelas = @Parcela,
                 @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;

            UPDATE #BaC
               SET APTA = CASE WHEN ISNULL(@Ok, 0) = 1 AND ISNULL(@Pend, 0) = 0 THEN 1 ELSE 0 END,
                   MOTIVO = CASE WHEN ISNULL(@Ok, 0) = 1 AND ISNULL(@Pend, 0) = 0 THEN N''
                                 ELSE N'Baixe pela linha: ' + ISNULL(NULLIF(@Msg, N''), N'a baixa pede conferência.') END
             WHERE ORDEM = @Ordem;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SET @Sucesso = 1;
            GOTO Totais;
        END;

        ---------------------------------------------------------------------
        -- Gravação: uma linha por vez (fila isolada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @Ordem = 0;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = c.ORDEM, @IdLinha = c.ID_EXTRATO_LINHA, @Parcela = CONVERT(NVARCHAR(20), c.ID_PARCELA)
            FROM #BaC c WHERE c.ORDEM > @Ordem AND c.ESCOLHIDA = 1 AND c.APTA = 1 ORDER BY c.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SELECT @Ok = 0, @Pend = 0, @Msg = N'', @Mov = NULL;
            BEGIN TRY
                IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION BaAuto;

                EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @Parcelas = @Parcela,
                     @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT,
                     @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mov OUTPUT;

                IF ISNULL(@Ok, 0) = 1 AND @Mov IS NOT NULL
                BEGIN
                    UPDATE l
                       SET l.BAIXA_AUTO = 1,
                           l.MOTIVO = N'Baixa automática pela conciliação (1 conta).',
                           l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
                    FROM BANCO.Extrato_Linha l
                    WHERE l.ID_EXTRATO_LINHA = @IdLinha AND l.SITUACAO = 'CONCILIADA' AND l.BAIXA_AUTO = 0;
                    IF @@ROWCOUNT <> 1
                        THROW 50001, N'A linha não ficou conciliada depois da baixa automática.', 1;
                    IF @TranEntrada = 0 COMMIT TRANSACTION;
                    UPDATE #BaC SET BAIXADA = 1, ID_MOVIMENTO = @Mov, MOTIVO = N'' WHERE ORDEM = @Ordem;
                END
                ELSE
                BEGIN
                    IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION BaAuto;
                    UPDATE #BaC SET MOTIVO = N'Não baixada: ' + ISNULL(NULLIF(@Msg, N''), N'a baixa foi recusada.') WHERE ORDEM = @Ordem;
                END;
            END TRY
            BEGIN CATCH
                IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION BaAuto;
                IF XACT_STATE() <> -1
                BEGIN
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, 'Gravação da linha ' + CONVERT(VARCHAR(20), @IdLinha), ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
                    UPDATE #BaC SET MOTIVO = N'Não baixada: erro registrado para análise.' WHERE ORDEM = @Ordem;
                END;
                IF XACT_STATE() = -1 THROW;
            END CATCH;
        END;
        SET @Sucesso = 1;

Totais:
        SELECT @QtdAptas = ISNULL(SUM(CASE WHEN APTA = 1 THEN 1 ELSE 0 END), 0),
               @QtdFora = ISNULL(SUM(CASE WHEN APTA = 0 THEN 1 ELSE 0 END), 0),
               @QtdBaixadas = ISNULL(SUM(CASE WHEN BAIXADA = 1 THEN 1 ELSE 0 END), 0)
        FROM #BaC WHERE ESCOLHIDA = 1;
        SET @Itens = ISNULL((SELECT c.ID_EXTRATO_LINHA AS idExtratoLinha, CONVERT(VARCHAR(10), c.DT_LANCAMENTO, 23) AS data, c.VALOR AS valor,
                                    c.HISTORICO_LINHA AS historicoLinha, c.ID_PARCELA AS idParcela, c.ID_LANCAMENTO AS idLancamento, c.TIPO AS tipo,
                                    c.PARCEIRO AS parceiro, c.PARCELA AS parcela, CONVERT(VARCHAR(10), c.DT_VENCIMENTO, 23) AS vencimento,
                                    c.SALDO AS saldo, c.DOCUMENTO AS documento, c.HISTORICO AS historico, c.DIAS AS dias,
                                    CAST(c.APTA AS BIT) AS apta, CAST(c.BAIXADA AS BIT) AS baixada, c.MOTIVO AS motivo, c.ID_MOVIMENTO AS idMovimento
                             FROM #BaC c WHERE c.ESCOLHIDA = 1 ORDER BY c.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Mensagem =
            CASE WHEN @SomenteConferir = 1 AND @QtdAptas + @QtdFora = 0 THEN N'Nenhuma linha para baixa automática.'
                 WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdAptas) + CASE WHEN @QtdAptas = 1 THEN N' linha pronta' ELSE N' linhas prontas' END
                      + N' para baixa automática' + CASE WHEN @QtdFora > 0 THEN N'; ' + CONVERT(NVARCHAR(10), @QtdFora) + N' para baixar pela linha.' ELSE N'.' END
                 WHEN @QtdBaixadas = 0 THEN N'Nenhuma conta foi baixada.'
                 ELSE CONVERT(NVARCHAR(10), @QtdBaixadas) + CASE WHEN @QtdBaixadas = 1 THEN N' conta baixada e conciliada' ELSE N' contas baixadas e conciliadas' END
                      + N' pela baixa automática.' END;

Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdAptasSaida = @QtdAptas, @QtdBaixadasSaida = @QtdBaixadas, @ItensSaida = @Itens;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@QtdAptas AS INT) AS QTD_APTAS,
               CAST(@QtdFora AS INT) AS QTD_FORA, CAST(@QtdBaixadas AS INT) AS QTD_BAIXADAS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;

        DROP TABLE IF EXISTS #BaC;
    END TRY
    BEGIN CATCH
        IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível fazer a baixa automática. O erro foi registrado para análise.',
               @QtdAptasSaida = 0, @QtdBaixadasSaida = @QtdBaixadas, @ItensSaida = N'[]';

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
            DROP TABLE IF EXISTS #BaC;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível fazer a baixa automática. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS INT) AS QTD_APTAS, CAST(0 AS INT) AS QTD_FORA, CAST(@QtdBaixadas AS INT) AS QTD_BAIXADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

PRINT N'Pacote ba_a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
