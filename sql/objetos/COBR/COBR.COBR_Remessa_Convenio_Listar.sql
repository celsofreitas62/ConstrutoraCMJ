/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Convênios da janela Remessa (tela Boletos, B5d): um por linha, com quantos
                boletos novos e pedidos de baixa podem ir ao banco agora e quantos ficam de
                fora. A regra é a da fn_COBR_Remessa_Boletos, a mesma da prévia e da geração.
                Aparecem os ligados que usam arquivo (CNAB 240) e, com a RECUSA preenchida, os
                que não podem gerar mas têm boleto esperando.
                Permissão: ENVIAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5d).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Convenio_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Remessa_Convenio_Listar]';
    DECLARE @Hoje     DATE          = SYSDATETIME();

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
        THROW 50001, N'Você não tem permissão para enviar boletos ao banco.', 1;

    BEGIN TRY
        SELECT v.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, c.DESCRICAO AS CONTA, h.HOMOLOGACAO,
               q.QTD_ENTRADAS, q.QTD_BAIXAS, q.QTD_FORA, q.VALOR_ENTRADAS, k.RECUSA
        FROM COBR.Convenio v WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY (SELECT CAST(CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END AS BIT) AS HOMOLOGACAO) h
        CROSS APPLY (SELECT ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '01' THEN 1 ELSE 0 END), 0) AS QTD_ENTRADAS,
                            ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '02' THEN 1 ELSE 0 END), 0) AS QTD_BAIXAS,
                            ISNULL(SUM(CASE WHEN f.CODIGO <> '' THEN 1 ELSE 0 END), 0) AS QTD_FORA,
                            CAST(ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '01' THEN b.VALOR ELSE 0 END), 0) AS DECIMAL(18,2)) AS VALOR_ENTRADAS
                     FROM COBR.fn_COBR_Remessa_Boletos(v.ID_CONVENIO, h.HOMOLOGACAO, @Hoje) f
                     INNER JOIN COBR.Boleto b WITH (NOLOCK) ON b.ID_BOLETO = f.ID_BOLETO) q
        CROSS APPLY (SELECT COBR.fn_COBR_Remessa_Recusa(@IdUsuario, v.ID_CONVENIO) AS RECUSA) k
        WHERE (v.SITUACAO <> 'DESLIGADO' AND v.CANAL = 'CNAB240')
           OR q.QTD_ENTRADAS + q.QTD_BAIXAS + q.QTD_FORA > 0
        ORDER BY CASE WHEN k.RECUSA = N'' AND q.QTD_ENTRADAS + q.QTD_BAIXAS > 0 THEN 0 ELSE 1 END, EMPRESA, c.DESCRICAO, v.ID_CONVENIO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os convênios da remessa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
