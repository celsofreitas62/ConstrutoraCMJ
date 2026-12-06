/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Entregas do livro caixa contábil (P33b2), da mais nova para a
                mais antiga, dos últimos @Meses meses (padrão 24), de uma
                empresa (as de "todas" também aparecem) ou de todas: período,
                modo, totais, forma, destinatário, e-mail, quando e quem,
                arquivo, situação do e-mail na fila, cancelamento, e
                DESATUALIZADA (entrega ativa cuja assinatura refeita hoje, com
                as mesmas regras gravadas, não bate: algo mudou depois de
                entregue) com QTD_LINHAS_ATUAL e SALDO_FINAL_ATUAL.
                Permissão: VER em FIN_LIVRO_CAIXA (recusa por THROW 50001).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT = NULL,
    @Meses      INT = 24
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as entregas do livro caixa.', 1;
        SET @Meses = CASE WHEN ISNULL(@Meses, 24) BETWEEN 1 AND 600 THEN @Meses ELSE 24 END;

        SELECT e.ID_LIVRO_ENTREGA, ISNULL(e.ID_EMPRESA, 0) AS ID_EMPRESA,
               CAST(CASE WHEN e.ID_EMPRESA IS NULL THEN N'Todas as empresas' ELSE ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               e.DT_DE, e.DT_ATE, e.MODO, e.QTD_LINHAS, e.ENTRADAS, e.SAIDAS, e.SALDO_FINAL,
               e.FORMA, e.DESTINATARIO, e.EMAIL_DESTINO, e.DT_HORA_ENTREGA, e.ENVIADO_POR,
               ISNULL(e.ID_ANEXO, 0) AS ID_ANEXO, CAST(ISNULL(an.NOME_ORIGINAL, N'') AS NVARCHAR(260)) AS NOME_ARQUIVO,
               ISNULL(e.ID_EMAIL, 0) AS ID_EMAIL, CAST(ISNULL(f.STATUS, '') AS VARCHAR(12)) AS SITUACAO_EMAIL,
               e.OBSERVACAO, e.SITUACAO, ISNULL(e.MOTIVO_CANCELAMENTO, N'') AS MOTIVO_CANCELAMENTO, e.DT_CANCELAMENTO,
               ISNULL(e.USUARIO_CANCELAMENTO, N'') AS USUARIO_CANCELAMENTO,
               CAST(CASE WHEN e.SITUACAO = 'ENTREGUE' AND a.ASSINATURA <> e.ASSINATURA THEN 1 ELSE 0 END AS BIT) AS DESATUALIZADA,
               CASE WHEN e.SITUACAO = 'ENTREGUE' THEN a.QTD_LINHAS END AS QTD_LINHAS_ATUAL,
               CASE WHEN e.SITUACAO = 'ENTREGUE' THEN a.SALDO_FINAL END AS SALDO_FINAL_ATUAL,
               e.DT_AVISO_DESATUALIZADA
        FROM FIN.Livro_Entrega e WITH (NOLOCK)
        LEFT JOIN CAD.Empresa em  WITH (NOLOCK) ON em.ID_EMPRESA = e.ID_EMPRESA
        LEFT JOIN SIS.Anexo an    WITH (NOLOCK) ON an.ID_ANEXO = e.ID_ANEXO
        LEFT JOIN SIS.Email_Fila f WITH (NOLOCK) ON f.ID_EMAIL = e.ID_EMAIL
        OUTER APPLY (SELECT s.ASSINATURA, s.QTD_LINHAS, s.SALDO_FINAL
                     FROM FIN.fn_FIN_Livro_Assinatura(e.ID_EMPRESA, e.DT_DE, e.DT_ATE, e.MODO, e.CAIXA_CONTABIL, e.SO_CENTRO_CONTABIL, e.INCLUI_SO_CONTABIL) s
                     WHERE e.SITUACAO = 'ENTREGUE') a
        WHERE e.DT_HORA_ENTREGA >= DATEADD(MONTH, -@Meses, SYSDATETIME())
          AND (@IdEmpresa IS NULL OR e.ID_EMPRESA = @IdEmpresa OR e.ID_EMPRESA IS NULL)
        ORDER BY e.DT_ATE DESC, e.DT_HORA_ENTREGA DESC, e.ID_LIVRO_ENTREGA DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as entregas do livro caixa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
