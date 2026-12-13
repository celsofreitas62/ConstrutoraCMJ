/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Linhas do relatório de custo por empresa/obra (P39, tela
                Financeiro › Custo por empresa/obra, FIN_CUSTO), nas duas
                visões aprovadas pelo Celso:
                  ANALITICO : uma linha por pagamento do período, como o
                              "Custo empresa fornec." do Access (fornecedor,
                              documento, data do movimento, do vencimento e
                              do pagamento, valor e ACUMULADO, que começa no
                              "Anterior");
                  SINTETICO : por conta do plano (grupo › subgrupo › conta):
                              ANTERIOR, PERIODO e TOTAL de cada conta (como o
                              "Custos Empresa" do Access, por plano).
                Mesmas regras e validações do FIN_Custo_Resumo (fonte
                fn_FIN_Custo_Linhas). Permissão: VER em FIN_CUSTO.
                ANALITICO devolve: ORIGEM, ID_LANCAMENTO, NUM_ACCESS,
                DT_PAGAMENTO, DT_MOVIMENTO, DT_VENCIMENTO, PARCEIRO, DOCUMENTO,
                HISTORICO, CENTRO, EMPRESA, CONTA_CODIGO, CONTA, GRUPO, VALOR,
                ACUMULADO.
                SINTETICO devolve: GRUPO_NUMERO, GRUPO, SUBGRUPO_NUMERO,
                SUBGRUPO, CONTA_CODIGO, CONTA, ANTERIOR, PERIODO, TOTAL,
                QTD_PERIODO (contas sem movimento nenhum até @DtAte não vêm).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: a fn_FIN_Custo_Linhas passou a trazer também
                        as receitas; aqui continuam só as despesas
                        (NATUREZA = 'D').

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Custo_Listar @IdUsuario = 2, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'ANALITICO';
    -- EXEC FIN.FIN_Custo_Listar @IdUsuario = 2, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'SINTETICO';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT         = NULL,
    @IdCentro   INT         = NULL,
    @DtDe       DATE        = NULL,
    @DtAte      DATE        = NULL,
    @Visao      VARCHAR(10) = 'ANALITICO'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;
    DECLARE @Anterior   DECIMAL(18,2);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @Visao   = UPPER(LTRIM(RTRIM(ISNULL(@Visao, 'ANALITICO'))));
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CUSTO_MAX_DIAS'), 3700);
        IF @Visao NOT IN ('ANALITICO', 'SINTETICO')
            THROW 50001, N'Visão inválida (analítico ou sintético).', 1;
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para o relatório (parâmetro FIN_CUSTO_MAX_DIAS).', 1;

        DROP TABLE IF EXISTS #S;
        DROP TABLE IF EXISTS #L;
        SET @EtapaAtual = 'Linhas';
        SELECT x.ORIGEM, x.TIPO_LINHA, x.ID_CENTRO_CUSTO, x.ID_EMPRESA, x.DT_PAGAMENTO, x.DT_MOVIMENTO, x.DT_VENCIMENTO, x.VALOR,
               x.PARCEIRO, x.DOCUMENTO, x.ID_PLANO_CONTA, x.PLANO_TEXTO, x.HISTORICO, x.ID_LANCAMENTO, x.NUM_ACCESS, x.ORDEM_ID,
               CAST(CASE WHEN x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe THEN 1 ELSE 0 END AS BIT) AS ANTES
        INTO #L
        FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x
        WHERE x.NATUREZA = 'D';

        IF @Visao = 'SINTETICO'
        BEGIN
            SET @EtapaAtual = 'Sintético';
            DROP TABLE IF EXISTS #S;
            SELECT CAST(ISNULL(d.NUMERO_GRUPO, 999) AS SMALLINT)                          AS GRUPO_NUMERO,
                   CAST(ISNULL(d.GRUPO_DESCRICAO, N'Sem conta do plano') AS NVARCHAR(80)) AS GRUPO,
                   CAST(ISNULL(d.NUMERO_SUBGRUPO, 0) AS SMALLINT)                        AS SUBGRUPO_NUMERO,
                   CAST(ISNULL(d.SUBGRUPO_DESCRICAO, N'') AS NVARCHAR(80))               AS SUBGRUPO,
                   CAST(ISNULL(d.CODIGO, '') AS VARCHAR(12))                             AS CONTA_CODIGO,
                   d.CONTA_NOME                                                          AS CONTA,
                   CAST(SUM(CASE WHEN d.ANTES = 1 THEN d.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ANTERIOR,
                   CAST(SUM(CASE WHEN d.ANTES = 0 THEN d.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS PERIODO,
                   CAST(SUM(d.VALOR) AS DECIMAL(18,2))                                   AS TOTAL,
                   CAST(SUM(CASE WHEN d.ANTES = 0 THEN 1 ELSE 0 END) AS INT)            AS QTD_PERIODO,
                   d.ORDEM
            INTO #S
            FROM (SELECT l.ANTES, l.VALOR, v.NUMERO_GRUPO, v.GRUPO_DESCRICAO, v.NUMERO_SUBGRUPO, v.SUBGRUPO_DESCRICAO, v.CODIGO,
                         CAST(ISNULL(v.DESCRICAO, CASE WHEN l.PLANO_TEXTO <> N'' THEN l.PLANO_TEXTO
                                                       WHEN l.TIPO_LINHA = 'SALDO_INICIAL' THEN N'Saldo inicial de despesas (Access)'
                                                       ELSE N'(sem conta)' END) AS NVARCHAR(200)) AS CONTA_NOME,
                         ISNULL(v.ORDEM_ARVORE, '99.99.999') AS ORDEM
                  FROM #L l
                  LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA) d
            GROUP BY d.NUMERO_GRUPO, d.GRUPO_DESCRICAO, d.NUMERO_SUBGRUPO, d.SUBGRUPO_DESCRICAO, d.CODIGO, d.CONTA_NOME, d.ORDEM;

            SELECT GRUPO_NUMERO, GRUPO, SUBGRUPO_NUMERO, SUBGRUPO, CONTA_CODIGO, CONTA, ANTERIOR, PERIODO, TOTAL, QTD_PERIODO
            FROM #S
            WHERE ANTERIOR <> 0 OR PERIODO <> 0 OR QTD_PERIODO > 0
            ORDER BY ORDEM, CONTA;

            DROP TABLE IF EXISTS #S;
            DROP TABLE IF EXISTS #L;
            RETURN;
        END;

        SET @EtapaAtual = 'Analítico';
        SELECT @Anterior = ISNULL(SUM(l.VALOR), 0) FROM #L l WHERE l.ANTES = 1;

        SELECT l.ORIGEM,
               l.ID_LANCAMENTO,
               l.NUM_ACCESS,
               l.DT_PAGAMENTO,
               l.DT_MOVIMENTO,
               l.DT_VENCIMENTO,
               l.PARCEIRO,
               l.DOCUMENTO,
               l.HISTORICO,
               CAST(cc.DESCRICAO AS NVARCHAR(100))                                     AS CENTRO,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150))                                   AS EMPRESA,
               CAST(ISNULL(v.CODIGO, '') AS VARCHAR(12))                               AS CONTA_CODIGO,
               CAST(ISNULL(v.DESCRICAO, l.PLANO_TEXTO) AS NVARCHAR(200))              AS CONTA,
               CAST(ISNULL(v.GRUPO_DESCRICAO, N'') AS NVARCHAR(80))                   AS GRUPO,
               l.VALOR,
               CAST(@Anterior + SUM(l.VALOR) OVER (ORDER BY l.DT_PAGAMENTO, l.ORIGEM, l.ORDEM_ID ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS ACUMULADO
        FROM #L l
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)       ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v          ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        WHERE l.ANTES = 0
        ORDER BY l.DT_PAGAMENTO, l.ORIGEM, l.ORDEM_ID;

        DROP TABLE IF EXISTS #L;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #S;
            DROP TABLE IF EXISTS #L;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
