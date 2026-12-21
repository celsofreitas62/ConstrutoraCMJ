/*******************************************************************************
  Pacote      : P50b - numero do parametro nos campos e telas (SIS_Parametro_Numero_Listar); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 21/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p50 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P50b_Homologacao_Numero_Nas_Telas.sql e os testes das telas (com o rodar.cmd reaberto).
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Parametro_Numero_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Parametro_Numero_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Número de cada parâmetro para as telas mostrarem "nº 37" no
                campo que depende dele (P50b-1, js/layout.js ParametroNumero).
                Qualquer usuário recebe a chave e o número (nunca o valor).
                CAMINHO = tela em que ELE pode abrir o parâmetro (a mesma regra
                da SIS_Parametro_Listar): Parâmetros (administrador geral) ou
                Parâmetros de uso (os dois administradores, só os de nível 1);
                vazio = só mostra o número, sem link e sem a descrição.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-1).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Parametro_Numero_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Parametro_Numero_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Parametro_Numero_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeTodos    BIT           = 0;
    DECLARE @VeUso      BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO', 'VER') = 1
            SET @VeTodos = 1;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO_USO', 'VER') = 1 AND SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1
            SET @VeUso = 1;

        SET @EtapaAtual = 'Consulta';
        SELECT p.CHAVE,
               p.NUMERO,
               CAST(CASE WHEN c.CAMINHO = '' THEN N'' ELSE p.DESCRICAO END AS NVARCHAR(400)) AS DESCRICAO,
               c.CAMINHO
        FROM SIS.Parametro p WITH (NOLOCK)
        CROSS APPLY (SELECT CAST(CASE WHEN @VeTodos = 1 THEN 'sis/parametros.html'
                                      WHEN @VeUso = 1 AND p.NIVEL_MINIMO = 1 THEN 'sis/parametros.html?uso=1'
                                      ELSE '' END AS VARCHAR(200)) AS CAMINHO) c
        WHERE p.NUMERO > 0
        ORDER BY p.NUMERO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os números dos parâmetros. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote p50b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
