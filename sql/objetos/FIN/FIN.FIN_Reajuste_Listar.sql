/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Histórico dos reajustes das parcelas de venda (P33a2), do mais
                novo para o mais antigo: índice e mês, número-índice, a partir
                de qual vencimento, empresa, quantidade, total antes e depois,
                situação, quem fez e quando, e se ainda dá para desfazer
                (PODE_DESFAZER: o mais novo do índice, aplicado, sem parcela que
                mudou depois). @Meses = quantos meses para trás (padrão 24).
                Permissão: VER em FIN_REAJUSTE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Listar]
    @IdUsuario  INT,
    @Meses      INT = 24
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os reajustes.', 1;
        SET @Meses = CASE WHEN ISNULL(@Meses, 24) BETWEEN 1 AND 600 THEN @Meses ELSE 24 END;

        SELECT r.ID_REAJUSTE, i.CODIGO AS INDICE, r.MES_INDICE, r.NUMERO_INDICE, r.VENCIMENTO_DE, r.INCLUI_VENCIDAS, r.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), ISNULL(e.RAZAO_SOCIAL, N'Todas')) AS EMPRESA,
               r.QTD_PARCELAS, r.VALOR_ANTES, r.VALOR_DEPOIS, CAST(r.VALOR_DEPOIS - r.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
               r.SITUACAO, r.MOTIVO_DESFEITO, r.DT_DESFEITO, r.USUARIO_DESFEITO, r.ID_LOTE, r.DT_CRIACAO, r.USUARIO_CRIACAO,
               CAST(CASE WHEN r.SITUACAO = 'APLICADO'
                          AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste x WHERE x.ID_INDICE = r.ID_INDICE AND x.SITUACAO = 'APLICADO' AND x.ID_REAJUSTE <> r.ID_REAJUSTE
                                            AND (x.MES_INDICE > r.MES_INDICE OR (x.MES_INDICE = r.MES_INDICE AND x.ID_REAJUSTE > r.ID_REAJUSTE)))
                          AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste_Item it INNER JOIN FIN.Parcela p ON p.ID_PARCELA = it.ID_PARCELA
                                          WHERE it.ID_REAJUSTE = r.ID_REAJUSTE AND (p.VALOR <> it.VALOR_DEPOIS OR p.SITUACAO <> 'ABERTA' OR p.VALOR_BAIXADO <> 0))
                         THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER
        FROM FIN.Reajuste r WITH (NOLOCK)
        INNER JOIN CAD.Indice i WITH (NOLOCK) ON i.ID_INDICE = r.ID_INDICE
        LEFT JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = r.ID_EMPRESA
        WHERE r.DT_CRIACAO >= DATEADD(MONTH, -@Meses, SYSDATETIME())
        ORDER BY r.MES_INDICE DESC, r.ID_REAJUSTE DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os reajustes. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
