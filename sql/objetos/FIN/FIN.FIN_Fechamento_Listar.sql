/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fechamento contábil do mês (P31, tela FIN_FECHAMENTO, FIN-0016):
                uma linha por empresa que vai para a contabilidade
                (CAD.Empresa.LIVRO_CONTABIL = 1), com a situação do mês, o que
                falta (CONFERENCIA, JSON: item, nivel, qtd, valor), a última
                entrega do livro caixa e quantos documentos há para o pacote.
                @Mes: qualquer dia do mês (padrão: mês passado).
                Permissão: VER em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Listar]
    @IdUsuario  INT,
    @Mes        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @De         DATE, @Ate DATE;
    DECLARE @PodeFechar BIT, @PodeReabrir BIT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o fechamento contábil.', 1;
        SET @Mes = ISNULL(@Mes, EOMONTH(@Hoje, -1));
        SET @De  = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Ate = EOMONTH(@Mes);
        SET @PodeFechar  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'INCLUIR');
        SET @PodeReabrir = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'REABRIR');

        SET @EtapaAtual = 'Conferência';
        CREATE TABLE #F (ID_EMPRESA INT NOT NULL, ITEM VARCHAR(20) NOT NULL, NIVEL VARCHAR(10) NOT NULL, QTD INT NOT NULL, VALOR DECIMAL(18,2) NULL);
        DECLARE @Id INT = 0;
        WHILE 1 = 1
        BEGIN
            SELECT @Id = MIN(e.ID_EMPRESA) FROM CAD.Empresa e WHERE e.ID_EMPRESA > @Id AND e.LIVRO_CONTABIL = 1 AND e.ATIVO = 1 AND e.DT_EXCLUSAO IS NULL;
            IF @Id IS NULL BREAK;
            INSERT INTO #F (ID_EMPRESA, ITEM, NIVEL, QTD, VALOR)
            SELECT @Id, c.ITEM, c.NIVEL, COUNT(*), SUM(ABS(c.VALOR))
            FROM FIN.fn_FIN_Fechamento_Conferencia(@Id, @De) c
            GROUP BY c.ITEM, c.NIVEL
            OPTION (RECOMPILE);
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(150)) AS EMPRESA, @De AS MES,
               CAST(ISNULL(m.FECHADO, 0) AS BIT) AS FECHADO, m.DT_FECHAMENTO, ISNULL(m.USUARIO_FECHAMENTO, N'') AS USUARIO_FECHAMENTO, ISNULL(m.OBSERVACAO, N'') AS OBSERVACAO,
               m.DT_REABERTURA, ISNULL(m.USUARIO_REABERTURA, N'') AS USUARIO_REABERTURA, ISNULL(m.MOTIVO_REABERTURA, N'') AS MOTIVO_REABERTURA,
               CAST(CASE WHEN @Ate < @Hoje THEN 1 ELSE 0 END AS BIT) AS MES_TERMINADO,
               CAST(ISNULL((SELECT SUM(f.QTD) FROM #F f WHERE f.ID_EMPRESA = e.ID_EMPRESA AND f.NIVEL = 'PENDENCIA'), 0) AS INT) AS QTD_PENDENCIAS,
               CAST(ISNULL((SELECT f.ITEM AS item, f.NIVEL AS nivel, f.QTD AS qtd, f.VALOR AS valor FROM #F f WHERE f.ID_EMPRESA = e.ID_EMPRESA ORDER BY f.ITEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS NVARCHAR(MAX)) AS CONFERENCIA,
               en.DT_HORA_ENTREGA, ISNULL(en.DESTINATARIO, N'') AS DESTINATARIO, ISNULL(en.FORMA, '') AS FORMA_ENTREGA,
               CAST(ISNULL((SELECT COUNT(DISTINCT a.ID_ANEXO)
                            FROM FIN.Baixa b WITH (NOLOCK)
                            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                            INNER JOIN SIS.Anexo a      WITH (NOLOCK) ON a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = l.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
                            WHERE b.DT_PAGAMENTO BETWEEN @De AND @Ate AND l.ID_EMPRESA = e.ID_EMPRESA AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL')), 0) AS INT) AS QTD_ARQUIVOS,
               @PodeFechar AS PODE_FECHAR, @PodeReabrir AS PODE_REABRIR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'EXPORTAR') AS PODE_BAIXAR
        FROM CAD.Empresa e WITH (NOLOCK)
        LEFT JOIN FIN.Mes_Fechado m WITH (NOLOCK) ON m.ID_EMPRESA = e.ID_EMPRESA AND m.MES = @De
        OUTER APPLY (SELECT TOP (1) v.DT_HORA_ENTREGA, v.DESTINATARIO, v.FORMA FROM FIN.Livro_Entrega v WITH (NOLOCK)
                     WHERE v.SITUACAO = 'ENTREGUE' AND (v.ID_EMPRESA = e.ID_EMPRESA OR v.ID_EMPRESA IS NULL) AND v.DT_DE <= @De AND v.DT_ATE >= @Ate
                     ORDER BY v.DT_HORA_ENTREGA DESC, v.ID_LIVRO_ENTREGA DESC) en
        WHERE e.LIVRO_CONTABIL = 1 AND e.ATIVO = 1 AND e.DT_EXCLUSAO IS NULL
        ORDER BY EMPRESA;
        DROP TABLE IF EXISTS #F;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #F;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir o mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
