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
                Usada só pelo SIS_Email_Enfileirar.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b1).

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

    RETURN CONVERT(NVARCHAR(MAX), N'<div style="border:2px solid #B7791F;background:#FFF8E1;color:#5C3D00;padding:10px 14px;margin:0 0 16px 0;font-family:Arial,Helvetica,sans-serif;font-size:13px;line-height:1.5">')
         + N'<b>E-MAIL DE TESTE</b> do ' + SIS.fn_SIS_Texto_HTML(ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'sistema')) + N' (' + @Onde + N'). Nada aqui tem valor oficial.<br>'
         + N'Em produção iria para: <b>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(@ParaOriginal, N''), N'(sem destinatário)')) + N'</b><br>'
         + N'Tipo do e-mail: ' + SIS.fn_SIS_Texto_HTML(ISNULL(@Tipo, '')) + CASE WHEN ISNULL(@Grupo, '') <> '' THEN N' · grupo de e-mail: ' + SIS.fn_SIS_Texto_HTML(@Grupo) ELSE N'' END
         + N'</div>';
END;
GO
