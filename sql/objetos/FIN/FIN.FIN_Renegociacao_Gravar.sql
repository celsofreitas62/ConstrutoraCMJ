/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegocia parcelas a receber, com juros (P40, oito regras
                aprovadas pelo Celso em 24/12/2026). Tudo ou nada: encerra as
                parcelas antigas com uma baixa só de abatimento, sem dinheiro
                (FIN_Baixa_Gravar), e cria um lançamento ACORDO com as novas.
                @Parcelas: JSON [1,2,3], ids das antigas (mesma compra: mesmo
                cliente, empresa, centro, conta, integração, índice e
                data-base). Vale o saldo.
                @DtCalculo: até quando contam multa e juros (vazio = hoje).
                @Multa, @Juros: vazios = os calculados (fn_FIN_Baixa_Sugerir,
                parcela a parcela); diferentes pedem @Motivo (PEDE_MOTIVO).
                @QtdParcelas e @PrimeiroVencimento: as novas, todo mês no mesmo
                dia; @Vencimentos (JSON ["aaaa-mm-dd",...], um por parcela)
                troca as datas.
                Cada nova = PRINCIPAL (continua no reajuste, com a parte dela do
                valor do contrato e a mesma data-base) + ENCARGOS (fixos). O que
                não divide certo fica na última. Encargos de uma renegociação
                anterior, ainda não pagos, continuam encargos.
                Data da renegociação = hoje.
                Avisos a confirmar: BOLETO_SITE, VENC_PASSADO e os da baixa.
                @TotalPrevia: total que a pessoa viu; diferente = recusa.
                @SomenteConferir = 1 (padrão): só a prévia.
                Chama a baixa por INSERT ... EXEC: outra procedure ou teste usa
                @SemResultado = 1 e as saídas.
                Permissão: RENEGOCIAR em FIN_RECEBER.
                Devolve uma linha por parcela nova com as colunas gerais, ou uma
                só com NUMERO nulo quando não há prévia.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Gravar]
    @IdUsuario           INT,
    @Parcelas            NVARCHAR(MAX),
    @DtCalculo           DATE            = NULL,
    @QtdParcelas         INT             = 1,
    @PrimeiroVencimento  DATE            = NULL,
    @Vencimentos         NVARCHAR(MAX)   = NULL,
    @Multa               DECIMAL(18,2)   = NULL,
    @Juros               DECIMAL(18,2)   = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @TotalPrevia         DECIMAL(18,2)   = NULL,
    @SomenteConferir     BIT             = 1,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdSaida             INT             = NULL OUTPUT,
    @IdLancamentoSaida   BIGINT          = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @AvisosSaida         NVARCHAR(MAX)   = NULL OUTPUT,
    @PreviaSaida         NVARCHAR(MAX)   = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Sucesso BIT = 0, @Mensagem NVARCHAR(400) = N'', @Pendente BIT = 0, @Avisos NVARCHAR(MAX) = N'[]', @PedeMotivo BIT = 0;
    DECLARE @TranEntrada  INT  = @@TRANCOUNT, @Hoje DATE = CONVERT(DATE, SYSDATETIME()), @Max INT, @Trava BIGINT;
    DECLARE @Saldo DECIMAL(18,2), @EncAnt DECIMAL(18,2), @Principal DECIMAL(18,2), @MultaCalc DECIMAL(18,2), @JurosCalc DECIMAL(18,2), @Encargos DECIMAL(18,2), @Total DECIMAL(18,2), @Base DECIMAL(18,2);
    DECLARE @Primeira BIGINT, @IdEmpresa INT, @IdConta INT, @TemDados BIT, @Tipo NVARCHAR(30), @Itens NVARCHAR(MAX), @Obs NVARCHAR(400), @Confirmados NVARCHAR(1200), @Texto NVARCHAR(400);
    DECLARE @IdLote BIGINT, @IdLoteBaixa BIGINT, @Id INT, @IdLancamento BIGINT, @Desc NVARCHAR(400), @Nulo BIGINT;
    -- avisos da baixa que não se aplicam: não passa dinheiro, e os encargos vão para as parcelas novas
    DECLARE @Fora TABLE (CODIGO VARCHAR(40));
    -- a prévia volta com ROLLBACK, que esvazia a #temp: o resultado sai da variável
    DECLARE @Novas TABLE (NUMERO INT NOT NULL PRIMARY KEY, DT_VENCIMENTO DATE, PRINCIPAL DECIMAL(18,2), ENCARGOS DECIMAL(18,2));
    DECLARE @Dias INT;
    INSERT INTO @Fora VALUES ('CONTA_OUTRA_EMPRESA'), ('BAIXA_ANTES_SALDO'), ('ENCARGO_AJUSTADO'), ('BAIXA_REPETIDA'), ('PAGTO_ANTES_EMISSAO');

    DROP TABLE IF EXISTS #O;
    DROP TABLE IF EXISTS #N;
    DROP TABLE IF EXISTS #RnBaixa;
    CREATE TABLE #O (ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NULL, TIPO CHAR(1) NULL, SITUACAO VARCHAR(10) NULL, VIVO BIT NULL, PREVISAO BIT NULL, INTEGRACAO VARCHAR(12) NULL, ID_PESSOA INT NULL, ID_EMPRESA INT NULL,
                     ID_CENTRO INT NULL, ID_PLANO INT NULL, NUMERO SMALLINT NULL, QTD SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, SALDO DECIMAL(18,2) NULL,
                     ENC_TOTAL DECIMAL(18,2) NULL, ENC_ABERTO DECIMAL(18,2) NULL, MULTA DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL, DIAS INT NULL,
                     TEM_DADOS BIT NULL, SOFRE BIT NULL, ID_INDICE INT NULL, MES_BASE DATE NULL, NUMERO_BASE DECIMAL(18,6) NULL, VALOR_BASE DECIMAL(18,2) NULL, TIPO_PARCELA NVARCHAR(30) NULL,
                     ULTIMO_MES DATE NULL, ULTIMO_FATOR DECIMAL(18,8) NULL, DT_ULTIMO DATETIME2(0) NULL, BOLETO NVARCHAR(40) NULL, SITE BIT NULL);
    CREATE TABLE #N (NUMERO INT NOT NULL PRIMARY KEY, DT_VENCIMENTO DATE NULL, PRINCIPAL DECIMAL(18,2) NULL, ENCARGOS DECIMAL(18,2) NULL, VALOR_BASE DECIMAL(18,2) NULL);
    CREATE TABLE #RnBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @DtCalculo       = ISNULL(@DtCalculo, @Hoje);
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Max             = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_RENEGOCIACAO_MAX_PARCELAS'), 60);
        IF @Max NOT BETWEEN 1 AND 360 SET @Max = 60;

        SET @Mensagem = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0 THEN N'Você não tem permissão para renegociar contas a receber.'
            WHEN SIS.fn_SIS_Parametro_SN('FIN_RENEGOCIACAO') = 0 THEN N'A renegociação está desligada (parâmetro FIN_RENEGOCIACAO).'
            WHEN ISJSON(ISNULL(@Parcelas, N'')) = 0 THEN N'Marque pelo menos uma parcela para renegociar.'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RnGravar;

        ---------------------------------------------------------------------
        -- 1) Parcelas antigas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        INSERT INTO #O (ID_PARCELA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) INNER JOIN #O o ON o.ID_PARCELA = p.ID_PARCELA;

        UPDATE o
           SET o.ID_LANCAMENTO = l.ID_LANCAMENTO, o.TIPO = l.TIPO, o.SITUACAO = p.SITUACAO, o.VIVO = CASE WHEN l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END,
               o.PREVISAO = l.PREVISAO, o.INTEGRACAO = l.INTEGRACAO, o.ID_PESSOA = l.ID_PESSOA, o.ID_EMPRESA = l.ID_EMPRESA, o.ID_CENTRO = l.ID_CENTRO_CUSTO, o.ID_PLANO = l.ID_PLANO_CONTA,
               o.NUMERO = p.NUMERO, o.QTD = p.QTD_PARCELAS, o.DT_VENCIMENTO = p.DT_VENCIMENTO, o.VALOR = p.VALOR, o.SALDO = p.SALDO,
               o.ENC_TOTAL = ISNULL(np.ENCARGOS, 0), o.ENC_ABERTO = CASE WHEN ISNULL(np.ENCARGOS, 0) > p.VALOR_BAIXADO THEN np.ENCARGOS - p.VALOR_BAIXADO ELSE 0 END,
               o.MULTA = s.MULTA, o.JUROS = s.JUROS, o.DIAS = s.DIAS_ATRASO,
               o.TEM_DADOS = CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END, o.SOFRE = r.SOFRE_REAJUSTE, o.ID_INDICE = r.ID_INDICE, o.MES_BASE = r.MES_BASE, o.NUMERO_BASE = r.NUMERO_INDICE_BASE,
               o.VALOR_BASE = r.VALOR_BASE, o.TIPO_PARCELA = r.TIPO_PARCELA, o.ULTIMO_MES = r.ULTIMO_MES_INDICE, o.ULTIMO_FATOR = r.ULTIMO_FATOR, o.DT_ULTIMO = r.DT_ULTIMO_REAJUSTE,
               o.BOLETO = (SELECT TOP 1 b.NOSSO_NUMERO_TEXTO FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC),
               o.SITE = CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Site bs WHERE bs.ID_PARCELA = p.ID_PARCELA AND bs.ATIVO = 1) THEN 1 ELSE 0 END
        FROM #O o
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = o.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(p.ID_PARCELA, @DtCalculo, NULL) s
        LEFT  JOIN FIN.Parcela_Reajuste r      ON r.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN FIN.Renegociacao_Parcela np ON np.ID_PARCELA = p.ID_PARCELA;

        SELECT TOP 1 @Primeira = o.ID_PARCELA, @IdEmpresa = o.ID_EMPRESA, @TemDados = o.TEM_DADOS FROM #O o ORDER BY o.DT_VENCIMENTO, o.ID_PARCELA;
        SELECT @Saldo = SUM(o.SALDO), @EncAnt = SUM(o.ENC_ABERTO), @MultaCalc = SUM(o.MULTA), @JurosCalc = SUM(o.JUROS),
               @Tipo = CASE WHEN COUNT(DISTINCT o.TIPO_PARCELA) > 1 THEN N'Renegociada' ELSE ISNULL(MAX(o.TIPO_PARCELA), N'') END
        FROM #O o;

        SET @Mensagem = CASE
            WHEN NOT EXISTS (SELECT 1 FROM #O) THEN N'Marque pelo menos uma parcela para renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE ID_LANCAMENTO IS NULL) THEN N'Parcela não encontrada. Abra a ficha de novo.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE TIPO <> 'R') THEN N'Só contas a receber podem ser renegociadas.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE VIVO = 0 OR SITUACAO NOT IN ('ABERTA', 'PARCIAL') OR SALDO <= 0) THEN N'Só parcela em aberto pode ser renegociada. Abra a ficha de novo.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE PREVISAO = 1) THEN N'O lançamento é só uma previsão: tire a marca de previsão antes de renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE INTEGRACAO = 'SO_CONTABIL') THEN N'Lançamento só contábil não pode ser renegociado.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE ID_PESSOA IS NULL) THEN N'O lançamento está sem o cliente. Informe o parceiro antes de renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O o INNER JOIN #O x ON x.ID_PARCELA = @Primeira
                         WHERE o.ID_PESSOA <> x.ID_PESSOA OR o.ID_EMPRESA <> x.ID_EMPRESA OR ISNULL(o.ID_CENTRO, 0) <> ISNULL(x.ID_CENTRO, 0) OR ISNULL(o.ID_PLANO, 0) <> ISNULL(x.ID_PLANO, 0) OR o.INTEGRACAO <> x.INTEGRACAO
                            OR o.TEM_DADOS <> x.TEM_DADOS OR ISNULL(CAST(o.SOFRE AS INT), -1) <> ISNULL(CAST(x.SOFRE AS INT), -1) OR ISNULL(o.ID_INDICE, 0) <> ISNULL(x.ID_INDICE, 0)
                            OR ISNULL(o.MES_BASE, '19000101') <> ISNULL(x.MES_BASE, '19000101') OR ISNULL(o.NUMERO_BASE, 0) <> ISNULL(x.NUMERO_BASE, 0))
                 THEN N'As parcelas marcadas não são da mesma compra (cliente, empresa, centro de custo, conta ou data-base diferentes). Renegocie cada compra separadamente.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE BOLETO IS NOT NULL)
                 THEN (SELECT TOP 1 N'A parcela que vence em ' + CONVERT(NVARCHAR(10), DT_VENCIMENTO, 103) + N' tem o boleto ' + BOLETO + N' valendo. Cancele o boleto (Cobrança › Boletos) antes de renegociar.' FROM #O WHERE BOLETO IS NOT NULL ORDER BY DT_VENCIMENTO)
            WHEN @DtCalculo NOT BETWEEN DATEADD(YEAR, -20, @Hoje) AND DATEADD(YEAR, 1, @Hoje) THEN N'Data do cálculo inválida: confira o ano.'
            WHEN @QtdParcelas IS NULL OR @QtdParcelas < 1 OR @QtdParcelas > @Max THEN N'Informe em quantas vezes, de 1 a ' + CONVERT(NVARCHAR(5), @Max) + N'.'
            WHEN @PrimeiroVencimento IS NULL AND ISNULL(@Vencimentos, N'') = N'' THEN N'Informe o primeiro vencimento.'
            WHEN @Multa < 0 OR @Juros < 0 THEN N'Multa e juros não podem ser negativos.'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;

        ---------------------------------------------------------------------
        -- 2) Parcelas novas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Cálculo';
        SELECT @Multa = ISNULL(@Multa, @MultaCalc), @Juros = ISNULL(@Juros, @JurosCalc);
        SET @PedeMotivo = CASE WHEN @Multa <> @MultaCalc OR @Juros <> @JurosCalc THEN 1 ELSE 0 END;
        SET @Principal  = @Saldo - @EncAnt;
        SET @Encargos   = @EncAnt + @Multa + @Juros;
        SET @Total      = @Saldo + @Multa + @Juros;
        -- a parte do valor do contrato que cabe ao principal em aberto
        SELECT @Base = SUM(ROUND(o.VALOR_BASE * (o.SALDO - o.ENC_ABERTO) / NULLIF(o.VALOR - o.ENC_TOTAL, 0), 2)) FROM #O o WHERE o.TEM_DADOS = 1;

        ;WITH n AS (SELECT TOP (@QtdParcelas) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) AS N FROM sys.all_objects)
        INSERT INTO #N (NUMERO, DT_VENCIMENTO, PRINCIPAL, ENCARGOS, VALOR_BASE)
        SELECT n.N, DATEADD(MONTH, n.N - 1, @PrimeiroVencimento), ROUND(@Principal / @QtdParcelas, 2), ROUND(@Encargos / @QtdParcelas, 2), ROUND(@Base / @QtdParcelas, 2)
        FROM n;
        UPDATE #N SET PRINCIPAL = @Principal - PRINCIPAL * (@QtdParcelas - 1), ENCARGOS = @Encargos - ENCARGOS * (@QtdParcelas - 1), VALOR_BASE = @Base - VALOR_BASE * (@QtdParcelas - 1)
        WHERE NUMERO = @QtdParcelas;

        IF ISNULL(@Vencimentos, N'') <> N''
        BEGIN
            IF ISJSON(@Vencimentos) = 0 OR (SELECT COUNT(*) FROM OPENJSON(@Vencimentos)) <> @QtdParcelas
                SET @Mensagem = N'Informe o vencimento de cada parcela.';
            ELSE
                UPDATE n SET n.DT_VENCIMENTO = TRY_CONVERT(DATE, j.[value], 23) FROM #N n INNER JOIN OPENJSON(@Vencimentos) j ON CONVERT(INT, j.[key]) + 1 = n.NUMERO;
        END;
        IF @Mensagem = N''
            SET @Mensagem = CASE
                WHEN EXISTS (SELECT 1 FROM #N WHERE PRINCIPAL <= 0 OR ENCARGOS < 0 OR VALOR_BASE < 0) THEN N'O valor é pequeno demais para dividir em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vezes.'
                WHEN EXISTS (SELECT 1 FROM #N WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO > '2099-12-31') THEN N'Informe um vencimento válido em cada parcela.'
                WHEN EXISTS (SELECT 1 FROM #N WHERE NUMERO = 1 AND DT_VENCIMENTO < @DtCalculo) THEN N'O primeiro vencimento não pode ser antes da data do cálculo (' + CONVERT(NVARCHAR(10), @DtCalculo, 103) + N').'
                WHEN EXISTS (SELECT 1 FROM #N a INNER JOIN #N b ON b.NUMERO = a.NUMERO + 1 WHERE b.DT_VENCIMENTO <= a.DT_VENCIMENTO) THEN N'Os vencimentos precisam estar em ordem, um depois do outro.'
                ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;
        INSERT INTO @Novas (NUMERO, DT_VENCIMENTO, PRINCIPAL, ENCARGOS) SELECT n.NUMERO, n.DT_VENCIMENTO, n.PRINCIPAL, n.ENCARGOS FROM #N n;
        SELECT @Dias = MAX(o.DIAS) FROM #O o;

        -- conta só de referência da baixa sem dinheiro: a corrente da empresa
        SELECT TOP 1 @IdConta = k.ID_CONTA FROM BANCO.Conta k WHERE k.ATIVO = 1 AND k.DT_EXCLUSAO IS NULL AND k.ID_EMPRESA = @IdEmpresa ORDER BY CASE WHEN k.TIPO = 'CORRENTE' THEN 0 WHEN k.TIPO = 'CAIXA' THEN 2 ELSE 1 END, k.ID_CONTA;
        IF @IdConta IS NULL
        BEGIN
            SET @Mensagem = N'A empresa não tem conta bancária ativa no cadastro. Cadastre uma conta antes de renegociar.';
            GOTO Desfaz;
        END;

        ---------------------------------------------------------------------
        -- 3) Avisos (os da baixa das antigas e os daqui)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Prévia da baixa';
        SET @Confirmados = @AvisosConfirmados + (SELECT STRING_AGG(N',' + f.CODIGO, N'') FROM @Fora f);
        SET @Itens = (SELECT o.ID_PARCELA AS idParcela, o.SALDO AS principal, o.SALDO AS abatimento FROM #O o ORDER BY o.DT_VENCIMENTO, o.ID_PARCELA FOR JSON PATH);
        SET @Obs   = N'Renegociada em ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N', em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es).';
        INSERT INTO #RnBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Hoje, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs, @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 1;
        SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Mensagem = ISNULL(x.MENSAGEM, N''), @Avisos = ISNULL(x.AVISOS, N'[]') FROM #RnBaixa x;
        SET @Avisos = ISNULL((SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, j.campo
                              FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12), mensagem NVARCHAR(400), idReferencia BIGINT, campo VARCHAR(40)) j
                              WHERE j.codigo COLLATE DATABASE_DEFAULT NOT IN (SELECT f.CODIGO FROM @Fora f) FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        IF @Sucesso = 0 GOTO Desfaz;
        SET @Mensagem = N'';

        IF EXISTS (SELECT 1 FROM #O WHERE SITE = 1)
        BEGIN
            SET @Texto = N'Há parcela com boleto feito no site do Sicredi, que continua valendo com o valor antigo. Cancele o boleto lá, senão o cliente pode pagar duas vezes.';
            SET @Avisos = JSON_MODIFY(@Avisos, 'append $', JSON_QUERY((SELECT 'BOLETO_SITE' AS codigo, 'AVISO' AS nivel, @Texto AS mensagem, @Primeira AS idReferencia, '' AS campo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)));
        END;
        IF EXISTS (SELECT 1 FROM #N WHERE DT_VENCIMENTO < @Hoje)
        BEGIN
            SET @Texto = N'O primeiro vencimento (' + (SELECT CONVERT(NVARCHAR(10), MIN(DT_VENCIMENTO), 103) FROM #N) + N') já passou: a parcela nova nasce vencida. Confira as datas.';
            SET @Avisos = JSON_MODIFY(@Avisos, 'append $', JSON_QUERY((SELECT 'VENC_PASSADO' AS codigo, 'AVISO' AS nivel, @Texto AS mensagem, @Primeira AS idReferencia, 'primeiroVencimento' AS campo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)));
        END;
        IF EXISTS (SELECT 1 FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12)) j WHERE j.nivel = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = j.codigo COLLATE DATABASE_DEFAULT))
            SET @Pendente = 1;

        IF @SomenteConferir = 1
        BEGIN
            SET @Mensagem = FORMAT(@Saldo, 'N2', 'pt-BR') + N' em aberto, mais ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' de multa e juros, em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es): total ' + FORMAT(@Total, 'N2', 'pt-BR') + N'.';
            GOTO Desfaz;
        END;
        SET @Sucesso = 0;
        SET @Mensagem = CASE
            WHEN @TotalPrevia IS NOT NULL AND @TotalPrevia <> @Total THEN N'Alguma parcela mudou enquanto a janela estava aberta. Confira a prévia de novo.'
            WHEN @PedeMotivo = 1 AND LEN(@Motivo) < 5 THEN N'Multa ou juros diferentes do calculado: informe o motivo (pelo menos 5 letras).'
            WHEN @Pendente = 1 THEN N'Confira os avisos antes de gravar.'
            ELSE N'' END;
        IF @Mensagem <> N''
        BEGIN
            IF @Mensagem <> N'Confira os avisos antes de gravar.' SET @Pendente = 0;
            GOTO Desfaz;
        END;

        ---------------------------------------------------------------------
        -- 4) Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Baixa das antigas';
        DELETE FROM #RnBaixa;
        INSERT INTO #RnBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Hoje, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs, @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP 1 @IdLoteBaixa = x.ID_LOTE FROM #RnBaixa x WHERE x.SUCESSO = 1;
        IF @IdLoteBaixa IS NULL
            THROW 50001, N'A baixa das parcelas antigas foi recusada depois da prévia.', 1;

        SET @EtapaAtual = 'Parcelas novas';
        SET @Desc = N'Renegociação de ' + FORMAT(@Saldo, 'N2', 'pt-BR') + N' em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es)';
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'RENEGOCIACAO', @Descricao = @Desc, @TabelaReferencia = N'FIN.Renegociacao', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

        -- ID_ORIGEM = o lançamento da venda, mesmo quando se renegocia uma renegociação
        INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL,
                                    ORIGEM, ID_ORIGEM, ID_LOTE, INTEGRACAO, USUARIO_CRIACAO)
        SELECT 'R', l.ID_EMPRESA, l.ID_CENTRO_CUSTO, l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_HISTORICO_PADRAO, l.DOCUMENTO, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1),
               CASE WHEN l.ORIGEM = 'ACORDO' THEN l.HISTORICO ELSE LEFT(N'Renegociação' + CASE WHEN l.HISTORICO <> N'' THEN N' - ' + l.HISTORICO ELSE N'' END, 200) END, @Total,
               'ACORDO', CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END, @IdLote, l.INTEGRACAO, @Usuario
        FROM FIN.Lancamento l INNER JOIN #O o ON o.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE o.ID_PARCELA = @Primeira;
        SET @IdLancamento = SCOPE_IDENTITY();

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, ID_LOTE, USUARIO_CRIACAO)
        SELECT @IdLancamento, n.NUMERO, @QtdParcelas, n.DT_VENCIMENTO, n.PRINCIPAL + n.ENCARGOS, @IdLote, @Usuario FROM #N n ORDER BY n.NUMERO;

        INSERT INTO FIN.Renegociacao (ID_LANCAMENTO, DT_RENEGOCIACAO, DT_CALCULO, VALOR_SALDO, ENCARGOS_ANTERIORES, MULTA, JUROS, MULTA_CALCULADA, JUROS_CALCULADOS, VALOR_TOTAL, QTD_PARCELAS, MOTIVO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdLancamento, @Hoje, @DtCalculo, @Saldo, @EncAnt, @Multa, @Juros, @MultaCalc, @JurosCalc, @Total, @QtdParcelas, @Motivo, @IdLote, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO FIN.Renegociacao_Origem (ID_RENEGOCIACAO, ID_PARCELA, ID_BAIXA, SALDO, MULTA_CALCULADA, JUROS_CALCULADOS, DIAS_ATRASO)
        SELECT @Id, o.ID_PARCELA, b.ID_BAIXA, o.SALDO, o.MULTA, o.JUROS, o.DIAS
        FROM #O o INNER JOIN FIN.Baixa b ON b.ID_PARCELA = o.ID_PARCELA AND b.ID_LOTE = @IdLoteBaixa;
        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM #O)
            THROW 50001, N'Faltou a baixa de uma das parcelas antigas.', 1;

        INSERT INTO FIN.Renegociacao_Parcela (ID_PARCELA, ID_RENEGOCIACAO, PRINCIPAL, ENCARGOS)
        SELECT p.ID_PARCELA, @Id, n.PRINCIPAL, n.ENCARGOS FROM FIN.Parcela p INNER JOIN #N n ON n.NUMERO = p.NUMERO WHERE p.ID_LANCAMENTO = @IdLancamento;

        -- o principal continua no reajuste do contrato (regra 3)
        IF @TemDados = 1
            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, ULTIMO_MES_INDICE, ULTIMO_FATOR, DT_ULTIMO_REAJUSTE, OBSERVACAO, USUARIO_CRIACAO)
            SELECT p.ID_PARCELA, u.SOFRE, u.ID_INDICE, u.MES_BASE, u.NUMERO_BASE, n.VALOR_BASE, @Tipo, n.NUMERO, @QtdParcelas, u.ULTIMO_MES, u.ULTIMO_FATOR, u.DT_ULTIMO, N'Renegociação nº ' + CONVERT(NVARCHAR(10), @Id) + N'.', @Usuario
            FROM FIN.Parcela p
            INNER JOIN #N n ON n.NUMERO = p.NUMERO
            CROSS JOIN (SELECT TOP 1 * FROM #O ORDER BY ISNULL(ULTIMO_MES, '19000101'), DT_VENCIMENTO, ID_PARCELA) u
            WHERE p.ID_LANCAMENTO = @IdLancamento;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, CASE j.codigo WHEN 'VENC_PASSADO' THEN 'VENC_ANTES_EMISSAO' ELSE j.codigo END, j.nivel, j.mensagem, CASE WHEN j.nivel = 'MOTIVO' THEN @Motivo ELSE N'' END, j.idReferencia, @IdUsuario, @Usuario
        FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12), mensagem NVARCHAR(400), idReferencia BIGINT) j;
        IF @PedeMotivo = 1
            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'RENEGOCIACAO_ENCARGOS', 'MOTIVO', N'Multa e juros da renegociação: ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' (calculado: ' + FORMAT(@MultaCalc + @JurosCalc, 'N2', 'pt-BR') + N').', @Motivo, @IdUsuario, @Usuario);

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdParcelas;
        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Pendente = 0,
               @Mensagem = N'Renegociação nº ' + CONVERT(NVARCHAR(10), @Id) + N' gravada: ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es), total ' + FORMAT(@Total, 'N2', 'pt-BR') + N'. As parcelas novas estão no lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N'.';
        GOTO Fim;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RnGravar;   -- recusa ou prévia: só solta as travas
