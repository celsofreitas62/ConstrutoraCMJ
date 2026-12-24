/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Reajuste das parcelas de venda pelo índice de um mês (P33a2,
                pedido da Renata de 06/12/2026; contrato, cláusula 7ª):
                  valor novo = VALOR_BASE × fator, fator = número-índice do mês
                  (CAD.Indice_Valor) ÷ número-índice da data-base da parcela
                  (FIN.Parcela_Reajuste), com FIN_REAJUSTE_CASAS_FATOR casas
                  (fábrica 8) e o valor em 2 casas.
                Quais parcelas: as de FIN.Parcela_Reajuste do índice, que
                sofrem reajuste, ABERTAS, de lançamento ativo, que vencem a
                partir de VENCIMENTO_DE = 1º dia do mês do índice +
                FIN_REAJUSTE_MESES_APOS_INDICE meses (fábrica 2: o INCC-M de
                novembro, aplicado em dezembro, reajusta a partir de janeiro);
                com FIN_REAJUSTE_VENCIDAS = S também as vencidas antes disso
                (como o Access faz; pergunta 4 do questionário). @IdEmpresa
                limita a uma empresa.
                Ficam de fora, com o motivo (SITUACAO FORA): parcela com baixa
                parcial em dinheiro (v1.2, P48: a parcela só com crédito
                abatido, baixa de abatimento sem dinheiro, É reajustada: o valor
                da parcela do contrato muda e o crédito continua abatendo;
                fica de fora só se o valor novo não passar do crédito), mês do lançamento fechado (conta contábil), data-base
                depois do mês do índice. IGUAL: o valor não muda.
                Recusa: mês do índice sem número cadastrado; o mesmo índice e
                mês já aplicado (desfaça antes); índice de um mês anterior a
                outro já aplicado; nada a reajustar.
                @SomenteConferir = 1 (padrão): só a prévia. Gravação: as OK de
                uma vez (tudo ou nada), num lote REAJUSTE; grava FIN.Reajuste e
                os itens, muda o valor da parcela e do lançamento e o último mês
                e fator da FIN.Parcela_Reajuste.
                Permissão: GERAR na tela FIN_REAJUSTE.
                Devolve a lista (uma linha por parcela; sem @SemResultado) e
                @Sucesso, @Mensagem, @IdReajuste, @QtdReajustadas em OUTPUT.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (14/12/2026) - P44d / P48 (Orival e Vanessa, regra confirmada pela
                        Renata com a parcela 32: contrato 10.416,69 × 1,0682 =
                        11.126,95, crédito 6.443,73, saldo 4.683,22): parcela
                        PARCIAL só com abatimento entra no reajuste.
    v1.3 (22/12/2026) - B1c (P16): parcela com boleto ativo fica de fora, com o
                        motivo na lista.
    v1.4 (23/12/2026) - B5b (regra 5, decisão do Celso): parcela com boleto feito
                        no site do Sicredi é reajustada, com aviso na MENSAGEM da
                        linha (primeiras da lista) e a quantidade na mensagem geral.
    v1.5 (24/12/2026) - P40a: parcela de renegociação: valor novo = principal
                        reajustado + encargos fixos (FIN.Renegociacao_Parcela);
                        obra, unidade e cliente do Access vêm da venda de origem.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = 2, @MesIndice = '2026-11-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Aplicar]
    @IdUsuario        INT,
    @MesIndice        DATE,
    @IdIndice         INT           = NULL,
    @IdEmpresa        INT           = NULL,
    @SomenteConferir  BIT           = 1,
    @SemResultado     BIT           = 0,
    @Sucesso          BIT           = NULL OUTPUT,
    @Mensagem         NVARCHAR(400) = NULL OUTPUT,
    @IdReajuste       INT           = NULL OUTPUT,
    @QtdReajustadas   INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Aplicar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Numero DECIMAL(18,6), @CodIndice VARCHAR(20), @VencDe DATE, @Vencidas BIT, @Casas INT, @MesesApos INT, @IdLote BIGINT, @Nulo BIGINT, @Trava INT;
    DECLARE @DescLote NVARCHAR(400), @AvisoSite NVARCHAR(200) = N'';

    SELECT @Sucesso = 0, @Mensagem = N'', @IdReajuste = NULL, @QtdReajustadas = 0;
    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_PARCELA BIGINT PRIMARY KEY, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200),
                     CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, VALOR_BASE DECIMAL(18,2),
                     MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2),
                     SITUACAO VARCHAR(6) NOT NULL DEFAULT ('OK'), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), SIT_PARCELA VARCHAR(10),
                     ULTIMO_MES DATE, ULTIMO_FATOR DECIMAL(18,8), DT_ULTIMO DATETIME2(0), ENCARGOS DECIMAL(18,2) NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @MesIndice = DATEFROMPARTS(YEAR(@MesIndice), MONTH(@MesIndice), 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
        SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
        SELECT @Numero = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesIndice;
        SET @Casas     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @MesesApos = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 2);
        SET @Vencidas  = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_VENCIDAS'), N'N')))) = N'S' THEN 1 ELSE 0 END;
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;
        IF @MesesApos NOT BETWEEN 0 AND 6 SET @MesesApos = 2;
        SET @VencDe = DATEADD(MONTH, @MesesApos, @MesIndice);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para reajustar as parcelas.';
        ELSE IF @CodIndice IS NULL
            SET @Mensagem = N'Índice não encontrado.';
        ELSE IF @Numero IS NULL
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE = @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' já foi aplicado. Para refazer, desfaça o reajuste antes.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE > @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'Já existe reajuste com um mês mais novo do ' + @CodIndice + N'. Não dá para aplicar um índice mais antigo por cima.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #P (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, EMPRESA, OBRA, UNIDADE, CLIENTE, TIPO_PARCELA, NUMERO, QTD, DT_VENCIMENTO,
                            VALOR_BASE, MES_BASE, NUMERO_BASE, VALOR_ANTES, SIT_PARCELA, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO, ENCARGOS)
            SELECT p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL),
                   ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')),
                   ISNULL(va.IMOVEL, N''), ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')),
                   r.TIPO_PARCELA, ISNULL(r.NUMERO_PARCELA, p.NUMERO), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS), p.DT_VENCIMENTO,
                   r.VALOR_BASE, r.MES_BASE, r.NUMERO_INDICE_BASE, p.VALOR, p.SITUACAO, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE, ISNULL(rn.ENCARGOS, 0)
            FROM FIN.Parcela_Reajuste r
            INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = r.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e    ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            LEFT JOIN CAD.Pessoa pe     ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT JOIN FIN.Lancamento_Venda_Access va ON va.ID_LANCAMENTO = CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END
            LEFT JOIN FIN.Renegociacao_Parcela rn ON rn.ID_PARCELA = p.ID_PARCELA
            WHERE r.SOFRE_REAJUSTE = 1
              AND r.ID_INDICE = @IdIndice
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND (p.DT_VENCIMENTO >= @VencDe OR @Vencidas = 1)
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa);

            UPDATE #P
               SET FATOR = CAST(ROUND(@Numero / NUMERO_BASE, @Casas) AS DECIMAL(18,8));
            UPDATE #P
               SET VALOR_DEPOIS = CAST(ROUND(VALOR_BASE * FATOR, 2) + ENCARGOS AS DECIMAL(18,2));

            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Boleto ' + b.NOSSO_NUMERO_TEXTO + N' ativo: a parcela fica com o valor do boleto.'
            FROM #P x
            INNER JOIN COBR.Boleto b ON b.ID_PARCELA = x.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Parcela com baixa parcial: o valor não muda.'
            FROM #P x
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL'
              AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA) v
                          INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                          WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0);
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Com o reajuste, o valor ficaria menor ou igual ao crédito já abatido.'
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL' AND x.VALOR_DEPOIS <= p.VALOR_BAIXADO;
            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Data-base (' + RIGHT(CONVERT(NVARCHAR(10), MES_BASE, 103), 7) + N') depois do mês do índice.'
            WHERE SITUACAO = 'OK' AND MES_BASE > @MesIndice;
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa (conta contábil).'
            FROM #P x
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
            INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE x.SITUACAO = 'OK';
            UPDATE #P SET SITUACAO = 'IGUAL', MENSAGEM = N'O valor não muda.' WHERE SITUACAO = 'OK' AND VALOR_DEPOIS = VALOR_ANTES;

            -- B5b: o reajuste vale, mas o boleto feito no site do banco fica com o valor antigo
            UPDATE x SET x.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #P x
            INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = x.ID_PARCELA
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = x.ID_PARCELA AND s.ATIVO = 1
            WHERE x.SITUACAO = 'OK' AND x.VALOR_DEPOIS - p.VALOR_BAIXADO <> s.VALOR;
            IF EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'')
                SET @AvisoSite = N' Atenção: ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'') AS NVARCHAR(10))
                               + N' com boleto feito no site do Sicredi, que fica com o valor antigo.';

            IF NOT EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK')
                SELECT @Sucesso = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN 1 ELSE 0 END,
                       @Mensagem = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN N'Nenhuma parcela muda de valor com este índice.'
                                        ELSE N'Nenhuma parcela de venda em aberto para reajustar a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N'.' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK') AS NVARCHAR(10)) + N' parcela(s) prontas para reajustar ('
                                 + FORMAT((SELECT SUM(VALOR_ANTES) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N' passam a '
                                 + FORMAT((SELECT SUM(VALOR_DEPOIS) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficam de fora' ELSE N'' END + N'.' + @AvisoSite;
        END;

        -- Gravação
        IF @Mensagem = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outro reajuste está em andamento. Tente de novo em alguns segundos.';
            END
            ELSE IF EXISTS (SELECT 1 FROM #P x INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = x.ID_PARCELA
                            WHERE x.SITUACAO = 'OK' AND (p.VALOR <> x.VALOR_ANTES OR p.SITUACAO <> x.SIT_PARCELA))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Alguma parcela mudou enquanto a prévia estava aberta. Abra a prévia de novo.';
            END
            ELSE
            BEGIN
                SET @DescLote = N'Reajuste ' + @CodIndice + N' ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7)
                              + N' (vencimentos a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N')';
                EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE', @Descricao = @DescLote,
                     @TabelaReferencia = N'FIN.Reajuste', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

                INSERT INTO FIN.Reajuste (ID_INDICE, MES_INDICE, NUMERO_INDICE, VENCIMENTO_DE, INCLUI_VENCIDAS, ID_EMPRESA, QTD_PARCELAS, VALOR_ANTES, VALOR_DEPOIS, ID_LOTE, USUARIO_CRIACAO)
                SELECT @IdIndice, @MesIndice, @Numero, @VencDe, @Vencidas, @IdEmpresa, COUNT(*), SUM(VALOR_ANTES), SUM(VALOR_DEPOIS), @IdLote, @Usuario
                FROM #P WHERE SITUACAO = 'OK';
                SET @IdReajuste = SCOPE_IDENTITY();

                INSERT INTO FIN.Reajuste_Item (ID_REAJUSTE, ID_PARCELA, ID_LANCAMENTO, NUMERO_INDICE_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES)
                SELECT @IdReajuste, ID_PARCELA, ID_LANCAMENTO, NUMERO_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO
                FROM #P WHERE SITUACAO = 'OK';

                UPDATE p SET p.VALOR = x.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA WHERE x.SITUACAO = 'OK';

                UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO IN (SELECT ID_LANCAMENTO FROM #P WHERE SITUACAO = 'OK') AND p.SITUACAO <> 'CANCELADA'
                            GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;

                UPDATE r SET r.ULTIMO_MES_INDICE = @MesIndice, r.ULTIMO_FATOR = x.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME(),
                             r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela_Reajuste r INNER JOIN #P x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.SITUACAO = 'OK';

                SET @QtdReajustadas = (SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK');
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdReajustadas;
                COMMIT TRANSACTION;

                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdReajustadas AS NVARCHAR(10)) + N' parcela(s) reajustada(s) com o ' + @CodIndice + N' de '
                                 + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' (reajuste nº ' + CAST(@IdReajuste AS NVARCHAR(10)) + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficaram de fora' ELSE N'' END + N'.' + @AvisoSite;
            END;
        END;

        IF ISNULL(@SemResultado, 0) = 0
            SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.ID_EMPRESA, x.EMPRESA, x.OBRA, x.UNIDADE, x.CLIENTE, x.TIPO_PARCELA, x.NUMERO, x.QTD, x.DT_VENCIMENTO,
                   x.VALOR_BASE, x.MES_BASE, x.NUMERO_BASE, x.FATOR, x.VALOR_ANTES, x.VALOR_DEPOIS, CAST(x.VALOR_DEPOIS - x.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
                   x.SITUACAO, x.MENSAGEM, @Numero AS NUMERO_INDICE, @VencDe AS VENCIMENTO_DE, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdReajuste AS ID_REAJUSTE
            FROM #P x
            ORDER BY CASE x.SITUACAO WHEN 'FORA' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, CASE WHEN x.SITUACAO = 'OK' AND x.MENSAGEM <> N'' THEN 0 ELSE 1 END, x.EMPRESA, x.OBRA, x.CLIENTE, x.DT_VENCIMENTO;
        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível reajustar as parcelas. O erro foi registrado para análise.', @IdReajuste = NULL, @QtdReajustadas = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
        END;
    END CATCH;
END;
GO
