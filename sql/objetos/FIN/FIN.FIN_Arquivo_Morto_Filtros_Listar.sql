/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Filtros_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Opções dos filtros da tela Arquivo morto (AM-a), tiradas do que
                existe no próprio arquivo (o arquivo morto não tem ligação com os
                cadastros novos). Permissão: VER em FIN_ARQUIVO_MORTO.
                TIPO: OBRA (VALOR1 empresa, VALOR2 obra), CONTA (VALOR1) e
                PLANO (VALOR1, VALOR2 e VALOR3 = os três níveis); LINHAS =
                quantas linhas usam a opção (sem os resumos "Sd Acum").

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Filtros_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Filtros_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Filtros_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para consultar o arquivo morto.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT x.TIPO, x.VALOR1, x.VALOR2, x.VALOR3, x.LINHAS
        FROM (SELECT CAST('OBRA' AS VARCHAR(10)) AS TIPO, CAST(a.EMPRESA AS NVARCHAR(150)) AS VALOR1, CAST(a.OBRA AS NVARCHAR(150)) AS VALOR2,
                     CAST(N'' AS NVARCHAR(150)) AS VALOR3, SUM(CASE WHEN a.DOCUMENTO <> N'Sd Acum' THEN 1 ELSE 0 END) AS LINHAS
              FROM FIN.Arquivo_Morto a WITH (NOLOCK)
              WHERE a.EMPRESA <> N''
              GROUP BY a.EMPRESA, a.OBRA
              UNION ALL
              SELECT 'CONTA', a.CONTA, N'', N'', SUM(CASE WHEN a.DOCUMENTO <> N'Sd Acum' THEN 1 ELSE 0 END)
              FROM FIN.Arquivo_Morto a WITH (NOLOCK)
              WHERE a.CONTA <> N''
              GROUP BY a.CONTA
              UNION ALL
              SELECT 'PLANO', a.PLANO1, a.PLANO2, a.PLANO3, SUM(CASE WHEN a.DOCUMENTO <> N'Sd Acum' THEN 1 ELSE 0 END)
              FROM FIN.Arquivo_Morto a WITH (NOLOCK)
              WHERE a.PLANO1 <> N''
              GROUP BY a.PLANO1, a.PLANO2, a.PLANO3) x
        ORDER BY x.TIPO, x.VALOR1, x.VALOR2, x.VALOR3;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar o arquivo morto. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
