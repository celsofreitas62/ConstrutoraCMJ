/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Valor_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Grava o índice de um mês (P33a1, pedido da Renata de 06/12/2026):
                  - com @NumeroIndice: número publicado pela FGV (OFICIAL);
                  - só com @VariacaoPerc: o sistema calcula, como a Renata faz
                    no dia da publicação: (variação ÷ 100 + 1) × número-índice
                    do mês anterior, arredondado em CAD.Indice.CASAS_CALCULO
                    (CALCULADO). Precisa do mês anterior cadastrado.
                Depois de gravar, refaz em cadeia os meses seguintes que foram
                CALCULADOS (o número deles depende deste). Mês já usado num
                reajuste gravado não muda (P33a2: a regra entra junto com o
                reajuste). @SomenteConferir = 1: só mostra o número, nada é
                gravado. Permissão: INCLUIR ou ALTERAR em CAD_INDICE.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, NUMERO_INDICE, ORIGEM,
                QTD_REFEITOS (meses seguintes recalculados).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = 2, @IdIndice = 1, @Mes = '2026-12-01', @VariacaoPerc = 0.25, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Valor_Gravar]
    @IdUsuario        INT,
    @IdIndice         INT,
    @Mes              DATE,
    @VariacaoPerc     DECIMAL(9,4)  = NULL,
    @NumeroIndice     DECIMAL(18,6) = NULL,
    @Observacao       NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Indice_Valor_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Casas      TINYINT, @Anterior DECIMAL(18,6), @Origem VARCHAR(10), @Id INT, @Existe BIT = 0, @Refeitos INT = 0;
    DECLARE @MesSeg DATE, @Var DECIMAL(9,4), @Num DECIMAL(18,6);

    BEGIN TRY
        SET @Mes          = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Observacao   = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SELECT @Casas = i.CASAS_CALCULO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;
        SELECT @Id = v.ID_INDICE_VALOR, @Existe = 1 FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @Mes;
        SELECT @Anterior = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = DATEADD(MONTH, -1, @Mes);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', CASE WHEN @Existe = 1 THEN 'ALTERAR' ELSE 'INCLUIR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar os índices.';
        ELSE IF @Casas IS NULL
            SET @Recusa = N'Índice não encontrado ou desativado.';
        ELSE IF @Mes IS NULL
            SET @Recusa = N'Informe o mês.';
        ELSE IF @Mes > DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1)
            SET @Recusa = N'O mês ainda não chegou: o índice só sai depois do mês.';
        ELSE IF @NumeroIndice IS NULL AND @VariacaoPerc IS NULL
            SET @Recusa = N'Informe a variação do mês (%) ou o número-índice publicado.';
        ELSE IF @NumeroIndice IS NOT NULL AND @NumeroIndice <= 0
            SET @Recusa = N'O número-índice precisa ser maior que zero.';
        ELSE IF @VariacaoPerc IS NOT NULL AND (@VariacaoPerc <= -100 OR @VariacaoPerc > 100)
            SET @Recusa = N'Variação fora do esperado: confira (é em %, ex.: 0,30).';
        ELSE IF @NumeroIndice IS NULL AND @Anterior IS NULL
            SET @Recusa = N'Para calcular pela variação, o mês anterior (' + RIGHT(CONVERT(NVARCHAR(10), DATEADD(MONTH, -1, @Mes), 103), 7)
                        + N') precisa estar cadastrado. Cadastre-o antes ou informe o número-índice publicado.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, @Recusa AS MENSAGEM, CAST(NULL AS INT) AS ID, CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE,
                   CAST(NULL AS VARCHAR(10)) AS ORIGEM, 0 AS QTD_REFEITOS;
            RETURN;
        END;

        SET @Origem = CASE WHEN @NumeroIndice IS NOT NULL THEN 'OFICIAL' ELSE 'CALCULADO' END;
        IF @NumeroIndice IS NULL
            SET @NumeroIndice = ROUND(@Anterior * (@VariacaoPerc / 100 + 1), @Casas);

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO,
                   CAST(N'Número-índice de ' + RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7) + N': ' + FORMAT(@NumeroIndice, 'N' + CAST(@Casas AS VARCHAR(1)), 'pt-BR')
                        + CASE WHEN @Origem = 'CALCULADO' THEN N' (calculado pela variação; nada foi gravado).' ELSE N' (publicado; nada foi gravado).' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Id AS ID, @NumeroIndice AS NUMERO_INDICE, @Origem AS ORIGEM, 0 AS QTD_REFEITOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        BEGIN TRANSACTION;

        IF @Existe = 1
            UPDATE CAD.Indice_Valor
               SET VARIACAO_PERC = @VariacaoPerc, NUMERO_INDICE = @NumeroIndice, ORIGEM = @Origem, OBSERVACAO = @Observacao,
                   DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_INDICE_VALOR = @Id;
        ELSE
        BEGIN
            INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, VARIACAO_PERC, NUMERO_INDICE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdIndice, @Mes, @VariacaoPerc, @NumeroIndice, @Origem, @Observacao, @Usuario);
            SET @Id = SCOPE_IDENTITY();
        END;

        -- Meses seguintes calculados: refaz em cadeia enquanto forem consecutivos e CALCULADOS
        SET @EtapaAtual = 'Meses seguintes';
        SET @MesSeg = DATEADD(MONTH, 1, @Mes); SET @Num = @NumeroIndice;
        WHILE EXISTS (SELECT 1 FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesSeg AND v.ORIGEM = 'CALCULADO' AND v.VARIACAO_PERC IS NOT NULL)
        BEGIN
            SELECT @Var = v.VARIACAO_PERC FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesSeg;
            SET @Num = ROUND(@Num * (@Var / 100 + 1), @Casas);
            UPDATE CAD.Indice_Valor SET NUMERO_INDICE = @Num, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_INDICE = @IdIndice AND MES = @MesSeg AND NUMERO_INDICE <> @Num;
            SET @Refeitos += @@ROWCOUNT;
            SET @MesSeg = DATEADD(MONTH, 1, @MesSeg);
        END;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Índice de ' + RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7) + N' gravado: ' + FORMAT(@NumeroIndice, 'N' + CAST(@Casas AS VARCHAR(1)), 'pt-BR')
                    + CASE WHEN @Origem = 'CALCULADO' THEN N' (calculado pela variação)' ELSE N' (publicado)' END
                    + CASE WHEN @Refeitos > 0 THEN N'; ' + CAST(@Refeitos AS NVARCHAR(5)) + N' mês(es) seguinte(s) recalculado(s)' ELSE N'' END + N'.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, @NumeroIndice AS NUMERO_INDICE, @Origem AS ORIGEM, @Refeitos AS QTD_REFEITOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível gravar o índice. O erro foi registrado para análise.' AS MENSAGEM,
               CAST(NULL AS INT) AS ID, CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE, CAST(NULL AS VARCHAR(10)) AS ORIGEM, 0 AS QTD_REFEITOS;
    END CATCH;
END;
GO
