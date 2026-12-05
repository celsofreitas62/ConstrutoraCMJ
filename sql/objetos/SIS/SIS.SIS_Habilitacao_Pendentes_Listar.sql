/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Pendentes_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Aviso "telas novas esperando liberação" (P30): telas que
                chegaram numa versão nova, nascem desligadas e ninguém
                revisou ainda (DT_HABILITACAO vazia), de módulo na licença.
                Só para o administrador geral (nível 2) e só com o parâmetro
                MODULOS_AVISO_TELAS_NOVAS = S; para os demais devolve a lista
                vazia (sem erro). A API ainda tira as telas que não existem no
                programa (em construção).
                A tela sai do aviso ao ser ligada ou "mantida desligada" na
                tela Sistema › Módulos e telas.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Pendentes_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Pendentes_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Consulta';
    DECLARE @Mostrar    BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) = 2 AND SIS.fn_SIS_Parametro_SN('MODULOS_AVISO_TELAS_NOVAS') = 1
            SET @Mostrar = 1;

        SELECT CAST(i.CODIGO AS VARCHAR(40))   AS CODIGO,
               CAST(i.NOME AS NVARCHAR(80))    AS NOME,
               CAST(m.NOME AS NVARCHAR(60))    AS MODULO_NOME,
               CAST(i.CAMINHO AS VARCHAR(200)) AS CAMINHO,
               i.DT_CRIACAO
        FROM SIS.Item i WITH (NOLOCK)
        INNER JOIN SIS.Modulo m WITH (NOLOCK) ON m.ID_MODULO = i.ID_MODULO
        WHERE @Mostrar = 1
          AND i.TIPO = 'TELA'
          AND i.ATIVO = 1
          AND i.HABILITADO = 0
          AND i.DT_HABILITACAO IS NULL
          AND m.ATIVO = 1
          AND m.LIBERADO_LICENCA = 1
        ORDER BY m.ORDEM_MENU, i.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as telas novas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
