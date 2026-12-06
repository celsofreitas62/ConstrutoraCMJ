/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Regras do livro caixa contábil lidas dos parâmetros (fonte
                única para o listar, o resumo e as entregas, P33b): MODO
                (FIN_LIVRO_MODO; @Modo informado tem prioridade),
                CAIXA_CONTABIL (FIN_LIVRO_CAIXA_CONTABIL), SO_CENTRO_CONTABIL e
                INCLUI_SO_CONTABIL (S/N). Modo fora de INTEGRADOS/REAL volta
                como veio, para quem chama recusar.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Regras] (@Modo VARCHAR(10))
RETURNS TABLE
AS
RETURN
    SELECT CAST(UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Modo)), ''), ISNULL(NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_LIVRO_MODO'))), N''), N'INTEGRADOS'))) AS VARCHAR(10)) AS MODO,
           CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CAIXA_CONTABIL'), N'Caixa contábil') AS NVARCHAR(60)) AS CAIXA_CONTABIL,
           CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SO_CENTRO_CONTABIL'), N'S')) = N'N' THEN 0 ELSE 1 END AS BIT) AS SO_CENTRO_CONTABIL,
           CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_INCLUI_SO_CONTABIL'), N'S')) = N'N' THEN 0 ELSE 1 END AS BIT) AS INCLUI_SO_CONTABIL;
GO
