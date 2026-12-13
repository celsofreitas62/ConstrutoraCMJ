/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Primeiro passo de toda saída do menu "Saídas" (P42, conversa
                P39): confere a permissão e devolve o que a API precisa para
                montar o arquivo (cabeçalho e rodapé do padrão de relatórios).
                @Tela  : caminho da tela no menu (SIS.Item.CAMINHO, ex.:
                         fin/lancamentos.html); a ficha manda o caminho da
                         lista que a abre (data-menu).
                @Acao  : IMPRIMIR, EXPORTAR (Excel ou PDF) ou ENVIAR (e-mail).
                Exige VER na tela e a ação pedida. Nada é gravado aqui: o
                registro (SIS.Saida) é feito pelo SIS_Saida_Gravar depois que
                o arquivo fica pronto.
                Devolve 1 linha: SUCESSO, MENSAGEM, ITEM, TELA_NOME,
                CODIGO_CURTO, USUARIO_NOME, USUARIO_EMAIL, RAZAO_SOCIAL, CNPJ,
                SISTEMA_NOME, COR_PRINCIPAL, LOGO_ARQUIVO, IDENTIDADE_PASTA,
                AMBIENTE_TESTE, PDF_MAX_LINHAS, EMAIL_MAX_DESTINATARIOS,
                PASTA_ANEXOS.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Obter @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Obter]
    @IdUsuario  INT,
    @Tela       VARCHAR(200),
    @Acao       VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saida_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Item       VARCHAR(40);
    DECLARE @TelaNome   NVARCHAR(80)  = N'';
    DECLARE @Codigo     VARCHAR(10)   = '';

    BEGIN TRY
        SET @Tela = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));
        SET @Acao = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));

        SELECT TOP (1) @Item = i.CODIGO, @TelaNome = i.NOME, @Codigo = ISNULL(i.CODIGO_CURTO, '')
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND @Item IS NULL
            SET @Msg = N'Esta tela não tem saídas (impressão, Excel, PDF ou e-mail).';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver esta tela.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, @Acao) = 0
            SET @Msg = CASE @Acao
                           WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir nesta tela.'
                           WHEN 'EXPORTAR' THEN N'Você não tem permissão para exportar (Excel ou PDF) nesta tela.'
                           ELSE N'Você não tem permissão para enviar por e-mail nesta tela.'
                       END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' THEN 1 ELSE 0 END AS BIT)                         AS SUCESSO,
               CAST(@Msg AS NVARCHAR(400))                                               AS MENSAGEM,
               CAST(ISNULL(@Item, '') AS VARCHAR(40))                                    AS ITEM,
               CAST(ISNULL(@TelaNome, N'') AS NVARCHAR(80))                              AS TELA_NOME,
               CAST(ISNULL(@Codigo, '') AS VARCHAR(10))                                  AS CODIGO_CURTO,
               CAST(ISNULL(u.NOME, N'') AS NVARCHAR(100))                                AS USUARIO_NOME,
               CAST(ISNULL(u.EMAIL, N'') AS NVARCHAR(200))                               AS USUARIO_EMAIL,
               CAST(ISNULL(SIS.fn_SIS_Empresa_Razao_Social(), N'') AS NVARCHAR(200))     AS RAZAO_SOCIAL,
               CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(SIS.fn_SIS_Empresa_CNPJ(), 0) AS VARCHAR(20)) AS CNPJ,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N''), N'SisCMJ') AS NVARCHAR(100)) AS SISTEMA_NOME,
               CAST(ISNULL(SIS.fn_SIS_Parametro('EMPRESA_COR_PRINCIPAL'), N'') AS VARCHAR(10)) AS COR_PRINCIPAL,
               CAST(ISNULL(SIS.fn_SIS_Parametro('EMPRESA_LOGO_HORIZONTAL'), N'') AS NVARCHAR(200)) AS LOGO_ARQUIVO,
               CAST(ISNULL(SIS.fn_SIS_Parametro('IDENTIDADE_PASTA'), N'') AS NVARCHAR(400)) AS IDENTIDADE_PASTA,
               CAST(CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'')))) = N'TESTE'
                           OR DB_NAME() LIKE N'%[_]LOCAL' THEN 1 ELSE 0 END AS BIT)       AS AMBIENTE_TESTE,
               CAST(ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_PDF_MAX_LINHAS'), 3000) AS INT)        AS PDF_MAX_LINHAS,
               CAST(ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_EMAIL_MAX_DESTINATARIOS'), 10) AS INT) AS EMAIL_MAX_DESTINATARIOS,
               CAST(ISNULL(SIS.fn_SIS_Parametro('ANEXO_PASTA_RAIZ'), N'') AS NVARCHAR(400)) AS PASTA_ANEXOS
        FROM (SELECT 1 AS X) x
        LEFT JOIN SIS.Usuario u WITH (NOLOCK) ON u.ID_USUARIO = @IdUsuario;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível preparar a saída. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST('' AS VARCHAR(40)) AS ITEM, CAST(N'' AS NVARCHAR(80)) AS TELA_NOME, CAST('' AS VARCHAR(10)) AS CODIGO_CURTO,
               CAST(N'' AS NVARCHAR(100)) AS USUARIO_NOME, CAST(N'' AS NVARCHAR(200)) AS USUARIO_EMAIL,
               CAST(N'' AS NVARCHAR(200)) AS RAZAO_SOCIAL, CAST('' AS VARCHAR(20)) AS CNPJ, CAST(N'' AS NVARCHAR(100)) AS SISTEMA_NOME,
               CAST('' AS VARCHAR(10)) AS COR_PRINCIPAL, CAST(N'' AS NVARCHAR(200)) AS LOGO_ARQUIVO, CAST(N'' AS NVARCHAR(400)) AS IDENTIDADE_PASTA,
               CAST(0 AS BIT) AS AMBIENTE_TESTE, CAST(0 AS INT) AS PDF_MAX_LINHAS, CAST(0 AS INT) AS EMAIL_MAX_DESTINATARIOS,
               CAST(N'' AS NVARCHAR(400)) AS PASTA_ANEXOS;
    END CATCH;
END;
GO
