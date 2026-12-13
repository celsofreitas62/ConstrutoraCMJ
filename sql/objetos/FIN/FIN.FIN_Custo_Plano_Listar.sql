/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Plano_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Lista da aba "Por plano de contas" da tela Financeiro › Custo
                por empresa/obra (P44a2 / P45; o "Relatório Custos Empresa" do
                Access): o que foi pago e recebido NO PERÍODO, por grupo › conta
                do plano › parceiro, com o % sobre o total do lado:
                  LADO R = grupos de receita (% sobre as receitas do período,
                           como o Plano1 4 do Access, que vem primeiro);
                  LADO D = os demais (% sobre as despesas do período).
                Linha sem conta do plano (Access sem de-para) vai para o grupo
                "Sem conta do plano", no lado da natureza dela.
                Valor = soma do que foi pago e recebido na linha (como o
                ValorMovto = crédito + débito do Access), com 4 casas,
                arredondado no fim. Uma linha por parceiro; a tela soma conta e
                grupo (e esconde os parceiros, se pedido).
                Mesmas validações do FIN_Custo_Resumo. Permissão: VER em
                FIN_CUSTO.
                Devolve: LADO, GRUPO_ORDEM, GRUPO_NUMERO, GRUPO, CONTA_CODIGO,
                CONTA, PARCEIRO, VALOR, PERCENTUAL (0 a 100, 2 casas),
                QTD_LINHAS, VALOR_EXATO (4 casas, para a tela somar).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44a2).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Custo_Plano_Listar @IdUsuario = 2, @IdCentro = 49, @DtDe = '20261101', @DtAte = '20261130';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Plano_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT  = NULL,
    @IdCentro   INT  = NULL,
    @DtDe       DATE = NULL,
    @DtAte      DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Plano_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;
    DECLARE @BaseR      DECIMAL(18,4);
    DECLARE @BaseD      DECIMAL(18,4);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CUSTO_MAX_DIAS'), 3700);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para o relatório (parâmetro FIN_CUSTO_MAX_DIAS).', 1;

        DROP TABLE IF EXISTS #L;
        SET @EtapaAtual = 'Linhas do período';
        SELECT x.NATUREZA, x.VALOR_EXATO, x.ID_PLANO_CONTA, x.PLANO_TEXTO, x.PARCEIRO
        INTO #L
        FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x
        WHERE x.TIPO_LINHA = 'MOVIMENTO'
          AND x.DT_PAGAMENTO >= @DtDe;

        SELECT @BaseR = ISNULL(SUM(CASE WHEN NATUREZA = 'R' THEN VALOR_EXATO ELSE 0 END), 0),
               @BaseD = ISNULL(SUM(CASE WHEN NATUREZA = 'D' THEN VALOR_EXATO ELSE 0 END), 0)
        FROM #L;

        SET @EtapaAtual = 'Agrupar';
        ;WITH D AS (
            SELECT CAST(CASE WHEN v.TIPO = 'RECEITA' THEN 'R' WHEN v.TIPO IS NULL THEN l.NATUREZA ELSE 'D' END AS CHAR(1)) AS LADO,
                   CAST(ISNULL(v.NUMERO_GRUPO, 999) AS SMALLINT)                              AS GRUPO_NUMERO,
                   CAST(ISNULL(v.GRUPO_DESCRICAO, N'Sem conta do plano') AS NVARCHAR(80))     AS GRUPO,
                   CAST(ISNULL(g.ORDEM, 999) AS SMALLINT)                                     AS GRUPO_ORDEM,
                   CAST(ISNULL(v.CODIGO, '') AS VARCHAR(12))                                  AS CONTA_CODIGO,
                   CAST(ISNULL(v.DESCRICAO, CASE WHEN l.PLANO_TEXTO <> N'' THEN l.PLANO_TEXTO ELSE N'(sem conta)' END) AS NVARCHAR(200)) AS CONTA,
                   ISNULL(v.ORDEM_ARVORE, '99.99.999')                                        AS ORDEM_CONTA,
                   CAST(CASE WHEN ISNULL(l.PARCEIRO, N'') = N'' THEN N'(sem parceiro)' ELSE l.PARCEIRO END AS NVARCHAR(150)) AS PARCEIRO,
                   l.VALOR_EXATO
            FROM #L l
            LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT JOIN CAD.Plano_Grupo g WITH (NOLOCK) ON g.ID_PLANO_GRUPO = v.ID_PLANO_GRUPO)
        SELECT d.LADO, d.GRUPO_ORDEM, d.GRUPO_NUMERO, d.GRUPO, d.CONTA_CODIGO, d.CONTA, d.PARCEIRO,
               CAST(SUM(d.VALOR_EXATO) AS DECIMAL(18,2))                                         AS VALOR,
               CAST(ISNULL(100 * SUM(d.VALOR_EXATO) / NULLIF(CASE d.LADO WHEN 'R' THEN @BaseR ELSE @BaseD END, 0), 0) AS DECIMAL(9,2)) AS PERCENTUAL,
               CAST(COUNT(*) AS INT)                                                             AS QTD_LINHAS,
               CAST(SUM(d.VALOR_EXATO) AS DECIMAL(18,4))                                         AS VALOR_EXATO
        FROM D d
        GROUP BY d.LADO, d.GRUPO_ORDEM, d.GRUPO_NUMERO, d.GRUPO, d.CONTA_CODIGO, d.CONTA, d.ORDEM_CONTA, d.PARCEIRO
        ORDER BY CASE d.LADO WHEN 'R' THEN 0 ELSE 1 END, d.GRUPO_ORDEM, d.GRUPO_NUMERO, d.GRUPO, d.ORDEM_CONTA, d.CONTA, d.PARCEIRO;

        DROP TABLE IF EXISTS #L;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
