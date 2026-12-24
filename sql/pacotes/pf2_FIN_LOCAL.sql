/*******************************************************************************
  Pacote      : PF2 - uso real: ficha alterada por outra pessoa no meio (SIS_Registro_Conflito_Obter), avisos de baixa e transferencia repetidas ou antes do saldo inicial, cancelar lancamento com as parcelas travadas; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote pf1 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/PF2_Homologacao_Uso_Real.sql, 04g, 04g2, R05, R10, 04i2, BA, B4c, B4d, B7e e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Registro_Conflito_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : PF2 (pente fino da 3.6): dois usuários no mesmo registro. A ficha
                manda a data da última alteração que ela leu (cabeçalho
                X-Registro-Lido); se o registro mudou depois disso, devolve
                CONFLITO = 1 com quem mudou e quando, e a tela pergunta antes de
                gravar por cima. Só consulta. Chamada pela API
                (Infra/ConflitoMiddleware.cs) antes da gravação.
                @Registro: LANCAMENTO, OCORRENCIA, PARCEIRO, EMPRESA, CENTRO,
                CONTA, PLANO_1, PLANO_2 ou PLANO_3 (nível do plano de contas).
                @Lido: DT_ALTERACAO lida (sem alteração = DT_CRIACAO).
                Registro não encontrado ou nome desconhecido: CONFLITO = 0 (quem
                grava dá a resposta certa).
                Devolve 1 linha: CONFLITO, MENSAGEM.
  Changelog:
    v1.0 (24/12/2026) - Criação (PF2).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Registro_Conflito_Obter @Registro = 'PARCEIRO', @IdRegistro = 1689, @Lido = '2026-01-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Registro_Conflito_Obter]
    @Registro    VARCHAR(20),
    @IdRegistro  BIGINT,
    @Lido        DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Atual   DATETIME2(0);
    DECLARE @Login   NVARCHAR(100);
    DECLARE @Quem    NVARCHAR(150);

    IF @Registro = 'LANCAMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Lancamento t WHERE t.ID_LANCAMENTO = @IdRegistro;
    ELSE IF @Registro = 'OCORRENCIA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Ocorrencia t WHERE t.ID_OCORRENCIA = @IdRegistro;
    ELSE IF @Registro = 'PARCEIRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Pessoa t WHERE t.ID_PESSOA = @IdRegistro;
    ELSE IF @Registro = 'EMPRESA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Empresa t WHERE t.ID_EMPRESA = @IdRegistro;
    ELSE IF @Registro = 'CENTRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Centro_Custo t WHERE t.ID_CENTRO_CUSTO = @IdRegistro;
    ELSE IF @Registro = 'CONTA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM BANCO.Conta t WHERE t.ID_CONTA = @IdRegistro;
    ELSE IF @Registro = 'PLANO_1'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Grupo t WHERE t.ID_PLANO_GRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_2'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Subgrupo t WHERE t.ID_PLANO_SUBGRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_3'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Conta t WHERE t.ID_PLANO_CONTA = @IdRegistro;

    SELECT @Quem = u.NOME FROM SIS.Usuario u WHERE u.LOGIN = @Login;

    SELECT CAST(CASE WHEN @Atual > @Lido THEN 1 ELSE 0 END AS BIT) AS CONFLITO,
           CAST(CASE WHEN @Atual > @Lido
                     THEN N'Depois que você abriu esta ficha, ela foi alterada por ' + COALESCE(@Quem, @Login, N'outra pessoa') + N' em ' + FORMAT(@Atual, 'dd/MM/yyyy') + N' às ' + FORMAT(@Atual, 'HH:mm')
                          + N'. Se você gravar por cima, as mudanças feitas nesse meio tempo podem se perder.'
                     ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Baixa (pagamento ou recebimento) de uma ou várias parcelas, total
                ou parcial (etapa 04g, desenho aprovado em 26/11/2026). Todas as
                parcelas do mesmo tipo (pagar ou receber). Tudo-ou-nada.
                @Itens: JSON [{"idParcela":1,"principal":100.00,"juros":0,
                "multa":0,"correcao":0,"desconto":0,"abatimento":0,
                "retencao":0,"tarifa":0}]. principal = quanto da parcela fica
                quitado (abate o saldo; o abatimento faz parte dele, sem
                dinheiro). Gera um lote (origem BAIXA), UM BANCO.Movimento pelo
                total líquido (entra no receber, sai no pagar; sem movimento
                quando o líquido é zero, ex.: só abatimento) e um movimento
                TARIFA pela soma das tarifas. Cheque nasce não compensado (a
                compensação entra com a conciliação).
                Regras (mesmo contrato do FIN_Lancamento_Gravar: BLOQUEIO,
                MOTIVO, AVISO; @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  parcela inexistente/repetida/cancelada/sem saldo,
                            lançamento cancelado/na lixeira/de previsão, tipos
                            misturados, valor acima do saldo ou negativo,
                            conta inativa, forma inválida, mês fechado (conta
                            contábil, mês do pagamento), caixa fechado
                            (BANCO.fn_BANCO_Caixa_Recusa); trava de datas,
                            pendência que bloqueia e desconto acima do limite
                            para quem não tem a permissão;
                  MOTIVO    trava de datas com LANCAR_RETROATIVO, pendência
                            que bloqueia com LIBERAR_PENDENCIA (justificativa)
                            e desconto acima do limite com DESCONTO_LIMITE:
                            grava só com @Motivo;
                  AVISO     encargo diferente do calculado (ENCARGO_AJUSTADO),
                            conta de outra empresa (CONTA_OUTRA_EMPRESA),
                            pagamento antes da emissão (PAGTO_ANTES_EMISSAO),
                            baixa igual já gravada na parcela (BAIXA_REPETIDA),
                            data antes do saldo inicial da conta
                            (BAIXA_ANTES_SALDO: não muda o saldo de hoje):
                            grava só com o código em @AvisosConfirmados.
                Avisos e motivos ficam em SIS.Aviso_Confirmado (TABELA
                FIN.Baixa).
                Permissão: BAIXAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (1ª baixa), ID_MOVIMENTO,
                ID_LOTE, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia = ID_PARCELA, campo).
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R05 parte 1 (Renata, M5): baixa de várias parcelas com
                        UM BANCO.Movimento POR PARCELA (como o banco mostra no
                        extrato: um pagamento por linha), para conciliar cada
                        um. @MovimentoPorParcela: 1 = um por parcela, 0 = um
                        pelo total (antigo), vazio = parâmetro
                        FIN_BAIXA_MOVIMENTO_POR_PARCELA (S), menos nas formas
                        de FIN_BAIXA_MOVIMENTO_UNICO_FORMAS (CHEQUE: um cheque
                        paga várias parcelas). A tarifa continua num movimento
                        só, pela soma. ID_MOVIMENTO devolvido = o da 1ª baixa.
    v1.3 (22/12/2026) - B1c (P16): aviso BOLETO_ATIVO no recebimento por fora.
    v1.4 (24/12/2026) - PF2: avisos BAIXA_REPETIDA (mesma parcela, data, conta e
                        valor: clique duplo ou internet que caiu na gravação)
                        e BAIXA_ANTES_SALDO.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Gravar @IdUsuario = 2, @DtPagamento = '2026-11-26', @IdConta = 1, @Forma = 'PIX',
    --      @Itens = N'[{"idParcela":1,"principal":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Gravar]
    @IdUsuario          INT,
    @DtPagamento        DATE            = NULL,
    @IdConta            INT             = NULL,
    @Forma              VARCHAR(12)     = NULL,
    @Itens              NVARCHAR(MAX)   = NULL,
    @Documento          NVARCHAR(40)    = NULL,
    @Observacao         NVARCHAR(400)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @Motivo             NVARCHAR(400)   = NULL,
    @SomenteConferir    BIT             = 0,
    @MovimentoPorParcela BIT            = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Baixa_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Item        VARCHAR(40);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdEmpresaConta INT;
    DECLARE @ContaAtiva  BIT;
    DECLARE @Liquido     DECIMAL(18,2);
    DECLARE @Tarifa      DECIMAL(18,2);
    DECLARE @IdLote      BIGINT;
    DECLARE @IdMovimento BIGINT;
    DECLARE @IdPrimeira  BIGINT;
    DECLARE @N           INT;
    DECLARE @Historico   NVARCHAR(200);
    DECLARE @PorParcela  BIT;
    DECLARE @MovI TABLE (ORDEM INT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL);

    CREATE TABLE #I (ORDEM INT NOT NULL, ID_PARCELA BIGINT NULL, PRINCIPAL DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL, MULTA DECIMAL(18,2) NULL,
                     CORRECAO DECIMAL(18,2) NULL, DESCONTO DECIMAL(18,2) NULL, ABATIMENTO DECIMAL(18,2) NULL, RETENCAO DECIMAL(18,2) NULL,
                     TARIFA DECIMAL(18,2) NULL, ID_LANCAMENTO BIGINT NULL, TIPO CHAR(1) NULL, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL,
                     NUMERO SMALLINT NULL, QTD SMALLINT NULL, SALDO DECIMAL(18,2) NULL, SITUACAO VARCHAR(10) NULL, SITUACAO_LANC VARCHAR(10) NULL,
                     PREVISAO BIT NULL, DT_EMISSAO DATE NULL, PESSOA NVARCHAR(150) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     SUG_JUROS DECIMAL(18,2) NULL, SUG_MULTA DECIMAL(18,2) NULL, CALCULA BIT NULL, DESC_LIMITE DECIMAL(18,2) NULL,
                     ID_BAIXA BIGINT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Forma             = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @Documento         = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Observacao        = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        ---------------------------------------------------------------------
        -- 1) Itens
        ---------------------------------------------------------------------
        IF ISJSON(ISNULL(@Itens, N'')) = 1
            INSERT INTO #I (ORDEM, ID_PARCELA, PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO, RETENCAO, TARIFA)
            SELECT CONVERT(INT, j.[key]) + 1, x.idParcela, x.principal, ISNULL(x.juros, 0), ISNULL(x.multa, 0), ISNULL(x.correcao, 0),
                   ISNULL(x.desconto, 0), ISNULL(x.abatimento, 0), ISNULL(x.retencao, 0), ISNULL(x.tarifa, 0)
            FROM OPENJSON(@Itens) j
            CROSS APPLY OPENJSON(j.[value]) WITH (idParcela BIGINT '$.idParcela', principal DECIMAL(18,2) '$.principal', juros DECIMAL(18,2) '$.juros',
                                                  multa DECIMAL(18,2) '$.multa', correcao DECIMAL(18,2) '$.correcao', desconto DECIMAL(18,2) '$.desconto',
                                                  abatimento DECIMAL(18,2) '$.abatimento', retencao DECIMAL(18,2) '$.retencao', tarifa DECIMAL(18,2) '$.tarifa') x;

        UPDATE i
           SET i.ID_LANCAMENTO = l.ID_LANCAMENTO, i.TIPO = l.TIPO, i.ID_EMPRESA = l.ID_EMPRESA, i.ID_PLANO_CONTA = l.ID_PLANO_CONTA,
               i.NUMERO = p.NUMERO, i.QTD = p.QTD_PARCELAS, i.SALDO = p.SALDO, i.SITUACAO = p.SITUACAO, i.SITUACAO_LANC = l.SITUACAO,
               i.PREVISAO = l.PREVISAO, i.DT_EMISSAO = l.DT_EMISSAO, i.DOCUMENTO = l.DOCUMENTO,
               i.PESSOA = ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME)
        FROM #I i
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = i.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    ON pe.ID_PESSOA = l.ID_PESSOA;

        SELECT TOP 1 @Tipo = i.TIPO FROM #I i WHERE i.TIPO IS NOT NULL ORDER BY i.ORDEM;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;

        IF NOT EXISTS (SELECT 1 FROM #I)
            SET @Recusa = N'Escolha pelo menos uma parcela para baixar.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I WHERE ID_LANCAMENTO IS NULL)
            SET @Recusa = N'Parcela não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'BAIXAR') = 0
            SET @Recusa = CASE @Tipo WHEN 'P' THEN N'Você não tem permissão para baixar contas a pagar.' ELSE N'Você não tem permissão para baixar contas a receber.' END;
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I WHERE TIPO <> @Tipo)
            SET @Recusa = N'Baixe as contas a pagar e as contas a receber separadamente.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I GROUP BY ID_PARCELA HAVING COUNT(*) > 1)
            SET @Recusa = N'A mesma parcela foi escolhida mais de uma vez.';
        IF @Recusa = N'' AND @DtPagamento IS NULL
            SET @Recusa = CASE @Tipo WHEN 'P' THEN N'Informe a data do pagamento.' ELSE N'Informe a data do recebimento.' END;

        SELECT @IdEmpresaConta = c.ID_EMPRESA, @ContaAtiva = c.ATIVO FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        IF @Recusa = N'' AND @ContaAtiva IS NULL
            SET @Recusa = N'Escolha a conta (banco ou caixa).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        UPDATE i
           SET i.SUG_JUROS = s.JUROS, i.SUG_MULTA = s.MULTA, i.CALCULA = s.CALCULA, i.DESC_LIMITE = s.DESCONTO_LIMITE
        FROM #I i
        CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(i.ID_PARCELA, @DtPagamento, i.PRINCIPAL) s;

        ---------------------------------------------------------------------
        -- 2) Regras
        ---------------------------------------------------------------------
        IF @ContaAtiva = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta escolhida está desativada.', 'idConta');

        IF @Forma NOT IN ('PIX', 'BOLETO', 'TED', 'DOC', 'DEBITO', 'DINHEIRO', 'CHEQUE', 'PERMUTA', 'CARTAO', 'OUTRA')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('FORMA', 'BLOQUEIO', N'Escolha a forma de pagamento.', 'forma');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'PARCELA_SITUACAO', 'BLOQUEIO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
               + CASE WHEN i.SITUACAO_LANC = 'CANCELADO' OR i.SITUACAO = 'CANCELADA' THEN N': está cancelada.'
                      WHEN SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', i.ID_LANCAMENTO) = 1 THEN N': o lançamento está na lixeira.'
                      WHEN i.PREVISAO = 1 THEN N': é uma previsão (tire a marca de previsão no lançamento antes de baixar).'
                      ELSE N': não tem saldo em aberto.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.SITUACAO_LANC = 'CANCELADO' OR i.SITUACAO = 'CANCELADA' OR i.PREVISAO = 1 OR i.SALDO <= 0
           OR SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', i.ID_LANCAMENTO) = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'VALOR', 'BLOQUEIO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
               + CASE WHEN ISNULL(i.PRINCIPAL, 0) <= 0 THEN N': informe o valor a baixar.'
                      WHEN i.PRINCIPAL > i.SALDO THEN N': o valor ' + FORMAT(i.PRINCIPAL, 'N2', 'pt-BR') + N' passa do saldo em aberto ' + FORMAT(i.SALDO, 'N2', 'pt-BR') + N'.'
                      WHEN i.ABATIMENTO > i.PRINCIPAL THEN N': o abatimento passa do valor baixado.'
                      ELSE N': juros, multa, correção, desconto, abatimento, retenção e tarifa não podem ser negativos, e o valor líquido não pode ficar negativo.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.SALDO > 0
          AND (ISNULL(i.PRINCIPAL, 0) <= 0 OR i.PRINCIPAL > i.SALDO OR i.ABATIMENTO > i.PRINCIPAL
               OR i.JUROS < 0 OR i.MULTA < 0 OR i.CORRECAO < 0 OR i.DESCONTO < 0 OR i.ABATIMENTO < 0 OR i.RETENCAO < 0 OR i.TARIFA < 0
               OR i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO < 0);

        -- mês fechado (conta contábil; regime de caixa: mês do pagamento)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtPagamento'
        FROM #I i
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = i.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtPagamento), MONTH(@DtPagamento), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = i.ID_PLANO_CONTA AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = i.ID_EMPRESA;

        -- caixa fechado
        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtPagamento) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtPagamento), 'dtPagamento');

        -- trava de datas
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtPagamento) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    FIN.fn_FIN_Data_Recusa('BAIXA', @DtPagamento), 'dtPagamento');

        -- pendência que bloqueia a baixa (P27): liberação com justificativa
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'PENDENCIA_BLOQUEIA',
               CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LIBERAR_PENDENCIA') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               LEFT(N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
                    + N': pendência que bloqueia a baixa (' + b.MOTIVO + N')'
                    + CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LIBERAR_PENDENCIA') = 1 THEN N'. Para liberar, informe a justificativa.'
                           ELSE N'. Resolva a pendência ou peça a quem pode liberar.' END, 400),
               i.ID_PARCELA, 'itens'
        FROM #I i
        CROSS APPLY FIN.fn_FIN_Pendencia_Bloqueia(i.ID_LANCAMENTO, i.ID_PARCELA) b
        WHERE b.BLOQUEIA = 1;

        -- desconto acima do limite (só a receber)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'DESCONTO_LIMITE',
               CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESCONTO_LIMITE') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': desconto de ' + FORMAT(i.DESCONTO, 'N2', 'pt-BR')
               + N' passa do limite de ' + FORMAT(i.DESC_LIMITE, 'N2', 'pt-BR')
               + CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESCONTO_LIMITE') = 1 THEN N'. Informe o motivo.' ELSE N'. Peça a quem pode dar desconto maior.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.DESC_LIMITE IS NOT NULL AND i.DESCONTO > i.DESC_LIMITE;

        -- avisos
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'ENCARGO_AJUSTADO', 'AVISO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': juros e multa informados ('
               + FORMAT(i.JUROS + i.MULTA, 'N2', 'pt-BR') + N') diferentes do calculado (' + FORMAT(i.SUG_JUROS + i.SUG_MULTA, 'N2', 'pt-BR') + N').',
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.CALCULA = 1 AND i.JUROS + i.MULTA <> i.SUG_JUROS + i.SUG_MULTA;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'CONTA_OUTRA_EMPRESA', 'AVISO', N'A conta escolhida é de outra empresa do grupo que não a do lançamento.', 'idConta'
        FROM #I i WHERE i.ID_EMPRESA <> @IdEmpresaConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT TOP 1 'PAGTO_ANTES_EMISSAO', 'AVISO',
               N'A data ' + CASE @Tipo WHEN 'P' THEN N'do pagamento' ELSE N'do recebimento' END + N' é anterior à emissão do lançamento ('
               + CONVERT(NVARCHAR(10), i.DT_EMISSAO, 103) + N').', i.ID_PARCELA, 'dtPagamento'
        FROM #I i WHERE @DtPagamento < i.DT_EMISSAO ORDER BY i.ORDEM;

        -- PF2: a mesma baixa de novo (parcial repetida por clique duplo ou por queda da internet)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'BAIXA_REPETIDA', 'AVISO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': já existe uma baixa de ' + FORMAT(i.PRINCIPAL, 'N2', 'pt-BR')
               + N' nesta data e nesta conta. Confira se não é a mesma, gravada duas vezes.', i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(i.ID_PARCELA) v
                      INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                      WHERE b.DT_PAGAMENTO = @DtPagamento AND b.ID_CONTA = @IdConta AND b.VALOR_PRINCIPAL = i.PRINCIPAL);

        -- PF2: data anterior ao saldo inicial da conta: vale para a parcela, não para o saldo
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'BAIXA_ANTES_SALDO', 'AVISO',
               N'A data ' + CONVERT(NVARCHAR(10), @DtPagamento, 103) + N' é anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), c.DT_SALDO_INICIAL, 103)
               + N'): a parcela fica paga, mas o saldo de hoje não muda. Se for cheque ainda não compensado, marque-o em trânsito no extrato da conta.', 'dtPagamento'
        FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND @DtPagamento < c.DT_SALDO_INICIAL;

        -- P16: recebimento por fora de um boleto ativo (a tg_FIN_Baixa_Boleto acerta o boleto)
        IF @Tipo = 'R'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT 'BOLETO_ATIVO', 'AVISO',
                   N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': tem o boleto ' + b.NOSSO_NUMERO_TEXTO
                   + CASE WHEN b.SITUACAO = 'EMITIDO' OR b.HOMOLOGACAO = 1 THEN N', que ainda não foi ao banco. Ao gravar, ele é cancelado.'
                          ELSE N' no banco. Ao gravar, sai o pedido de baixa, para o cliente não pagar duas vezes. Se ele pagou pelo boleto, use a forma Boleto.' END,
                   i.ID_PARCELA, 'itens'
            FROM #I i
            INNER JOIN COBR.Boleto b ON b.ID_PARCELA = i.ID_PARCELA
            WHERE b.SITUACAO = 'EMITIDO' OR (b.SITUACAO IN ('ENVIADO', 'REGISTRADO') AND @Forma <> 'BOLETO');

        ---------------------------------------------------------------------
        -- 3) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                  THEN N'Informe o motivo (justificativa) para gravar a baixa.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE,
                   @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 4) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N       = (SELECT COUNT(*) FROM #I);
        SELECT @Liquido = SUM(i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO), @Tarifa = SUM(i.TARIFA) FROM #I i;
        SET @Historico = LEFT(CASE @Tipo WHEN 'P' THEN N'Pagamento' ELSE N'Recebimento' END
                         + CASE WHEN @N = 1 THEN (SELECT N' - ' + ISNULL(i.PESSOA, N'') + N' - parc. ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD)
                                                  + CASE WHEN i.DOCUMENTO <> N'' THEN N' - doc. ' + i.DOCUMENTO ELSE N'' END FROM #I i)
                                ELSE N' de ' + CONVERT(NVARCHAR(10), @N) + N' parcelas' END, 200);

        -- R05: uma saída do banco por parcela (padrão pelo parâmetro; cheque fica num movimento só)
        SET @PorParcela = ISNULL(@MovimentoPorParcela,
                          CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_BAIXA_MOVIMENTO_POR_PARCELA'), N'S')) = N'S'
                                    AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS'), N'CHEQUE')), N',') s
                                                    WHERE LTRIM(RTRIM(s.value)) = @Forma)
                               THEN 1 ELSE 0 END);
        IF @N <= 1 SET @PorParcela = 0;

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'BAIXA', @Descricao = @Historico,
             @TabelaReferencia = N'FIN.Baixa', @IdLote = @IdLote OUTPUT;

        -- trava as parcelas e confere o saldo de novo (concorrência)
        IF EXISTS (SELECT 1 FROM #I i INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = i.ID_PARCELA
                   WHERE p.SALDO < i.PRINCIPAL OR p.SITUACAO = 'CANCELADA')
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Uma das parcelas foi alterada por outra pessoa. Abra a baixa de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @PorParcela = 1
        BEGIN
            MERGE BANCO.Movimento AS t
            USING (SELECT i.ORDEM,
                          i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO AS LIQ,
                          LEFT(CASE @Tipo WHEN 'P' THEN N'Pagamento' ELSE N'Recebimento' END + N' - ' + ISNULL(i.PESSOA, N'') + N' - parc. '
                               + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD)
                               + CASE WHEN i.DOCUMENTO <> N'' THEN N' - doc. ' + i.DOCUMENTO ELSE N'' END, 200) AS HIST,
                          CASE WHEN @Documento <> N'' THEN @Documento ELSE LEFT(ISNULL(i.DOCUMENTO, N''), 40) END AS DOC
                   FROM #I i
                   WHERE i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO <> 0) AS s
            ON 1 = 0
            WHEN NOT MATCHED THEN
                INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, USUARIO_CRIACAO)
                VALUES (@IdConta, @DtPagamento, CASE @Tipo WHEN 'P' THEN -s.LIQ ELSE s.LIQ END, 'BAIXA', s.HIST, s.DOC, @IdLote, ISNULL(@Usuario, N'sistema'))
            OUTPUT s.ORDEM, inserted.ID_MOVIMENTO INTO @MovI (ORDEM, ID_MOVIMENTO);
        END
        ELSE IF @Liquido <> 0
        BEGIN
            INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (@IdConta, @DtPagamento, CASE @Tipo WHEN 'P' THEN -@Liquido ELSE @Liquido END, 'BAIXA', @Historico, @Documento, @IdLote, ISNULL(@Usuario, N'sistema'));
            SET @IdMovimento = SCOPE_IDENTITY();
        END;

        IF @Tarifa > 0
            INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (@IdConta, @DtPagamento, -@Tarifa, 'TARIFA', LEFT(N'Tarifa - ' + @Historico, 200), @Documento, @IdLote, ISNULL(@Usuario, N'sistema'));

        DECLARE @Ids TABLE (ID_BAIXA BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL);

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        OUTPUT inserted.ID_BAIXA, inserted.ID_PARCELA INTO @Ids (ID_BAIXA, ID_PARCELA)
        SELECT i.ID_PARCELA, @DtPagamento, @IdConta, @Forma, i.PRINCIPAL, i.JUROS, i.MULTA, i.CORRECAO, i.DESCONTO, i.ABATIMENTO,
               i.TARIFA, i.RETENCAO, CASE WHEN @PorParcela = 1 THEN mi.ID_MOVIMENTO ELSE @IdMovimento END,
               CASE WHEN @Forma = 'CHEQUE' THEN 0 ELSE 1 END, @Observacao, @IdLote, ISNULL(@Usuario, N'sistema')
        FROM #I i
        LEFT JOIN @MovI mi ON mi.ORDEM = i.ORDEM
        ORDER BY i.ORDEM;

        UPDATE i SET i.ID_BAIXA = d.ID_BAIXA FROM #I i INNER JOIN @Ids d ON d.ID_PARCELA = i.ID_PARCELA;
        SELECT TOP 1 @IdPrimeira = i.ID_BAIXA FROM #I i ORDER BY i.ORDEM;
        IF @PorParcela = 1
            SELECT TOP 1 @IdMovimento = mi.ID_MOVIMENTO FROM @MovI mi ORDER BY mi.ORDEM;

        -- avisos confirmados e motivos (na baixa da parcela citada; os gerais na primeira)
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', ISNULL(i.ID_BAIXA, @IdPrimeira), r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        LEFT JOIN #I i ON i.ID_PARCELA = r.ID_REFERENCIA
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @N;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @N = 1 THEN CASE @Tipo WHEN 'P' THEN N'Pagamento gravado.' ELSE N'Recebimento gravado.' END
                         ELSE CONVERT(NVARCHAR(10), @N) + CASE @Tipo WHEN 'P' THEN N' pagamentos gravados.' ELSE N' recebimentos gravados.' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdPrimeira AS ID, @IdMovimento AS ID_MOVIMENTO, @IdLote AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #I;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Transferencia_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Transferencia_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Transferência entre duas contas (etapa 04g2, desenho aprovado
                em 26/11/2026). Gera um lote (origem TRANSFERENCIA), a
                FIN.Transferencia e dois BANCO.Movimento TIPO TRANSFERENCIA
                (saída na origem, entrada no destino). Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, MOTIVO, AVISO;
                @SomenteConferir = 1 é a prévia), sempre nas duas pontas:
                  BLOQUEIO  conta inexistente, desativada ou na lixeira;
                            caixa fechado (BANCO.fn_BANCO_Caixa_Recusa); mês
                            fechado da empresa da conta; trava de datas para
                            quem não tem LANCAR_RETROATIVO; entre empresas
                            com FIN_TRANSF_ENTRE_EMPRESAS = BLOQUEIO;
                  MOTIVO    trava de datas com LANCAR_RETROATIVO;
                  AVISO     entre empresas do grupo (ENTRE_EMPRESAS, com
                            FIN_TRANSF_ENTRE_EMPRESAS = AVISO); saldo da
                            origem na data, mais o limite, menor que o valor
                            (SALDO_INSUFICIENTE); transferência igual já gravada
                            (TRANSF_REPETIDA); data antes do saldo inicial de
                            uma das contas (TRANSF_ANTES_SALDO).
                Avisos e motivos em SIS.Aviso_Confirmado (TABELA
                FIN.Transferencia).
                Permissão: INCLUIR em BANCO_TRANSFERENCIA.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE,
                AVISOS (JSON: codigo, nivel, mensagem, idReferencia, campo).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (24/12/2026) - PF2: avisos TRANSF_REPETIDA (mesmas contas, data e valor:
                        clique duplo ou internet que caiu) e TRANSF_ANTES_SALDO.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = 2, @DtTransferencia = '2026-11-27', @IdContaOrigem = 1,
    --      @IdContaDestino = 2, @Valor = 100, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Transferencia_Gravar]
    @IdUsuario          INT,
    @DtTransferencia    DATE            = NULL,
    @IdContaOrigem      INT             = NULL,
    @IdContaDestino     INT             = NULL,
    @Valor              DECIMAL(18,2)   = NULL,
    @Historico          NVARCHAR(200)   = NULL,
    @Documento          NVARCHAR(40)    = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @Motivo             NVARCHAR(400)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Transferencia_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @EntreEmp     VARCHAR(10);
    DECLARE @IdLote       BIGINT;
    DECLARE @Id           BIGINT;
    DECLARE @NomeOrigem   NVARCHAR(60);
    DECLARE @NomeDestino  NVARCHAR(60);
    DECLARE @HistOrigem   NVARCHAR(200);
    DECLARE @HistDestino  NVARCHAR(200);
    DECLARE @Saldo        DECIMAL(18,2);
    DECLARE @Limite       DECIMAL(18,2);
    DECLARE @TemSaldo     BIT;

    CREATE TABLE #C (PONTA VARCHAR(7) NOT NULL PRIMARY KEY, ID_CONTA INT NULL, ID_EMPRESA INT NULL, DESCRICAO NVARCHAR(60) NULL,
                     ATIVO BIT NULL, NA_LIXEIRA BIT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Historico         = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Documento         = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        INSERT INTO #C (PONTA, ID_CONTA, ID_EMPRESA, DESCRICAO, ATIVO, NA_LIXEIRA)
        SELECT v.PONTA, c.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, c.ATIVO, CAST(CASE WHEN c.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT)
        FROM (VALUES (CAST('ORIGEM' AS VARCHAR(7)), @IdContaOrigem), ('DESTINO', @IdContaDestino)) v (PONTA, ID)
        LEFT JOIN BANCO.Conta c ON c.ID_CONTA = v.ID;

        SELECT @NomeOrigem  = ISNULL(DESCRICAO, N'') FROM #C WHERE PONTA = 'ORIGEM';
        SELECT @NomeDestino = ISNULL(DESCRICAO, N'') FROM #C WHERE PONTA = 'DESTINO';

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir transferências.';
        IF @Recusa = N'' AND @DtTransferencia IS NULL
            SET @Recusa = N'Informe a data da transferência.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #C WHERE PONTA = 'ORIGEM' AND ID_CONTA IS NULL)
            SET @Recusa = N'Escolha a conta de origem (de onde sai o dinheiro).';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #C WHERE PONTA = 'DESTINO' AND ID_CONTA IS NULL)
            SET @Recusa = N'Escolha a conta de destino (para onde vai o dinheiro).';
        IF @Recusa = N'' AND @IdContaOrigem = @IdContaDestino
            SET @Recusa = N'A conta de origem e a de destino precisam ser diferentes.';
        IF @Recusa = N'' AND ISNULL(@Valor, 0) <= 0
            SET @Recusa = N'Informe o valor da transferência.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Regras (nas duas pontas)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CONTA_INATIVA', 'BLOQUEIO',
               N'A conta ' + c.DESCRICAO + CASE WHEN c.NA_LIXEIRA = 1 THEN N' está na lixeira.' ELSE N' está desativada.' END,
               c.ID_CONTA, CASE c.PONTA WHEN 'ORIGEM' THEN 'idContaOrigem' ELSE 'idContaDestino' END
        FROM #C c WHERE c.ATIVO = 0 OR c.NA_LIXEIRA = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(c.ID_CONTA, @DtTransferencia), c.ID_CONTA, 'dtTransferencia'
        FROM #C c WHERE BANCO.fn_BANCO_Caixa_Recusa(c.ID_CONTA, @DtTransferencia) <> N'';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado na empresa da conta ' + c.DESCRICAO + N'.', c.ID_CONTA, 'dtTransferencia'
        FROM #C c
        INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = c.ID_EMPRESA AND m.FECHADO = 1
                                    AND m.MES = DATEFROMPARTS(YEAR(@DtTransferencia), MONTH(@DtTransferencia), 1);

        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtTransferencia) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_TRANSFERENCIA',
                    CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtTransferencia), N'de pagamento', N'da transferência'), 'dtTransferencia');

        SET @EntreEmp = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_TRANSF_ENTRE_EMPRESAS'))), N''), N'AVISO'));
        IF @EntreEmp IN ('AVISO', 'BLOQUEIO')
           AND (SELECT COUNT(DISTINCT ID_EMPRESA) FROM #C) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'ENTRE_EMPRESAS', @EntreEmp,
                   CASE WHEN @EntreEmp = 'BLOQUEIO'
                        THEN N'Transferência entre contas de empresas diferentes não é permitida (parâmetro FIN_TRANSF_ENTRE_EMPRESAS).'
                        ELSE N'As contas são de empresas diferentes do grupo (' + ISNULL(NULLIF(eo.NOME_FANTASIA, N''), eo.RAZAO_SOCIAL) + N' → ' + ISNULL(NULLIF(ed.NOME_FANTASIA, N''), ed.RAZAO_SOCIAL)
                             + N'). Confira com a contabilidade (empréstimo entre empresas).' END,
                   'idContaDestino'
            FROM #C o
            INNER JOIN #C d ON d.PONTA = 'DESTINO'
            LEFT  JOIN CAD.Empresa eo ON eo.ID_EMPRESA = o.ID_EMPRESA
            LEFT  JOIN CAD.Empresa ed ON ed.ID_EMPRESA = d.ID_EMPRESA
            WHERE o.PONTA = 'ORIGEM';

        SELECT @Saldo = s.SALDO, @Limite = s.LIMITE_CREDITO, @TemSaldo = s.TEM_SALDO
        FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaOrigem, @DtTransferencia) s;
        IF @TemSaldo = 1 AND @Saldo + ISNULL(@Limite, 0) < @Valor
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            VALUES ('SALDO_INSUFICIENTE', 'AVISO',
                    N'O saldo da conta ' + @NomeOrigem + N' em ' + CONVERT(NVARCHAR(10), @DtTransferencia, 103) + N' é de '
                    + FORMAT(@Saldo, 'N2', 'pt-BR') + CASE WHEN ISNULL(@Limite, 0) > 0 THEN N' (limite ' + FORMAT(@Limite, 'N2', 'pt-BR') + N')' ELSE N'' END
                    + N', menor que o valor transferido. A conta ficará negativa.', @IdContaOrigem, 'valor');

        -- PF2: a mesma transferência de novo
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT TOP 1 'TRANSF_REPETIDA', 'AVISO',
               N'Já existe uma transferência de ' + FORMAT(@Valor, 'N2', 'pt-BR') + N' entre estas contas nesta data, feita por ' + t.USUARIO_CRIACAO + N' em '
               + FORMAT(t.DT_CRIACAO, 'dd/MM/yyyy HH:mm') + N'. Confira se não é a mesma, gravada duas vezes.', t.ID_TRANSFERENCIA, 'valor'
        FROM FIN.Transferencia t
        WHERE t.SITUACAO = 'ATIVA' AND t.ID_CONTA_ORIGEM = @IdContaOrigem AND t.ID_CONTA_DESTINO = @IdContaDestino
          AND t.DT_TRANSFERENCIA = @DtTransferencia AND t.VALOR = @Valor
        ORDER BY t.ID_TRANSFERENCIA DESC;

        -- PF2: data anterior ao saldo inicial: o saldo daquela conta não muda
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'TRANSF_ANTES_SALDO', 'AVISO',
               N'A data ' + CONVERT(NVARCHAR(10), @DtTransferencia, 103) + N' é anterior ao saldo inicial de ' + STRING_AGG(c.DESCRICAO + N' (' + CONVERT(NVARCHAR(10), c.DT_SALDO_INICIAL, 103) + N')', N' e ')
               + N': o saldo de hoje não muda nessa conta.', 'dtTransferencia'
        FROM BANCO.Conta c WHERE c.ID_CONTA IN (@IdContaOrigem, @IdContaDestino) AND @DtTransferencia < c.DT_SALDO_INICIAL
        HAVING COUNT(*) > 0;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                  THEN N'Informe o motivo (justificativa) para gravar a transferência.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LOTE, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario     = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @HistOrigem  = LEFT(N'Transferência para ' + @NomeDestino + CASE WHEN @Historico <> N'' THEN N': ' + @Historico ELSE N'' END, 200);
        SET @HistDestino = LEFT(N'Transferência de ' + @NomeOrigem + CASE WHEN @Historico <> N'' THEN N': ' + @Historico ELSE N'' END, 200);

        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'TRANSFERENCIA', @Descricao = @HistOrigem,
             @TabelaReferencia = N'FIN.Transferencia', @IdReferencia = NULL, @IdLote = @IdLote OUTPUT;

        INSERT INTO FIN.Transferencia (DT_TRANSFERENCIA, ID_CONTA_ORIGEM, ID_CONTA_DESTINO, VALOR, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@DtTransferencia, @IdContaOrigem, @IdContaDestino, @Valor, @Historico, @Documento, 'ATIVA', @IdLote, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_TRANSFERENCIA, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdContaOrigem,  @DtTransferencia, -@Valor, 'TRANSFERENCIA', @HistOrigem,  @Documento, @Id, 'ATIVO', @IdLote, @Usuario),
               (@IdContaDestino, @DtTransferencia,  @Valor, 'TRANSFERENCIA', @HistDestino, @Documento, @Id, 'ATIVO', @IdLote, @Usuario);

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Transferencia', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END,
               r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Transferência gravada.' AS NVARCHAR(400)) AS MENSAGEM, @Id AS ID, @IdLote AS ID_LOTE,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Cancela um lançamento (botão Cancelar da ficha): o lançamento
                fica CANCELADO, com data, usuário e motivo, e as parcelas em
                aberto ficam CANCELADA. Continua na lista (filtro Canceladas) e
                no histórico; volta pelo desfazer da aba Histórico. Só sem
                baixa, fora de mês fechado (conta contábil) e de origem manual
                ou migração. Motivo obrigatório. Tudo-ou-nada.
                Permissão: CANCELAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).

    v1.1 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) impede o
                        cancelamento (fn_FIN_Parcela_Baixa_Viva).
    v1.2 (05/12/2026) - P02b: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) também pode ser cancelado (o mês
                        continua contado como gerado; desfazer o lote usa esta
                        procedure).
    v1.3 (22/12/2026) - B1c (P16): recusa com boleto ativo.
    v1.4 (23/12/2026) - B5c2 (regra 7, decisão do Celso): cancela normalmente, mas a
                        MENSAGEM avisa quando há boleto feito no site do Sicredi, e
                        o aviso fica registrado (BOLETO_SITE_CANCELADO).
    v1.5 (24/12/2026) - PF2: confere as baixas de novo com as parcelas travadas
                        (baixa gravada por outra pessoa no mesmo instante).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = 2, @IdLancamento = 1, @Motivo = N'Lançado em dobro';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Cancelar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @Motivo        NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Tipo       CHAR(1);
    DECLARE @Situacao   VARCHAR(10);
    DECLARE @Origem     VARCHAR(15);
    DECLARE @Linhas     INT;
    DECLARE @AvisoSite  NVARCHAR(400) = N'';

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tipo = l.TIPO, @Situacao = l.SITUACAO, @Origem = l.ORIGEM
        FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLancamento;

        IF @Tipo IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar lançamentos.';
        IF @Recusa = N'' AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira.';
        IF @Recusa = N'' AND @Situacao = 'CANCELADO'
            SET @Recusa = N'O lançamento já está cancelado.';
        IF @Recusa = N'' AND @Origem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @Origem) + N'): cancele pela tela de origem.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
            SET @Recusa = N'O lançamento tem pagamento ou recebimento: estorne as baixas antes de cancelar.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                                     INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                                     INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                     WHERE l.ID_LANCAMENTO = @IdLancamento)
            SET @Recusa = N'O mês do lançamento está fechado (conta contábil).';
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = b.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b ORDER BY b.ID_BOLETO;   -- P16
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do cancelamento.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        -- PF2: a baixa trava a parcela antes de gravar; aqui a trava é a mesma, e a conferência é repetida
        IF EXISTS (SELECT 1 FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'O lançamento acabou de receber uma baixa de outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID;
            RETURN;
        END;

        UPDATE l
           SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario,
               l.MOTIVO_CANCELAMENTO = @Motivo, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO';
        SET @Linhas = @@ROWCOUNT;

        UPDATE p
           SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO = 'ABERTA';

        IF @Linhas = 1
            SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdLancamento) s;
        IF @AvisoSite <> N''
            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'BOLETO_SITE_CANCELADO', 'AVISO', @AvisoSite, @Motivo, @IdUsuario, ISNULL(@Usuario, N'sistema'));

        COMMIT TRANSACTION;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN N'Lançamento cancelado.' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END ELSE N'O lançamento foi alterado por outra pessoa. Abra a ficha de novo.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa no contas a receber os boletos que o banco informou como pagos (B4c; regras aprovadas
                pelo Celso em 23/12/2026). Pega os itens PAGAR ainda PENDENTE de COBR.Retorno_Item com a
                data do crédito já chegada: os do retorno que acabou de entrar e os que esperavam.
                Cada um: boleto LIQUIDADO, FIN.FIN_Baixa_Gravar na DATA DO CRÉDITO, conta do convênio,
                forma BOLETO, valor do boleto + multa e juros do banco, documento = nosso número (um
                movimento por boleto, para conciliar), e o item passa a APLICADO com o ID_BAIXA.
                Tarifa não entra: vem pelo extrato.
                Antes de baixar, confere a parcela de novo (fn_COBR_Retorno_Parcela):
                  JA_BAIXADA        mesmo dinheiro (ex.: entrou pelo extrato): INFORMATIVO, boleto LIQUIDADO
                  PAGO_DUAS_VEZES, SALDO_DIFERENTE, PARCELA_INVALIDA: continua PENDENTE, com o motivo
                Regra do financeiro que recusa (mês fechado, trava de datas, pendência...): o item
                continua PENDENTE com CODIGO BAIXA_RECUSADA e o motivo, e os outros baixam. O que pede
                justificativa sai com @Motivo, para quem tem a permissão.
                Erro técnico: desfaz tudo (regra 16).
                @IdRetorno: só os desse retorno; vazio = todos os pendentes.
                @SomenteConferir = 1: mostra o que aconteceria, sem gravar.
                Usa INSERT ... EXEC por dentro: outra procedure ou teste chama com @SemResultado = 1 e as
                saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_BAIXADOS, VALOR_BAIXADOS, QTD_JA_BAIXADOS, QTD_FORA,
                QTD_ESPERA (crédito futuro), ITENS (JSON: idRetornoItem, retorno, idBoleto, nossoNumero,
                cliente, idLancamento, idParcela, valorPago, multa, juros, credito, resultado = BAIXADO,
                JA_BAIXADO, FORA ou ESPERA, codigo, mensagem, idBaixa).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
    v1.1 (24/12/2026) - B7e: vale também para os pagamentos trazidos pela API do Sicredi (NOME nos textos).
    v1.2 (24/12/2026) - PF2: os avisos novos da baixa (repetida, antes do saldo) não seguram o que o banco confirmou.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Baixar]
    @IdUsuario        INT,
    @IdRetorno        BIGINT         = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @QtdSaida         INT            = NULL OUTPUT,
    @ValorSaida       DECIMAL(18,2)  = NULL OUTPUT,
    @ItensSaida       NVARCHAR(MAX)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    -- o banco é a fonte: estes avisos da baixa são confirmados e ficam registrados em SIS.Aviso_Confirmado
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO';
    DECLARE @Trava        INT;
    DECLARE @Ordem        INT = 0, @IdItem BIGINT, @IdBoleto BIGINT, @IdParcela BIGINT, @IdConta INT, @Credito DATE, @Pago DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Texto NVARCHAR(400), @Aviso NVARCHAR(400), @Resultado VARCHAR(10), @IdBaixa BIGINT;
    DECLARE @Itens        NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @MotivoBoleto NVARCHAR(400);
    DECLARE @Baixados     INT = 0, @Ja INT = 0, @Fora INT = 0, @Espera INT = 0;
    DECLARE @Total        DECIMAL(18,2) = 0;
    DECLARE @Json         NVARCHAR(MAX) = N'[]';

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    CREATE TABLE #RbItem (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_RETORNO_ITEM BIGINT NOT NULL, NUMERO INT NOT NULL, NOME NVARCHAR(40) NOT NULL, ID_BOLETO BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_CONTA INT NOT NULL,
                          NOSSO_NUMERO VARCHAR(11) NOT NULL, CLIENTE NVARCHAR(150) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, MULTA DECIMAL(18,2) NOT NULL, JUROS DECIMAL(18,2) NOT NULL, VALOR_PAGO DECIMAL(18,2) NOT NULL,
                          DT_OCORRENCIA DATE NOT NULL, DT_CREDITO DATE NOT NULL, RESULTADO VARCHAR(10) NOT NULL DEFAULT ('ESPERA'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_BAIXA BIGINT NULL);
    CREATE TABLE #RbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber. Os pagamentos ficam pendentes no retorno.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RbBaixar;

        SET @EtapaAtual = 'Pagamentos pendentes';
        INSERT INTO #RbItem (ID_RETORNO_ITEM, NUMERO, NOME, ID_BOLETO, ID_PARCELA, ID_LANCAMENTO, ID_CONTA, NOSSO_NUMERO, CLIENTE, VALOR, MULTA, JUROS, VALOR_PAGO, DT_OCORRENCIA, DT_CREDITO)
        SELECT i.ID_RETORNO_ITEM, r.NUMERO, r.NOME, b.ID_BOLETO, b.ID_PARCELA, b.ID_LANCAMENTO, v.ID_CONTA, b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME, i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO AND r.HOMOLOGACAO = 0
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO AND b.HOMOLOGACAO = 0
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno)
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;

        -- mesma ordem do sistema: parcela, boleto; por último o item, que outra pessoa pode ter baixado enquanto esperava
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA IN (SELECT x.ID_PARCELA FROM #RbItem x);
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO IN (SELECT x.ID_BOLETO FROM #RbItem x);
        DELETE x FROM #RbItem x
        WHERE NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = x.ID_RETORNO_ITEM AND i.SITUACAO = 'PENDENTE');

        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @Ordem = x.ORDEM, @IdItem = x.ID_RETORNO_ITEM, @IdBoleto = x.ID_BOLETO, @IdParcela = x.ID_PARCELA, @IdConta = x.ID_CONTA, @Credito = x.DT_CREDITO, @Pago = x.VALOR_PAGO, @Valor = x.VALOR,
                           @Documento = x.NOSSO_NUMERO,
                           @Itens = (SELECT x.ID_PARCELA AS idParcela, x.VALOR AS principal, x.MULTA AS multa, x.JUROS AS juros FOR JSON PATH),
                           @Obs = N'Boleto ' + x.NOSSO_NUMERO + N', ' + x.NOME + N', pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N'.',
                           @MotivoBoleto = UPPER(LEFT(x.NOME, 1)) + SUBSTRING(x.NOME, 2, 40) + N': Pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N', crédito em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103)
                                         + N', R$ ' + FORMAT(x.VALOR_PAGO, 'N2', 'pt-BR') + N'.'
            FROM #RbItem x WHERE x.ORDEM > @Ordem AND x.DT_CREDITO <= @Hoje ORDER BY x.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SET @EtapaAtual = LEFT('Conferir o boleto ' + @Documento, 100);
            SELECT @IdBaixa = NULL, @Resultado = 'BAIXADO';
            SELECT @Codigo = f.CODIGO, @Texto = f.TEXTO, @Aviso = f.AVISO FROM COBR.fn_COBR_Retorno_Parcela(@IdParcela, @IdConta, @Valor, @Pago, @Credito, @Dias) f;
            IF @Codigo <> ''
                SELECT @Resultado = CASE @Codigo WHEN 'JA_BAIXADA' THEN 'JA_BAIXADO' ELSE 'FORA' END,
                       @Texto = LEFT(N'Pago no banco.' + @Texto + CASE WHEN @Aviso <> N'' THEN N' ' + @Aviso ELSE N'' END, 400);
            ELSE
            BEGIN
                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
                IF NOT EXISTS (SELECT 1 FROM #RbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                    SELECT @Resultado = 'FORA', @Codigo = 'BAIXA_RECUSADA',
                           @Texto = LEFT(N'Pago no banco, falta baixar: ' + ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                                                             WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #RbBaixa x), N'a baixa foi recusada.'), 400);
            END;

            IF @Resultado = 'BAIXADO' AND @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = LEFT('Baixar o boleto ' + @Documento, 100);
                -- o item tem de estar PENDENTE e sem CODIGO, e o boleto LIQUIDADO, antes da baixa: é assim que a
                -- tg_FIN_Baixa_Boleto sabe qual boleto foi pago quando a parcela tem outro valendo
                UPDATE COBR.Retorno_Item SET CODIGO = '' WHERE ID_RETORNO_ITEM = @IdItem AND CODIGO <> '';
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
                SELECT TOP (1) @IdBaixa = x.ID FROM #RbBaixa x WHERE x.SUCESSO = 1;
                IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                    THROW 50001, N'A baixa do boleto pago não ficou gravada como o banco informou.', 1;
                SET @Texto = N'Pago no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito.';
            END;

            IF @SomenteConferir = 0
            BEGIN
                IF @Codigo IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES')
                    UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
                UPDATE COBR.Retorno_Item
                   SET SITUACAO = CASE @Resultado WHEN 'BAIXADO' THEN 'APLICADO' WHEN 'JA_BAIXADO' THEN 'INFORMATIVO' ELSE 'PENDENTE' END,
                       CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
                 WHERE ID_RETORNO_ITEM = @IdItem AND (@Resultado <> 'FORA' OR CODIGO <> @Codigo OR MENSAGEM <> @Texto);
            END;
            UPDATE #RbItem SET RESULTADO = @Resultado, CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa WHERE ORDEM = @Ordem;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SELECT @Baixados = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN 1 ELSE 0 END), 0), @Total = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN x.VALOR_PAGO ELSE 0 END), 0),
               @Ja = ISNULL(SUM(CASE x.RESULTADO WHEN 'JA_BAIXADO' THEN 1 ELSE 0 END), 0), @Fora = ISNULL(SUM(CASE x.RESULTADO WHEN 'FORA' THEN 1 ELSE 0 END), 0),
               @Espera = ISNULL(SUM(CASE x.RESULTADO WHEN 'ESPERA' THEN 1 ELSE 0 END), 0)
        FROM #RbItem x;
        SET @Json = ISNULL((SELECT x.ID_RETORNO_ITEM AS idRetornoItem, x.NUMERO AS retorno, x.ID_BOLETO AS idBoleto, x.NOSSO_NUMERO AS nossoNumero, x.CLIENTE AS cliente, x.ID_LANCAMENTO AS idLancamento, x.ID_PARCELA AS idParcela,
                                   x.VALOR_PAGO AS valorPago, x.MULTA AS multa, x.JUROS AS juros, x.DT_CREDITO AS credito, x.RESULTADO AS resultado, x.CODIGO AS codigo,
                                   CASE x.RESULTADO WHEN 'ESPERA' THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103) + N'.' ELSE x.MENSAGEM END AS mensagem, x.ID_BAIXA AS idBaixa
                            FROM #RbItem x ORDER BY CASE x.RESULTADO WHEN 'FORA' THEN 1 WHEN 'JA_BAIXADO' THEN 2 WHEN 'BAIXADO' THEN 3 ELSE 4 END, x.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Sucesso = 1;
        SET @Mensagem = CASE WHEN @Baixados + @Ja + @Fora + @Espera = 0 THEN N'Nenhum pagamento de boleto para baixar.'
                             ELSE CASE WHEN @Baixados = 0 THEN CASE @SomenteConferir WHEN 1 THEN N'Nenhum pagamento para baixar agora.' ELSE N'Nenhum pagamento baixado.' END
                                       ELSE CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' pagamento ' ELSE N' pagamentos ' END
                                          + CASE @SomenteConferir WHEN 1 THEN N'para baixar' ELSE CASE @Baixados WHEN 1 THEN N'baixado' ELSE N'baixados' END END + N' (R$ ' + FORMAT(@Total, 'N2', 'pt-BR') + N').' END
                                  + CASE WHEN @Ja > 0 THEN N' Já estavam baixados: ' + CONVERT(NVARCHAR(10), @Ja) + N'.' ELSE N'' END
                                  + CASE WHEN @Fora > 0 THEN N' Precisam de atenção: ' + CONVERT(NVARCHAR(10), @Fora) + N'.' ELSE N'' END
                                  + CASE WHEN @Espera > 0 THEN N' Esperando a data do crédito: ' + CONVERT(NVARCHAR(10), @Espera) + N'.' ELSE N'' END END;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdSaida = @Baixados, @ValorSaida = @Total, @ItensSaida = @Json;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Baixados AS QTD_BAIXADOS, @Total AS VALOR_BAIXADOS, @Ja AS QTD_JA_BAIXADOS, @Fora AS QTD_FORA, @Espera AS QTD_ESPERA, @Json AS ITENS;
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION RbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
        SELECT @SucessoSaida = 0, @QtdSaida = 0, @ValorSaida = 0, @ItensSaida = N'[]',
               @MensagemSaida = N'Não foi possível baixar os boletos pagos. Nenhum foi baixado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_BAIXADOS, CAST(0 AS INT) AS QTD_JA_BAIXADOS, CAST(0 AS INT) AS QTD_FORA,
                   CAST(0 AS INT) AS QTD_ESPERA, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa o pagamento de UM boleto emitido fora do SisCMJ na parcela que a pessoa escolheu
                (B4d1, regra 7 aprovada pelo Celso em 23/12/2026). Mesma baixa do boleto do SisCMJ:
                FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio, forma BOLETO, multa e juros
                do banco, documento = nosso número. O item vira APLICADO com ID_PARCELA e ID_BAIXA.
                Parcela já recebida com este mesmo dinheiro (entrou pelo extrato): não baixa de novo, só
                liga o item à baixa que existe (INFORMATIVO).
                Não aceita: parcela de outra empresa, saldo diferente do valor do boleto, paga duas vezes.
                AVISO preenchido (outro cliente, outro vencimento, boleto do SisCMJ valendo...): grava só
                com @Confirmado = 1; sem isso devolve PENDENTE = 1. O que o financeiro só aceita com
                justificativa sai com @Motivo.
                Errou a parcela: estornar a baixa devolve o pagamento para a lista (tg_FIN_Baixa_Boleto).
                @SomenteConferir = 1: prévia. Usa INSERT ... EXEC por dentro: outra procedure ou teste
                chama com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, PENDENTE, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (24/12/2026) - PF2: os avisos novos da baixa (repetida, antes do saldo) não seguram o que o banco confirmou.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @IdParcela        BIGINT,
    @Confirmado       BIT            = 0,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @AvisoSaida       NVARCHAR(400)  = NULL OUTPUT,
    @PendenteSaida    BIT            = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0, @Pendente BIT = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Aviso        NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO';
    DECLARE @Trava        BIGINT;
    DECLARE @IdConta      INT, @IdBaixa BIGINT, @IdLancamento BIGINT, @Credito DATE, @Pago DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Itens NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @Parcela NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #DbBaixa;
    CREATE TABLE #DbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION DbBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Mensagem = f.TEXTO, @IdConta = f.ID_CONTA, @Credito = f.DT_CREDITO, @Pago = f.VALOR_PAGO, @Documento = f.NOSSO_NUMERO_TEXTO,
               @Itens = (SELECT @IdParcela AS idParcela, f.VALOR AS principal, f.MULTA AS multa, f.JUROS AS juros FOR JSON PATH),
               @Obs = N'Boleto ' + f.NOSSO_NUMERO_TEXTO + N' (de fora do SisCMJ), ' + f.NOME + ISNULL(N', pago em ' + CONVERT(NVARCHAR(10), f.DT_OCORRENCIA, 103), N'') + N'.'
        FROM COBR.fn_COBR_Retorno_De_Fora_Item(@IdRetornoItem, @Hoje) f;
        IF @IdConta IS NULL SET @Mensagem = N'Pagamento não encontrado no retorno do banco.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Conferir a parcela';
            SELECT @Codigo = p.CODIGO, @IdLancamento = p.ID_LANCAMENTO, @IdBaixa = p.ID_BAIXA,
                   @Parcela = p.CLIENTE + N', parcela ' + CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS),
                   @Mensagem = CASE WHEN p.PODE = 0 THEN LTRIM(p.TEXTO) ELSE N'' END,
                   @Aviso = LEFT(LTRIM(CASE WHEN p.MESMO_CLIENTE = 0 THEN CASE WHEN ISNULL(c.CPF_CNPJ, '') = '' THEN N'O cliente da parcela está sem CPF/CNPJ no cadastro: confira se é ' + i.PAGADOR_NOME + N'.'
                                                                             ELSE N'O boleto foi pago em nome de ' + i.PAGADOR_NOME + N', e a parcela é de ' + p.CLIENTE + N'.' END ELSE N'' END
                                 + CASE WHEN p.DIAS > @Dias THEN N' O vencimento do boleto (' + ISNULL(CONVERT(NVARCHAR(10), i.DT_VENCIMENTO, 103), N'sem data') + N') é diferente do da parcela (' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N').' ELSE N'' END
                                 + CASE WHEN p.CODIGO = '' AND EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                        THEN N' A parcela tem um boleto do SisCMJ valendo: ele será cancelado ou irá para o pedido de baixa.' ELSE N'' END
                                 + CASE WHEN p.AVISO <> N'' THEN N' ' + p.AVISO ELSE N'' END), 400)
            FROM COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, @IdParcela, @Dias) p
            INNER JOIN COBR.Retorno_Item i ON i.ID_RETORNO_ITEM = @IdRetornoItem
            LEFT JOIN CAD.Pessoa c ON c.ID_PESSOA = p.ID_PESSOA;
            IF @IdLancamento IS NULL SET @Mensagem = N'Escolha uma parcela a receber, em ordem, da mesma empresa do boleto.';
        END;

        IF @Mensagem = N'' AND @Codigo = ''
        BEGIN
            SET @EtapaAtual = 'Conferir a baixa';
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #DbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #DbBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' SET @IdBaixa = NULL;
        ELSE IF @SomenteConferir = 1 OR (@Aviso <> N'' AND @Confirmado = 0)
        BEGIN
            SELECT @Sucesso = @SomenteConferir, @Pendente = CASE WHEN @Aviso <> N'' AND @Confirmado = 0 THEN 1 ELSE 0 END;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira o aviso antes de confirmar.'
                                 WHEN @Codigo = 'JA_BAIXADA' THEN N'Este dinheiro já está baixado na parcela: o pagamento só será ligado a ela.' ELSE N'Pronto para baixar.' END;
            SET @IdBaixa = NULL;
        END
        ELSE IF @Codigo = 'JA_BAIXADA'
        BEGIN
            SET @EtapaAtual = 'Ligar à baixa que existe';
            UPDATE COBR.Retorno_Item SET SITUACAO = 'INFORMATIVO', CODIGO = 'JA_BAIXADA', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Já estava baixado: ' + @Parcela + N'.', 400), ID_PARCELA = @IdParcela, ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Já estava baixado. O pagamento foi ligado a ' + @Parcela + N'.', 400);
        END
        ELSE
        BEGIN
            SET @EtapaAtual = 'Baixar';
            -- a parcela no item ainda PENDENTE diz à tg_FIN_Baixa_Boleto que quem pagou foi o boleto de fora
            UPDATE COBR.Retorno_Item SET ID_PARCELA = @IdParcela WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            DELETE FROM #DbBaixa;
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
            SELECT TOP (1) @IdBaixa = x.ID FROM #DbBaixa x WHERE x.SUCESSO = 1;
            IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                THROW 50001, N'A baixa do boleto de fora não ficou gravada como o banco informou.', 1;
            UPDATE COBR.Retorno_Item SET SITUACAO = 'APLICADO', CODIGO = '', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N'.', 400), ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N', R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N'.', 400);
        END;
        IF @TranEntrada = 0 COMMIT TRANSACTION;   -- na recusa e na prévia, nada foi gravado
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @AvisoSaida = @Aviso, @PendenteSaida = @Pendente, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Aviso AS AVISO, @Pendente AS PENDENTE, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #DbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION DbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #DbBaixa;
        SELECT @SucessoSaida = 0, @AvisoSaida = N'', @PendenteSaida = 0, @IdBaixaSaida = NULL,
               @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO, CAST(0 AS BIT) AS PENDENTE, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO

PRINT N'Pacote pf2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
