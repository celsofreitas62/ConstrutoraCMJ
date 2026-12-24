/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Estorna uma baixa (etapa 04g, aprovado em 26/11/2026). Nada é
                apagado: cada baixa estornada ganha uma baixa com os valores
                negativos (ID_BAIXA_ESTORNADA) e o movimento bancário ganha um
                movimento inverso; original e inverso ficam com SITUACAO
                ESTORNADO (o saldo soma os dois e zera). Pagamento em lote (um
                movimento para várias baixas) estorna inteiro, com a tarifa do
                mesmo lote. A parcela volta ao saldo anterior (gatilho do saldo).
                @DtEstorno (padrão hoje): data do estorno no banco/caixa;
                confere trava de datas (motivo com LANCAR_RETROATIVO), mês
                fechado (conta contábil) e caixa fechado nessa data.
                Motivo obrigatório (vai em OBSERVACAO das baixas de estorno e
                em SIS.Aviso_Confirmado, código ESTORNO).
                @SomenteConferir = 1: devolve, sem gravar, quantas baixas e o
                valor que serão estornados (prévia da tela).
                Permissão: ESTORNAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID (baixa informada), QTD_BAIXAS,
                VALOR (líquido estornado), PENDENTE, AVISOS.
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (30/11/2026) - Etapa 04i2b: BLOQUEIO CONCILIADO quando o movimento
                        da baixa (ou a tarifa do mesmo lote) já foi
                        conciliado com o extrato do banco: desfazer a
                        conciliação antes (sugestão aprovada na 04i).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R05 parte 1 (M5): com um movimento por parcela no lote,
                        estornar uma baixa leva só o movimento dela; a tarifa
                        do lote sai junto com a última baixa viva do lote.
    v1.4 (22/12/2026) - R24: o inverso herda a marca de cheque em trânsito.
    v1.5 (24/12/2026) - PF1: baixa anterior ao saldo inicial da conta (e fora do
                        trânsito) não está no saldo: o movimento inverso fica
                        na data do original, para o saldo não mudar (aviso
                        ANTERIOR_SALDO). Data do estorno nunca antes da baixa
                        (BLOQUEIO ESTORNO_ANTES; sem data = a maior entre hoje
                        e a da baixa). Aviso DATA_ORIGINAL, com dataSugerida:
                        a data da baixa, para erro de digitação (R36).
    v1.6 (24/12/2026) - P09a: recebimento que gerou crédito leva o crédito
                        junto (o lançamento dele é cancelado); crédito já usado
                        = BLOQUEIO CREDITO_USADO. Estornar a baixa do uso
                        desfaz o uso e devolve o valor ao crédito.
    v1.7 (24/12/2026) - P40a: baixa de parcela renegociada só sai pelo desfazer
                        da renegociação (@DaRenegociacao = 1); aqui é BLOQUEIO
                        RENEGOCIADA.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Estornar @IdUsuario = 2, @IdBaixa = 1, @Motivo = N'Baixa em dobro', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Estornar]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0,
    @DaRenegociacao   BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Baixa_Estornar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Tipo         CHAR(1);
    DECLARE @Item         VARCHAR(40);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @IdLoteOrig   BIGINT;
    DECLARE @OrigemLote   VARCHAR(30);
    DECLARE @IdConta      INT;
    DECLARE @Estornada    BIGINT;
    DECLARE @IdLote       BIGINT;
    DECLARE @Qtd          INT;
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @PodeRetro    BIT;
    DECLARE @DtBaixa      DATE;
    DECLARE @DtSaldoIni   DATE;
    DECLARE @ForaSaldo    BIT = 0;
    DECLARE @QtdCredito   INT = 0;
    DECLARE @Trava        INT;

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''), DATA_SUGERIDA DATE NULL);

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA,
               @DtBaixa = b.DT_PAGAMENTO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;
        SELECT @DtSaldoIni = c.DT_SALDO_INICIAL FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        SET @DtEstorno = ISNULL(@DtEstorno, CASE WHEN @DtBaixa > CONVERT(DATE, SYSDATETIME()) THEN @DtBaixa ELSE CONVERT(DATE, SYSDATETIME()) END);

        IF @Tipo IS NULL
            SET @Recusa = N'Baixa não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar baixas.';
        IF @Recusa = N'' AND @Estornada IS NOT NULL
            SET @Recusa = N'Este registro já é um estorno.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Recusa = N'Esta baixa já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, 0 AS QTD_BAIXAS,
                   CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- o que vai junto: as baixas do mesmo movimento (pagamento em lote) ainda não estornadas
        INSERT INTO #B (ID_BAIXA, ID_EMPRESA, ID_PLANO_CONTA, LIQUIDO)
        SELECT b.ID_BAIXA, l.ID_EMPRESA, l.ID_PLANO_CONTA, b.VALOR_LIQUIDO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE (b.ID_BAIXA = @IdBaixa OR (@IdMovimento IS NOT NULL AND b.ID_MOVIMENTO = @IdMovimento))
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);

        -- movimentos: o da baixa e a tarifa do mesmo lote de baixa (R05: com um movimento por
        -- parcela, a tarifa do lote só sai junto com a última baixa viva do lote)
        INSERT INTO #M (ID_MOVIMENTO)
        SELECT m.ID_MOVIMENTO
        FROM BANCO.Movimento m
        WHERE m.SITUACAO = 'ATIVO'
          AND (m.ID_MOVIMENTO = @IdMovimento
               OR (@OrigemLote = 'BAIXA' AND m.ID_LOTE = @IdLoteOrig AND m.TIPO = 'TARIFA'
                   AND NOT EXISTS (SELECT 1 FROM FIN.Baixa o
                                   WHERE o.ID_LOTE = @IdLoteOrig AND o.ID_BAIXA_ESTORNADA IS NULL
                                     AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = o.ID_BAIXA)
                                     AND NOT EXISTS (SELECT 1 FROM #B bb WHERE bb.ID_BAIXA = o.ID_BAIXA))));

        SELECT @Qtd = COUNT(*), @Valor = SUM(LIQUIDO) FROM #B;
        SELECT @QtdCredito = COUNT(*) FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA;   -- P09

        -- regras na data do estorno
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), 'dtEstorno');

        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno), 'dtEstorno');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES)) + N' está fechado (conta contábil).', 'dtEstorno'
        FROM #B b
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = b.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = b.ID_PLANO_CONTA AND pc.CONTABIL = 1;

        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO WHERE m.CONCILIADO = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONCILIADO', 'BLOQUEIO', N'O movimento desta baixa já foi conciliado com o extrato do banco: desfaça a conciliação (Bancos › Conciliação) antes de estornar.', '');

        -- PF1: estorno antes da própria baixa deixaria o saldo errado entre as duas datas
        IF @DtEstorno < @DtBaixa
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_ANTES', 'BLOQUEIO', N'A data do estorno não pode ser anterior à da baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N').', 'dtEstorno');

        -- PF1: movimento anterior ao saldo inicial (e fora do trânsito) nunca entrou no saldo
        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
                   WHERE m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < @DtSaldoIni)
        BEGIN
            SET @ForaSaldo = 1;
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ANTERIOR_SALDO', 'INFO', N'Esta baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N') é anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103)
                    + N'): o estorno reabre a parcela e não muda o saldo de hoje. Se o dinheiro voltou agora para a conta, faça um lançamento novo com essa entrada.', '');
        END;

        IF @ForaSaldo = 0 AND @DtEstorno > @DtBaixa AND EXISTS (SELECT 1 FROM #M)
           AND FIN.fn_FIN_Data_Recusa('BAIXA', @DtBaixa) = N'' AND BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtBaixa) = N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO, DATA_SUGERIDA)
            VALUES ('DATA_ORIGINAL', 'INFO', N'A baixa é de ' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N'. Se ela foi erro de digitação, use essa mesma data no estorno: com data diferente, o saldo da conta fica alterado nos dias entre as duas.', 'dtEstorno', @DtBaixa);

        -- P09: crédito do cliente gerado neste recebimento, ou usado por esta baixa
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'CREDITO_USADO', 'BLOQUEIO',
               N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' deste recebimento já foi usado (' + FORMAT(u.VALOR, 'N2', 'pt-BR') + N', lançamento nº ' + CONVERT(NVARCHAR(20), p.ID_LANCAMENTO)
               + N'): estorne primeiro o uso do crédito, na aba Baixas daquele lançamento.', ''
        FROM #B b
        INNER JOIN FIN.Credito c     ON c.ID_BAIXA = b.ID_BAIXA
        INNER JOIN FIN.Credito_Uso u ON u.ID_CREDITO = c.ID_CREDITO AND u.SITUACAO = 'ATIVO'
        INNER JOIN FIN.Parcela p     ON p.ID_PARCELA = u.ID_PARCELA
        ORDER BY u.ID_CREDITO_USO;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'CREDITO_SAI', 'INFO', N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' do cliente (' + FORMAT(c.VALOR, 'N2', 'pt-BR') + N'), gerado neste recebimento, sai junto.', ''
        FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA
        UNION ALL
        SELECT 'CREDITO_VOLTA', 'INFO', N'Esta baixa é o uso do crédito nº ' + CONVERT(NVARCHAR(10), u.ID_CREDITO) + N': ' + FORMAT(u.VALOR, 'N2', 'pt-BR') + N' voltam para o crédito do cliente e a parcela reabre.', ''
        FROM #B b INNER JOIN FIN.Credito_Uso u ON u.ID_BAIXA = b.ID_BAIXA;

        -- P40: a parcela antiga de uma renegociação só reabre junto com o cancelamento das novas
        IF ISNULL(@DaRenegociacao, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'RENEGOCIADA', 'BLOQUEIO', N'Esta parcela foi renegociada (renegociação nº ' + CONVERT(NVARCHAR(10), n.ID_RENEGOCIACAO) + N', lançamento nº ' + CONVERT(NVARCHAR(20), n.ID_LANCAMENTO)
                   + N'). Para voltar atrás, use o botão Desfazer renegociação.', ''
            FROM #B b
            INNER JOIN FIN.Renegociacao_Origem o ON o.ID_BAIXA = b.ID_BAIXA
            INNER JOIN FIN.Renegociacao n        ON n.ID_RENEGOCIACAO = o.ID_RENEGOCIACAO AND n.SITUACAO = 'ATIVA'
            ORDER BY n.ID_RENEGOCIACAO;

        IF @Qtd - @QtdCredito > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo,
                                     r.DATA_SUGERIDA AS dataSugerida
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_BAIXA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Baixa', @IdReferencia = @IdBaixa, @IdLote = @IdLote OUTPUT;

        -- concorrência: alguém estornou no meio
        IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Baixa x WITH (UPDLOCK, HOLDLOCK) ON x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A baixa foi estornada por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- P09: o crédito usado enquanto a janela estava aberta
        IF @QtdCredito > 0
        BEGIN
            SELECT @Trava = COUNT(*) FROM FIN.Credito c WITH (UPDLOCK, HOLDLOCK) INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA INNER JOIN FIN.Credito_Uso u ON u.ID_CREDITO = c.ID_CREDITO AND u.SITUACAO = 'ATIVO')
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'O crédito deste recebimento acabou de ser usado por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                       @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
                DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
                RETURN;
            END;
        END;

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.EM_TRANSITO,
                      CASE WHEN m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN m.DT_MOVIMENTO ELSE @DtEstorno END AS DT_INVERSO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
               INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
            VALUES (s.ID_CONTA, s.DT_INVERSO, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'), s.EM_TRANSITO)
        OUTPUT s.ID_MOVIMENTO, inserted.ID_MOVIMENTO INTO @Mov (ID_ORIGINAL, ID_INVERSO);

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, ID_BAIXA_ESTORNADA, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        SELECT b.ID_PARCELA, @DtEstorno, b.ID_CONTA, b.FORMA, -b.VALOR_PRINCIPAL, -b.JUROS, -b.MULTA, -b.CORRECAO, -b.DESCONTO, -b.ABATIMENTO,
               -b.TARIFA, -b.RETENCAO, mv.ID_INVERSO, b.COMPENSADO, b.DT_COMPENSACAO, b.ID_BAIXA, LEFT(N'Estorno: ' + @Motivo, 400), @IdLote, ISNULL(@Usuario, N'sistema')
        FROM FIN.Baixa b
        INNER JOIN #B x ON x.ID_BAIXA = b.ID_BAIXA
        LEFT  JOIN @Mov mv ON mv.ID_ORIGINAL = b.ID_MOVIMENTO;

        -- P09: o crédito sai com o recebimento (o lançamento dele não pode ficar em aberto); o uso desfeito volta para o crédito
        IF @QtdCredito > 0
        BEGIN
            UPDATE c SET c.SITUACAO = 'ESTORNADO', c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Credito c INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            UPDATE p SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p INNER JOIN FIN.Credito c ON c.ID_LANCAMENTO = p.ID_LANCAMENTO INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            UPDATE l SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario,
                         l.MOTIVO_CANCELAMENTO = LEFT(N'Recebimento estornado: ' + @Motivo, 400), l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l INNER JOIN FIN.Credito c ON c.ID_LANCAMENTO = l.ID_LANCAMENTO INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
        END;
        UPDATE u SET u.SITUACAO = 'DESFEITO', u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Credito_Uso u INNER JOIN #B b ON b.ID_BAIXA = u.ID_BAIXA
        WHERE u.SITUACAO = 'ATIVO';

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', b.ID_BAIXA, 'ESTORNO', 'MOTIVO', N'Baixa estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.', @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #B b
        UNION ALL
        SELECT N'FIN.Baixa', @IdBaixa, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 1 THEN N'Baixa estornada.' ELSE CONVERT(NVARCHAR(10), @Qtd) + N' baixas estornadas.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, @Qtd AS QTD_BAIXAS, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
