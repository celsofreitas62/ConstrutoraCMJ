/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Histórico dos dados de reajuste informados na ficha de um
                lançamento a receber (R27a), do mais novo para o mais antigo,
                para a janela mostrar e desfazer (FIN_Reajuste_Dados_Desfazer;
                se ainda dá, quem responde é ela, com @SomenteConferir = 1).
                Permissão: VER em FIN_REAJUSTE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os dados de reajuste.', 1;

        SELECT g.ID_REAJUSTE_DADOS, g.SOFRE_REAJUSTE, ISNULL(i.CODIGO, '') AS INDICE, g.MES_BASE, g.QTD_PARCELAS, g.QTD_VALOR_MUDOU, g.VALOR_ANTES, g.VALOR_DEPOIS,
               r.MES_INDICE AS MES_INDICE_USADO, g.MOTIVO, g.SITUACAO, g.MOTIVO_DESFEITO, g.DT_DESFEITO, ISNULL(g.USUARIO_DESFEITO, N'') AS USUARIO_DESFEITO,
               g.ID_LOTE, g.DT_CRIACAO, g.USUARIO_CRIACAO
        FROM FIN.Reajuste_Dados g WITH (NOLOCK)
        LEFT JOIN CAD.Indice i   WITH (NOLOCK) ON i.ID_INDICE = g.ID_INDICE
        LEFT JOIN FIN.Reajuste r WITH (NOLOCK) ON r.ID_REAJUSTE = g.ID_REAJUSTE_USADO
        WHERE g.ID_LANCAMENTO = @IdLancamento
        ORDER BY g.ID_REAJUSTE_DADOS DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os dados de reajuste. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
