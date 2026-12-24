/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Conexao_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Conta e ambiente para o botão "Testar conexão" da tela Convênios (B7b3).
                Não grava nada nem fala com o banco: quem faz o login é o programa
                (Infra/SicrediLogin.cs). @Ambiente tem de ser um dos que este sistema
                pode usar (fn_COBR_Api_Ambiente, regra 6). Permissão: ALTERAR em
                COBR_CONVENIO. Devolve 1 linha.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7b3).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = 2, @IdConvenio = 1, @Ambiente = 'SIMULADOR';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Conexao_Obter]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Ambiente    VARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Conexao_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para testar a conexão com o Sicredi.';

        IF @Recusa = N''
        BEGIN
            SELECT @Cooperativa = v.COOPERATIVA, @Posto = v.POSTO, @Beneficiario = v.BENEFICIARIO
            FROM COBR.Convenio v WITH (NOLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
            IF @Beneficiario IS NULL SET @Recusa = N'Convênio não encontrado.';
        END;

        IF @Recusa = N'' AND ISNULL(@Ambiente, '') NOT IN (COBR.fn_COBR_Api_Ambiente(0), COBR.fn_COBR_Api_Ambiente(1))
            SET @Recusa = N'Este sistema não pode usar esse ambiente do Sicredi.';

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO, @Recusa AS MENSAGEM, @IdConvenio AS ID,
               @Ambiente AS AMBIENTE, @Cooperativa AS COOPERATIVA, @Posto AS POSTO, @Beneficiario AS BENEFICIARIO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível testar a conexão. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID,
               @Ambiente AS AMBIENTE, @Cooperativa AS COOPERATIVA, @Posto AS POSTO, @Beneficiario AS BENEFICIARIO;
    END CATCH;
END;
GO
