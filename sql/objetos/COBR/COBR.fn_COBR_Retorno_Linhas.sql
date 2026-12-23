/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Linhas de um arquivo de retorno, com 240 posições cada (B4a). Aceita fim de linha do
                Windows ou só LF, linha sem os espaços do fim e o caractere de fim de arquivo.
                TAMANHO = tamanho da linha como veio.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Linhas]
(
    @Conteudo  VARCHAR(MAX)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(ROW_NUMBER() OVER (ORDER BY s.ordinal) AS INT) AS N, CAST(s.value AS CHAR(240)) AS T, CAST(DATALENGTH(s.value) AS INT) AS TAMANHO
    FROM STRING_SPLIT(REPLACE(REPLACE(ISNULL(@Conteudo, ''), CHAR(13), ''), CHAR(26), ''), CHAR(10), 1) s
    WHERE s.value <> ''
);
GO
