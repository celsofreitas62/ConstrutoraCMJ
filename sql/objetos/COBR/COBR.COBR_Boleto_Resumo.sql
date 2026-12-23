/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Quadros do alto da tela Boletos (COB-0001): quantidade e valor em cada situação,
                com os mesmos filtros da lista, menos a situação. O valor não soma homologação.
                Uma linha. EMPRESAS (JSON): as que têm convênio ou boleto, para o filtro.
                Permissão: VER em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c1).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Resumo @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT           = NULL,
    @CampoData  VARCHAR(12)   = 'VENCIMENTO',
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Ambiente   VARCHAR(12)   = 'TODOS',
    @Busca      NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Resumo]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = SYSDATETIME();
    DECLARE @Empresas   NVARCHAR(MAX);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver esta tela.', 1;

        SET @EtapaAtual = 'Validação';
        SET @CampoData = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'EMISSAO' THEN 'EMISSAO' ELSE 'VENCIMENTO' END;
        SET @Ambiente  = CASE UPPER(ISNULL(@Ambiente, '')) WHEN 'PRODUCAO' THEN 'PRODUCAO' WHEN 'HOMOLOGACAO' THEN 'HOMOLOGACAO' ELSE 'TODOS' END;
        IF @De > @Ate
            THROW 50001, N'A data inicial do período é depois da final.', 1;

        SET @EtapaAtual = 'Empresas';
        SET @Empresas = ISNULL((SELECT e.ID_EMPRESA AS id, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS nome
                                FROM CAD.Empresa e WITH (NOLOCK)
                                WHERE EXISTS (SELECT 1 FROM COBR.Boleto b WITH (NOLOCK) WHERE b.ID_EMPRESA = e.ID_EMPRESA)
                                   OR EXISTS (SELECT 1 FROM COBR.Convenio v WITH (NOLOCK) INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA WHERE c.ID_EMPRESA = e.ID_EMPRESA)
                                ORDER BY nome FOR JSON PATH), N'[]');

        SET @EtapaAtual = 'Resumo';
        SELECT r.QTD_EMITIDO, r.VALOR_EMITIDO, r.QTD_ENVIADO, r.VALOR_ENVIADO, r.QTD_REGISTRADO, r.VALOR_REGISTRADO, r.QTD_VENCIDOS, r.VALOR_VENCIDOS,
               r.QTD_PAGO_PENDENTE, r.VALOR_PAGO_PENDENTE, r.QTD_BAIXA_PEDIDA, r.VALOR_BAIXA_PEDIDA, r.QTD_RECUSADO, r.VALOR_RECUSADO,
               @Empresas AS EMPRESAS
        FROM (SELECT
                 ISNULL(SUM(CASE WHEN f.SITUACAO = 'EMITIDO' THEN 1 ELSE 0 END), 0) AS QTD_EMITIDO, ISNULL(SUM(CASE WHEN f.SITUACAO = 'EMITIDO' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_EMITIDO,
                 ISNULL(SUM(CASE WHEN f.SITUACAO = 'ENVIADO' THEN 1 ELSE 0 END), 0) AS QTD_ENVIADO, ISNULL(SUM(CASE WHEN f.SITUACAO = 'ENVIADO' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_ENVIADO,
                 ISNULL(SUM(CASE WHEN f.SITUACAO = 'REGISTRADO' THEN 1 ELSE 0 END), 0) AS QTD_REGISTRADO, ISNULL(SUM(CASE WHEN f.SITUACAO = 'REGISTRADO' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_REGISTRADO,
                 ISNULL(SUM(CASE WHEN f.VENCIDO = 1 THEN 1 ELSE 0 END), 0) AS QTD_VENCIDOS, ISNULL(SUM(CASE WHEN f.VENCIDO = 1 AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_VENCIDOS,
                 ISNULL(SUM(CASE WHEN f.PAGO_PENDENTE <> N'' THEN 1 ELSE 0 END), 0) AS QTD_PAGO_PENDENTE, ISNULL(SUM(CASE WHEN f.PAGO_PENDENTE <> N'' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_PAGO_PENDENTE,
                 ISNULL(SUM(CASE WHEN f.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), 0) AS QTD_BAIXA_PEDIDA, ISNULL(SUM(CASE WHEN f.SITUACAO = 'BAIXA_PEDIDA' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_BAIXA_PEDIDA,
                 ISNULL(SUM(CASE WHEN f.SITUACAO = 'RECUSADO' THEN 1 ELSE 0 END), 0) AS QTD_RECUSADO, ISNULL(SUM(CASE WHEN f.SITUACAO = 'RECUSADO' AND f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) AS VALOR_RECUSADO
              FROM COBR.fn_COBR_Boleto_Filtro(@IdEmpresa, @CampoData, @De, @Ate, @Ambiente, @Busca, @Hoje) f) r
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar os boletos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
