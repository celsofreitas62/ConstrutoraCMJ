/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança uma linha do extrato que não tem par no sistema (etapa
                04i4a, aprovado pelo Celso em 02/12/2026): tarifa, IOF, PIX
                avulso, rendimento. Numa só transação (tudo-ou-nada):
                  1) cria o lançamento a pagar (débito) ou a receber
                     (crédito), parcela única, emissão e vencimento na data
                     da linha, valor da linha (FIN.FIN_Lancamento_Gravar);
                  2) baixa a parcela na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar), que gera o BANCO.Movimento;
                  3) concilia a linha com esse movimento.
                As regras do lançamento e da baixa são as das próprias
                procedures (nada repetido aqui): os avisos e o motivo valem
                para as duas (mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL);
                  AVISO     crédito com cara de liquidação de cobrança
                            (LIQUIDACAO_COBRANCA, parâmetro
                            BANCO_LIQUIDACAO_TEXTOS: o normal é "Procurar
                            outros movimentos", para não duplicar a receita);
                            centro de custo de outra empresa
                            (CONTA_OUTRA_EMPRESA, o mesmo código da baixa).
                @SomenteConferir = 1: prévia (regras daqui + prévia do
                lançamento); as regras da baixa aparecem na gravação: se ela
                pedir confirmação, nada fica gravado e a resposta volta
                PENDENTE com os avisos dela.
                Chama as procedures do FIN por INSERT ... EXEC (o resultado
                delas não vai para a API); tabelas temporárias com nomes
                próprios (#Lc*) para não cruzar com as delas. Por isso quem
                chama de dentro de outra rotina (ou de um teste) não pode
                usar INSERT ... EXEC nesta: usa @SemResultado = 1 e as
                saídas @SucessoSaida, @PendenteSaida, @MensagemSaida e
                @IdLancamentoSaida. Dentro de transação aberta por quem
                chama, desfaz só o que fez (SAVE TRANSACTION, regra 17).
                Permissão: ALTERAR em BANCO_CONCILIACAO (e as do FIN: INCLUIR
                e BAIXAR em Contas a pagar ou a receber).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_LANCAMENTO,
                ID_MOVIMENTO, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.1 (02/12/2026) - Etapa 04i4b: regras de classificação. Campos não
                        informados (parceiro, centro, conta do plano,
                        histórico, forma) vêm da regra que vale para a linha
                        (BANCO.fn_BANCO_Regra_Escolher; parceiro também do
                        padrão da conta). Ao gravar, @LembrarRegra = 1 aprende:
                        a regra usada sem mudança só soma um uso; com outra
                        classificação (ou sem regra), grava/atualiza a regra
                        IGUAL da conta para o texto-chave do histórico
                        (ORIGEM APRENDIDA). @LancarAutomatico (NULL = não
                        muda) marca a regra para lançar sozinha. O aviso
                        DUPLIC_VALOR do lançamento (mesmo parceiro e valor em
                        poucos dias) vale como confirmado: a linha do extrato
                        prova que houve as duas saídas (ex.: tarifas de saque).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R09 (M8b): regra do tipo transferência não preenche o
                        lançamento (é a BANCO_Conciliacao_Transferir que usa);
                        ao aprender pela linha lançada, a regra IGUAL deixa
                        de ser de transferência.
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @IdPessoa            INT             = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @Observacao          NVARCHAR(400)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @LembrarRegra        BIT             = 1,
    @LancarAutomatico    BIT             = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdLancamentoSaida   BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @IdEmpresaConta INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @FormaSug     VARCHAR(12);
    DECLARE @Liquidacao   BIT = 0;
    DECLARE @HistLinha    NVARCHAR(255);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Parcelas     NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(400);
    DECLARE @IdLancamento BIGINT;
    DECLARE @IdParcela    BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @PessoaConta  INT;
    DECLARE @RgId INT, @RgPessoa INT, @RgCentro INT, @RgPlano INT, @RgHist NVARCHAR(200), @RgForma VARCHAR(12), @RgCondicao VARCHAR(10);
    DECLARE @Chave        NVARCHAR(200);
    DECLARE @Sinal        CHAR(1);

    DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    CREATE TABLE #LcRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #LcLanc  (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #LcBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'') + N',DUPLIC_VALOR';
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Observacao        = LTRIM(RTRIM(ISNULL(@Observacao, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @HistLinha = l.HISTORICO, @DocLinha = LEFT(l.DOCUMENTO, 40),
               @IdEmpresaConta = c.ID_EMPRESA, @DtSaldoIni = c.DT_SALDO_INICIAL, @PessoaConta = c.ID_PESSOA_PADRAO,
               @Tipo = s.TIPO, @FormaSug = s.FORMA, @Liquidacao = s.LIQUIDACAO
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND ISNULL(@ValorLinha, 0) = 0
            SET @Mensagem = N'Linha do extrato com valor zero: ignore-a em vez de lançar.';
        IF @Mensagem <> N''
            GOTO Fim;

        -- campos não informados vêm da regra (04i4b) e do padrão da conta
        SELECT @RgId = g.ID_REGRA, @RgPessoa = g.ID_PESSOA, @RgCentro = g.ID_CENTRO_CUSTO, @RgPlano = g.ID_PLANO_CONTA,
               @RgHist = NULLIF(g.HISTORICO, N''), @RgForma = NULLIF(g.FORMA, ''), @RgCondicao = g.CONDICAO
        FROM BANCO.fn_BANCO_Regra_Escolher(@IdExtratoLinha) g
        WHERE g.ID_CONTA_TRANSFERENCIA IS NULL;
        SET @IdPessoa      = ISNULL(@IdPessoa, ISNULL(@RgPessoa, @PessoaConta));
        SET @IdCentroCusto = ISNULL(@IdCentroCusto, @RgCentro);
        SET @IdPlanoConta  = ISNULL(@IdPlanoConta, @RgPlano);
        SET @Historico     = ISNULL(@Historico, @RgHist);
        SET @Forma         = ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @RgForma);
        SET @Chave         = BANCO.fn_BANCO_Texto_Chave(@HistLinha);
        SET @Sinal         = CASE @Tipo WHEN 'P' THEN 'D' ELSE 'C' END;

        SET @Valor     = ABS(@ValorLinha);
        SET @Historico = LEFT(ISNULL(NULLIF(LTRIM(RTRIM(@Historico)), N''), @HistLinha), 200);
        SET @Documento = LTRIM(RTRIM(ISNULL(@Documento, @DocLinha)));
        SET @Forma     = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @FormaSug));
        SET @Parcelas  = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), @DtLinha, 23) + N'","valor":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'A linha é anterior ao saldo inicial da conta (só histórico): não pode ser lançada.');
        IF @Liquidacao = 1
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LIQUIDACAO_COBRANCA', 'AVISO', N'Esta linha parece liquidação de cobrança (o banco credita junto as parcelas recebidas no dia). '
                    + N'O normal é usar "Procurar outros movimentos" e marcar as baixas das parcelas; lançar aqui pode duplicar a receita.');
        INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'CONTA_OUTRA_EMPRESA', 'AVISO', N'O centro de custo é de outra empresa (' + ISNULL(e.NOME_FANTASIA, N'') + N') e a conta é de '
               + ISNULL(ec.NOME_FANTASIA, N'') + N'. Confira se é isso mesmo.', 'idCentroCusto'
        FROM CAD.Centro_Custo cc
        INNER JOIN CAD.Empresa e  ON e.ID_EMPRESA = cc.ID_EMPRESA
        INNER JOIN CAD.Empresa ec ON ec.ID_EMPRESA = @IdEmpresaConta
        WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.ID_EMPRESA <> @IdEmpresaConta;

        IF NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            -- prévia do lançamento (as regras dele)
            SET @EtapaAtual = 'Prévia do lançamento';
            INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
                 @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
                 @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
                 @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 1;

            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcLanc x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);

            -- recusa sem aviso (campo obrigatório etc.)
            IF EXISTS (SELECT 1 FROM #LcLanc x WHERE x.SUCESSO = 0 AND x.PENDENTE = 0)
               AND NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
                INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'LANCAMENTO', 'BLOQUEIO', ISNULL(x.MENSAGEM, N'O lançamento foi recusado.') FROM #LcLanc x;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #LcRegra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #LcRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF (EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #LcRegra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 0 THEN N'Pronto para lançar.'
                                 WHEN EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                      THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                                 ELSE N'Confira os avisos antes de lançar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        DELETE FROM #LcLanc;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION LcLancar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação do lançamento';
        INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
        EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
             @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
             @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
             @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
             @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 0;

        SELECT TOP 1 @IdLancamento = x.ID FROM #LcLanc x WHERE x.SUCESSO = 1;
        IF @IdLancamento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'O lançamento foi recusado.'), @Pendente = ISNULL(x.PENDENTE, 0),
                         @Avisos = ISNULL(NULLIF(x.AVISOS, N'[]'), @Avisos)
            FROM #LcLanc x;
            GOTO Fim;
        END;

        SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento;
        SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #LcBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @Documento, @Observacao = N'Lançado pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #LcBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0)
            FROM #LcBaixa x;
            -- junta os avisos da baixa aos daqui, para a tela pedir a confirmação de todos
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcBaixa x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #LcRegra r
                                  ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                                  FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Lançada pela conciliação (lançamento ' + CONVERT(NVARCHAR(20), @IdLancamento) + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'O movimento gerado não bate com a linha do extrato. Nada foi gravado.';
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #LcRegra r WHERE r.CODIGO IN ('LIQUIDACAO_COBRANCA');

        -- regra de classificação (04i4b)
        SET @EtapaAtual = 'Regra';
        IF @RgId IS NOT NULL AND ISNULL(@RgPessoa, -1) = ISNULL(@IdPessoa, -1) AND @RgCentro = @IdCentroCusto AND @RgPlano = @IdPlanoConta
            UPDATE r
               SET r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora,
                   r.LANCAR_AUTOMATICO = CASE WHEN @LembrarRegra = 1 THEN ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO) ELSE r.LANCAR_AUTOMATICO END
            FROM BANCO.Regra_Classificacao r WHERE r.ID_REGRA = @RgId;
        ELSE IF @LembrarRegra = 1 AND @Chave <> N''
        BEGIN
            UPDATE r
               SET r.ID_PESSOA = @IdPessoa, r.ID_CENTRO_CUSTO = @IdCentroCusto, r.ID_PLANO_CONTA = @IdPlanoConta,
                   r.HISTORICO = CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                   r.FORMA = CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                   r.LANCAR_AUTOMATICO = ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO), r.ORIGEM = 'APRENDIDA', r.ATIVO = 1,
                   r.ID_CONTA_TRANSFERENCIA = NULL,
                   r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Regra_Classificacao r
            WHERE r.DT_EXCLUSAO IS NULL AND r.ID_CONTA = @IdConta AND r.SINAL = @Sinal AND r.CONDICAO = 'IGUAL' AND r.TEXTO = @Chave;

            IF @@ROWCOUNT = 0
                INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                       LANCAR_AUTOMATICO, ORIGEM, QTD_USOS, DT_ULTIMO_USO, USUARIO_CRIACAO)
                VALUES (@IdConta, @Sinal, 'IGUAL', @Chave, @IdPessoa, @IdCentroCusto, @IdPlanoConta,
                        CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                        CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                        ISNULL(@LancarAutomatico, 0), 'APRENDIDA', 1, @Agora, @Usuario);
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Linha lançada e conciliada.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdLancamentoSaida = @IdLancamento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdLancamento AS BIGINT) AS ID_LANCAMENTO, CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível lançar a linha. O erro foi registrado para análise.', @IdLancamentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar a linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LANCAMENTO, CAST(NULL AS BIGINT) AS ID_MOVIMENTO,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
