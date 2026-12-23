/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Remessas geradas (B3c), da mais nova para a mais antiga, com o que dá para fazer em cada
                uma e o lembrete da que falta enviar (fn_COBR_Remessa_Regras).
                @SoPendentes = 1: só as geradas e não enviadas, a mais antiga primeiro (é o
                lembrete da tela). @IdConvenio NULL = todos.
                Página do tamanho do parâmetro FIN_LISTA_POR_PAGINA; QTD_TOTAL em cada linha.
                Permissão: VER em COBR_BOLETO. PODE_* só com ENVIAR.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
    v1.1 (23/12/2026) - B5d: EMPRESA com o nome fantasia, como no resto da tela Boletos.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Listar]
    @IdUsuario    INT,
    @IdConvenio   INT = NULL,
    @SoPendentes  BIT = 0,
    @Pagina       INT = 1,
    @Agora        DATETIME2(0) = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Listar]';
    DECLARE @PorPagina  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 50);
    DECLARE @Envia      BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @SoPendentes = ISNULL(@SoPendentes, 0);
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE ISNULL(@Pagina, 1) END;
        SET @PorPagina = CASE WHEN @PorPagina < 1 THEN 50 ELSE @PorPagina END;
        SET @Envia = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR');

        SELECT r.ID_REMESSA, r.ID_CONVENIO, e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.SITUACAO, r.MOTIVO_SITUACAO,
               r.QTD_ENTRADAS, r.QTD_BAIXAS, r.VALOR_ENTRADAS, r.DT_CRIACAO, r.USUARIO_CRIACAO, r.DT_ENVIO, ISNULL(r.USUARIO_ENVIO, N'') AS USUARIO_ENVIO,
               g.QTD_DOWNLOADS, g.DT_ULTIMO_DOWNLOAD, g.LEMBRETE, g.ATRASADA,
               CAST(CASE WHEN @Envia = 1 AND r.SITUACAO <> 'DESFEITA' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR_ARQUIVO,
               CAST(CASE WHEN @Envia = 1 AND g.MOTIVO_MARCAR = N''   THEN 1 ELSE 0 END AS BIT) AS PODE_MARCAR,   g.MOTIVO_MARCAR,
               CAST(CASE WHEN @Envia = 1 AND g.MOTIVO_DESFAZER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER, g.MOTIVO_DESFAZER,
               p.QTD_TOTAL
        FROM (SELECT x.ID_REMESSA, COUNT(*) OVER () AS QTD_TOTAL
              FROM COBR.Remessa x
              WHERE (@IdConvenio IS NULL OR x.ID_CONVENIO = @IdConvenio) AND (@SoPendentes = 0 OR x.SITUACAO = 'GERADA')
              ORDER BY CASE WHEN @SoPendentes = 1 THEN x.ID_REMESSA END, x.ID_REMESSA DESC
              OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) p
        INNER JOIN COBR.Remessa r  ON r.ID_REMESSA = p.ID_REMESSA
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA
        ORDER BY CASE WHEN @SoPendentes = 1 THEN r.ID_REMESSA END, r.ID_REMESSA DESC;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar as remessas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
