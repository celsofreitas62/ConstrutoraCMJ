/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Movimentos do sistema da conta no período, lado direito da tela
                Bancos › Conciliação (etapa 04i2c): por padrão só os ainda não
                conciliados (@SoNaoConciliados = 1), ativos, sem o saldo
                inicial e não anteriores a ele. Origem como no extrato
                (lançamento e parceiro da baixa, quantidade de baixas do lote,
                outra conta da transferência) e quantas linhas do extrato
                servem para cada um (QTD_LINHAS_CANDIDATAS).
                @Procurar: histórico, documento, parceiro ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (22/12/2026) - R24: cheque em trânsito ainda não conciliado aparece
                        sempre, mesmo emitido antes do período; EM_TRANSITO.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Movimentos_Listar @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
    @IdUsuario         INT,
    @IdConta           INT,
    @De                DATE          = NULL,
    @Ate               DATE          = NULL,
    @SoNaoConciliados  BIT           = 1,
    @Procurar          NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Movimentos_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #MC (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, QTD INT NOT NULL);
        INSERT INTO #MC (ID_MOVIMENTO, QTD)
        SELECT c.ID_MOVIMENTO, COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c GROUP BY c.ID_MOVIMENTO;

        SELECT m.ID_MOVIMENTO, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS DT_MOVIMENTO, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO,
               m.SITUACAO, m.CONCILIADO, m.ID_EXTRATO_LINHA, m.ID_TRANSFERENCIA, m.ID_LOTE,
               ISNULL(o.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(o.LANC_TIPO, '') AS LANCAMENTO_TIPO, ISNULL(o.PESSOA, N'') AS PESSOA,
               ISNULL(o.QTD, 0) AS QTD_BAIXAS, ISNULL(oc.DESCRICAO, N'') AS OUTRA_CONTA,
               ISNULL(mc.QTD, 0) AS QTD_LINHAS_CANDIDATAS,
               CAST(CASE WHEN m.EM_TRANSITO = 1 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS EM_TRANSITO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        LEFT  JOIN #MC mc ON mc.ID_MOVIMENTO = m.ID_MOVIMENTO
        OUTER APPLY (SELECT TOP 1 l.ID_LANCAMENTO, l.TIPO AS LANC_TIPO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA,
                            COUNT(*) OVER () AS QTD
                     FROM FIN.Baixa bx WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
                     WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO
                     ORDER BY bx.ID_BAIXA) o
        OUTER APPLY (SELECT TOP 1 k.DESCRICAO
                     FROM FIN.Transferencia t WITH (NOLOCK)
                     INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = CASE WHEN t.ID_CONTA_ORIGEM = @IdConta THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END
                     WHERE m.ID_TRANSFERENCIA IS NOT NULL AND t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA) oc
        WHERE m.ID_CONTA = @IdConta
          AND (m.DT_MOVIMENTO BETWEEN @De AND @Ate OR (m.EM_TRANSITO = 1 AND m.CONCILIADO = 0 AND m.DT_MOVIMENTO <= @Ate))
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR m.EM_TRANSITO = 1)
          AND (ISNULL(@SoNaoConciliados, 1) = 0 OR (m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO'))
          AND (@Procurar IS NULL OR m.HISTORICO LIKE N'%' + @Procurar + N'%' OR m.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR o.PESSOA LIKE N'%' + @Procurar + N'%' OR (@ProcValor IS NOT NULL AND ABS(m.VALOR) = ABS(@ProcValor)))
        ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO;

        DROP TABLE IF EXISTS #MC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
