/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Parametro_Numerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Põe o número único (P50) na frente de cada parâmetro citado num
                texto: "parâmetro LIXEIRA_AVISO_DIAS" vira "parâmetro
                nº 163 – LIXEIRA_AVISO_DIAS". Usada nos e-mails (dicas de
                configuração e avisos), para ninguém escrever o número à mão.
                Só troca a palavra inteira, em maiúsculas, igual ao nome do
                parâmetro (pode ter pontuação ou parêntese colado). Passar
                texto puro, sem HTML colado no nome. Nunca NULL.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50).

  Homologação:
    -- SELECT SIS.fn_SIS_Parametro_Numerar(N'Quem recebe: parâmetro LIXEIRA_AVISO_GRUPO (Sistema).');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Parametro_Numerar] (@Texto NVARCHAR(MAX))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Saida NVARCHAR(MAX) = N'';

    IF ISNULL(@Texto, N'') = N'' RETURN N'';

    SELECT @Saida = STRING_AGG(CONVERT(NVARCHAR(MAX),
                        CASE WHEN p.NUMERO IS NULL THEN s.value
                             ELSE REPLACE(s.value, t.PALAVRA, N'nº ' + CONVERT(NVARCHAR(10), p.NUMERO) + N' – ' + t.PALAVRA) END), N' ')
                    WITHIN GROUP (ORDER BY s.ordinal)
    FROM STRING_SPLIT(@Texto, N' ', 1) s
    CROSS APPLY (SELECT TRIM(N'.,;:()"' FROM s.value) AS PALAVRA) t
    LEFT JOIN SIS.Parametro p WITH (NOLOCK)
           ON p.CHAVE = CONVERT(VARCHAR(60), LEFT(t.PALAVRA, 60))
          AND t.PALAVRA = CONVERT(NVARCHAR(60), p.CHAVE) COLLATE Latin1_General_BIN2
          AND p.NUMERO > 0;

    RETURN ISNULL(@Saida, N'');
END;
GO