Fim:
        SET @PreviaSaida = (SELECT n.NUMERO AS numero, n.DT_VENCIMENTO AS vencimento, n.PRINCIPAL AS principal, n.ENCARGOS AS encargos, CAST(n.PRINCIPAL + n.ENCARGOS AS DECIMAL(18,2)) AS valor FROM @Novas n ORDER BY n.NUMERO FOR JSON PATH);
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @IdSaida = @Id, @IdLancamentoSaida = @IdLancamento, @PendenteSaida = @Pendente, @AvisosSaida = @Avisos;
        IF @SemResultado = 0
            SELECT n.NUMERO, @QtdParcelas AS QTD_PARCELAS, n.DT_VENCIMENTO, n.PRINCIPAL, n.ENCARGOS, CAST(n.PRINCIPAL + n.ENCARGOS AS DECIMAL(18,2)) AS VALOR,
                   @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @Pendente AS PENDENTE, @Avisos AS AVISOS, @PedeMotivo AS PEDE_MOTIVO,
                   @Saldo AS SALDO, @EncAnt AS ENCARGOS_ANTERIORES, @Multa AS MULTA, @Juros AS JUROS, @MultaCalc AS MULTA_CALCULADA, @JurosCalc AS JUROS_CALCULADOS, @Total AS TOTAL,
                   @Dias AS DIAS_ATRASO, @Id AS ID_RENEGOCIACAO, @IdLancamento AS ID_LANCAMENTO
            FROM (SELECT 1 AS UM) u LEFT JOIN @Novas n ON 1 = 1
            ORDER BY n.NUMERO;
        DROP TABLE IF EXISTS #O;
        DROP TABLE IF EXISTS #N;
        DROP TABLE IF EXISTS #RnBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;

        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #O;
            DROP TABLE IF EXISTS #N;
            DROP TABLE IF EXISTS #RnBaixa;
        END;

        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível renegociar. Nada foi gravado; o erro foi registrado para análise.', @IdSaida = NULL, @IdLancamentoSaida = NULL, @PendenteSaida = 0, @AvisosSaida = N'[]', @PreviaSaida = NULL;
        IF @SemResultado = 0
            SELECT CAST(NULL AS INT) AS NUMERO, CAST(NULL AS INT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS PRINCIPAL, CAST(NULL AS DECIMAL(18,2)) AS ENCARGOS, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
                   CAST(0 AS BIT) AS SUCESSO_GERAL, @MensagemSaida AS MENSAGEM_GERAL, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(0 AS BIT) AS PEDE_MOTIVO,
                   CAST(NULL AS DECIMAL(18,2)) AS SALDO, CAST(NULL AS DECIMAL(18,2)) AS ENCARGOS_ANTERIORES, CAST(NULL AS DECIMAL(18,2)) AS MULTA, CAST(NULL AS DECIMAL(18,2)) AS JUROS, CAST(NULL AS DECIMAL(18,2)) AS MULTA_CALCULADA,
                   CAST(NULL AS DECIMAL(18,2)) AS JUROS_CALCULADOS, CAST(NULL AS DECIMAL(18,2)) AS TOTAL, CAST(NULL AS INT) AS DIAS_ATRASO, CAST(NULL AS INT) AS ID_RENEGOCIACAO, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO
