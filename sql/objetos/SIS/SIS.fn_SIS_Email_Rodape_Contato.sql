/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Rodape_Contato]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Faixa com os contatos da empresa (P11, CAD.Empresa.RODAPE_EMAIL:
                texto livre, uma informação por linha) para o fim dos e-mails a
                clientes e terceiros, em HTML. E-mails e sites viram links; o
                texto digitado é escapado. Mesmo visual da prévia da ficha da
                empresa (js/cad/empresa.js).
                @IdEmpresa: empresa do e-mail. NULL, ou empresa sem o texto:
                usa o da empresa principal da licença. Sem nenhum, devolve
                vazio (o e-mail sai como antes). Quando os contatos não são da
                empresa principal, o nome da empresa aparece acima deles.
                Usada só pelo SIS_Email_Enfileirar. Nunca NULL.

  Changelog:
    v1.0 (22/12/2026) - Criação (P11).

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Rodape_Contato(NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Rodape_Contato] (@IdEmpresa INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Texto  NVARCHAR(1000);
    DECLARE @Nome   NVARCHAR(200);
    DECLARE @Outra  BIT;
    DECLARE @Linhas NVARCHAR(MAX);
    DECLARE @Cor    VARCHAR(7) = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Cor('EMPRESA_COR_SECUNDARIA'), ''), '#A8A8A8');

    SELECT TOP (1) @Texto = REPLACE(LTRIM(RTRIM(e.RODAPE_EMAIL)), NCHAR(13), N''), @Nome = e.RAZAO_SOCIAL,
           @Outra = CASE WHEN p.CNPJ IS NULL THEN 1 ELSE 0 END
    FROM CAD.Empresa e WITH (NOLOCK)
    LEFT JOIN (SELECT le.CNPJ
               FROM SIS.Licenca l WITH (NOLOCK)
               INNER JOIN SIS.Licenca_Empresa le WITH (NOLOCK) ON le.ID_LICENCA = l.ID_LICENCA AND le.PRINCIPAL = 1
               WHERE l.ATIVA = 1) p ON p.CNPJ = e.CNPJ
    WHERE LTRIM(RTRIM(e.RODAPE_EMAIL)) <> N''
      AND (e.ID_EMPRESA = @IdEmpresa OR p.CNPJ IS NOT NULL)
    ORDER BY CASE WHEN e.ID_EMPRESA = @IdEmpresa THEN 0 ELSE 1 END, e.ID_EMPRESA;

    IF ISNULL(@Texto, N'') = N'' RETURN N'';

    -- linha > palavra: e-mail e site viram link; a pontuação do fim fica fora do link
    WITH palavra AS
    (
        SELECT l.ordinal AS LINHA, w.ordinal AS POS, w.value AS PALAVRA,
               CASE WHEN w.value LIKE N'%[.,;:)]' THEN LEFT(w.value, LEN(w.value) - 1) ELSE w.value END AS NUCLEO
        FROM STRING_SPLIT(REPLACE(@Texto, NCHAR(9), N' '), NCHAR(10), 1) l
        CROSS APPLY STRING_SPLIT(l.value, N' ', 1) w
    ),
    marcada AS
    (
        SELECT p.LINHA, p.POS,
               CASE WHEN SIS.fn_SIS_Email_Valido(p.NUCLEO) = 1
                         THEN N'<a href="mailto:' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'" style="color:#555555;">' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'</a>'
                    WHEN p.NUCLEO LIKE N'www._%._%' OR p.NUCLEO LIKE N'http://_%._%' OR p.NUCLEO LIKE N'https://_%._%'
                         THEN N'<a href="' + CASE WHEN p.NUCLEO LIKE N'www.%' THEN N'https://' ELSE N'' END + SIS.fn_SIS_Texto_HTML(p.NUCLEO)
                              + N'" style="color:#555555;">' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'</a>'
                    ELSE SIS.fn_SIS_Texto_HTML(p.NUCLEO) END
               + CASE WHEN LEN(p.NUCLEO) < LEN(p.PALAVRA) THEN RIGHT(p.PALAVRA, 1) ELSE N'' END AS HTML
        FROM palavra p
    ),
    linha AS
    (
        SELECT m.LINHA, STRING_AGG(CONVERT(NVARCHAR(MAX), m.HTML), N' ') WITHIN GROUP (ORDER BY m.POS) AS HTML
        FROM marcada m
        GROUP BY m.LINHA
    )
    SELECT @Linhas = STRING_AGG(CONVERT(NVARCHAR(MAX), x.HTML), N'<br>') WITHIN GROUP (ORDER BY x.LINHA)
    FROM linha x;

    RETURN N'<div style="margin:0 20px;padding:12px 0 14px;border-top:2px solid ' + @Cor
         + N';font-size:12px;line-height:1.6;color:#555555;text-align:justify;">'
         + CASE WHEN @Outra = 1 THEN N'<b>' + SIS.fn_SIS_Texto_HTML(@Nome) + N'</b><br>' ELSE N'' END
         + ISNULL(@Linhas, N'') + N'</div>';
END;
GO
