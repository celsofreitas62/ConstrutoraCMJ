/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Rodape_Parametros]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Linha do rodapé dos e-mails internos com o número dos parâmetros
                que configuram aquele e-mail (P50b-2b), em HTML. @Chaves: chaves
                separadas por espaço; a que não existe é ignorada. Sem nenhuma
                válida, devolve vazio. Usada só pelo SIS_Email_Enfileirar.
                Nunca NULL.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2b).

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Rodape_Parametros('LIXEIRA_AVISO_GRUPO LIXEIRA_AVISO_DIAS');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Rodape_Parametros] (@Chaves VARCHAR(400))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Lista NVARCHAR(MAX);
    DECLARE @Qtd   INT;

    SELECT @Lista = STRING_AGG(CONVERT(NVARCHAR(MAX), N'nº ' + CONVERT(NVARCHAR(10), x.NUMERO)), N', ') WITHIN GROUP (ORDER BY x.NUMERO),
           @Qtd   = COUNT(*)
    FROM (SELECT DISTINCT p.NUMERO
          FROM STRING_SPLIT(ISNULL(@Chaves, ''), ' ') s
          INNER JOIN SIS.Parametro p WITH (NOLOCK) ON p.CHAVE = LTRIM(RTRIM(s.value))
          WHERE LTRIM(RTRIM(s.value)) <> '' AND p.NUMERO > 0) x;

    IF ISNULL(@Qtd, 0) = 0 RETURN N'';

    RETURN N'<div>Configurável ' + CASE WHEN @Qtd = 1 THEN N'no parâmetro ' ELSE N'nos parâmetros ' END + @Lista
         + N' (busque pelo número na tela de Parâmetros do sistema)</div>';
END;
GO
