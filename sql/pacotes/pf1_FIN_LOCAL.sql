/*******************************************************************************
  Pacote      : PF1 - pente fino do dinheiro: estorno de baixa e de transferencia anteriores ao saldo inicial nao mexe mais no saldo, data do estorno nunca antes do original, vencimento em dia sem banco sem multa ate o proximo dia util, resgate com linha ja conciliada; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p53 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/PF1_Homologacao_Dinheiro.sql, 04g, 04g2, R05, R10, R24, P33b, P44e e as telas (com o rodar.cmd reaberto).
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
    v1.5 (24/12/2026) - PF1: no modo REAL a linha da baixa usa a data do
                        movimento (o estorno de baixa anterior ao saldo inicial
                        fica na data do original), para o livro continuar com
                        a mesma soma do BANCO.Movimento. Mais rápido: as baixas do
                        período migrado são cortadas logo na leitura e os
                        parâmetros são lidos uma vez só.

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
    -- os parâmetros lidos de uma vez (v1.5): função escalar aqui era chamada de novo a cada linha
    WITH Valores AS
    (
        SELECT ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_AUTO_DESDE' THEN p.VALOR END), N'') AS AUTO_DESDE,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA' THEN p.VALOR END), N'') AS CONTRAPARTIDA,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO' THEN p.VALOR END), N'') AS SUPRIMENTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO_FORMAS' THEN p.VALOR END), N'') AS SUPRIMENTO_FORMAS,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_TEXTO' THEN p.VALOR END), N'') AS CONTRAPARTIDA_TEXTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO_TEXTO' THEN p.VALOR END), N'') AS SUPRIMENTO_TEXTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_MIGRADO_ATE' THEN p.VALOR END), N'') AS MIGRADO_ATE,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO' THEN p.VALOR END), N'') AS CONTRAPARTIDA_SO_PADRAO
        FROM SIS.Parametro p WITH (NOLOCK)
        WHERE p.CHAVE IN ('FIN_LIVRO_AUTO_DESDE', 'FIN_LIVRO_CONTRAPARTIDA', 'FIN_LIVRO_SUPRIMENTO', 'FIN_LIVRO_SUPRIMENTO_FORMAS', 'FIN_LIVRO_CONTRAPARTIDA_TEXTO', 'FIN_LIVRO_SUPRIMENTO_TEXTO', 'FIN_LIVRO_MIGRADO_ATE', 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO')
    ),
    Regras AS
    (
        SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(v.AUTO_DESDE)), N''), 23) AS DESDE,
               CAST(CASE WHEN UPPER(ISNULL(v.CONTRAPARTIDA, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS CONTRAPARTIDA,
               CAST(CASE WHEN UPPER(ISNULL(v.SUPRIMENTO, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SUPRIMENTO,
               CAST(N',' + REPLACE(UPPER(ISNULL(v.SUPRIMENTO_FORMAS, N'CHEQUE,CARTAO')), N' ', N'') + N',' AS NVARCHAR(200)) AS FORMAS,
               CAST(ISNULL(NULLIF(v.CONTRAPARTIDA_TEXTO, N''), N'Pagamento pelo banco') AS NVARCHAR(100)) AS TEXTO_CONTRAPARTIDA,
               CAST(ISNULL(NULLIF(v.SUPRIMENTO_TEXTO, N''), N'Suprimento de caixa') AS NVARCHAR(100)) AS TEXTO_SUPRIMENTO,
               TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(v.MIGRADO_ATE)), N''), 23) AS MIGRADO_ATE,
               CAST(CASE WHEN UPPER(ISNULL(v.CONTRAPARTIDA_SO_PADRAO, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SO_PADRAO
        FROM Valores v
    ),
    Base AS
    (
        -- Baixas (os dois modos)
        SELECT CASE WHEN @Modo = 'REAL' THEN k.ID_EMPRESA ELSE l.ID_EMPRESA END AS ID_EMPRESA,
               b.ID_CONTA,
               CAST(CASE WHEN @Modo = 'REAL' THEN ISNULL(m.DT_MOVIMENTO, b.DT_PAGAMENTO) ELSE b.DT_PAGAMENTO END AS DATE) AS DATA,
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
        CROSS JOIN Regras r
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE CASE WHEN @Modo = 'REAL' THEN ISNULL(m.DT_MOVIMENTO, b.DT_PAGAMENTO) ELSE b.DT_PAGAMENTO END <= @DtAte
          -- v1.5: no período migrado valem só as linhas do Access (ver o fim); cortar já aqui é mais rápido
          AND (@Modo = 'REAL' OR r.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > r.MIGRADO_ATE)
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
          AND (r.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > r.MIGRADO_ATE)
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

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Baixa_Sugerir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Baixa_Sugerir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Baixa (04g): sugestão de juros, multa e limite de desconto de
                uma parcela numa data de pagamento. Fonte única do cálculo
                (tela e FIN_Baixa_Gravar). Função em linha (parâmetros lidos
                direto de SIS.Parametro, lição de desempenho da 04f2c).
                  - calcula só a receber, ou também a pagar quando
                    FIN_BAIXA_CALCULA_PAGAR = S;
                  - atraso = dias entre o vencimento e o pagamento; dentro da
                    carência (FIN_BAIXA_CARENCIA_DIAS) não há encargo; passou,
                    conta desde o vencimento;
                  - multa (FIN_BAIXA_MULTA_PERC) sobre o principal pago, uma
                    vez só: se a parcela já pagou multa numa baixa parcial,
                    não sugere de novo;
                  - juros (FIN_BAIXA_JUROS_MES_PERC) ao mês, pro rata dia
                    (mês de 30 dias), sobre o principal pago;
                  - DESCONTO_LIMITE: só a receber; % do saldo
                    (FIN_BAIXA_DESCONTO_LIMITE_PERC); NULL = sem limite.
                @Principal NULL = o saldo da parcela.
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (24/12/2026) - PF1: vencimento em dia sem banco (fim de semana,
                        feriado) pago até o próximo dia útil não é atraso: sem
                        multa e sem juros (mesma regra do boleto, em
                        COBR.fn_COBR_Boleto_Encargos). Depois disso, os dias
                        contam desde o vencimento.
  Homologação (LOCAL):
    -- SELECT * FROM FIN.fn_FIN_Baixa_Sugerir(1, '2026-11-26', NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Baixa_Sugerir] (@IdParcela BIGINT, @DtPagamento DATE, @Principal DECIMAL(18,2))
RETURNS TABLE
AS
RETURN
    WITH Par AS
    (
        SELECT ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_BAIXA_MULTA_PERC'           THEN TRY_CONVERT(DECIMAL(9,4), REPLACE(p.VALOR, N',', N'.')) END), 0) AS MULTA_PERC,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_BAIXA_JUROS_MES_PERC'       THEN TRY_CONVERT(DECIMAL(9,4), REPLACE(p.VALOR, N',', N'.')) END), 0) AS JUROS_PERC,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_BAIXA_CARENCIA_DIAS'        THEN TRY_CONVERT(INT, p.VALOR) END), 0)                                  AS CARENCIA,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_BAIXA_CALCULA_PAGAR'        THEN UPPER(LEFT(p.VALOR, 1)) END), N'N')                                 AS CALCULA_PAGAR,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_BAIXA_DESCONTO_LIMITE_PERC' THEN TRY_CONVERT(DECIMAL(9,4), REPLACE(p.VALOR, N',', N'.')) END), 0) AS DESC_PERC
        FROM SIS.Parametro p
        WHERE p.CHAVE IN ('FIN_BAIXA_MULTA_PERC', 'FIN_BAIXA_JUROS_MES_PERC', 'FIN_BAIXA_CARENCIA_DIAS', 'FIN_BAIXA_CALCULA_PAGAR', 'FIN_BAIXA_DESCONTO_LIMITE_PERC')
    ),
    Base AS
    (
        SELECT p.ID_PARCELA, l.TIPO, p.DT_VENCIMENTO, p.SALDO,
               CAST(ISNULL(@Principal, p.SALDO) AS DECIMAL(18,2)) AS PRINCIPAL,
               CASE WHEN @DtPagamento > SIS.fn_SIS_Dia_Util_Ajustar(p.DT_VENCIMENTO, 'BANCO', 'PROXIMO') THEN DATEDIFF(DAY, p.DT_VENCIMENTO, @DtPagamento) ELSE 0 END AS DIAS_ATRASO,
               CASE WHEN EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA GROUP BY b.ID_PARCELA HAVING SUM(b.MULTA) > 0)
                    THEN 1 ELSE 0 END AS JA_PAGOU_MULTA,
               x.MULTA_PERC, x.JUROS_PERC, x.CARENCIA, x.DESC_PERC,
               CASE WHEN l.TIPO = 'R' OR x.CALCULA_PAGAR = N'S' THEN 1 ELSE 0 END AS CALCULA_TIPO
        FROM FIN.Parcela p
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        CROSS JOIN Par x
        WHERE p.ID_PARCELA = @IdParcela
    )
    SELECT b.ID_PARCELA, b.TIPO, b.DT_VENCIMENTO, b.SALDO, b.PRINCIPAL, b.DIAS_ATRASO,
           CAST(CASE WHEN b.CALCULA_TIPO = 1 AND b.DIAS_ATRASO > b.CARENCIA THEN 1 ELSE 0 END AS BIT) AS CALCULA,
           CAST(CASE WHEN b.CALCULA_TIPO = 1 AND b.DIAS_ATRASO > b.CARENCIA AND b.JA_PAGOU_MULTA = 0
                     THEN ROUND(b.PRINCIPAL * b.MULTA_PERC / 100.0, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
           CAST(CASE WHEN b.CALCULA_TIPO = 1 AND b.DIAS_ATRASO > b.CARENCIA
                     THEN ROUND(b.PRINCIPAL * b.JUROS_PERC / 100.0 / 30.0 * b.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS,
           CAST(CASE WHEN b.TIPO = 'R' AND b.DESC_PERC > 0 THEN ROUND(b.SALDO * b.DESC_PERC / 100.0, 2) END AS DECIMAL(18,2)) AS DESCONTO_LIMITE,
           b.MULTA_PERC, b.JUROS_PERC, b.CARENCIA
    FROM Base b;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Valor_Atualizado_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Valor atualizado das parcelas de um lançamento a receber numa
                data (P44e / P41: parcela em processo judicial do Maui, quando
                o advogado pede o valor atualizado). SÓ SIMULAÇÃO: não muda a
                parcela nem o reajuste automático (sugestão aprovada no plano
                P44). Por parcela em aberto (com @SoVencidas = 1, só as
                vencidas até a data):
                  - saldo = valor da parcela - valor já baixado;
                  - correção monetária pelo índice (o da parcela; sem ele,
                    @IdIndice ou o primeiro índice ativo): fator = número-índice
                    do mês de destino ÷ número-índice do mês de partida, com
                    FIN_REAJUSTE_CASAS_FATOR casas;
                      mês de destino = mês da data do cálculo menos
                        FIN_REAJUSTE_MESES_APOS_INDICE (o índice que vale na
                        data, como no reajuste); sem esse mês cadastrado, o
                        último mês que houver antes dele;
                      mês de partida = o último índice já aplicado na parcela
                        (ULTIMO_MES_INDICE); sem reajuste aplicado, a
                        data-base (MES_BASE) se a parcela sofre reajuste; nos
                        demais casos (fora do reajuste ou sem data-base) o
                        índice que valia no vencimento (mês do vencimento
                        menos FIN_REAJUSTE_MESES_APOS_INDICE);
                      @MesPartida informado = esse mês para todas as parcelas
                        (quando o advogado ou o contrato pedem outro início);
                      partida depois do destino ou sem número-índice = sem
                      correção (fator 1, com o motivo em OBS);
                  - multa (@MultaPerc; vazio = FIN_BAIXA_MULTA_PERC) sobre o
                    saldo corrigido, uma vez, se vencida depois da carência
                    (FIN_BAIXA_CARENCIA_DIAS);
                  - juros (@JurosMesPerc; vazio = FIN_BAIXA_JUROS_MES_PERC)
                    ao mês, simples, pro rata dia (mês de 30 dias), sobre o
                    saldo corrigido, do vencimento até a data do cálculo (como
                    a sugestão da baixa, fn_FIN_Baixa_Sugerir);
                  - TOTAL = saldo corrigido + multa + juros.
                Permissão: VER em FIN_RECEBER. Só lançamento a receber.
                Devolve uma linha por parcela (com os dados do lançamento e
                dos percentuais usados em todas as linhas).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44e).
    v1.1 (24/12/2026) - PF1: vencimento em dia sem banco, até o próximo dia
                        útil, não é atraso (mesma regra da baixa e do boleto).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = 1, @IdLancamento = 32007, @DtCalculo = '20261213';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Valor_Atualizado_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @DtCalculo     DATE         = NULL,
    @SoVencidas    BIT          = 1,
    @MultaPerc     DECIMAL(9,4) = NULL,
    @JurosMesPerc  DECIMAL(9,4) = NULL,
    @IdIndice      INT          = NULL,
    @MesPartida    DATE         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Valor_Atualizado_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesesApos  INT;
    DECLARE @Casas      INT;
    DECLARE @Carencia   INT;
    DECLARE @MesDestino DATE;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento AND l.TIPO = 'R')
            THROW 50001, N'Lançamento a receber não encontrado.', 1;

        SET @DtCalculo    = ISNULL(@DtCalculo, CAST(SYSDATETIME() AS DATE));
        SET @MultaPerc    = ISNULL(@MultaPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0));
        SET @JurosMesPerc = ISNULL(@JurosMesPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0));
        SET @MesesApos    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
        SET @Casas        = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @Carencia     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_BAIXA_CARENCIA_DIAS'), 0);
        IF @MultaPerc < 0 OR @MultaPerc > 100 OR @JurosMesPerc < 0 OR @JurosMesPerc > 100
            THROW 50001, N'Percentual de multa ou de juros inválido (0 a 100).', 1;
        IF @IdIndice IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice WITH (NOLOCK) WHERE ID_INDICE = @IdIndice)
            THROW 50001, N'Índice não encontrado.', 1;
        IF @IdIndice IS NULL
            SELECT TOP (1) @IdIndice = i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.SISTEMA DESC, i.ID_INDICE;

        SET @MesDestino = DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(@DtCalculo), MONTH(@DtCalculo), 1));

        DROP TABLE IF EXISTS #P;
        SET @EtapaAtual = 'Parcelas';
        SELECT pa.ID_PARCELA, pa.NUMERO, pa.QTD_PARCELAS, pa.DT_VENCIMENTO, pa.VALOR, pa.VALOR_BAIXADO,
               CAST(pa.VALOR - pa.VALOR_BAIXADO AS DECIMAL(18,2)) AS SALDO,
               CAST(ISNULL(pr.SOFRE_REAJUSTE, 0) AS BIT) AS SOFRE_REAJUSTE,
               ISNULL(pr.ID_INDICE, @IdIndice) AS ID_INDICE,
               CAST(COALESCE(DATEFROMPARTS(YEAR(@MesPartida), MONTH(@MesPartida), 1),
                             pr.ULTIMO_MES_INDICE,
                             CASE WHEN pr.SOFRE_REAJUSTE = 1 THEN pr.MES_BASE END,
                             DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(pa.DT_VENCIMENTO), MONTH(pa.DT_VENCIMENTO), 1))) AS DATE) AS MES_PARTIDA,
               CAST(CASE WHEN @MesPartida IS NOT NULL THEN N'informado'
                         WHEN pr.ULTIMO_MES_INDICE IS NOT NULL THEN N'último reajuste'
                         WHEN pr.SOFRE_REAJUSTE = 1 AND pr.MES_BASE IS NOT NULL THEN N'data-base'
                         ELSE N'vencimento' END AS NVARCHAR(20)) AS PARTIDA_POR,
               ISNULL(pr.TIPO_PARCELA, N'') AS TIPO_PARCELA
        INTO #P
        FROM FIN.Parcela pa WITH (NOLOCK)
        LEFT JOIN FIN.Parcela_Reajuste pr WITH (NOLOCK) ON pr.ID_PARCELA = pa.ID_PARCELA
        WHERE pa.ID_LANCAMENTO = @IdLancamento
          AND pa.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND (@SoVencidas = 0 OR pa.DT_VENCIMENTO <= @DtCalculo);

        SET @EtapaAtual = 'Cálculo';
        ;WITH I AS (
            SELECT p.*,
                   dest.MES AS MES_DESTINO, dest.NUMERO_INDICE AS IDX_DESTINO,
                   (SELECT v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK) WHERE v.ID_INDICE = p.ID_INDICE AND v.MES = p.MES_PARTIDA) AS IDX_PARTIDA
            FROM #P p
            OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK)
                         WHERE v.ID_INDICE = p.ID_INDICE AND v.MES <= @MesDestino ORDER BY v.MES DESC) dest),
        F AS (
            SELECT i.*,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL OR i.IDX_PARTIDA IS NULL OR i.IDX_PARTIDA = 0 OR i.MES_PARTIDA >= i.MES_DESTINO THEN 1
                             ELSE ROUND(i.IDX_DESTINO / i.IDX_PARTIDA, @Casas) END AS DECIMAL(18,8)) AS FATOR,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL THEN N'Sem número-índice cadastrado: sem correção.'
                             WHEN i.IDX_PARTIDA IS NULL THEN N'Sem número-índice do mês de partida: sem correção.'
                             WHEN i.MES_PARTIDA >= i.MES_DESTINO THEN N'Já corrigida até o índice da data.'
                             ELSE N'' END AS NVARCHAR(120)) AS OBS,
                   CASE WHEN @DtCalculo > SIS.fn_SIS_Dia_Util_Ajustar(i.DT_VENCIMENTO, 'BANCO', 'PROXIMO') THEN DATEDIFF(DAY, i.DT_VENCIMENTO, @DtCalculo) ELSE 0 END AS DIAS_ATRASO
            FROM I i),
        C AS (
            SELECT f.*, CAST(ROUND(f.SALDO * f.FATOR, 2) AS DECIMAL(18,2)) AS SALDO_CORRIGIDO
            FROM F f),
        E AS (
            SELECT c.*,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @MultaPerc / 100, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @JurosMesPerc / 100 / 30 * c.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS
            FROM C c)
        SELECT e.ID_PARCELA, e.NUMERO, e.QTD_PARCELAS, e.TIPO_PARCELA, e.DT_VENCIMENTO, e.VALOR, e.VALOR_BAIXADO, e.SALDO, e.SOFRE_REAJUSTE,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20))                  AS INDICE,
               e.MES_PARTIDA, e.PARTIDA_POR, e.MES_DESTINO,
               e.FATOR,
               e.SALDO_CORRIGIDO,
               CAST(e.SALDO_CORRIGIDO - e.SALDO AS DECIMAL(18,2))          AS CORRECAO,
               e.DIAS_ATRASO, e.MULTA, e.JUROS,
               CAST(e.SALDO_CORRIGIDO + e.MULTA + e.JUROS AS DECIMAL(18,2)) AS TOTAL,
               e.OBS,
               @DtCalculo                                                   AS DT_CALCULO,
               @MultaPerc                                                   AS MULTA_PERC,
               @JurosMesPerc                                                AS JUROS_MES_PERC,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150))                  AS CLIENTE,
               CAST(l.HISTORICO AS NVARCHAR(200))                           AS HISTORICO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(100))             AS CENTRO,
               CAST(emp.RAZAO_SOCIAL AS NVARCHAR(150))                      AS EMPRESA
        FROM E e
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = @IdLancamento
        INNER JOIN CAD.Empresa emp WITH (NOLOCK)       ON emp.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK)         ON ix.ID_INDICE = e.ID_INDICE
        ORDER BY e.DT_VENCIMENTO, e.NUMERO;

        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Estorna uma baixa (etapa 04g, aprovado em 26/11/2026). Nada é
                apagado: cada baixa estornada ganha uma baixa com os valores
                negativos (ID_BAIXA_ESTORNADA) e o movimento bancário ganha um
                movimento inverso; original e inverso ficam com SITUACAO
                ESTORNADO (o saldo soma os dois e zera). Pagamento em lote (um
                movimento para várias baixas) estorna inteiro, com a tarifa do
                mesmo lote. A parcela volta ao saldo anterior (gatilho do saldo).
                @DtEstorno (padrão hoje): data do estorno no banco/caixa;
                confere trava de datas (motivo com LANCAR_RETROATIVO), mês
                fechado (conta contábil) e caixa fechado nessa data.
                Motivo obrigatório (vai em OBSERVACAO das baixas de estorno e
                em SIS.Aviso_Confirmado, código ESTORNO).
                @SomenteConferir = 1: devolve, sem gravar, quantas baixas e o
                valor que serão estornados (prévia da tela).
                Permissão: ESTORNAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID (baixa informada), QTD_BAIXAS,
                VALOR (líquido estornado), PENDENTE, AVISOS.
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (30/11/2026) - Etapa 04i2b: BLOQUEIO CONCILIADO quando o movimento
                        da baixa (ou a tarifa do mesmo lote) já foi
                        conciliado com o extrato do banco: desfazer a
                        conciliação antes (sugestão aprovada na 04i).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R05 parte 1 (M5): com um movimento por parcela no lote,
                        estornar uma baixa leva só o movimento dela; a tarifa
                        do lote sai junto com a última baixa viva do lote.
    v1.4 (22/12/2026) - R24: o inverso herda a marca de cheque em trânsito.
    v1.5 (24/12/2026) - PF1: baixa anterior ao saldo inicial da conta (e fora do
                        trânsito) não está no saldo: o movimento inverso fica
                        na data do original, para o saldo não mudar (aviso
                        ANTERIOR_SALDO). Data do estorno nunca antes da baixa
                        (BLOQUEIO ESTORNO_ANTES; sem data = a maior entre hoje
                        e a da baixa). Aviso DATA_ORIGINAL, com dataSugerida:
                        a data da baixa, para erro de digitação (R36).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Estornar @IdUsuario = 2, @IdBaixa = 1, @Motivo = N'Baixa em dobro', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Estornar]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Baixa_Estornar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Tipo         CHAR(1);
    DECLARE @Item         VARCHAR(40);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @IdLoteOrig   BIGINT;
    DECLARE @OrigemLote   VARCHAR(30);
    DECLARE @IdConta      INT;
    DECLARE @Estornada    BIGINT;
    DECLARE @IdLote       BIGINT;
    DECLARE @Qtd          INT;
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @PodeRetro    BIT;
    DECLARE @DtBaixa      DATE;
    DECLARE @DtSaldoIni   DATE;
    DECLARE @ForaSaldo    BIT = 0;

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''), DATA_SUGERIDA DATE NULL);

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA,
               @DtBaixa = b.DT_PAGAMENTO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;
        SELECT @DtSaldoIni = c.DT_SALDO_INICIAL FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        SET @DtEstorno = ISNULL(@DtEstorno, CASE WHEN @DtBaixa > CONVERT(DATE, SYSDATETIME()) THEN @DtBaixa ELSE CONVERT(DATE, SYSDATETIME()) END);

        IF @Tipo IS NULL
            SET @Recusa = N'Baixa não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar baixas.';
        IF @Recusa = N'' AND @Estornada IS NOT NULL
            SET @Recusa = N'Este registro já é um estorno.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Recusa = N'Esta baixa já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, 0 AS QTD_BAIXAS,
                   CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- o que vai junto: as baixas do mesmo movimento (pagamento em lote) ainda não estornadas
        INSERT INTO #B (ID_BAIXA, ID_EMPRESA, ID_PLANO_CONTA, LIQUIDO)
        SELECT b.ID_BAIXA, l.ID_EMPRESA, l.ID_PLANO_CONTA, b.VALOR_LIQUIDO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE (b.ID_BAIXA = @IdBaixa OR (@IdMovimento IS NOT NULL AND b.ID_MOVIMENTO = @IdMovimento))
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);

        -- movimentos: o da baixa e a tarifa do mesmo lote de baixa (R05: com um movimento por
        -- parcela, a tarifa do lote só sai junto com a última baixa viva do lote)
        INSERT INTO #M (ID_MOVIMENTO)
        SELECT m.ID_MOVIMENTO
        FROM BANCO.Movimento m
        WHERE m.SITUACAO = 'ATIVO'
          AND (m.ID_MOVIMENTO = @IdMovimento
               OR (@OrigemLote = 'BAIXA' AND m.ID_LOTE = @IdLoteOrig AND m.TIPO = 'TARIFA'
                   AND NOT EXISTS (SELECT 1 FROM FIN.Baixa o
                                   WHERE o.ID_LOTE = @IdLoteOrig AND o.ID_BAIXA_ESTORNADA IS NULL
                                     AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = o.ID_BAIXA)
                                     AND NOT EXISTS (SELECT 1 FROM #B bb WHERE bb.ID_BAIXA = o.ID_BAIXA))));

        SELECT @Qtd = COUNT(*), @Valor = SUM(LIQUIDO) FROM #B;

        -- regras na data do estorno
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), 'dtEstorno');

        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno), 'dtEstorno');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES)) + N' está fechado (conta contábil).', 'dtEstorno'
        FROM #B b
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = b.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = b.ID_PLANO_CONTA AND pc.CONTABIL = 1;

        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO WHERE m.CONCILIADO = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONCILIADO', 'BLOQUEIO', N'O movimento desta baixa já foi conciliado com o extrato do banco: desfaça a conciliação (Bancos › Conciliação) antes de estornar.', '');

        -- PF1: estorno antes da própria baixa deixaria o saldo errado entre as duas datas
        IF @DtEstorno < @DtBaixa
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_ANTES', 'BLOQUEIO', N'A data do estorno não pode ser anterior à da baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N').', 'dtEstorno');

        -- PF1: movimento anterior ao saldo inicial (e fora do trânsito) nunca entrou no saldo
        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
                   WHERE m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < @DtSaldoIni)
        BEGIN
            SET @ForaSaldo = 1;
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ANTERIOR_SALDO', 'INFO', N'Esta baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N') é anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103)
                    + N'): o estorno reabre a parcela e não muda o saldo de hoje. Se o dinheiro voltou agora para a conta, faça um lançamento novo com essa entrada.', '');
        END;

        IF @ForaSaldo = 0 AND @DtEstorno > @DtBaixa AND EXISTS (SELECT 1 FROM #M)
           AND FIN.fn_FIN_Data_Recusa('BAIXA', @DtBaixa) = N'' AND BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtBaixa) = N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO, DATA_SUGERIDA)
            VALUES ('DATA_ORIGINAL', 'INFO', N'A baixa é de ' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N'. Se ela foi erro de digitação, use essa mesma data no estorno: com data diferente, o saldo da conta fica alterado nos dias entre as duas.', 'dtEstorno', @DtBaixa);

        IF @Qtd > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo,
                                     r.DATA_SUGERIDA AS dataSugerida
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_BAIXA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Baixa', @IdReferencia = @IdBaixa, @IdLote = @IdLote OUTPUT;

        -- concorrência: alguém estornou no meio
        IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Baixa x WITH (UPDLOCK, HOLDLOCK) ON x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A baixa foi estornada por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.EM_TRANSITO,
                      CASE WHEN m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN m.DT_MOVIMENTO ELSE @DtEstorno END AS DT_INVERSO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
               INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
            VALUES (s.ID_CONTA, s.DT_INVERSO, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'), s.EM_TRANSITO)
        OUTPUT s.ID_MOVIMENTO, inserted.ID_MOVIMENTO INTO @Mov (ID_ORIGINAL, ID_INVERSO);

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, ID_BAIXA_ESTORNADA, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        SELECT b.ID_PARCELA, @DtEstorno, b.ID_CONTA, b.FORMA, -b.VALOR_PRINCIPAL, -b.JUROS, -b.MULTA, -b.CORRECAO, -b.DESCONTO, -b.ABATIMENTO,
               -b.TARIFA, -b.RETENCAO, mv.ID_INVERSO, b.COMPENSADO, b.DT_COMPENSACAO, b.ID_BAIXA, LEFT(N'Estorno: ' + @Motivo, 400), @IdLote, ISNULL(@Usuario, N'sistema')
        FROM FIN.Baixa b
        INNER JOIN #B x ON x.ID_BAIXA = b.ID_BAIXA
        LEFT  JOIN @Mov mv ON mv.ID_ORIGINAL = b.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', b.ID_BAIXA, 'ESTORNO', 'MOTIVO', N'Baixa estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.', @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #B b
        UNION ALL
        SELECT N'FIN.Baixa', @IdBaixa, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 1 THEN N'Baixa estornada.' ELSE CONVERT(NVARCHAR(10), @Qtd) + N' baixas estornadas.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, @Qtd AS QTD_BAIXAS, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Transferencia_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Transferencia_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Estorna uma transferência (etapa 04g2). Nada é apagado: os
                dois movimentos ganham um movimento inverso na data do estorno
                (lote ESTORNO_TRANSFERENCIA); originais e inversos ficam
                ESTORNADO (o saldo soma os quatro e zera) e a transferência
                fica ESTORNADA com data, motivo e quem estornou.
                @DtEstorno (padrão hoje): nas duas contas valem a trava de
                datas (motivo com LANCAR_RETROATIVO), o caixa fechado e o mês
                fechado da empresa. Movimento já conciliado bloqueia (desfazer
                a conciliação antes). Motivo obrigatório.
                @SomenteConferir = 1: prévia, sem gravar.
                Permissão: ESTORNAR em BANCO_TRANSFERENCIA.
                Devolve SUCESSO, MENSAGEM, ID, VALOR, PENDENTE, AVISOS.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (22/12/2026) - R24: o inverso herda a marca de cheque em trânsito.
    v1.3 (24/12/2026) - PF1: na conta em que o movimento é anterior ao saldo
                        inicial (e fora do trânsito), o inverso fica na data do
                        original, para o saldo não mudar (aviso ANTERIOR_SALDO).
                        Data do estorno nunca antes da transferência (BLOQUEIO
                        ESTORNO_ANTES). Aviso DATA_ORIGINAL, com dataSugerida:
                        a data da transferência, para erro de digitação (R36).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = 2, @IdTransferencia = 1, @Motivo = N'Conta errada', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Transferencia_Estornar]
    @IdUsuario        INT,
    @IdTransferencia  BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Transferencia_Estornar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @Valor       DECIMAL(18,2);
    DECLARE @IdLote      BIGINT;
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Linhas      INT;
    DECLARE @DtTransf    DATE;

    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_CONTA INT NOT NULL, ID_EMPRESA INT NOT NULL, DESCRICAO NVARCHAR(60) NOT NULL, CONCILIADO BIT NOT NULL,
                     DT_MOVIMENTO DATE NOT NULL, FORA_SALDO BIT NOT NULL, DT_SALDO_INICIAL DATE NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''), DATA_SUGERIDA DATE NULL);

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Situacao = t.SITUACAO, @Valor = t.VALOR FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar transferências.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Transferência não encontrada.';
        IF @Recusa = N'' AND @Situacao = 'ESTORNADA'
            SET @Recusa = N'Esta transferência já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa = N''
            INSERT INTO #M (ID_MOVIMENTO, ID_CONTA, ID_EMPRESA, DESCRICAO, CONCILIADO, DT_MOVIMENTO, FORA_SALDO, DT_SALDO_INICIAL)
            SELECT m.ID_MOVIMENTO, m.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, m.CONCILIADO, m.DT_MOVIMENTO,
                   CASE WHEN m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END, c.DT_SALDO_INICIAL
            FROM BANCO.Movimento m
            INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA
            WHERE m.ID_TRANSFERENCIA = @IdTransferencia AND m.SITUACAO = 'ATIVO';

        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM #M)
            SET @Recusa = N'A transferência não tem movimentos ativos para estornar.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Regras na data do estorno, nas duas contas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        SELECT @DtTransf = MAX(m.DT_MOVIMENTO) FROM #M m;
        SET @DtEstorno = ISNULL(@DtEstorno, CASE WHEN @DtTransf > CONVERT(DATE, SYSDATETIME()) THEN @DtTransf ELSE CONVERT(DATE, SYSDATETIME()) END);

        -- PF1: estorno antes da própria transferência deixaria os saldos errados entre as duas datas
        IF @DtEstorno < @DtTransf
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_ANTES', 'BLOQUEIO', N'A data do estorno não pode ser anterior à da transferência (' + CONVERT(NVARCHAR(10), @DtTransf, 103) + N').', 'dtEstorno');

        -- PF1: movimento anterior ao saldo inicial (e fora do trânsito) nunca entrou no saldo da conta
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'ANTERIOR_SALDO', 'INFO', N'Na conta ' + m.DESCRICAO + N' a transferência (' + CONVERT(NVARCHAR(10), m.DT_MOVIMENTO, 103) + N') é anterior ao saldo inicial ('
               + CONVERT(NVARCHAR(10), m.DT_SALDO_INICIAL, 103) + N'): o estorno não muda o saldo de hoje.', m.ID_CONTA, ''
        FROM #M m WHERE m.FORA_SALDO = 1;

        IF @DtEstorno > @DtTransf AND EXISTS (SELECT 1 FROM #M m WHERE m.FORA_SALDO = 0)
           AND FIN.fn_FIN_Data_Recusa('BAIXA', @DtTransf) = N''
           AND NOT EXISTS (SELECT 1 FROM #M m WHERE BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtTransf) <> N'')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO, DATA_SUGERIDA)
            VALUES ('DATA_ORIGINAL', 'INFO', N'A transferência é de ' + CONVERT(NVARCHAR(10), @DtTransf, 103) + N'. Se ela foi erro de digitação, use essa mesma data no estorno: com data diferente, o saldo das contas fica alterado nos dias entre as duas.', 'dtEstorno', @DtTransf);

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CONCILIADO', 'BLOQUEIO', N'O movimento na conta ' + m.DESCRICAO + N' já foi conciliado com o extrato do banco: desfaça a conciliação antes de estornar.',
               m.ID_CONTA, ''
        FROM #M m WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno), m.ID_CONTA, 'dtEstorno'
        FROM #M m WHERE BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno) <> N'';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(f.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(f.MES))
               + N' está fechado na empresa da conta ' + m.DESCRICAO + N'.', m.ID_CONTA, 'dtEstorno'
        FROM #M m
        INNER JOIN FIN.Mes_Fechado f ON f.ID_EMPRESA = m.ID_EMPRESA AND f.FECHADO = 1
                                    AND f.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1);

        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_ESTORNO',
                    CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), N'de pagamento', N'do estorno'), 'dtEstorno');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo,
                                     r.DATA_SUGERIDA AS dataSugerida
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
                   CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        BEGIN TRANSACTION;

        -- concorrência: alguém estornou no meio
        UPDATE t
           SET t.SITUACAO = 'ESTORNADA', t.DT_ESTORNO = @DtEstorno, t.MOTIVO_ESTORNO = @Motivo, t.USUARIO_ESTORNO = @Usuario,
               t.DT_HORA_ESTORNO = SYSDATETIME(), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Transferencia t WITH (UPDLOCK, HOLDLOCK)
        WHERE t.ID_TRANSFERENCIA = @IdTransferencia AND t.SITUACAO = 'ATIVA';
        SET @Linhas = @@ROWCOUNT;

        IF @Linhas = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A transferência foi estornada por outra pessoa. Abra a lista de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdTransferencia AS ID, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_TRANSFERENCIA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Transferencia', @IdReferencia = @IdTransferencia, @IdLote = @IdLote OUTPUT;

        UPDATE t SET t.ID_LOTE_ESTORNO = @IdLote FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_TRANSFERENCIA, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
        SELECT m.ID_CONTA, CASE WHEN x.FORA_SALDO = 1 THEN m.DT_MOVIMENTO ELSE @DtEstorno END, -m.VALOR, m.TIPO, LEFT(N'Estorno: ' + m.HISTORICO, 200), m.DOCUMENTO, m.ID_TRANSFERENCIA, 'ESTORNADO', @IdLote, @Usuario, m.EM_TRANSITO
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Transferencia', @IdTransferencia, 'ESTORNO', 'MOTIVO', N'Transferência estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.',
               @Motivo, NULL, @IdUsuario, @Usuario
        UNION ALL
        SELECT N'FIN.Transferencia', @IdTransferencia, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Transferência estornada.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdTransferencia AS ID, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Aplicacao_Resgate_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Aplicacao_Resgate_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Resgate de aplicação financeira numa só gravação (R10 da Renata,
                M9; o "passo 2" do Passo a passo das aplicações): com os dados
                do extrato do investimento (principal, rendimento bruto e IR
                retido daquele resgate), numa só transação:
                  1) rendimento: lançamento a receber (conta do plano
                     FIN_APLIC_PLANO_RENDIMENTO, integração
                     FIN_APLIC_INTEGRACAO) recebido na conta da aplicação;
                  2) IR retido: lançamento a pagar (FIN_APLIC_PLANO_IRRF) pago
                     na conta da aplicação (forma OUTRA);
                  3) transferência do líquido (principal + rendimento − IR) da
                     aplicação para a conta corrente;
                  4) se vier @IdExtratoLinha (linha pendente da corrente com o
                     valor do líquido), concilia a linha com a entrada.
                Todos na data do resgate, com o centro de custo das aplicações
                e o parceiro escolhidos. Rendimento ou IR zero: não lança.
                As regras do lançamento, da baixa e da transferência são as
                das próprias procedures (avisos e motivo pelos mesmos
                @AvisosConfirmados e @Motivo); avisos de baixa e de lançamento
                só aparecem na gravação: se pedirem confirmação, nada fica
                gravado e a resposta volta PENDENTE com os avisos.
                @Creditado (R31): o valor que entrou na conta corrente, como vem no
                extrato (líquido). Informado, o principal é calculado aqui
                (creditado − rendimento + IR); se vier também @Principal, os dois
                têm de fechar. Sem ele, vale o @Principal, como antes.
                Regras desta procedure (BLOQUEIO): conta da aplicação (tipo
                APLICACAO) e corrente válidas e diferentes; valores negativos;
                IR maior que o rendimento; líquido zero; centro de custo e
                parceiro obrigatórios; contas do plano dos parâmetros não
                encontradas; linha do extrato não pendente, de outra conta ou
                com valor diferente do líquido.
                Permissão: INCLUIR em FIN_APLICACOES (e as do FIN e do BANCO
                conferidas pelas procedures chamadas).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_TRANSFERENCIA,
                ID_LANCAMENTO_RENDIMENTO, ID_LANCAMENTO_IR, LIQUIDO, PENDENTE,
                AVISOS (JSON), PRINCIPAL.
  Changelog:
    v1.0 (19/12/2026) - Criação (R10, M9a).
    v1.1 (23/12/2026) - R31: @Creditado (o valor do extrato), com o principal calculado.
    v1.2 (24/12/2026) - PF1: linha do extrato conciliada por outra pessoa no meio
                        desfaz o resgate (antes ficavam dois movimentos na linha).
  Homologação (LOCAL): ver sql/testes/FIN/R10_Homologacao_Aplicacoes.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Aplicacao_Resgate_Gravar]
    @IdUsuario           INT,
    @IdContaAplicacao    INT             = NULL,
    @IdContaCorrente     INT             = NULL,
    @DtResgate           DATE            = NULL,
    @Principal           DECIMAL(18,2)   = NULL,
    @Rendimento          DECIMAL(18,2)   = NULL,
    @IrRetido            DECIMAL(18,2)   = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @IdExtratoLinha      BIGINT          = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdTransferenciaSaida BIGINT         = NULL OUTPUT,
    @Creditado           DECIMAL(18,2)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Aplicacao_Resgate_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Liquido      DECIMAL(18,2);
    DECLARE @PlanoRend    INT;
    DECLARE @PlanoIr      INT;
    DECLARE @CodRend      VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_RENDIMENTO'), '20.4.01')));
    DECLARE @CodIr        VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_IRRF'), '14.1.11')));
    DECLARE @Integracao   VARCHAR(12) = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_APLIC_INTEGRACAO'), N''), 'NENHUMA'))));
    DECLARE @NomeAplic    NVARCHAR(60);
    DECLARE @Parcelas     NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(400);
    DECLARE @IdLancRend   BIGINT;
    DECLARE @IdLancIr     BIGINT;
    DECLARE @IdTransf     BIGINT;
    DECLARE @IdParcela    BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @HistRend     NVARCHAR(200);
    DECLARE @HistIr       NVARCHAR(200);
    DECLARE @HistTransf   NVARCHAR(200);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @Trava        INT;
    DECLARE @LinhaOk      INT = 0;
    DECLARE @NomeTrava    NVARCHAR(255);

    DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
    CREATE TABLE #RgRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #RgLanc  (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #RgBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #RgTransf (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo     = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Documento  = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Rendimento = ISNULL(@Rendimento, 0);
        SET @IrRetido   = ISNULL(@IrRetido, 0);
        IF @Creditado IS NOT NULL AND @Principal IS NOT NULL AND @Principal <> @Creditado - @Rendimento + @IrRetido
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('NAO_FECHA', 'BLOQUEIO', N'Os valores não fecham: o principal tem que ser o creditado menos o rendimento mais o IR.', 'creditado');
        SET @Principal  = CASE WHEN @Creditado IS NOT NULL THEN @Creditado - @Rendimento + @IrRetido ELSE ISNULL(@Principal, 0) END;
        SET @Liquido    = @Principal + @Rendimento - @IrRetido;
        SET @DtResgate  = ISNULL(@DtResgate, CONVERT(DATE, SYSDATETIME()));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_APLICACOES', 'INCLUIR') = 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PERMISSAO', 'BLOQUEIO', N'Você não tem permissão para lançar resgates de aplicação.');

        SELECT @NomeAplic = c.DESCRICAO FROM BANCO.Conta c
        WHERE c.ID_CONTA = @IdContaAplicacao AND c.TIPO = 'APLICACAO' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL;
        IF @NomeAplic IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_APLICACAO', 'BLOQUEIO', N'Escolha a conta da aplicação (conta ativa do tipo Aplicação).', 'idContaAplicacao');
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaCorrente AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.TIPO <> 'APLICACAO')
           OR @IdContaCorrente = @IdContaAplicacao
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_CORRENTE', 'BLOQUEIO', N'Escolha a conta que recebeu o resgate (ativa e diferente da aplicação).', 'idContaCorrente');
        IF @Creditado > 0 AND @Rendimento >= 0 AND @IrRetido >= 0 AND @Principal < 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CREDITADO_MENOR', 'BLOQUEIO', N'O valor creditado é menor que o rendimento menos o IR. Confira os três valores no extrato.', 'creditado');
        ELSE IF @Principal < 0 OR @Rendimento < 0 OR @IrRetido < 0 OR @Creditado < 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('VALOR_NEGATIVO', 'BLOQUEIO', N'Os valores não podem ser negativos.');
        IF @IrRetido > @Rendimento
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('IR_MAIOR', 'BLOQUEIO', N'O IR retido não pode ser maior que o rendimento.', 'irRetido');
        IF @Liquido <= 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('LIQUIDO_ZERO', 'BLOQUEIO', N'O valor creditado na conta corrente (principal + rendimento − IR) tem que ser maior que zero.', 'creditado');
        IF @Rendimento > 0 AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo x WHERE x.ID_CENTRO_CUSTO = @IdCentroCusto AND x.ATIVO = 1)
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO', 'BLOQUEIO', N'Escolha o centro de custo das aplicações.', 'idCentroCusto');
        IF @Rendimento > 0 AND @IdPessoa IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO', 'BLOQUEIO', N'Escolha o parceiro (normalmente o banco).', 'idPessoa');

        SELECT @PlanoRend = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta p ON p.ID_PLANO_CONTA = v.ID_PLANO_CONTA
        WHERE v.CODIGO = @CodRend AND p.ATIVO = 1;
        SELECT @PlanoIr = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta p ON p.ID_PLANO_CONTA = v.ID_PLANO_CONTA
        WHERE v.CODIGO = @CodIr AND p.ATIVO = 1;
        IF @Rendimento > 0 AND @PlanoRend IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PLANO_RENDIMENTO', 'BLOQUEIO', N'A conta do plano do rendimento (' + @CodRend + N') não existe ou está desativada. Confira o parâmetro FIN_APLIC_PLANO_RENDIMENTO.');
        IF @IrRetido > 0 AND @PlanoIr IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PLANO_IRRF', 'BLOQUEIO', N'A conta do plano do IR retido (' + @CodIr + N') não existe. Crie "IRRF sobre aplicações financeiras" no plano de contas (subgrupo 14.1) e confira o parâmetro FIN_APLIC_PLANO_IRRF.');

        IF @IdExtratoLinha IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE'
                                                               AND l.ID_CONTA = @IdContaCorrente AND l.VALOR = @Liquido)
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('LINHA_EXTRATO', 'BLOQUEIO', N'A linha do extrato não está pendente, é de outra conta ou o valor é diferente do líquido do resgate.');

        IF EXISTS (SELECT 1 FROM #RgRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #RgRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Avisos;
        END;

        SET @HistRend   = LEFT(N'Rendimento do resgate - ' + @NomeAplic, 200);
        SET @HistIr     = LEFT(N'IR retido no resgate - ' + @NomeAplic, 200);
        SET @HistTransf = N'Resgate de aplicação';
        SET @Parcelas   = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), @DtResgate, 23) + N'","valor":';

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            IF @Rendimento > 0
                INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'R', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                     @IdPlanoConta = @PlanoRend, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                     @Historico = @HistRend, @ValorTotal = @Rendimento, @Integracao = @Integracao,
                     @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 1;
            IF @IrRetido > 0
            BEGIN
                SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
                INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'P', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                     @IdPlanoConta = @PlanoIr, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                     @Historico = @HistIr, @ValorTotal = @IrRetido, @Integracao = @Integracao,
                     @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 1;
            END;
            INSERT INTO #RgTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtResgate, @IdContaOrigem = @IdContaAplicacao,
                 @IdContaDestino = @IdContaCorrente, @Valor = @Liquido, @Historico = @HistTransf, @Documento = @Documento,
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 1;
            IF EXISTS (SELECT 1 FROM #RgLanc WHERE ISNULL(SUCESSO, 0) = 0) OR EXISTS (SELECT 1 FROM #RgTransf WHERE ISNULL(SUCESSO, 0) = 0)
                SELECT TOP 1 @Mensagem = x.MENSAGEM FROM (SELECT MENSAGEM, SUCESSO FROM #RgLanc UNION ALL SELECT MENSAGEM, SUCESSO FROM #RgTransf) x WHERE ISNULL(x.SUCESSO, 0) = 0;
            ELSE
            BEGIN
                SET @Sucesso = 1;
                SET @Pendente = CASE WHEN EXISTS (SELECT 1 FROM #RgLanc WHERE PENDENTE = 1) OR EXISTS (SELECT 1 FROM #RgTransf WHERE PENDENTE = 1) THEN 1 ELSE 0 END;
                SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de gravar.' ELSE N'Pronto para gravar o resgate.' END;
            END;
            GOTO Avisos;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RgResgate;

        IF @Rendimento > 0
        BEGIN
            SET @EtapaAtual = 'Rendimento';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'R', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @PlanoRend, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                 @Historico = @HistRend, @ValorTotal = @Rendimento, @Integracao = @Integracao,
                 @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 0;
            SELECT TOP 1 @IdLancRend = x.ID FROM #RgLanc x WHERE x.SUCESSO = 1;
            IF @IdLancRend IS NULL GOTO Desfaz;
            SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancRend;
            SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            INSERT INTO #RgBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtResgate, @IdConta = @IdContaAplicacao, @Forma = 'OUTRA',
                 @Itens = @Itens, @Documento = @Documento, @Observacao = N'Resgate de aplicação.',
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
            IF NOT EXISTS (SELECT 1 FROM #RgBaixa WHERE SUCESSO = 1) GOTO Desfaz;
            DELETE FROM #RgLanc; DELETE FROM #RgBaixa;
        END;

        IF @IrRetido > 0
        BEGIN
            SET @EtapaAtual = 'IR retido';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
            INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'P', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @PlanoIr, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                 @Historico = @HistIr, @ValorTotal = @IrRetido, @Integracao = @Integracao,
                 @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 0;
            SELECT TOP 1 @IdLancIr = x.ID FROM #RgLanc x WHERE x.SUCESSO = 1;
            IF @IdLancIr IS NULL GOTO Desfaz;
            SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancIr;
            SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
            INSERT INTO #RgBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtResgate, @IdConta = @IdContaAplicacao, @Forma = 'OUTRA',
                 @Itens = @Itens, @Documento = @Documento, @Observacao = N'Resgate de aplicação.',
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
            IF NOT EXISTS (SELECT 1 FROM #RgBaixa WHERE SUCESSO = 1) GOTO Desfaz;
            DELETE FROM #RgLanc; DELETE FROM #RgBaixa;
        END;

        SET @EtapaAtual = 'Transferência';
        INSERT INTO #RgTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtResgate, @IdContaOrigem = @IdContaAplicacao,
             @IdContaDestino = @IdContaCorrente, @Valor = @Liquido, @Historico = @HistTransf, @Documento = @Documento,
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP 1 @IdTransf = x.ID FROM #RgTransf x WHERE x.SUCESSO = 1;
        IF @IdTransf IS NULL GOTO Desfaz;

        IF @IdExtratoLinha IS NOT NULL
        BEGIN
            SET @EtapaAtual = 'Conciliação';
            SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaCorrente);
            EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            SELECT @IdMovimento = m.ID_MOVIMENTO FROM BANCO.Movimento m WHERE m.ID_TRANSFERENCIA = @IdTransf AND m.ID_CONTA = @IdContaCorrente;
            UPDATE l SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Resgate de aplicação lançado pela conciliação.',
                         l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';
            SET @LinhaOk = @@ROWCOUNT;
            UPDATE m SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;
            IF @@ROWCOUNT <> 1 OR @Trava < 0 OR @LinhaOk <> 1
            BEGIN
                IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RgResgate;
                SELECT @Mensagem = N'Não foi possível conciliar a linha do extrato. Nada foi gravado.', @IdTransf = NULL, @IdLancRend = NULL, @IdLancIr = NULL;
                GOTO Avisos;
            END;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SET @Sucesso  = 1;
        SET @Mensagem = N'Resgate gravado: ' + CASE WHEN @Rendimento > 0 THEN N'rendimento, ' ELSE N'' END
                        + CASE WHEN @IrRetido > 0 THEN N'IR retido e ' ELSE N'' END + N'transferência de ' + FORMAT(@Liquido, 'N2', 'pt-BR') + N' para a conta corrente'
                        + CASE WHEN @IdExtratoLinha IS NOT NULL THEN N' (linha do extrato conciliada).' ELSE N'.' END;
        GOTO Avisos;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RgResgate;
        SELECT TOP 1 @Mensagem = x.MENSAGEM, @Pendente = ISNULL(x.PENDENTE, 0)
        FROM (SELECT MENSAGEM, PENDENTE, 1 AS O FROM #RgBaixa WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1
              UNION ALL SELECT MENSAGEM, PENDENTE, 2 FROM #RgLanc WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1
              UNION ALL SELECT MENSAGEM, PENDENTE, 3 FROM #RgTransf WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1) x ORDER BY x.O;
        SET @Mensagem = ISNULL(@Mensagem, N'O resgate foi recusado.');
        SELECT @IdTransf = NULL, @IdLancRend = NULL, @IdLancIr = NULL;

Avisos:
        -- junta os avisos daqui e os das procedures chamadas (para a tela pedir a confirmação de todos)
        INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
        FROM (SELECT AVISOS FROM #RgLanc UNION ALL SELECT AVISOS FROM #RgBaixa UNION ALL SELECT AVISOS FROM #RgTransf) x
        CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                          idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
        WHERE j.codigo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #RgRegra r WHERE r.CODIGO = j.codigo);
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #RgRegra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdTransferenciaSaida = @IdTransf;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdTransf AS BIGINT) AS ID_TRANSFERENCIA,
               CAST(@IdLancRend AS BIGINT) AS ID_LANCAMENTO_RENDIMENTO, CAST(@IdLancIr AS BIGINT) AS ID_LANCAMENTO_IR,
               CAST(@Liquido AS DECIMAL(18,2)) AS LIQUIDO, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS,
               CAST(@Principal AS DECIMAL(18,2)) AS PRINCIPAL;

        DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível gravar o resgate. O erro foi registrado para análise.', @IdTransferenciaSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o resgate. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_TRANSFERENCIA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO_RENDIMENTO, CAST(NULL AS BIGINT) AS ID_LANCAMENTO_IR,
               CAST(NULL AS DECIMAL(18,2)) AS LIQUIDO, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS,
               CAST(NULL AS DECIMAL(18,2)) AS PRINCIPAL;
    END CATCH;
END;
GO

PRINT N'Pacote pf1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
