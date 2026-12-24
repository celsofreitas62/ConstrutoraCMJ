/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Retornos do banco já gravados (B5e), do mais novo para o mais antigo, com a contagem do que
                cada um trouxe. QTD_PENDENTES = títulos que ainda esperam alguém ou a data do crédito.
                VALOR_PAGO = tudo o que o arquivo trouxe como pago, baixado aqui ou não.
                Página do tamanho do parâmetro FIN_LISTA_POR_PAGINA; QTD_TOTAL em cada linha.
                Permissão: VER em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - B7e: ORIGEM e NOME.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Listar]
    @IdUsuario    INT,
    @IdConvenio   INT = NULL,
    @Pagina       INT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Listar]';
    DECLARE @PorPagina  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 50);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE ISNULL(@Pagina, 1) END;
        SET @PorPagina = CASE WHEN @PorPagina < 1 THEN 50 ELSE @PorPagina END;

        SELECT r.ID_RETORNO, r.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.DT_GERACAO, r.DT_CRIACAO, r.USUARIO_CRIACAO,
               r.QTD_TITULOS, r.VALOR_PAGO, q.QTD_REGISTRADOS, q.QTD_RECUSADOS, q.QTD_BAIXADOS, q.QTD_PAGOS, q.QTD_PENDENTES, p.QTD_TOTAL, r.ORIGEM, r.NOME
        FROM (SELECT x.ID_RETORNO, COUNT(*) OVER () AS QTD_TOTAL
              FROM COBR.Retorno x
              WHERE @IdConvenio IS NULL OR x.ID_CONVENIO = @IdConvenio
              ORDER BY x.ID_RETORNO DESC
              OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) p
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = p.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY (SELECT ISNULL(SUM(CASE WHEN i.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0) AS QTD_REGISTRADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0) AS QTD_RECUSADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0) AS QTD_BAIXADOS,
                            ISNULL(SUM(CASE WHEN i.VALOR_PAGO > 0 THEN 1 ELSE 0 END), 0) AS QTD_PAGOS,
                            ISNULL(SUM(CASE WHEN i.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END), 0) AS QTD_PENDENTES
                     FROM COBR.Retorno_Item i WHERE i.ID_RETORNO = r.ID_RETORNO) q
        ORDER BY r.ID_RETORNO DESC;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os retornos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
