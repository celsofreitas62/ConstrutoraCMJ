/*******************************************************************************
  Objeto      : [FIN].[FIN_Documento_Aviso_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Rotina agendada DOCUMENTO_AVISO (todo dia às 07:20; P37 e P38):
                um e-mail para o grupo FIN_DOCS_AVISO_GRUPO com as contas a
                pagar sem nota fiscal e os anexos vencidos ou a vencer
                (fn_FIN_Documento_Aviso). Sem nada a avisar ou com o grupo
                vazio, não manda. Até 50 linhas por quadro; o resto é contado.
                @Hoje e @bRunLocal só para teste (no LOCAL a chave do e-mail
                não se repete).
  Changelog:
    v1.0 (22/12/2026) - Criação (P37 e P38, versão 3.6).
  Homologação (LOCAL):
    -- ver sql/testes/FIN/P37_Homologacao_Documentos.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Documento_Aviso_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Documento_Aviso_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Grupo';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Grupo      VARCHAR(30)   = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_DOCS_AVISO_GRUPO'), N''))));
    DECLARE @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @QtdNota INT, @QtdVal INT, @TabNota NVARCHAR(MAX), @TabVal NVARCHAR(MAX);
    DECLARE @Tabela NVARCHAR(200) = N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse">';
    DECLARE @d TABLE (GRUPO VARCHAR(10), ORDEM INT, ID_REGISTRO BIGINT, NOME NVARCHAR(200), DETALHE NVARCHAR(400), DATA DATE, DIAS INT, VALOR DECIMAL(18,2));

    BEGIN TRY
        IF @Grupo = '' RETURN;

        SET @EtapaAtual = 'Levantamento';
        INSERT INTO @d (GRUPO, ORDEM, ID_REGISTRO, NOME, DETALHE, DATA, DIAS, VALOR)
        SELECT f.GRUPO, ROW_NUMBER() OVER (PARTITION BY f.GRUPO ORDER BY f.DATA, f.NOME, f.ID_REGISTRO), f.ID_REGISTRO, f.NOME, f.DETALHE, f.DATA, f.DIAS, f.VALOR
        FROM FIN.fn_FIN_Documento_Aviso(@Hoje) f
        OPTION (RECOMPILE);
        SELECT @QtdNota = ISNULL(SUM(CASE WHEN GRUPO = 'NOTA' THEN 1 ELSE 0 END), 0),
               @QtdVal  = ISNULL(SUM(CASE WHEN GRUPO = 'VALIDADE' THEN 1 ELSE 0 END), 0) FROM @d;
        IF @QtdNota + @QtdVal = 0 RETURN;

        SET @Para = SIS.fn_SIS_Emails_Do_Grupo(@Grupo);
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de documentos não enviado: o grupo de e-mail do parâmetro FIN_DOCS_AVISO_GRUPO está sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SET @EtapaAtual = 'E-mail';
        SELECT @TabNota = STRING_AGG(CAST(N'<tr><td>' + CONVERT(NVARCHAR(10), d.DATA, 103) + CASE WHEN d.DIAS < 0 THEN N' (vencida)' ELSE N'' END
                                          + N'</td><td>' + CONVERT(NVARCHAR(20), d.ID_REGISTRO) + N'</td><td>' + SIS.fn_SIS_Texto_HTML(d.NOME)
                                          + N'</td><td align="right">' + SIS.fn_SIS_Formatar_Moeda(d.VALOR) + N'</td></tr>' AS NVARCHAR(MAX)), N'') WITHIN GROUP (ORDER BY d.ORDEM)
        FROM @d d WHERE d.GRUPO = 'NOTA' AND d.ORDEM <= 50;
        SELECT @TabVal = STRING_AGG(CAST(N'<tr><td>' + CONVERT(NVARCHAR(10), d.DATA, 103) + CASE WHEN d.DIAS < 0 THEN N' (vencido)' ELSE N'' END
                                         + N'</td><td>' + SIS.fn_SIS_Texto_HTML(d.NOME) + N'</td><td>' + SIS.fn_SIS_Texto_HTML(d.DETALHE) + N'</td></tr>' AS NVARCHAR(MAX)), N'') WITHIN GROUP (ORDER BY d.ORDEM)
        FROM @d d WHERE d.GRUPO = 'VALIDADE' AND d.ORDEM <= 50;

        SET @Texto = CASE WHEN @QtdNota > 0 THEN N'<p><b>Contas a pagar sem a nota fiscal: ' + CONVERT(NVARCHAR(10), @QtdNota) + N'</b></p>' + @Tabela
                          + N'<tr><th>Vencimento</th><th>Lançamento</th><th>Parceiro</th><th>Valor</th></tr>' + @TabNota + N'</table>'
                          + CASE WHEN @QtdNota > 50 THEN N'<p>E mais ' + CONVERT(NVARCHAR(10), @QtdNota - 50) + N'.</p>' ELSE N'' END
                          + N'<p>Para resolver: informe o número da nota no campo Documento ou anexe a nota no lançamento. Se a despesa não tem nota, marque "Dispensa nota fiscal" na conta, em Cadastros › Plano de contas.</p>' ELSE N'' END
                   + CASE WHEN @QtdVal > 0 THEN N'<p><b>Documentos vencidos ou a vencer: ' + CONVERT(NVARCHAR(10), @QtdVal) + N'</b></p>' + @Tabela
                          + N'<tr><th>Validade</th><th>De quem</th><th>Documento</th></tr>' + @TabVal + N'</table>'
                          + CASE WHEN @QtdVal > 50 THEN N'<p>E mais ' + CONVERT(NVARCHAR(10), @QtdVal - 50) + N'.</p>' ELSE N'' END
                          + N'<p>Para resolver: anexe o documento novo com a validade dele, com o mesmo tipo e a mesma descrição, ou exclua o antigo.</p>' ELSE N'' END
                   + N'<p>A lista completa está na tela inicial, no quadro Documentos.</p>';
        SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Documentos: notas que faltam e validades', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
        SET @Assunto = LEFT(@Sistema + N' - Documentos de ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N': ' + CONVERT(NVARCHAR(10), @QtdNota) + N' sem nota fiscal, '
                            + CONVERT(NVARCHAR(10), @QtdVal) + N' com validade vencida ou a vencer', 400);
        SET @Chave   = N'DOCUMENTO_AVISO_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                     + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'DOCUMENTO_AVISO',
             @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
