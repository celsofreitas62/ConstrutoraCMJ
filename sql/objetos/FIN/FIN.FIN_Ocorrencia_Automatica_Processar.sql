/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Automatica_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Rotina agendada OCORRENCIA_GERAR (todo dia; P02e1, decisões
                do Celso de 06/12/2026). Gera sozinha os lançamentos das
                ocorrências mensais marcadas "geração automática":
                  - só com o parâmetro FIN_OCORRENCIA_AUTO_ATIVA = S (nasce N:
                    liga na virada do Access para não gerar em dobro);
                  - gera do mês atual até FIN_OCORRENCIA_AUTO_MESES_FRENTE
                    mês(es) à frente quando faltam FIN_OCORRENCIA_AUTO_DIAS_ANTES
                    dias ou menos para a virada do mês (fora dessa janela,
                    só o que faltou do mês atual);
                  - decisão (a): gera as que passaram e deixa de fora as
                    recusadas (FIN_Ocorrencia_Gerar @IgnorarRecusados = 1). Se
                    um lançamento for recusado já na gravação, tenta de novo
                    sem ele (até 3 vezes);
                  - e-mail para o grupo FIN_OCORRENCIA_AUTO_GRUPO (fábrica
                    SISTEMA_AVISO): resumo do que foi gerado (INFO) ou ALERTA
                    com as recusadas e o motivo. No máximo um por dia; sem
                    nada a gerar, não manda nada.
                Usuário: o interno "sistema" (o mesmo do agendador).
                @Hoje só para os testes (padrão: hoje).

  Changelog:
    v1.0 (06/12/2026) - Criação (P02e1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Automatica_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Automatica_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Parâmetros';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @IdSistema  INT           = (SELECT u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema');
    DECLARE @MesAtual   DATE          = DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1);
    DECLARE @Dias INT, @Frente INT, @Janela INT, @Ate DATE;
    DECLARE @Tentativa INT = 0, @Sucesso BIT, @Mensagem NVARCHAR(400), @Qtd INT, @QtdTotal INT = 0, @QtdRecusa INT = 0, @Falhou BIT = 0;
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;

    IF UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_OCORRENCIA_AUTO_ATIVA'), N'N')))) <> N'S'
        RETURN;   -- desligada: não faz nada e não avisa

    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Excluir;
    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Resultado;
    DROP TABLE IF EXISTS #Gerado;
    CREATE TABLE #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA INT NOT NULL, COMPETENCIA DATE NOT NULL, MENSAGEM NVARCHAR(400) NULL,
                                            PRIMARY KEY (ID_OCORRENCIA, COMPETENCIA));
    CREATE TABLE #Ocorrencia_Gerar_Resultado (ID_OCORRENCIA INT NULL, DESCRICAO NVARCHAR(80) NULL, TIPO CHAR(1) NULL, COMPETENCIA DATE NULL,
                                              DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, SITUACAO VARCHAR(10) NULL,
                                              MENSAGEM NVARCHAR(400) NULL, ID_LANCAMENTO BIGINT NULL, ID_LOTE BIGINT NULL);
    CREATE TABLE #Gerado (ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), COMPETENCIA DATE, VALOR DECIMAL(18,2),
                          SITUACAO VARCHAR(10), MENSAGEM NVARCHAR(400), ID_LOTE BIGINT);

    -- 1) Geração
    BEGIN TRY
        SET @Dias   = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_OCORRENCIA_AUTO_DIAS_ANTES'), 5);
        SET @Frente = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_OCORRENCIA_AUTO_MESES_FRENTE'), 1);
        IF @Dias < 0 SET @Dias = 0;
        IF @Frente < 0 SET @Frente = 0;
        IF @Frente > 12 SET @Frente = 12;
        SET @Janela = CASE WHEN @Hoje >= DATEADD(DAY, -@Dias, DATEADD(MONTH, 1, @MesAtual)) THEN 1 ELSE 0 END;
        SET @Ate    = DATEADD(MONTH, CASE WHEN @Frente - 1 + @Janela > 0 THEN @Frente - 1 + @Janela ELSE 0 END, @MesAtual);

        IF @IdSistema IS NULL
            THROW 50002, N'Usuário interno "sistema" não encontrado.', 1;

        SET @EtapaAtual = 'Geração';
        WHILE @Tentativa < 3
        BEGIN
            SET @Tentativa += 1;
            TRUNCATE TABLE #Ocorrencia_Gerar_Resultado;
            SELECT @Sucesso = NULL, @Mensagem = NULL, @Qtd = 0;

            EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @IdSistema, @CompetenciaDe = @MesAtual, @CompetenciaAte = @Ate,
                 @SomenteConferir = 0, @Automatica = 1, @SemResultado = 1, @IgnorarRecusados = 1,
                 @Sucesso = @Sucesso OUTPUT, @Mensagem = @Mensagem OUTPUT, @QtdGerados = @Qtd OUTPUT;

            SET @QtdTotal += ISNULL(@Qtd, 0);
            INSERT INTO #Gerado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, VALOR, SITUACAO, MENSAGEM, ID_LOTE)
            SELECT r.ID_OCORRENCIA, r.DESCRICAO, r.TIPO, r.COMPETENCIA, r.VALOR, r.SITUACAO, r.MENSAGEM, r.ID_LOTE
            FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO = 'GERADO';

            IF @Sucesso = 1 BREAK;

            -- Recusa na gravação (rara: a prévia passou): tenta de novo sem o item recusado
            IF NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Resultado r
                           WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL
                             AND NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Excluir e WHERE e.ID_OCORRENCIA = r.ID_OCORRENCIA AND e.COMPETENCIA = r.COMPETENCIA))
               OR NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO <> 'RECUSADO')
                BREAK;

            INSERT INTO #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA, COMPETENCIA, MENSAGEM)
            SELECT DISTINCT r.ID_OCORRENCIA, r.COMPETENCIA, r.MENSAGEM
            FROM #Ocorrencia_Gerar_Resultado r
            WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Excluir e WHERE e.ID_OCORRENCIA = r.ID_OCORRENCIA AND e.COMPETENCIA = r.COMPETENCIA);
        END;

        -- As recusadas da última tentativa (inclui as excluídas de antemão)
        INSERT INTO #Gerado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, VALOR, SITUACAO, MENSAGEM, ID_LOTE)
        SELECT r.ID_OCORRENCIA, r.DESCRICAO, r.TIPO, r.COMPETENCIA, r.VALOR, r.SITUACAO, r.MENSAGEM, NULL
        FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL;
        SET @QtdRecusa = @@ROWCOUNT;

        -- Falha técnica (erro registrado, outra geração em andamento...): nada recusado a mostrar e nada gerado
        IF ISNULL(@Sucesso, 0) = 0 AND @QtdRecusa = 0 AND @QtdTotal = 0
            SET @Falhou = 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Falhou = 1, @Mensagem = LEFT(ERROR_MESSAGE(), 400);
    END CATCH;

    -- 2) Aviso por e-mail (bloco independente: sai mesmo se a geração falhar)
    BEGIN TRY
        SET @EtapaAtual = 'Aviso';
        IF @QtdTotal > 0 OR @QtdRecusa > 0 OR @Falhou = 1
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_OCORRENCIA_AUTO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso da geração automática não enviado: o grupo de e-mail do parâmetro FIN_OCORRENCIA_AUTO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            ELSE
            BEGIN
                SET @Texto = N'';
                IF @Falhou = 1
                    SET @Texto += N'<p>A geração automática das ocorrências mensais <b>não conseguiu gerar</b>: '
                               + SIS.fn_SIS_Texto_HTML(ISNULL(@Mensagem, N'erro sem mensagem')) + N' O detalhe está em <b>Sistema › Log de erros</b>. '
                               + N'Ela tenta de novo amanhã; se preferir, gere à mão em <b>Financeiro › Ocorrências mensais › Gerar</b>.</p>';

                IF @QtdTotal > 0
                    SET @Texto += N'<p>A geração automática lançou <b>' + CAST(@QtdTotal AS NVARCHAR(10)) + N'</b> conta(s) das ocorrências mensais:</p>'
                               + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Mês</th><th>Lote</th><th>A pagar</th><th>Valor a pagar</th><th>A receber</th><th>Valor a receber</th></tr>'
                               + (SELECT STRING_AGG(CAST(N'<tr><td>' + RIGHT(CONVERT(NVARCHAR(10), x.COMPETENCIA, 103), 7) + N'</td><td>' + CAST(x.ID_LOTE AS NVARCHAR(20))
                                                    + N'</td><td align="right">' + CAST(x.QP AS NVARCHAR(10)) + N'</td><td align="right">' + FORMAT(x.VP, 'N2', 'pt-BR')
                                                    + N'</td><td align="right">' + CAST(x.QR AS NVARCHAR(10)) + N'</td><td align="right">' + FORMAT(x.VR, 'N2', 'pt-BR') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                         WITHIN GROUP (ORDER BY x.COMPETENCIA)
                                  FROM (SELECT g.COMPETENCIA, MAX(g.ID_LOTE) AS ID_LOTE,
                                               SUM(CASE WHEN g.TIPO = 'P' THEN 1 ELSE 0 END) AS QP, SUM(CASE WHEN g.TIPO = 'P' THEN g.VALOR ELSE 0 END) AS VP,
                                               SUM(CASE WHEN g.TIPO = 'R' THEN 1 ELSE 0 END) AS QR, SUM(CASE WHEN g.TIPO = 'R' THEN g.VALOR ELSE 0 END) AS VR
                                        FROM #Gerado g WHERE g.SITUACAO = 'GERADO' GROUP BY g.COMPETENCIA) x)
                               + N'</table><p>Para conferir ou desfazer: <b>Financeiro › Ocorrências mensais › Lotes</b>.</p>';

                IF @QtdRecusa > 0
                    SET @Texto += N'<p><b>' + CAST(@QtdRecusa AS NVARCHAR(10)) + N' ocorrência(s) ficaram de fora</b> (recusadas pelas regras do lançamento). '
                               + N'Corrija o motivo e gere à mão em <b>Financeiro › Ocorrências mensais › Gerar</b>; enquanto não for gerada, este aviso se repete a cada dia.</p>'
                               + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Ocorrência</th><th>Tipo</th><th>Mês</th><th>Valor</th><th>Motivo</th></tr>'
                               + (SELECT STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(g.DESCRICAO) + N' (nº ' + CAST(g.ID_OCORRENCIA AS NVARCHAR(10)) + N')</td><td>'
                                                    + CASE g.TIPO WHEN 'P' THEN N'A pagar' ELSE N'A receber' END + N'</td><td>' + RIGHT(CONVERT(NVARCHAR(10), g.COMPETENCIA, 103), 7)
                                                    + N'</td><td align="right">' + FORMAT(ISNULL(g.VALOR, 0), 'N2', 'pt-BR') + N'</td><td>' + SIS.fn_SIS_Texto_HTML(g.MENSAGEM) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                         WITHIN GROUP (ORDER BY g.COMPETENCIA, g.DESCRICAO)
                                  FROM #Gerado g WHERE g.SITUACAO = 'RECUSADO')
                               + N'</table>';

                SET @Corpo = SIS.fn_SIS_Email_HTML(CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN N'Geração automática das ocorrências mensais precisa de atenção'
                                                        ELSE N'Ocorrências mensais geradas' END,
                                                   CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN 'ALERTA' ELSE 'INFO' END,
                                                   @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN N' - Geração automática das ocorrências mensais precisa de atenção'
                                                    ELSE N' - Ocorrências mensais geradas (' + CAST(@QtdTotal AS NVARCHAR(10)) + N')' END, 400);
                SET @Chave = N'OCORRENCIA_AUTO_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                           + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;

                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'OCORRENCIA_AUTOMATICA',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
            END;
        END;
    END TRY
    BEGIN CATCH
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Falhou = 1;
    END CATCH;

    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Excluir;
    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Resultado;
    DROP TABLE IF EXISTS #Gerado;

    IF @Falhou = 1
        THROW 50002, N'Geração automática das ocorrências mensais terminou com falha (ver o log de erros).', 1;
END;
GO
