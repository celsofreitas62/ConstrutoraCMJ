/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_A_Emitir_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas que a pessoa pode escolher para emitir boleto (B5c2, tela Boletos):
                em aberto, a vencer (o banco não registra vencimento passado), sem boleto e
                sem a marca do site (COBR.fn_COBR_Parcelas_Sem_Boleto), das empresas com a
                cobrança ligada. Quem decide se o boleto sai é a COBR_Boleto_Emitir.
                No máximo 500 linhas; TOTAL_LINHAS diz quantas são ao todo.
                Volta sempre pelo menos uma linha: EMPRESAS (JSON das empresas ligadas) vem
                em todas; sem parcela, ID_PARCELA vem vazio.
                Permissão: INCLUIR em COBR_BOLETO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c2).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_A_Emitir_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT           = NULL,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Busca      NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_A_Emitir_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE          = SYSDATETIME();
    DECLARE @Termo      NVARCHAR(100) = LTRIM(RTRIM(ISNULL(@Busca, N'')));
    DECLARE @Parte      NVARCHAR(320);
    DECLARE @Valor      DECIMAL(18,2);
    DECLARE @Total      INT;
    DECLARE @Empresas   NVARCHAR(MAX);

    DROP TABLE IF EXISTS #E;
    DROP TABLE IF EXISTS #A;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            THROW 50001, N'Você não tem permissão para emitir boletos.', 1;
        IF @De > @Ate
            THROW 50001, N'A data inicial do período é depois da final.', 1;

        SET @EtapaAtual = 'Empresas';
        SELECT e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA,
               CAST(MAX(CASE v.SITUACAO WHEN 'PRODUCAO' THEN 1 ELSE 0 END) AS BIT) AS PRODUCAO
        INTO #E
        FROM COBR.Convenio v
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE v.SITUACAO <> 'DESLIGADO'
        GROUP BY e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL);
        SET @Empresas = ISNULL((SELECT x.ID_EMPRESA AS id, x.EMPRESA AS nome, x.PRODUCAO AS producao FROM #E x ORDER BY x.EMPRESA FOR JSON PATH), N'[]');

        SET @EtapaAtual = 'Parcelas';
        SET @Parte = N'%' + REPLACE(REPLACE(REPLACE(@Termo, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Valor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Termo, N'.', N''), N',', N'.'));
        SELECT s.ID_PARCELA, s.ID_LANCAMENTO, e.EMPRESA, e.PRODUCAO, s.NUMERO, s.QTD_PARCELAS, s.DT_VENCIMENTO, s.SALDO, s.HISTORICO, s.DOCUMENTO, ISNULL(pe.NOME, N'') AS CLIENTE
        INTO #A
        FROM #E e
        CROSS APPLY COBR.fn_COBR_Parcelas_Sem_Boleto(e.ID_EMPRESA) s
        LEFT JOIN CAD.Pessoa pe ON pe.ID_PESSOA = s.ID_PESSOA
        WHERE (@IdEmpresa IS NULL OR e.ID_EMPRESA = @IdEmpresa)
          AND s.DT_VENCIMENTO >= @Hoje
          AND (@De  IS NULL OR s.DT_VENCIMENTO >= @De)
          AND (@Ate IS NULL OR s.DT_VENCIMENTO <= @Ate)
          AND (   @Termo = N''
               OR pe.NOME     COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.HISTORICO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.DOCUMENTO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.SALDO = @Valor
               OR s.ID_LANCAMENTO = TRY_CONVERT(BIGINT, @Termo))
        OPTION (RECOMPILE);
        SET @Total = @@ROWCOUNT;

        SET @EtapaAtual = 'Resultado';
        SELECT a.ID_PARCELA, a.ID_LANCAMENTO, a.EMPRESA, a.PRODUCAO, a.NUMERO, a.QTD_PARCELAS, a.DT_VENCIMENTO, a.SALDO, a.HISTORICO, a.DOCUMENTO, a.CLIENTE,
               @Total AS TOTAL_LINHAS, @Empresas AS EMPRESAS
        FROM (SELECT 1 AS X) u
        LEFT JOIN (SELECT TOP (500) x.* FROM #A x ORDER BY x.DT_VENCIMENTO, x.CLIENTE, x.ID_PARCELA) a ON 1 = 1
        ORDER BY a.DT_VENCIMENTO, a.CLIENTE, a.ID_PARCELA;

        DROP TABLE IF EXISTS #E;
        DROP TABLE IF EXISTS #A;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #E;
            DROP TABLE IF EXISTS #A;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
