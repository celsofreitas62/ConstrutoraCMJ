/*******************************************************************************
  Objeto      : [FIN].[FIN_Documento_Aviso_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Quadro Documentos da tela inicial (P37 e P38): contas a pagar
                sem nota fiscal e anexos com a validade vencida ou perto de
                vencer (fn_FIN_Documento_Aviso). Precisa de VER na agenda; cada
                linha só vem para quem vê a tela do registro (FIN_PAGAR /
                FIN_RECEBER ou o cadastro dono da tabela).
  Changelog:
    v1.0 (22/12/2026) - Criação (P37 e P38, versão 3.6).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Documento_Aviso_Listar @IdUsuario = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Documento_Aviso_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Documento_Aviso_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Pagar BIT, @Receber BIT, @Empresa BIT, @Pessoa BIT, @Centro BIT, @Conta BIT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a agenda financeira.', 1;
        SET @Pagar   = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @Receber = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @Empresa = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_EMPRESA', 'VER');
        SET @Pessoa  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_PESSOA', 'VER');
        SET @Centro  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_CENTRO_CUSTO', 'VER');
        SET @Conta   = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'VER');

        SET @EtapaAtual = 'Consulta';
        SELECT d.GRUPO, d.TABELA, d.ID_REGISTRO, d.TIPO_LANCAMENTO, d.NOME, d.DETALHE, d.DATA, d.DIAS, d.VALOR, d.BLOQUEIA
        FROM FIN.fn_FIN_Documento_Aviso(@Hoje) d
        WHERE (d.TABELA = N'FIN.Lancamento'   AND ((d.TIPO_LANCAMENTO = 'P' AND @Pagar = 1) OR (d.TIPO_LANCAMENTO = 'R' AND @Receber = 1)))
           OR (d.TABELA = N'CAD.Empresa'      AND @Empresa = 1)
           OR (d.TABELA = N'CAD.Pessoa'       AND @Pessoa = 1)
           OR (d.TABELA = N'CAD.Centro_Custo' AND @Centro = 1)
           OR (d.TABELA = N'BANCO.Conta'      AND @Conta = 1)
        ORDER BY d.GRUPO, d.DATA, d.NOME, d.ID_REGISTRO
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os documentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
