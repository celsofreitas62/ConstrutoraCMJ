/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : "Aceitar todas as sugestões de alta confiança" da tela Bancos ›
                Conciliação (etapa 04i2b, sugestão aprovada em 30/11/2026).
                Par aceito: candidato de CONFIANCA ALTA (mesma data ou mesmo
                documento, BANCO.fn_BANCO_Conciliacao_Candidatos) e único
                entre os de alta confiança dos dois lados (a linha só tem
                esse movimento ALTA e o movimento só é ALTA dessa linha).
                @SomenteConferir = 1: devolve os pares em PARES (JSON), para a
                pessoa conferir. Ao gravar, @Pares ("linha:movimento" separados
                por vírgula) limita aos pares que a pessoa deixou marcados;
                vazio = todos. Cada par é conferido de novo na hora de
                gravar; o que deixou de valer fica de fora. Tudo-ou-nada.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_CONTA, QTD, PARES (JSON:
                idExtratoLinha, idMovimento, data, valor, historico,
                documento, dtMovimento, historicoMovimento, dias, docIgual).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
    @IdUsuario          INT,
    @IdConta            INT,
    @Pares              NVARCHAR(MAX)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Aceitar_Altas]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Qtd         INT = 0;
    DECLARE @Json        NVARCHAR(MAX) = N'[]';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #AA_Cand (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                           PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Par  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, ID_MOVIMENTO BIGINT NOT NULL UNIQUE, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL);
    CREATE TABLE #AA_Esc  (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Feito (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c
                                            WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            SET @Mensagem = N'Conta não encontrada, desativada ou sem banco (caixa e permuta não têm extrato).';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        -- pares escolhidos pela pessoa ("linha:movimento")
        INSERT INTO #AA_Esc (ID_EXTRATO_LINHA, ID_MOVIMENTO)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)), TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30))
        FROM (SELECT P = LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(ISNULL(@Pares, N''), N',') s) v
        WHERE CHARINDEX(':', v.P) > 1
          AND TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)) IS NOT NULL
          AND TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30)) IS NOT NULL;

        IF ISNULL(@SomenteConferir, 0) = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
                GOTO Fim;
            END;
        END;

        INSERT INTO #AA_Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c
        WHERE c.CONFIANCA = 'ALTA';

        INSERT INTO #AA_Par (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM #AA_Cand c
        WHERE NOT EXISTS (SELECT 1 FROM #AA_Cand x WHERE x.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> c.ID_MOVIMENTO)
          AND NOT EXISTS (SELECT 1 FROM #AA_Cand y WHERE y.ID_MOVIMENTO = c.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> c.ID_EXTRATO_LINHA)
          AND (NOT EXISTS (SELECT 1 FROM #AA_Esc)
               OR EXISTS (SELECT 1 FROM #AA_Esc e WHERE e.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND e.ID_MOVIMENTO = c.ID_MOVIMENTO));

        IF ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SET @Qtd  = (SELECT COUNT(*) FROM #AA_Par);
            SET @Json = ISNULL((SELECT p.ID_EXTRATO_LINHA AS idExtratoLinha, p.ID_MOVIMENTO AS idMovimento, l.DT_LANCAMENTO AS data, l.VALOR AS valor,
                                       l.HISTORICO AS historico, l.DOCUMENTO AS documento, m.DT_MOVIMENTO AS dtMovimento, m.HISTORICO AS historicoMovimento,
                                       p.DIAS AS dias, p.DOC_IGUAL AS docIgual
                                FROM #AA_Par p
                                INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA
                                INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = p.ID_MOVIMENTO
                                ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA
                                FOR JSON PATH), N'[]');
            SET @Sucesso  = 1;
            SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma sugestão de alta confiança para aceitar.'
                                 ELSE CONVERT(NVARCHAR(10), @Qtd) + N' sugestões de alta confiança para conferir.' END;
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM #AA_Par)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Nenhuma sugestão de alta confiança para aceitar (pode ter sido conciliada por outra pessoa). Atualize a tela.';
            GOTO Fim;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        OUTPUT inserted.ID_MOVIMENTO, inserted.ID_EXTRATO_LINHA INTO #AA_Feito (ID_MOVIMENTO, ID_EXTRATO_LINHA)
        FROM BANCO.Movimento m
        INNER JOIN #AA_Par p ON p.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Sugestão de alta confiança aceita (valor igual'
                       + CASE WHEN p.DIAS = 0 THEN N', mesma data' ELSE N', ' + CONVERT(NVARCHAR(5), p.DIAS) + N' dia(s) de diferença' END
                       + CASE WHEN p.DOC_IGUAL = 1 THEN N', mesmo documento' ELSE N'' END + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #AA_Feito f ON f.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        INNER JOIN #AA_Par p ON p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM #AA_Feito)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @Qtd = (SELECT COUNT(*) FROM #AA_Feito);
        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CONVERT(NVARCHAR(10), @Qtd) + N' linhas conciliadas pelas sugestões de alta confiança.';

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdConta AS INT) AS ID_CONTA,
               CAST(@Qtd AS INT) AS QTD, CAST(@Json AS NVARCHAR(MAX)) AS PARES;
        DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdConta AS INT) AS ID_CONTA, CAST(0 AS INT) AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS PARES;
    END CATCH;
END;
GO
