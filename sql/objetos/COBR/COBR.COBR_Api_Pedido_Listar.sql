/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Pedidos à API do Sicredi que ainda não terminaram (B7f), para a tela Boletos (COB-0001): os
                parados primeiro. @IdBoleto limita a um boleto (janela do boleto).
                ESTADO: PARADO (espera alguém), SEM_LOGIN (o sistema não entra no Sicredi), TENTANDO
                (falhou e tenta de novo sozinho), CONFIRMANDO (baixa aceita, falta o banco concluir),
                ENVIANDO, DESLIGADA (parâmetro COBR_API_LIGADA em N) ou ESPERANDO. TEXTO: a frase para a tela.
                No máximo 200 linhas; QTD_TOTAL e QTD_PARADOS contam todas.
                Permissão: VER em COBR_BOLETO; PODE_REENVIAR exige ENVIAR.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Listar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Listar]';
    DECLARE @Ligada   BIT = SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA');
    DECLARE @Reenvia  BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SELECT TOP (200) p.ID_API_PEDIDO, p.ID_BOLETO, p.TIPO, k.ESTADO,
               CAST(CASE k.ESTADO
                         WHEN 'PARADO'      THEN CASE WHEN p.MENSAGEM = N'' THEN N'O pedido parou.' ELSE p.MENSAGEM END
                         WHEN 'SEM_LOGIN'   THEN p.MENSAGEM
                         WHEN 'TENTANDO'    THEN p.MENSAGEM
                         WHEN 'CONFIRMANDO' THEN N'O Sicredi aceitou a baixa. Falta ele concluir.'
                         WHEN 'ENVIANDO'    THEN N'Falando com o Sicredi agora.'
                         WHEN 'DESLIGADA'   THEN N'A comunicação com o Sicredi está desligada: o pedido espera.'
                         ELSE N'Vai ao Sicredi em instantes.' END AS NVARCHAR(400)) AS TEXTO,
               p.TENTATIVAS, CASE WHEN p.STATUS = 'PENDENTE' AND k.ESTADO <> 'DESLIGADA' THEN p.PROXIMA_TENTATIVA END AS DT_PROXIMA, ISNULL(p.DT_ALTERACAO, p.DT_CRIACAO) AS DT_ULTIMA,
               b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME AS CLIENTE, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, b.DT_VENCIMENTO, b.VALOR, b.HOMOLOGACAO,
               CAST(CASE WHEN p.STATUS = 'ERRO' AND @Reenvia = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_REENVIAR,
               COUNT(*) OVER () AS QTD_TOTAL, SUM(CASE WHEN p.STATUS = 'ERRO' THEN 1 ELSE 0 END) OVER () AS QTD_PARADOS
        FROM COBR.Api_Pedido p WITH (NOLOCK)
        INNER JOIN COBR.Boleto b WITH (NOLOCK) ON b.ID_BOLETO = p.ID_BOLETO
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = b.ID_EMPRESA
        OUTER APPLY (SELECT TOP (1) l.RESULTADO FROM COBR.Api_Pedido_Log l WITH (NOLOCK) WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO ORDER BY l.ID_API_PEDIDO_LOG DESC) u
        CROSS APPLY (SELECT CASE WHEN p.STATUS = 'ERRO' THEN 'PARADO'
                                 WHEN p.STATUS = 'PROCESSANDO' THEN 'ENVIANDO'
                                 WHEN @Ligada = 0 THEN 'DESLIGADA'
                                 WHEN u.RESULTADO = 'SEM_LOGIN' AND p.MENSAGEM <> N'' THEN 'SEM_LOGIN'
                                 WHEN u.RESULTADO IN ('INCERTO', 'NAO_ENVIADO', 'PRESO') AND p.TENTATIVAS > 0 AND p.MENSAGEM <> N'' THEN 'TENTANDO'
                                 WHEN p.TIPO = 'BAIXAR' AND p.DT_ACEITE IS NOT NULL THEN 'CONFIRMANDO'
                                 ELSE 'ESPERANDO' END AS ESTADO) k
        WHERE p.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO')
          AND (@IdBoleto IS NULL OR p.ID_BOLETO = @IdBoleto)
        ORDER BY CASE k.ESTADO WHEN 'PARADO' THEN 0 WHEN 'SEM_LOGIN' THEN 1 WHEN 'TENTANDO' THEN 2 ELSE 3 END, p.ID_API_PEDIDO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os pedidos ao Sicredi. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
