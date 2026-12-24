/*******************************************************************************
  Objeto      : [FIN].[FIN_Credito_Uso_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usos de um crédito de cliente (P09), também os desfeitos, com a
                parcela que recebeu o valor. PODE_DESFAZER: uso ativo e ação
                ESTORNAR em Contas a receber (desfaz pela FIN_Baixa_Estornar da
                ID_BAIXA). Permissão: VER em FIN_CREDITO ou em FIN_RECEBER.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Credito_Uso_Listar]
    @IdUsuario  INT,
    @IdCredito  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Credito_Uso_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CREDITO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os créditos de clientes.', 1;

        DECLARE @Pode BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'ESTORNAR');

        SET @EtapaAtual = 'Consulta';
        SELECT u.ID_CREDITO_USO, u.ID_CREDITO, u.DT_USO, u.VALOR, u.SITUACAO, u.ID_BAIXA, u.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO,
               CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO, u.USUARIO_CRIACAO, u.DT_CRIACAO,
               CASE u.SITUACAO WHEN 'DESFEITO' THEN u.DT_ALTERACAO END AS DT_DESFEITO, CAST(CASE u.SITUACAO WHEN 'DESFEITO' THEN ISNULL(u.USUARIO_ALTERACAO, N'') ELSE N'' END AS NVARCHAR(100)) AS USUARIO_DESFEITO,
               CAST(CASE WHEN u.SITUACAO = 'ATIVO' AND @Pode = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER
        FROM FIN.Credito_Uso u WITH (NOLOCK)
        INNER JOIN FIN.Parcela p WITH (NOLOCK)    ON p.ID_PARCELA = u.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE u.ID_CREDITO = @IdCredito
        ORDER BY u.ID_CREDITO_USO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os usos do crédito. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
