/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Sem_Boleto_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas em aberto da empresa do convênio sem boleto no SisCMJ e sem a marca
                do site, para conferir com o site do Sicredi antes de ligar a cobrança (B5b,
                regra 4). Uma linha por parcela. Regra em COBR.fn_COBR_Parcelas_Sem_Boleto.
                Permissão: VER em COBR_CONVENIO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Sem_Boleto_Listar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Sem_Boleto_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Convenio_Sem_Boleto_Listar]';
    DECLARE @IdEmpresa INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os convênios de cobrança.', 1;
        SELECT @IdEmpresa = c.ID_EMPRESA FROM COBR.Convenio v WITH (NOLOCK) INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA WHERE v.ID_CONVENIO = @IdConvenio;
        IF @IdEmpresa IS NULL
            THROW 50001, N'Convênio não encontrado.', 1;

        SELECT s.ID_PARCELA, s.ID_LANCAMENTO, s.NUMERO, s.QTD_PARCELAS, s.DT_VENCIMENTO, s.SALDO, s.HISTORICO, s.DOCUMENTO, ISNULL(pe.NOME, N'') AS CLIENTE,
               CAST(CASE WHEN s.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS VENCIDA
        FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@IdEmpresa) s
        LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = s.ID_PESSOA
        ORDER BY s.DT_VENCIMENTO, CLIENTE, s.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
