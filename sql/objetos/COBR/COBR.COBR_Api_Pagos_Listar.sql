/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Situação da consulta dos boletos pagos na API do Sicredi (B7f), uma linha por convênio, para a
                tela Boletos (COB-0001). Nenhuma linha = nenhuma empresa usa a API em produção.
                ESTADO: DESLIGADA (COBR_API_LIGADA em N ou COBR_API_PAGOS_MINUTOS em 0), CONSULTANDO, FALHA
                (a última não deu certo: MENSAGEM diz por quê), NUNCA ou CERTA.
                Permissão: VER em COBR_BOLETO; PODE_CONSULTAR exige IMPORTAR.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Listar]
    @IdUsuario  INT,
    @Agora      DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Listar]';
    DECLARE @Ligada   BIT = CASE WHEN SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 1 AND ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60) > 0 THEN 1 ELSE 0 END;
    DECLARE @Consulta BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());

        SELECT v.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, c.DESCRICAO AS CONTA, k.ESTADO, a.DT_ULTIMA_CERTA, ISNULL(a.FALHAS, 0) AS FALHAS,
               ISNULL(a.MENSAGEM, N'') AS MENSAGEM, CASE WHEN k.ESTADO <> 'DESLIGADA' AND a.DT_PROXIMA > @Agora THEN a.DT_PROXIMA END AS DT_PROXIMA,
               a.ID_REQUISICAO, CAST(CASE WHEN @Consulta = 1 AND k.ESTADO NOT IN ('DESLIGADA', 'CONSULTANDO') THEN 1 ELSE 0 END AS BIT) AS PODE_CONSULTAR
        FROM COBR.fn_COBR_Api_Pagos_Convenios() q
        INNER JOIN COBR.Convenio v WITH (NOLOCK) ON v.ID_CONVENIO = q.ID_CONVENIO
        INNER JOIN BANCO.Conta c   WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN COBR.Api_Pagos a WITH (NOLOCK) ON a.ID_CONVENIO = v.ID_CONVENIO
        -- na captura, DT_ALTERACAO = DT_CAPTURA; a conclusão muda DT_PROXIMA e, se deu certo, DT_ULTIMA_CERTA
        CROSS APPLY (SELECT CASE WHEN @Ligada = 0 THEN 'DESLIGADA'
                                 WHEN a.DT_CAPTURA > DATEADD(MINUTE, -5, @Agora) AND a.DT_ALTERACAO = a.DT_CAPTURA AND a.DT_PROXIMA = DATEADD(MINUTE, 30, a.DT_CAPTURA)
                                      AND ISNULL(a.DT_ULTIMA_CERTA, '19000101') < a.DT_CAPTURA THEN 'CONSULTANDO'
                                 WHEN ISNULL(a.MENSAGEM, N'') <> N'' OR a.FALHAS > 0 THEN 'FALHA'
                                 WHEN a.DT_ULTIMA_CERTA IS NULL THEN 'NUNCA'
                                 ELSE 'CERTA' END AS ESTADO) k
        ORDER BY EMPRESA, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível ver a consulta dos boletos pagos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
