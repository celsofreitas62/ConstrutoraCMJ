/*******************************************************************************
  Pacote      : R31 - resgate de aplicacao pelo valor creditado (FIN_Aplicacao_Resgate_Gravar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b6a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/R10_Homologacao_Aplicacoes.sql e as telas (com o rodar.cmd reaberto).
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Aplicacao_Resgate_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Aplicacao_Resgate_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Resgate de aplicação financeira numa só gravação (R10 da Renata,
                M9; o "passo 2" do Passo a passo das aplicações): com os dados
                do extrato do investimento (principal, rendimento bruto e IR
                retido daquele resgate), numa só transação:
                  1) rendimento: lançamento a receber (conta do plano
                     FIN_APLIC_PLANO_RENDIMENTO, integração
                     FIN_APLIC_INTEGRACAO) recebido na conta da aplicação;
                  2) IR retido: lançamento a pagar (FIN_APLIC_PLANO_IRRF) pago
                     na conta da aplicação (forma OUTRA);
                  3) transferência do líquido (principal + rendimento − IR) da
                     aplicação para a conta corrente;
                  4) se vier @IdExtratoLinha (linha pendente da corrente com o
                     valor do líquido), concilia a linha com a entrada.
                Todos na data do resgate, com o centro de custo das aplicações
                e o parceiro escolhidos. Rendimento ou IR zero: não lança.
                As regras do lançamento, da baixa e da transferência são as
                das próprias procedures (avisos e motivo pelos mesmos
                @AvisosConfirmados e @Motivo); avisos de baixa e de lançamento
                só aparecem na gravação: se pedirem confirmação, nada fica
                gravado e a resposta volta PENDENTE com os avisos.
                @Creditado (R31): o valor que entrou na conta corrente, como vem no
                extrato (líquido). Informado, o principal é calculado aqui
                (creditado − rendimento + IR); se vier também @Principal, os dois
                têm de fechar. Sem ele, vale o @Principal, como antes.
                Regras desta procedure (BLOQUEIO): conta da aplicação (tipo
                APLICACAO) e corrente válidas e diferentes; valores negativos;
                IR maior que o rendimento; líquido zero; centro de custo e
                parceiro obrigatórios; contas do plano dos parâmetros não
                encontradas; linha do extrato não pendente, de outra conta ou
                com valor diferente do líquido.
                Permissão: INCLUIR em FIN_APLICACOES (e as do FIN e do BANCO
                conferidas pelas procedures chamadas).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_TRANSFERENCIA,
                ID_LANCAMENTO_RENDIMENTO, ID_LANCAMENTO_IR, LIQUIDO, PENDENTE,
                AVISOS (JSON), PRINCIPAL.
  Changelog:
    v1.0 (19/12/2026) - Criação (R10, M9a).
    v1.1 (23/12/2026) - R31: @Creditado (o valor do extrato), com o principal calculado.
  Homologação (LOCAL): ver sql/testes/FIN/R10_Homologacao_Aplicacoes.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Aplicacao_Resgate_Gravar]
    @IdUsuario           INT,
    @IdContaAplicacao    INT             = NULL,
    @IdContaCorrente     INT             = NULL,
    @DtResgate           DATE            = NULL,
    @Principal           DECIMAL(18,2)   = NULL,
    @Rendimento          DECIMAL(18,2)   = NULL,
    @IrRetido            DECIMAL(18,2)   = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @IdExtratoLinha      BIGINT          = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdTransferenciaSaida BIGINT         = NULL OUTPUT,
    @Creditado           DECIMAL(18,2)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Aplicacao_Resgate_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Liquido      DECIMAL(18,2);
    DECLARE @PlanoRend    INT;
    DECLARE @PlanoIr      INT;
    DECLARE @CodRend      VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_RENDIMENTO'), '20.4.01')));
    DECLARE @CodIr        VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_IRRF'), '14.1.11')));
    DECLARE @Integracao   VARCHAR(12) = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_APLIC_INTEGRACAO'), N''), 'NENHUMA'))));
    DECLARE @NomeAplic    NVARCHAR(60);
    DECLARE @Parcelas     NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(400);
    DECLARE @IdLancRend   BIGINT;
    DECLARE @IdLancIr     BIGINT;
    DECLARE @IdTransf     BIGINT;
    DECLARE @IdParcela    BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @HistRend     NVARCHAR(200);
    DECLARE @HistIr       NVARCHAR(200);
    DECLARE @HistTransf   NVARCHAR(200);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);

    DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
    CREATE TABLE #RgRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #RgLanc  (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #RgBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #RgTransf (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo     = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Documento  = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Rendimento = ISNULL(@Rendimento, 0);
        SET @IrRetido   = ISNULL(@IrRetido, 0);
        IF @Creditado IS NOT NULL AND @Principal IS NOT NULL AND @Principal <> @Creditado - @Rendimento + @IrRetido
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('NAO_FECHA', 'BLOQUEIO', N'Os valores não fecham: o principal tem que ser o creditado menos o rendimento mais o IR.', 'creditado');
        SET @Principal  = CASE WHEN @Creditado IS NOT NULL THEN @Creditado - @Rendimento + @IrRetido ELSE ISNULL(@Principal, 0) END;
        SET @Liquido    = @Principal + @Rendimento - @IrRetido;
        SET @DtResgate  = ISNULL(@DtResgate, CONVERT(DATE, SYSDATETIME()));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_APLICACOES', 'INCLUIR') = 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PERMISSAO', 'BLOQUEIO', N'Você não tem permissão para lançar resgates de aplicação.');

        SELECT @NomeAplic = c.DESCRICAO FROM BANCO.Conta c
        WHERE c.ID_CONTA = @IdContaAplicacao AND c.TIPO = 'APLICACAO' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL;
        IF @NomeAplic IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_APLICACAO', 'BLOQUEIO', N'Escolha a conta da aplicação (conta ativa do tipo Aplicação).', 'idContaAplicacao');
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaCorrente AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.TIPO <> 'APLICACAO')
           OR @IdContaCorrente = @IdContaAplicacao
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_CORRENTE', 'BLOQUEIO', N'Escolha a conta que recebeu o resgate (ativa e diferente da aplicação).', 'idContaCorrente');
        IF @Creditado > 0 AND @Rendimento >= 0 AND @IrRetido >= 0 AND @Principal < 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CREDITADO_MENOR', 'BLOQUEIO', N'O valor creditado é menor que o rendimento menos o IR. Confira os três valores no extrato.', 'creditado');
        ELSE IF @Principal < 0 OR @Rendimento < 0 OR @IrRetido < 0 OR @Creditado < 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('VALOR_NEGATIVO', 'BLOQUEIO', N'Os valores não podem ser negativos.');
        IF @IrRetido > @Rendimento
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('IR_MAIOR', 'BLOQUEIO', N'O IR retido não pode ser maior que o rendimento.', 'irRetido');
        IF @Liquido <= 0
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('LIQUIDO_ZERO', 'BLOQUEIO', N'O valor creditado na conta corrente (principal + rendimento − IR) tem que ser maior que zero.', 'creditado');
        IF @Rendimento > 0 AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo x WHERE x.ID_CENTRO_CUSTO = @IdCentroCusto AND x.ATIVO = 1)
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO', 'BLOQUEIO', N'Escolha o centro de custo das aplicações.', 'idCentroCusto');
        IF @Rendimento > 0 AND @IdPessoa IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO', 'BLOQUEIO', N'Escolha o parceiro (normalmente o banco).', 'idPessoa');

        SELECT @PlanoRend = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta p ON p.ID_PLANO_CONTA = v.ID_PLANO_CONTA
        WHERE v.CODIGO = @CodRend AND p.ATIVO = 1;
        SELECT @PlanoIr = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta p ON p.ID_PLANO_CONTA = v.ID_PLANO_CONTA
        WHERE v.CODIGO = @CodIr AND p.ATIVO = 1;
        IF @Rendimento > 0 AND @PlanoRend IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PLANO_RENDIMENTO', 'BLOQUEIO', N'A conta do plano do rendimento (' + @CodRend + N') não existe ou está desativada. Confira o parâmetro FIN_APLIC_PLANO_RENDIMENTO.');
        IF @IrRetido > 0 AND @PlanoIr IS NULL
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('PLANO_IRRF', 'BLOQUEIO', N'A conta do plano do IR retido (' + @CodIr + N') não existe. Crie "IRRF sobre aplicações financeiras" no plano de contas (subgrupo 14.1) e confira o parâmetro FIN_APLIC_PLANO_IRRF.');

        IF @IdExtratoLinha IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE'
                                                               AND l.ID_CONTA = @IdContaCorrente AND l.VALOR = @Liquido)
            INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM) VALUES ('LINHA_EXTRATO', 'BLOQUEIO', N'A linha do extrato não está pendente, é de outra conta ou o valor é diferente do líquido do resgate.');

        IF EXISTS (SELECT 1 FROM #RgRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #RgRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Avisos;
        END;

        SET @HistRend   = LEFT(N'Rendimento do resgate - ' + @NomeAplic, 200);
        SET @HistIr     = LEFT(N'IR retido no resgate - ' + @NomeAplic, 200);
        SET @HistTransf = N'Resgate de aplicação';
        SET @Parcelas   = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), @DtResgate, 23) + N'","valor":';

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            IF @Rendimento > 0
                INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'R', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                     @IdPlanoConta = @PlanoRend, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                     @Historico = @HistRend, @ValorTotal = @Rendimento, @Integracao = @Integracao,
                     @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 1;
            IF @IrRetido > 0
            BEGIN
                SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
                INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'P', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                     @IdPlanoConta = @PlanoIr, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                     @Historico = @HistIr, @ValorTotal = @IrRetido, @Integracao = @Integracao,
                     @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 1;
            END;
            INSERT INTO #RgTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtResgate, @IdContaOrigem = @IdContaAplicacao,
                 @IdContaDestino = @IdContaCorrente, @Valor = @Liquido, @Historico = @HistTransf, @Documento = @Documento,
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 1;
            IF EXISTS (SELECT 1 FROM #RgLanc WHERE ISNULL(SUCESSO, 0) = 0) OR EXISTS (SELECT 1 FROM #RgTransf WHERE ISNULL(SUCESSO, 0) = 0)
                SELECT TOP 1 @Mensagem = x.MENSAGEM FROM (SELECT MENSAGEM, SUCESSO FROM #RgLanc UNION ALL SELECT MENSAGEM, SUCESSO FROM #RgTransf) x WHERE ISNULL(x.SUCESSO, 0) = 0;
            ELSE
            BEGIN
                SET @Sucesso = 1;
                SET @Pendente = CASE WHEN EXISTS (SELECT 1 FROM #RgLanc WHERE PENDENTE = 1) OR EXISTS (SELECT 1 FROM #RgTransf WHERE PENDENTE = 1) THEN 1 ELSE 0 END;
                SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de gravar.' ELSE N'Pronto para gravar o resgate.' END;
            END;
            GOTO Avisos;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RgResgate;

        IF @Rendimento > 0
        BEGIN
            SET @EtapaAtual = 'Rendimento';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'R', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @PlanoRend, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                 @Historico = @HistRend, @ValorTotal = @Rendimento, @Integracao = @Integracao,
                 @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 0;
            SELECT TOP 1 @IdLancRend = x.ID FROM #RgLanc x WHERE x.SUCESSO = 1;
            IF @IdLancRend IS NULL GOTO Desfaz;
            SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancRend;
            SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @Rendimento) + N'}]';
            INSERT INTO #RgBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtResgate, @IdConta = @IdContaAplicacao, @Forma = 'OUTRA',
                 @Itens = @Itens, @Documento = @Documento, @Observacao = N'Resgate de aplicação.',
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
            IF NOT EXISTS (SELECT 1 FROM #RgBaixa WHERE SUCESSO = 1) GOTO Desfaz;
            DELETE FROM #RgLanc; DELETE FROM #RgBaixa;
        END;

        IF @IrRetido > 0
        BEGIN
            SET @EtapaAtual = 'IR retido';
            SET @Itens = @Parcelas + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
            INSERT INTO #RgLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = 'P', @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @PlanoIr, @Documento = @Documento, @DtEmissao = @DtResgate, @DtCompetencia = @DtResgate,
                 @Historico = @HistIr, @ValorTotal = @IrRetido, @Integracao = @Integracao,
                 @Parcelas = @Itens, @AvisosConfirmados = @AvisosConfirmados, @MotivoRetroativo = @Motivo, @SomenteConferir = 0;
            SELECT TOP 1 @IdLancIr = x.ID FROM #RgLanc x WHERE x.SUCESSO = 1;
            IF @IdLancIr IS NULL GOTO Desfaz;
            SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancIr;
            SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @IrRetido) + N'}]';
            INSERT INTO #RgBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtResgate, @IdConta = @IdContaAplicacao, @Forma = 'OUTRA',
                 @Itens = @Itens, @Documento = @Documento, @Observacao = N'Resgate de aplicação.',
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
            IF NOT EXISTS (SELECT 1 FROM #RgBaixa WHERE SUCESSO = 1) GOTO Desfaz;
            DELETE FROM #RgLanc; DELETE FROM #RgBaixa;
        END;

        SET @EtapaAtual = 'Transferência';
        INSERT INTO #RgTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtResgate, @IdContaOrigem = @IdContaAplicacao,
             @IdContaDestino = @IdContaCorrente, @Valor = @Liquido, @Historico = @HistTransf, @Documento = @Documento,
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP 1 @IdTransf = x.ID FROM #RgTransf x WHERE x.SUCESSO = 1;
        IF @IdTransf IS NULL GOTO Desfaz;

        IF @IdExtratoLinha IS NOT NULL
        BEGIN
            SET @EtapaAtual = 'Conciliação';
            SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaCorrente);
            EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            SELECT @IdMovimento = m.ID_MOVIMENTO FROM BANCO.Movimento m WHERE m.ID_TRANSFERENCIA = @IdTransf AND m.ID_CONTA = @IdContaCorrente;
            UPDATE l SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Resgate de aplicação lançado pela conciliação.',
                         l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';
            UPDATE m SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;
            IF @Trava < 0 OR @@ROWCOUNT <> 1
            BEGIN
                IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RgResgate;
                SELECT @Mensagem = N'Não foi possível conciliar a linha do extrato. Nada foi gravado.', @IdTransf = NULL, @IdLancRend = NULL, @IdLancIr = NULL;
                GOTO Avisos;
            END;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SET @Sucesso  = 1;
        SET @Mensagem = N'Resgate gravado: ' + CASE WHEN @Rendimento > 0 THEN N'rendimento, ' ELSE N'' END
                        + CASE WHEN @IrRetido > 0 THEN N'IR retido e ' ELSE N'' END + N'transferência de ' + FORMAT(@Liquido, 'N2', 'pt-BR') + N' para a conta corrente'
                        + CASE WHEN @IdExtratoLinha IS NOT NULL THEN N' (linha do extrato conciliada).' ELSE N'.' END;
        GOTO Avisos;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RgResgate;
        SELECT TOP 1 @Mensagem = x.MENSAGEM, @Pendente = ISNULL(x.PENDENTE, 0)
        FROM (SELECT MENSAGEM, PENDENTE, 1 AS O FROM #RgBaixa WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1
              UNION ALL SELECT MENSAGEM, PENDENTE, 2 FROM #RgLanc WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1
              UNION ALL SELECT MENSAGEM, PENDENTE, 3 FROM #RgTransf WHERE ISNULL(SUCESSO, 0) = 0 OR PENDENTE = 1) x ORDER BY x.O;
        SET @Mensagem = ISNULL(@Mensagem, N'O resgate foi recusado.');
        SELECT @IdTransf = NULL, @IdLancRend = NULL, @IdLancIr = NULL;

Avisos:
        -- junta os avisos daqui e os das procedures chamadas (para a tela pedir a confirmação de todos)
        INSERT INTO #RgRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
        FROM (SELECT AVISOS FROM #RgLanc UNION ALL SELECT AVISOS FROM #RgBaixa UNION ALL SELECT AVISOS FROM #RgTransf) x
        CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                          idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
        WHERE j.codigo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #RgRegra r WHERE r.CODIGO = j.codigo);
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #RgRegra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdTransferenciaSaida = @IdTransf;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdTransf AS BIGINT) AS ID_TRANSFERENCIA,
               CAST(@IdLancRend AS BIGINT) AS ID_LANCAMENTO_RENDIMENTO, CAST(@IdLancIr AS BIGINT) AS ID_LANCAMENTO_IR,
               CAST(@Liquido AS DECIMAL(18,2)) AS LIQUIDO, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS,
               CAST(@Principal AS DECIMAL(18,2)) AS PRINCIPAL;

        DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível gravar o resgate. O erro foi registrado para análise.', @IdTransferenciaSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RgRegra; DROP TABLE IF EXISTS #RgLanc; DROP TABLE IF EXISTS #RgBaixa; DROP TABLE IF EXISTS #RgTransf;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o resgate. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_TRANSFERENCIA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO_RENDIMENTO, CAST(NULL AS BIGINT) AS ID_LANCAMENTO_IR,
               CAST(NULL AS DECIMAL(18,2)) AS LIQUIDO, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS,
               CAST(NULL AS DECIMAL(18,2)) AS PRINCIPAL;
    END CATCH;
END;
GO

PRINT N'Pacote r31 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
