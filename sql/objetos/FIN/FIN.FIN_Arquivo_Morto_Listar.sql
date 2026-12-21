/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Consulta do arquivo morto (só leitura; tela Financeiro › Arquivo
                morto, FIN_ARQUIVO_MORTO). Permissão: VER. Filtros: período
                (pela data do movimento, do vencimento ou do pagamento),
                empresa, obra, parceiro (parte do nome), conta, plano (3
                níveis), faixa de valor (débito ou crédito) e busca por parte
                do texto ou valor exato, sem diferença de acento.
                Resumos "Sd Acum" do Access (saldo transportado na virada de
                ano, documento = "Sd Acum"; não são movimento) ficam de fora,
                salvo @Resumos = COM (junto) ou SO (só eles).
                Devolve uma página (FIN_LISTA_POR_PAGINA) com os totais do
                filtro inteiro em todas as linhas. @Tudo = 1 (menu Saídas)
                devolve todas, até o limite do @Formato: XLSX (planilha) =
                FIN_ARQ_MORTO_MAX_EXPORTAR; PDF (PDF e impressão) =
                SAIDA_PDF_MAX_LINHAS (0 = o da planilha). Acima disso recusa.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v2.0 (21/12/2026) - AM-a: filtros da tela, resumos "Sd Acum" separados,
                        ordem, paginação, totais do filtro e @Tudo (Excel).
                        Sai o @Limite; colunas novas no fim.
    v2.1 (21/12/2026) - AM-b: @Formato, com o limite próprio do PDF.
    v2.2 (21/12/2026) - AM-c1: linha retornada ao movimento (RETORNO_*, no
                        fim), TIPO_LINHA e o filtro @Retorno (TODA, SEM, SO).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = 2, @Busca = N'pintor', @DtInicio = '2010-01-01', @DtFim = '2010-12-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Listar]
    @IdUsuario  INT,
    @Busca      NVARCHAR(100) = NULL,
    @DtInicio   DATE          = NULL,
    @DtFim      DATE          = NULL,
    @Conta      NVARCHAR(80)  = NULL,
    @CampoData  VARCHAR(12)   = 'MOVIMENTO',
    @Empresa    NVARCHAR(150) = NULL,
    @Obra       NVARCHAR(150) = NULL,
    @Pessoa     NVARCHAR(100) = NULL,
    @Plano1     NVARCHAR(80)  = NULL,
    @Plano2     NVARCHAR(80)  = NULL,
    @Plano3     NVARCHAR(120) = NULL,
    @ValorDe    DECIMAL(18,2) = NULL,
    @ValorAte   DECIMAL(18,2) = NULL,
    @Resumos    VARCHAR(4)    = 'SEM',
    @Ordem      VARCHAR(12)   = 'RECENTES',
    @Pagina     INT           = 1,
    @PorPagina  INT           = NULL,
    @Tudo       BIT           = 0,
    @Formato    VARCHAR(4)    = 'XLSX',
    @Retorno    VARCHAR(4)    = 'TODA'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Like       NVARCHAR(210);
    DECLARE @LikePessoa NVARCHAR(210);
    DECLARE @Valor      DECIMAL(18,2);
    DECLARE @Linhas     INT = 0;
    DECLARE @Debito     DECIMAL(18,2) = 0;
    DECLARE @Credito    DECIMAL(18,2) = 0;
    DECLARE @Maximo     INT;
    DECLARE @MaximoPdf  INT;
    DECLARE @Erro       NVARCHAR(400);

    DROP TABLE IF EXISTS #F;
    DROP TABLE IF EXISTS #Pg;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para consultar o arquivo morto.', 1;

        SET @EtapaAtual = 'Validação';
        SET @Busca      = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @Pessoa     = LTRIM(RTRIM(ISNULL(@Pessoa, N'')));
        SET @Conta      = LTRIM(RTRIM(ISNULL(@Conta, N'')));
        SET @Empresa    = LTRIM(RTRIM(ISNULL(@Empresa, N'')));
        SET @Obra       = LTRIM(RTRIM(ISNULL(@Obra, N'')));
        SET @Plano1     = LTRIM(RTRIM(ISNULL(@Plano1, N'')));
        SET @Plano2     = LTRIM(RTRIM(ISNULL(@Plano2, N'')));
        SET @Plano3     = LTRIM(RTRIM(ISNULL(@Plano3, N'')));
        SET @CampoData  = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'VENCIMENTO' THEN 'VENCIMENTO' WHEN 'PAGAMENTO' THEN 'PAGAMENTO' ELSE 'MOVIMENTO' END;
        SET @Resumos    = CASE UPPER(ISNULL(@Resumos, '')) WHEN 'COM' THEN 'COM' WHEN 'SO' THEN 'SO' ELSE 'SEM' END;
        SET @Retorno    = CASE UPPER(ISNULL(@Retorno, '')) WHEN 'SEM' THEN 'SEM' WHEN 'SO' THEN 'SO' ELSE 'TODA' END;
        SET @Ordem      = CASE WHEN UPPER(ISNULL(@Ordem, '')) IN ('ANTIGAS', 'PARCEIRO', 'VALOR') THEN UPPER(@Ordem) ELSE 'RECENTES' END;
        SET @Pagina     = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;
        SET @PorPagina  = ISNULL(@PorPagina, ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100));
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;
        SET @Tudo       = ISNULL(@Tudo, 0);
        SET @Formato    = CASE UPPER(ISNULL(@Formato, '')) WHEN 'PDF' THEN 'PDF' ELSE 'XLSX' END;
        SET @Like       = N'%' + REPLACE(REPLACE(REPLACE(@Busca, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @LikePessoa = N'%' + REPLACE(REPLACE(REPLACE(@Pessoa, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Valor      = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Busca, N'.', N''), N',', N'.'));

        IF @DtInicio > @DtFim
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF @ValorDe > @ValorAte
            THROW 50001, N'O valor inicial é maior que o final.', 1;

        SET @EtapaAtual = 'Filtro';
        SELECT a.ID_ARQUIVO_MORTO, a.DT_MOVIMENTO, a.PESSOA, a.VALOR_DEBITO, a.VALOR_CREDITO
        INTO #F
        FROM FIN.Arquivo_Morto a WITH (NOLOCK)
        CROSS APPLY (SELECT CASE @CampoData WHEN 'VENCIMENTO' THEN a.DT_VENCIMENTO WHEN 'PAGAMENTO' THEN a.DT_PAGAMENTO ELSE a.DT_MOVIMENTO END AS DT) d
        WHERE (@DtInicio IS NULL OR d.DT >= @DtInicio)
          AND (@DtFim    IS NULL OR d.DT <= @DtFim)
          AND (   @Resumos = 'COM'
               OR (@Resumos = 'SEM' AND a.DOCUMENTO <> N'Sd Acum')
               OR (@Resumos = 'SO'  AND a.DOCUMENTO =  N'Sd Acum'))
          AND (   @Retorno = 'TODA'
               OR (@Retorno = 'SO'  AND EXISTS     (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0))
               OR (@Retorno = 'SEM' AND NOT EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0)))
          AND (@Empresa = N'' OR a.EMPRESA = @Empresa)
          AND (@Obra    = N'' OR a.OBRA    = @Obra)
          AND (@Conta   = N'' OR a.CONTA   = @Conta)
          AND (@Plano1  = N'' OR a.PLANO1  = @Plano1)
          AND (@Plano2  = N'' OR a.PLANO2  = @Plano2)
          AND (@Plano3  = N'' OR a.PLANO3  = @Plano3)
          AND (@Pessoa  = N'' OR a.PESSOA COLLATE Latin1_General_CI_AI LIKE @LikePessoa)
          AND (   (@ValorDe IS NULL AND @ValorAte IS NULL)
               OR (a.VALOR_DEBITO  <> 0 AND a.VALOR_DEBITO  >= ISNULL(@ValorDe, a.VALOR_DEBITO)  AND a.VALOR_DEBITO  <= ISNULL(@ValorAte, a.VALOR_DEBITO))
               OR (a.VALOR_CREDITO <> 0 AND a.VALOR_CREDITO >= ISNULL(@ValorDe, a.VALOR_CREDITO) AND a.VALOR_CREDITO <= ISNULL(@ValorAte, a.VALOR_CREDITO)))
          AND (   @Busca = N''
               OR a.PESSOA      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.OBRA        COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.EMPRESA     COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.COMPLEMENTO COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.OBSERVACAO  COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.IMOVEL      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.PLANO3      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.HISTORICO   COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.DOCUMENTO   LIKE @Like
               OR a.NOTA_FISCAL LIKE @Like
               OR (@Valor IS NOT NULL AND (a.VALOR_DEBITO = @Valor OR a.VALOR_CREDITO = @Valor)))
        OPTION (RECOMPILE);

        SELECT @Linhas = COUNT(*), @Debito = ISNULL(SUM(f.VALOR_DEBITO), 0), @Credito = ISNULL(SUM(f.VALOR_CREDITO), 0) FROM #F f;

        IF @Tudo = 1
        BEGIN
            SET @Maximo = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_ARQ_MORTO_MAX_EXPORTAR'), 20000);
            IF @Maximo NOT BETWEEN 1 AND 100000 SET @Maximo = 20000;
            IF @Formato = 'PDF'
            BEGIN
                SET @MaximoPdf = ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_PDF_MAX_LINHAS'), 3000);
                IF @MaximoPdf > 0 AND @Linhas > @MaximoPdf
                BEGIN
                    SET @Erro = N'São ' + CONVERT(NVARCHAR(12), @Linhas) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @MaximoPdf)
                              + N' para PDF e impressão (parâmetro SAIDA_PDF_MAX_LINHAS). Use os filtros para diminuir ou escolha o Excel.';
                    THROW 50001, @Erro, 1;
                END;
            END;
            IF @Linhas > @Maximo
            BEGIN
                SET @Erro = N'São ' + CONVERT(NVARCHAR(12), @Linhas) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @Maximo)
                          + N' da planilha (parâmetro FIN_ARQ_MORTO_MAX_EXPORTAR). Use os filtros para diminuir, por exemplo um ano de cada vez.';
                THROW 50001, @Erro, 1;
            END;
            SELECT @Pagina = 1, @PorPagina = CASE WHEN @Linhas < 1 THEN 1 ELSE @Linhas END;
        END;

        SET @EtapaAtual = 'Página';
        CREATE TABLE #Pg (ORDEM INT NOT NULL, ID_ARQUIVO_MORTO BIGINT NOT NULL);
        INSERT INTO #Pg (ORDEM, ID_ARQUIVO_MORTO)
        SELECT x.ORDEM, x.ID_ARQUIVO_MORTO
        FROM (SELECT f.ID_ARQUIVO_MORTO,
                     ROW_NUMBER() OVER (ORDER BY CASE WHEN @Ordem = 'PARCEIRO' THEN f.PESSOA END,
                                                 CASE WHEN @Ordem = 'VALOR'    THEN f.VALOR_DEBITO + f.VALOR_CREDITO END DESC,
                                                 CASE WHEN @Ordem = 'ANTIGAS'  THEN f.DT_MOVIMENTO END,
                                                 CASE WHEN @Ordem = 'ANTIGAS'  THEN f.ID_ARQUIVO_MORTO END,
                                                 f.DT_MOVIMENTO DESC, f.ID_ARQUIVO_MORTO DESC) AS ORDEM
              FROM #F f) x
        WHERE x.ORDEM > CONVERT(BIGINT, @Pagina - 1) * @PorPagina
          AND x.ORDEM <= CONVERT(BIGINT, @Pagina) * @PorPagina;

        SET @EtapaAtual = 'Consulta';
        SELECT a.ID_ARQUIVO_MORTO, a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.DT_PAGAMENTO,
               a.EMPRESA, a.OBRA, a.PESSOA, a.CONTA, a.PLANO1, a.PLANO2, a.PLANO3,
               a.HISTORICO, a.COMPLEMENTO, a.DOCUMENTO, a.NOTA_FISCAL, a.IMOVEL,
               a.VALOR_DEBITO, a.VALOR_CREDITO, a.CONFIRMADO, a.ORIGEM_ACCESS, a.CODIGO_ACCESS,
               a.EFETUADO, a.OBSERVACAO,
               @Linhas AS TOTAL_LINHAS, @Debito AS TOTAL_DEBITO, @Credito AS TOTAL_CREDITO, @PorPagina AS POR_PAGINA,
               a.TIPO_LINHA, t.ID_LANCAMENTO AS RETORNO_LANCAMENTO, t.DT_CRIACAO AS RETORNO_DATA, t.USUARIO_CRIACAO AS RETORNO_USUARIO, t.MOTIVO AS RETORNO_MOTIVO
        FROM #Pg p
        INNER JOIN FIN.Arquivo_Morto a WITH (NOLOCK) ON a.ID_ARQUIVO_MORTO = p.ID_ARQUIVO_MORTO
        LEFT  JOIN FIN.Arquivo_Morto_Retorno t WITH (NOLOCK) ON t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0
        ORDER BY p.ORDEM;

        DROP TABLE IF EXISTS #F;
        DROP TABLE IF EXISTS #Pg;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #F;
            DROP TABLE IF EXISTS #Pg;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar o arquivo morto. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
