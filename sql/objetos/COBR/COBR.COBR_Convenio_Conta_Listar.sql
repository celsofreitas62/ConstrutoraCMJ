/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Conta_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Contas correntes ativas do Sicredi (banco 748) que ainda não têm convênio de
                cobrança, para a escolha na inclusão (B5b).
                Permissão: VER em COBR_CONVENIO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Conta_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Conta_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Convenio_Conta_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os convênios de cobrança.', 1;

        SELECT c.ID_CONTA, c.DESCRICAO AS CONTA, c.AGENCIA, c.NUMERO, c.NUMERO_DV, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO AND b.CODIGO = '748'
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE c.TIPO = 'CORRENTE' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
          AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONTA = c.ID_CONTA)
        ORDER BY EMPRESA, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as contas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
