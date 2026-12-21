/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Aviso_Teste]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Quadro em HTML que vai no topo de todo e-mail desviado pelo
                modo teste (banco _LOCAL ou AMBIENTE = TESTE): avisa que é
                teste e mostra para quem o e-mail iria em produção. Texto do
                destinatário escapado (fn_SIS_Texto_HTML). Estilo inline
                (e-mail não usa folha de estilo). Nunca NULL.
                No AMBIENTE = TESTE com AMBIENTE_TESTE_DICAS = S, acrescenta
                as dicas de configuração do tipo e as que valem para todos
                (SIS.Email_Tipo_Dica). Usada só pelo SIS_Email_Enfileirar.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b1).
    v1.1 (28/11/2026) - Etapa P28b2: dicas de configuração do tipo de e-mail.
    v1.2 (21/12/2026) - P50: as dicas citam o número de cada parâmetro.

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Aviso_Teste(N'a@b.com.br', 'COMUNICADO', 'VERSAO_AVISO');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Aviso_Teste] (@ParaOriginal NVARCHAR(4000), @Tipo VARCHAR(30), @Grupo VARCHAR(30))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Ambiente NVARCHAR(20) = UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N''))));
    DECLARE @Onde     NVARCHAR(200) = CASE WHEN @Ambiente = N'TESTE' THEN N'ambiente de teste (homologação)' ELSE N'banco de desenvolvimento' END;
    DECLARE @Dicas    NVARCHAR(MAX) = N'';

    IF @Ambiente = N'TESTE' AND SIS.fn_SIS_Parametro_SN('AMBIENTE_TESTE_DICAS') = 1
        SELECT @Dicas = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), N'<li>' + SIS.fn_SIS_Texto_HTML(SIS.fn_SIS_Parametro_Numerar(LTRIM(RTRIM(x.value)))) + N'</li>'), N'')
                               WITHIN GROUP (ORDER BY CASE WHEN d.TIPO = '*' THEN 1 ELSE 0 END, x.ordinal), N'')
        FROM SIS.Email_Tipo_Dica d
        CROSS APPLY STRING_SPLIT(d.DICAS, N'|', 1) x
        WHERE d.ATIVO = 1 AND d.TIPO IN ('*', UPPER(ISNULL(@Tipo, ''))) AND LTRIM(RTRIM(x.value)) <> N'';

    RETURN CONVERT(NVARCHAR(MAX), N'<div style="border:2px solid #B7791F;background:#FFF8E1;color:#5C3D00;padding:10px 14px;margin:0 0 16px 0;font-family:Arial,Helvetica,sans-serif;font-size:13px;line-height:1.5">')
         + N'<b>E-MAIL DE TESTE</b> do ' + SIS.fn_SIS_Texto_HTML(ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'sistema')) + N' (' + @Onde + N'). Nada aqui tem valor oficial.<br>'
         + N'Em produção iria para: <b>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(@ParaOriginal, N''), N'(sem destinatário)')) + N'</b><br>'
         + N'Tipo do e-mail: ' + SIS.fn_SIS_Texto_HTML(ISNULL(@Tipo, '')) + CASE WHEN ISNULL(@Grupo, '') <> '' THEN N' · grupo de e-mail: ' + SIS.fn_SIS_Texto_HTML(@Grupo) ELSE N'' END
         + CASE WHEN @Dicas <> N'' THEN N'<div style="margin-top:8px"><b>Dicas: o que pode ser configurado neste e-mail</b><ul style="margin:4px 0 0 18px;padding:0">' + @Dicas + N'</ul></div>' ELSE N'' END
         + N'</div>';
END;
GO
