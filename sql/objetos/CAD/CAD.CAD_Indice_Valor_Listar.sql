/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Valor_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Meses de um índice (P33a1), do mais novo para o mais antigo,
                com a variação, o número-índice, a origem, o acumulado em 12
                meses e no ano (calculados pelo número-índice) e o próximo mês
                que falta (PROXIMO_MES, na primeira linha). @IdIndice NULL = o
                primeiro índice ativo (INCC-M). @Meses = quantos meses (padrão
                36). Permissão: VER em CAD_INDICE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Valor_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Valor_Listar]
    @IdUsuario  INT,
    @IdIndice   INT = NULL,
    @Meses      INT = 36
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[CAD].[CAD_Indice_Valor_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os índices.', 1;

        SET @IdIndice = ISNULL(@IdIndice, (SELECT TOP (1) i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.ID_INDICE));
        SET @Meses = CASE WHEN ISNULL(@Meses, 36) BETWEEN 1 AND 1200 THEN @Meses ELSE 36 END;

        SELECT TOP (@Meses)
               i.ID_INDICE, i.CODIGO, i.NOME, i.CASAS_CALCULO,
               v.ID_INDICE_VALOR, v.MES, v.VARIACAO_PERC, v.NUMERO_INDICE, v.ORIGEM, v.OBSERVACAO,
               CAST(CASE WHEN a12.NUMERO_INDICE > 0 THEN (v.NUMERO_INDICE / a12.NUMERO_INDICE - 1) * 100 END AS DECIMAL(9,2)) AS ACUMULADO_12M,
               CAST(CASE WHEN dez.NUMERO_INDICE > 0 THEN (v.NUMERO_INDICE / dez.NUMERO_INDICE - 1) * 100 END AS DECIMAL(9,2)) AS ACUMULADO_ANO,
               ISNULL(v.USUARIO_ALTERACAO, v.USUARIO_CRIACAO) AS USUARIO, ISNULL(v.DT_ALTERACAO, v.DT_CRIACAO) AS DT_GRAVACAO,
               CASE WHEN ROW_NUMBER() OVER (ORDER BY v.MES DESC) = 1 THEN DATEADD(MONTH, 1, v.MES) END AS PROXIMO_MES
        FROM CAD.Indice i WITH (NOLOCK)
        INNER JOIN CAD.Indice_Valor v WITH (NOLOCK) ON v.ID_INDICE = i.ID_INDICE
        LEFT JOIN CAD.Indice_Valor a12 WITH (NOLOCK) ON a12.ID_INDICE = v.ID_INDICE AND a12.MES = DATEADD(MONTH, -12, v.MES)
        LEFT JOIN CAD.Indice_Valor dez WITH (NOLOCK) ON dez.ID_INDICE = v.ID_INDICE AND dez.MES = DATEFROMPARTS(YEAR(v.MES) - 1, 12, 1)
        WHERE i.ID_INDICE = @IdIndice
        ORDER BY v.MES DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os índices. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
