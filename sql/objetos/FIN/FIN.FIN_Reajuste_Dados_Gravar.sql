/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dados de reajuste das parcelas de uma venda lançada no SisCMJ
                (R27a, desenho aprovado em 23/12/2026): grava ou corrige a
                FIN.Parcela_Reajuste das parcelas de um lançamento a receber.
                @Parcelas: JSON [{"id":ID_PARCELA,"tipo":"Mensal",
                "valorContrato":1000.00,"numero":1,"total":36}]; só o id é
                obrigatório. NULL = todas as parcelas em aberto. O que não vem
                fica como já está gravado; sem dados gravados: tipo = começo do
                histórico, se reconhecer; valor do contrato = valor da parcela;
                nº e total = os da parcela. @TipoParcela vale para todas as que
                não trazem o próprio tipo.
                @SofreReajuste = 0: valor fixo, sem índice nem data-base.
                @AplicarUltimo = 1 (regra 2): atualiza na hora o valor com o
                último índice que o SisCMJ já aplicou (FIN.Reajuste do índice,
                da empresa ou de todas), com a mesma conta do reajuste: valor do
                contrato × fator. A coluna OFERECE_ATUALIZAR diz quando cabe.
                Regra 3 - o valor NÃO muda, mas os dados são gravados: parcela
                paga, com boleto ativo, com baixa parcial em dinheiro, de mês
                fechado (conta contábil), com crédito maior que o valor novo ou
                que vence antes do reajuste usado (o motivo vem em MENSAGEM).
                Regra 4 - corrigir parcela que o SisCMJ já reajustou pede
                @Motivo (PEDE_MOTIVO = 1). Tudo fica em FIN.Reajuste_Dados e
                desfaz pela FIN_Reajuste_Dados_Desfazer.
                Data-base: o número-índice vem de CAD.Indice_Valor; parcela que
                já tem o mesmo índice e mês mantém o número que já usava.
                @TotalPrevia: total de VALOR_DEPOIS que a pessoa viu na prévia;
                diferente = recusa (NULL não compara: a API deve mandar sempre).
                @SomenteConferir = 1 (padrão): só a prévia; a lista vem mesmo
                quando ainda falta um campo. Gravação: tudo ou nada, num lote
                REAJUSTE_DADOS.
                Permissão: GERAR na tela FIN_REAJUSTE (regra 1).
                Devolve uma linha por parcela, com as colunas gerais
                (SUCESSO_GERAL, MENSAGEM_GERAL...), ou uma linha só com
                ID_PARCELA nulo quando não há lista.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
    v1.1 (23/12/2026) - B5b (regra 5): avisa quando muda o valor de parcela com boleto
                        feito no site do Sicredi (MENSAGEM da linha e mensagem geral).
    v1.2 (24/12/2026) - P40a: em parcela de renegociação, os encargos são fixos: o valor do
                        contrato sugerido é sem eles, e eles somam depois do reajuste.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = 2, @IdLancamento = 1, @MesBase = '2026-10-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Gravar]
    @IdUsuario        INT,
    @IdLancamento     BIGINT,
    @SofreReajuste    BIT            = 1,
    @IdIndice         INT            = NULL,
    @MesBase          DATE           = NULL,
    @TipoParcela      NVARCHAR(30)   = NULL,
    @Parcelas         NVARCHAR(MAX)  = NULL,
    @AplicarUltimo    BIT            = 0,
    @Motivo           NVARCHAR(400)  = N'',
    @TotalPrevia      DECIMAL(18,2)  = NULL,
    @SomenteConferir  BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Mensagem NVARCHAR(400) = N'', @Sucesso BIT = 0, @SemLista BIT = 0, @AbriuTran BIT = 0, @Trava INT;
    DECLARE @TipoLanc CHAR(1), @SitLanc VARCHAR(10), @Excluido DATETIME2(0), @IdEmpresa INT, @Historico NVARCHAR(200), @TipoSugerido NVARCHAR(30) = N'', @MesFechado NVARCHAR(400) = N'';
    DECLARE @CodIndice VARCHAR(20), @NumeroBase DECIMAL(18,6), @Casas INT, @IdLote BIGINT, @Nulo BIGINT, @DescLote NVARCHAR(400);
    DECLARE @IdRj INT, @MesRj DATE, @NumeroRj DECIMAL(18,6), @VencDeRj DATE, @VencidasRj BIT;
    DECLARE @Oferece BIT = 0, @PedeMotivo BIT = 0, @TotalDepois DECIMAL(18,2), @QtdGravar INT = 0, @QtdValor INT = 0, @QtdTravadas INT = 0, @QtdSite INT = 0, @IdDados INT;

    DROP TABLE IF EXISTS #D;
    DROP TABLE IF EXISTS #J;
    CREATE TABLE #J (ID_PARCELA BIGINT NULL, TIPO NVARCHAR(100) NULL, VALOR_CONTRATO DECIMAL(18,2) NULL, NUMERO INT NULL, TOTAL INT NULL);
    CREATE TABLE #D (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, SIT_PARCELA VARCHAR(10), VALOR_BAIXADO DECIMAL(18,2),
                     VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), VALOR_ULTIMO DECIMAL(18,2), FATOR DECIMAL(18,8),
                     TINHA BIT, aSOFRE BIT, aID_INDICE INT, aMES_BASE DATE, aNUMERO_BASE DECIMAL(18,6), aVALOR_BASE DECIMAL(18,2), aTIPO NVARCHAR(30), aNUMERO SMALLINT, aQTD SMALLINT,
                     aULTIMO_MES DATE, aULTIMO_FATOR DECIMAL(18,8), aDT_ULTIMO DATETIME2(0),
                     NUMERO_BASE DECIMAL(18,6), VALOR_BASE DECIMAL(18,2), TIPO NVARCHAR(30), NUM_CONTRATO INT, QTD_CONTRATO INT, ENCARGOS DECIMAL(18,2) NOT NULL DEFAULT (0),
                     ACAO VARCHAR(8) NOT NULL DEFAULT ('IGUAL'), TRAVADA BIT NOT NULL DEFAULT (0), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @SofreReajuste   = ISNULL(@SofreReajuste, 1);
        SET @AplicarUltimo   = CASE WHEN @SofreReajuste = 1 THEN ISNULL(@AplicarUltimo, 0) ELSE 0 END;
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @TipoParcela     = NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(@TipoParcela, 'ARRUMADO'), N'');
        SET @MesBase         = CASE WHEN @SofreReajuste = 1 AND @MesBase IS NOT NULL THEN DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1) END;
        SET @Casas           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;

        IF @SomenteConferir = 0
        BEGIN
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
            BEGIN TRANSACTION;
            SET @AbriuTran = 1;
            -- mesma trava do reajuste do mês: um não atravessa o outro
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
        END;

        ---------------------------------------------------------------------
        -- 1) Permissão, lançamento e lista de parcelas (sem isso não há prévia)
        ---------------------------------------------------------------------
        SELECT @TipoLanc = l.TIPO, @SitLanc = l.SITUACAO, @Excluido = l.DT_EXCLUSAO, @IdEmpresa = l.ID_EMPRESA, @Historico = l.HISTORICO
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento;

        IF @Trava < 0
            SET @Recusa = N'Um reajuste está em andamento. Tente de novo em alguns segundos.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Recusa = N'Você não tem permissão para informar os dados de reajuste.';
        ELSE IF @TipoLanc IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        ELSE IF @TipoLanc <> 'R'
            SET @Recusa = N'Dados de reajuste só existem em contas a receber.';
        ELSE IF @SitLanc <> 'ATIVO' OR @Excluido IS NOT NULL
            SET @Recusa = N'O lançamento está cancelado ou na lixeira.';
        ELSE IF @Parcelas IS NOT NULL AND ISJSON(@Parcelas) = 0
            SET @Recusa = N'Lista de parcelas inválida: abra a ficha de novo.';

        IF @Recusa = N'' AND @Parcelas IS NOT NULL
        BEGIN
            INSERT INTO #J (ID_PARCELA, TIPO, VALOR_CONTRATO, NUMERO, TOTAL)
            SELECT j.id, NULLIF(LTRIM(RTRIM(j.tipo)), N''), j.valorContrato, j.numero, j.total
            FROM OPENJSON(@Parcelas) WITH (id BIGINT '$.id', tipo NVARCHAR(100) '$.tipo', valorContrato DECIMAL(18,2) '$.valorContrato', numero INT '$.numero', total INT '$.total') j;

            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'Marque pelo menos uma parcela.';
            ELSE IF EXISTS (SELECT 1 FROM #J j WHERE NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = j.ID_PARCELA AND p.ID_LANCAMENTO = @IdLancamento))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT j.ID_PARCELA FROM #J j GROUP BY j.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #J j INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA WHERE p.SITUACAO = 'CANCELADA')
                SET @Recusa = N'Parcela cancelada não recebe dados de reajuste.';
        END
        ELSE IF @Recusa = N''
        BEGIN
            INSERT INTO #J (ID_PARCELA)
            SELECT p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO IN ('ABERTA', 'PARCIAL');
            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'O lançamento não tem parcela em aberto. Marque as parcelas que devem receber os dados.';
        END;
        IF @Recusa <> N'' SET @SemLista = 1;

        ---------------------------------------------------------------------
        -- 2) O que cada parcela tem e o que vai ficar
        ---------------------------------------------------------------------
        IF @SemLista = 0
        BEGIN
            SET @EtapaAtual = 'Índice';
            IF @SofreReajuste = 1
            BEGIN
                SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
                SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
                SELECT @NumeroBase = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesBase;
                -- último índice que o SisCMJ aplicou para esta empresa, da data-base em diante (regra 2)
                SELECT TOP 1 @IdRj = r.ID_REAJUSTE, @MesRj = r.MES_INDICE, @NumeroRj = r.NUMERO_INDICE, @VencDeRj = r.VENCIMENTO_DE, @VencidasRj = r.INCLUI_VENCIDAS
                FROM FIN.Reajuste r
                WHERE r.ID_INDICE = @IdIndice AND r.SITUACAO = 'APLICADO' AND (r.ID_EMPRESA IS NULL OR r.ID_EMPRESA = @IdEmpresa) AND r.MES_INDICE >= @MesBase
                ORDER BY r.MES_INDICE DESC, r.ID_REAJUSTE DESC;
            END
            ELSE
                SET @IdIndice = NULL;

            -- "Mensal - Apto. 25 - ..." -> Mensal; o que não é um tipo conhecido fica em branco
            SET @TipoSugerido = FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(LTRIM(LEFT(ISNULL(@Historico, N''), CHARINDEX(N' - ', ISNULL(@Historico, N'') + N' - ') - 1)), 30), 'ARRUMADO');
            IF NOT EXISTS (SELECT 1 FROM (VALUES (N'Reserva'), (N'Entrada'), (N'Sinal'), (N'Aporte'), (N'Mensal'), (N'Bimestral'), (N'Trimestral'), (N'Semestral'), (N'Anual'), (N'Chaves')) t (NOME)
                           WHERE @TipoSugerido = t.NOME OR (@TipoSugerido LIKE t.NOME + N' [0-9]%' AND @TipoSugerido NOT LIKE t.NOME + N' %[^0-9]%'))
                SET @TipoSugerido = N'';

            SELECT TOP 1 @MesFechado = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa: o valor não muda.'
            FROM FIN.Lancamento l
            INNER JOIN FIN.Mes_Fechado m   ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc  ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE l.ID_LANCAMENTO = @IdLancamento
            ORDER BY m.MES;

            SET @EtapaAtual = 'Parcelas';
            IF @SomenteConferir = 0
                SELECT @Nulo = MAX(p.ID_PARCELA) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;
            SET @Nulo = NULL;

            INSERT INTO #D (ID_PARCELA, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, SIT_PARCELA, VALOR_BAIXADO, VALOR_ANTES, VALOR_DEPOIS, TINHA,
                            aSOFRE, aID_INDICE, aMES_BASE, aNUMERO_BASE, aVALOR_BASE, aTIPO, aNUMERO, aQTD, aULTIMO_MES, aULTIMO_FATOR, aDT_ULTIMO,
                            NUMERO_BASE, VALOR_BASE, TIPO, NUM_CONTRATO, QTD_CONTRATO, ENCARGOS)
            SELECT p.ID_PARCELA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SITUACAO, p.VALOR_BAIXADO, p.VALOR, p.VALOR, CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.NUMERO_INDICE_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE,
                   CASE WHEN @SofreReajuste = 0 THEN NULL WHEN r.ID_INDICE = @IdIndice AND r.MES_BASE = @MesBase AND r.NUMERO_INDICE_BASE > 0 THEN r.NUMERO_INDICE_BASE ELSE @NumeroBase END,
                   COALESCE(j.VALOR_CONTRATO, r.VALOR_BASE, p.VALOR - ISNULL(rn.ENCARGOS, 0)),
                   COALESCE(NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(j.TIPO, 30), 'ARRUMADO'), N''), @TipoParcela, NULLIF(r.TIPO_PARCELA, N''), @TipoSugerido),
                   COALESCE(j.NUMERO, r.NUMERO_PARCELA, p.NUMERO), COALESCE(j.TOTAL, r.QTD_PARCELAS, p.QTD_PARCELAS), ISNULL(rn.ENCARGOS, 0)
            FROM #J j
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA
            LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA
            LEFT JOIN FIN.Renegociacao_Parcela rn ON rn.ID_PARCELA = p.ID_PARCELA;

            -- campos que faltam ou não fecham (a lista continua na tela)
            IF @SofreReajuste = 1 AND @CodIndice IS NULL
                SET @Recusa = N'Escolha o índice do reajuste.';
            ELSE IF @SofreReajuste = 1 AND @MesBase IS NULL
                SET @Recusa = N'Informe o mês da data-base.';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0 ORDER BY NUMERO) + N': informe o valor do contrato (maior que zero).';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO ORDER BY NUMERO)
                            + N': confira o nº e o total de parcelas (o nº vai de 1 até o total).';
            ELSE IF @SofreReajuste = 1 AND EXISTS (SELECT 1 FROM #D WHERE NUMERO_BASE IS NULL)
                SET @Recusa = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';

            -- valor com o último índice aplicado e o que protege o valor (regras 2 e 3)
            IF @Recusa = N'' AND @IdRj IS NOT NULL
            BEGIN
                SET @EtapaAtual = 'Cálculo';
                UPDATE #D SET FATOR = CAST(ROUND(@NumeroRj / NULLIF(NUMERO_BASE, 0), @Casas) AS DECIMAL(18,8));
                UPDATE #D SET VALOR_ULTIMO = CAST(ROUND(VALOR_BASE * FATOR, 2) + ENCARGOS AS DECIMAL(18,2));

                UPDATE d
                   SET d.TRAVADA = 1, d.MENSAGEM = t.MOTIVO
                FROM #D d
                CROSS APPLY (SELECT CASE
                        WHEN d.SIT_PARCELA = 'PAGA' THEN N'Parcela já recebida: o valor não muda.'
                        WHEN EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = d.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                             THEN N'Parcela com boleto ativo: fica com o valor do boleto.'
                        WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(d.ID_PARCELA) v INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                     WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                             THEN N'Parcela com baixa parcial: o valor não muda.'
                        WHEN d.VALOR_BAIXADO > 0 AND d.VALOR_ULTIMO <= d.VALOR_BAIXADO THEN N'O valor ficaria menor ou igual ao crédito já abatido.'
                        WHEN @MesFechado <> N'' THEN @MesFechado
                        WHEN d.DT_VENCIMENTO < @VencDeRj AND @VencidasRj = 0 THEN N'Vence antes de ' + CONVERT(NVARCHAR(10), @VencDeRj, 103) + N': o último reajuste não vale para ela.'
                        ELSE N'' END AS MOTIVO) t
                WHERE d.VALOR_ULTIMO <> d.VALOR_ANTES AND t.MOTIVO <> N'';

                IF EXISTS (SELECT 1 FROM #D WHERE TRAVADA = 0 AND VALOR_ULTIMO <> VALOR_ANTES)
                    SET @Oferece = 1;
                IF @AplicarUltimo = 1
                    UPDATE #D SET VALOR_DEPOIS = VALOR_ULTIMO WHERE TRAVADA = 0;
            END;

            UPDATE #D
               SET ACAO = CASE WHEN TINHA = 0 THEN 'INCLUIR'
                               WHEN aSOFRE <> @SofreReajuste OR ISNULL(aID_INDICE, 0) <> ISNULL(@IdIndice, 0) OR ISNULL(aMES_BASE, '19000101') <> ISNULL(@MesBase, '19000101')
                                    OR aVALOR_BASE <> VALOR_BASE OR aTIPO <> TIPO COLLATE Latin1_General_BIN2 OR ISNULL(aNUMERO, 0) <> ISNULL(NUM_CONTRATO, 0) OR ISNULL(aQTD, 0) <> ISNULL(QTD_CONTRATO, 0)
                                    OR VALOR_DEPOIS <> VALOR_ANTES THEN 'ALTERAR'
                               ELSE 'IGUAL' END;

            SELECT @QtdGravar   = ISNULL(SUM(CASE WHEN ACAO <> 'IGUAL' THEN 1 ELSE 0 END), 0),
                   @QtdValor    = ISNULL(SUM(CASE WHEN VALOR_DEPOIS <> VALOR_ANTES THEN 1 ELSE 0 END), 0),
                   @QtdTravadas = ISNULL(SUM(CASE WHEN TRAVADA = 1 AND @AplicarUltimo = 1 THEN 1 ELSE 0 END), 0),
                   @PedeMotivo  = ISNULL(MAX(CASE WHEN ACAO = 'ALTERAR' AND aDT_ULTIMO IS NOT NULL THEN 1 ELSE 0 END), 0),
                   @TotalDepois = SUM(VALOR_DEPOIS)
            FROM #D;

            -- B5b: o boleto feito no site do banco fica com o valor antigo (só avisa)
            UPDATE d SET d.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #D d
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = d.ID_PARCELA AND s.ATIVO = 1
            WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES AND d.VALOR_DEPOIS - d.VALOR_BAIXADO <> s.VALOR;
            SET @QtdSite = @@ROWCOUNT;

            IF @Recusa = N'' AND @QtdGravar = 0
                SET @Recusa = N'Nada mudou: as parcelas já têm estes dados.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @TotalPrevia IS NOT NULL AND @TotalPrevia <> @TotalDepois
                SET @Recusa = N'Alguma parcela mudou enquanto a prévia estava aberta. Confira a prévia de novo.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @PedeMotivo = 1 AND LEN(@Motivo) < 5
                SET @Recusa = N'Há parcela que já foi reajustada: informe o motivo da correção.';
        END;

        ---------------------------------------------------------------------
        -- 3) Gravação
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @DescLote = N'Dados de reajuste do lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento)
                          + CASE WHEN @SofreReajuste = 1 THEN N' (' + @CodIndice + N', data-base ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N')' ELSE N' (valor fixo)' END;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE_DADOS', @Descricao = @DescLote,
                 @TabelaReferencia = N'FIN.Lancamento', @IdReferencia = @IdLancamento, @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

            INSERT INTO FIN.Reajuste_Dados (ID_LANCAMENTO, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, ID_REAJUSTE_USADO, QTD_PARCELAS, QTD_VALOR_MUDOU, VALOR_ANTES, VALOR_DEPOIS, MOTIVO, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdLancamento, @SofreReajuste, @IdIndice, @MesBase, CASE WHEN @QtdValor > 0 THEN @IdRj END, @QtdGravar, @QtdValor,
                   SUM(d.VALOR_ANTES), SUM(d.VALOR_DEPOIS), @Motivo, @IdLote, @Usuario
            FROM #D d WHERE d.ACAO <> 'IGUAL';
            SET @IdDados = SCOPE_IDENTITY();

            UPDATE r
               SET r.SOFRE_REAJUSTE = @SofreReajuste, r.ID_INDICE = @IdIndice, r.MES_BASE = @MesBase, r.NUMERO_INDICE_BASE = d.NUMERO_BASE,
                   r.VALOR_BASE = d.VALOR_BASE, r.TIPO_PARCELA = ISNULL(d.TIPO, N''), r.NUMERO_PARCELA = d.NUM_CONTRATO, r.QTD_PARCELAS = d.QTD_CONTRATO,
                   r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela_Reajuste r
            INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
            WHERE d.ACAO = 'ALTERAR';

            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, OBSERVACAO, USUARIO_CRIACAO)
            SELECT d.ID_PARCELA, @SofreReajuste, @IdIndice, @MesBase, d.NUMERO_BASE, d.VALOR_BASE, ISNULL(d.TIPO, N''), d.NUM_CONTRATO, d.QTD_CONTRATO, N'Informado na ficha do lançamento.', @Usuario
            FROM #D d WHERE d.ACAO = 'INCLUIR';

            -- o valor já traz este índice: a parcela atualizada (ou que já estava igual) guarda o mês e o fator
            IF @AplicarUltimo = 1 AND @IdRj IS NOT NULL
                UPDATE r
                   SET r.ULTIMO_MES_INDICE = @MesRj, r.ULTIMO_FATOR = d.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME()
                FROM FIN.Parcela_Reajuste r
                INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
                WHERE d.ACAO <> 'IGUAL' AND d.VALOR_DEPOIS = d.VALOR_ULTIMO AND d.SIT_PARCELA IN ('ABERTA', 'PARCIAL');

            IF @QtdValor > 0
            BEGIN
                UPDATE p
                   SET p.VALOR = d.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p
                INNER JOIN #D d ON d.ID_PARCELA = p.ID_PARCELA
                WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES;

                UPDATE l
                   SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO <> 'CANCELADA' GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;
            END;

            INSERT INTO FIN.Reajuste_Dados_Item (ID_REAJUSTE_DADOS, ID_PARCELA, TINHA_DADOS, SOFRE_ANTES, ID_INDICE_ANTES, MES_BASE_ANTES, NUMERO_INDICE_BASE_ANTES, VALOR_BASE_ANTES,
                                                 TIPO_PARCELA_ANTES, NUMERO_PARCELA_ANTES, QTD_PARCELAS_ANTES, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES, VALOR_ANTES,
                                                 SOFRE_DEPOIS, ID_INDICE_DEPOIS, MES_BASE_DEPOIS, VALOR_BASE_DEPOIS, TIPO_PARCELA_DEPOIS, NUMERO_PARCELA_DEPOIS, QTD_PARCELAS_DEPOIS, ULTIMO_MES_DEPOIS, VALOR_DEPOIS)
            SELECT @IdDados, d.ID_PARCELA, d.TINHA, d.aSOFRE, d.aID_INDICE, d.aMES_BASE, d.aNUMERO_BASE, d.aVALOR_BASE,
                   d.aTIPO, d.aNUMERO, d.aQTD, d.aULTIMO_MES, d.aULTIMO_FATOR, d.aDT_ULTIMO, d.VALOR_ANTES,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, p.VALOR
            FROM #D d
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA
            INNER JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = d.ID_PARCELA
            WHERE d.ACAO <> 'IGUAL';

            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdGravar;
        END;

        -- recusa: nada foi gravado até aqui, então só fecha a transação e solta as travas
        IF @AbriuTran = 1
        BEGIN
            COMMIT TRANSACTION;
            SET @AbriuTran = 0;
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT @Sucesso = CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END,
               @Mensagem = CASE WHEN @Recusa <> N'' THEN @Recusa
                                ELSE CAST(@QtdGravar AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' parcela(s) vão receber os dados' ELSE N' parcela(s) com os dados de reajuste gravados' END
                                   + CASE WHEN @QtdValor > 0 THEN N'; ' + CAST(@QtdValor AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' mudam' ELSE N' mudaram' END
                                               + N' de valor com o ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesRj, 103), 7) ELSE N'' END
                                   + CASE WHEN @QtdTravadas > 0 THEN N'; ' + CAST(@QtdTravadas AS NVARCHAR(10)) + N' ficam com o valor de hoje' ELSE N'' END + N'.'
                                   + CASE WHEN @QtdSite > 0 THEN N' Atenção: ' + CAST(@QtdSite AS NVARCHAR(10)) + N' com boleto feito no site do Sicredi, que fica com o valor antigo.' ELSE N'' END END;

        IF @SemLista = 1
            INSERT INTO #D (ID_PARCELA) VALUES (0);
        SELECT NULLIF(d.ID_PARCELA, 0) AS ID_PARCELA, d.NUMERO, d.QTD_PARCELAS, d.DT_VENCIMENTO, d.SIT_PARCELA AS SITUACAO_PARCELA,
               d.VALOR_ANTES, d.VALOR_DEPOIS, CAST(d.VALOR_DEPOIS - d.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
               ISNULL(d.TIPO, N'') AS TIPO_PARCELA, d.VALOR_BASE AS VALOR_CONTRATO, d.NUM_CONTRATO AS NUMERO_CONTRATO, d.QTD_CONTRATO AS TOTAL_CONTRATO,
               d.NUMERO_BASE AS NUMERO_INDICE_BASE, d.FATOR, d.TINHA AS TINHA_DADOS, d.aSOFRE AS SOFRE_ATUAL, d.aID_INDICE AS ID_INDICE_ATUAL, d.aMES_BASE AS MES_BASE_ATUAL,
               d.aULTIMO_MES AS ULTIMO_MES_INDICE, d.ACAO, d.TRAVADA, d.MENSAGEM,
               @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdDados AS ID_REAJUSTE_DADOS, @Oferece AS OFERECE_ATUALIZAR,
               CASE WHEN @IdRj IS NOT NULL THEN @MesRj END AS MES_ULTIMO_INDICE, @PedeMotivo AS PEDE_MOTIVO, @TotalDepois AS TOTAL_DEPOIS, @QtdValor AS QTD_VALOR_MUDA
        FROM #D d
        ORDER BY d.DT_VENCIMENTO, d.NUMERO;

        DROP TABLE IF EXISTS #D;
        DROP TABLE IF EXISTS #J;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @Nulo = NULL;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS SMALLINT) AS NUMERO, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS VARCHAR(10)) AS SITUACAO_PARCELA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_ANTES, CAST(NULL AS DECIMAL(18,2)) AS VALOR_DEPOIS, CAST(NULL AS DECIMAL(18,2)) AS DIFERENCA,
               CAST(N'' AS NVARCHAR(30)) AS TIPO_PARCELA, CAST(NULL AS DECIMAL(18,2)) AS VALOR_CONTRATO, CAST(NULL AS INT) AS NUMERO_CONTRATO, CAST(NULL AS INT) AS TOTAL_CONTRATO,
               CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE_BASE, CAST(NULL AS DECIMAL(18,8)) AS FATOR, CAST(NULL AS BIT) AS TINHA_DADOS, CAST(NULL AS BIT) AS SOFRE_ATUAL, CAST(NULL AS INT) AS ID_INDICE_ATUAL, CAST(NULL AS DATE) AS MES_BASE_ATUAL,
               CAST(NULL AS DATE) AS ULTIMO_MES_INDICE, CAST('IGUAL' AS VARCHAR(8)) AS ACAO, CAST(0 AS BIT) AS TRAVADA, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS SUCESSO_GERAL, CAST(N'Não foi possível gravar os dados de reajuste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               CAST(NULL AS INT) AS ID_REAJUSTE_DADOS, CAST(0 AS BIT) AS OFERECE_ATUALIZAR, CAST(NULL AS DATE) AS MES_ULTIMO_INDICE, CAST(0 AS BIT) AS PEDE_MOTIVO, CAST(NULL AS DECIMAL(18,2)) AS TOTAL_DEPOIS, 0 AS QTD_VALOR_MUDA;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #D;
            DROP TABLE IF EXISTS #J;
        END;
    END CATCH;
END;
GO
