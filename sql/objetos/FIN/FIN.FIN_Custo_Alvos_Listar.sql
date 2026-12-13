/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Alvos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Empresas e obras/centros de custo que a tela Financeiro › Custo
                por empresa/obra (FIN_CUSTO, P39) oferece nos filtros: centros
                ativos e os que têm despesa trazida do Access ou paga no
                SisCMJ (obra encerrada continua consultável).
                Permissão: VER em FIN_CUSTO.
                Devolve: ID_EMPRESA, EMPRESA, ID_CENTRO_CUSTO, CODIGO, CENTRO,
                TIPO, ATIVO.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39c).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Custo_Alvos_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Alvos_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Alvos_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @EtapaAtual = 'Lista';
        SELECT e.ID_EMPRESA,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA,
               cc.ID_CENTRO_CUSTO,
               cc.CODIGO,
               CAST(cc.DESCRICAO AS NVARCHAR(100))   AS CENTRO,
               cc.TIPO,
               cc.ATIVO
        FROM CAD.Centro_Custo cc WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = cc.ID_EMPRESA
        WHERE cc.ATIVO = 1
           OR EXISTS (SELECT 1 FROM FIN.Custo_Linha_Migrada m WITH (NOLOCK) WHERE m.ID_CENTRO_CUSTO = cc.ID_CENTRO_CUSTO)
           OR EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_CENTRO_CUSTO = cc.ID_CENTRO_CUSTO AND l.TIPO = 'P')
        ORDER BY e.RAZAO_SOCIAL, cc.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
