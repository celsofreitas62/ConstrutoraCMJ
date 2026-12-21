/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Retornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : "Retornar ao movimento" (AM-c, pedido do Celso de 17/11/2026,
                regras aprovadas em 21/12/2026): cada linha marcada do arquivo
                morto vira um lançamento com uma parcela (débito = a pagar,
                crédito = a receber). Tudo-ou-nada.
                @Linhas: JSON [{"id":1,"idCentroCusto":null,"idPessoa":null,
                "idPlanoConta":null,"idConta":null}]; o que vier preenchido
                vale no lugar do de-para da migração.
                Linha PAGA (Confirmado, ou Efetuado com data de pagamento, como
                na migração) volta paga na data original; sem data, usa o
                vencimento (ou a data do movimento), com aviso. A baixa NÃO
                gera movimento no banco: não muda saldo nem conciliação. Livro
                caixa, custo e notas não mudam, porque até *_MIGRADO_ATE eles
                usam as linhas do Access; por isso pagamento depois do menor
                desses limites é recusado.
                Linha NÃO PAGA volta em aberto, sem baixa.
                Não voltam: resumo "Sd Acum", contrapartida ("Creditos" e
                "Debitos"), movimento entre contas, total de pagamento em lote, linha sem valor ou com
                débito e crédito, linha já retornada ou que já existe no
                movimento e linha de mês fechado (conta contábil).
                Cadastro antigo inativo é aceito (é história).
                ORIGEM do lançamento = MIGRACAO (veio do Access: pode ser
                cancelado, não vai para a lixeira); lote ARQ_MORTO_RETORNO.
                Senha: a API confere e manda @SenhaConferida (como na
                restauração de backup). Motivo obrigatório.
                @SomenteConferir = 1: prévia (sem senha nem motivo).
                Permissão: RETORNAR em FIN_ARQUIVO_MORTO e ser administrador
                (perfil comum não faz, mesmo com a ação marcada). Limite por
                vez: FIN_ARQ_MORTO_MAX_RETORNAR.
                Devolve uma linha por linha pedida (ou uma só, na recusa
                geral), com SUCESSO, MENSAGEM, PENDENTE (falta escolher algo ou
                há linha que não volta) e ID_LOTE repetidos. SITUACAO: PRONTA,
                ESCOLHER (CAMPOS diz o que falta) ou NAO_VOLTA.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = 2, @Linhas = N'[{"id":1}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Retornar]
    @IdUsuario        INT,
    @Linhas           NVARCHAR(MAX)  = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SenhaConferida   BIT            = 0,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Retornar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Maximo      INT;
    DECLARE @Qtd         INT = 0;
    DECLARE @Pendente    BIT = 0;
    DECLARE @Gravou      BIT = 0;
    DECLARE @IdLote      BIGINT;
    DECLARE @Nulo        BIGINT = NULL;
    DECLARE @MigradoAte  DATE;
    DECLARE @Descricao   NVARCHAR(400);

    DROP TABLE IF EXISTS #R;
    DROP TABLE IF EXISTS #Mapa;
    CREATE TABLE #R (ORDEM INT NOT NULL, ID_ARQUIVO_MORTO BIGINT NULL, ID_CENTRO_CUSTO INT NULL, ID_PESSOA INT NULL, ID_PLANO_CONTA INT NULL, ID_CONTA INT NULL,
                     ACHOU BIT NOT NULL DEFAULT (0), ORIGEM_ACCESS VARCHAR(20) NULL, CODIGO_ACCESS INT NULL, TIPO_LINHA VARCHAR(15) NULL,
                     TIPO CHAR(1) NULL, VALOR DECIMAL(18,2) NULL, PAGO BIT NOT NULL DEFAULT (0), ID_EMPRESA INT NULL,
                     DT_EMISSAO DATE NULL, DT_VENCIMENTO DATE NULL, DT_PAGAMENTO DATE NULL, INTEGRACAO VARCHAR(12) NULL, ID_HISTORICO_PADRAO INT NULL,
                     DOCUMENTO NVARCHAR(40) NULL, HISTORICO NVARCHAR(200) NULL, OBSERVACAO NVARCHAR(2000) NULL,
                     SITUACAO VARCHAR(10) NOT NULL DEFAULT ('PRONTA'), CAMPOS VARCHAR(100) NOT NULL DEFAULT (''), AVISO NVARCHAR(400) NOT NULL DEFAULT (N''));
    CREATE TABLE #Mapa (ORDEM INT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NOT NULL);

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SET @Maximo          = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_ARQ_MORTO_MAX_RETORNAR'), 50);
        IF @Maximo NOT BETWEEN 1 AND 1000 SET @Maximo = 50;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'RETORNAR') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @Recusa = N'Só os administradores podem retornar linhas do arquivo morto ao movimento.';
        IF @Recusa = N'' AND ISNULL(ISJSON(@Linhas), 0) = 0
            SET @Recusa = N'Marque pelo menos uma linha.';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #R (ORDEM, ID_ARQUIVO_MORTO, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_CONTA)
            SELECT CONVERT(INT, j.[key]) + 1, x.id, x.idCentroCusto, x.idPessoa, x.idPlanoConta, x.idConta
            FROM OPENJSON(@Linhas) j
            CROSS APPLY OPENJSON(j.[value]) WITH (id BIGINT, idCentroCusto INT, idPessoa INT, idPlanoConta INT, idConta INT) x
            WHERE j.[type] = 5;
            SET @Qtd = @@ROWCOUNT;

            IF @Qtd = 0
                SET @Recusa = N'Marque pelo menos uma linha.';
            ELSE IF @Qtd > @Maximo
                SET @Recusa = N'São ' + CONVERT(NVARCHAR(12), @Qtd) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @Maximo)
                            + N' por vez (parâmetro FIN_ARQ_MORTO_MAX_RETORNAR).';
            ELSE IF EXISTS (SELECT 1 FROM #R r GROUP BY r.ID_ARQUIVO_MORTO HAVING COUNT(*) > 1)
                SET @Recusa = N'A mesma linha foi marcada mais de uma vez.';
        END;
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do retorno (pelo menos 5 letras).';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND ISNULL(@SenhaConferida, 0) = 0
            SET @Recusa = N'Senha não confere. Digite a sua senha de entrada no sistema.';

        IF @Recusa = N''
        BEGIN
            ---------------------------------------------------------------------
            -- 1) Dados da linha (o que o administrador escolheu vale antes do de-para)
            ---------------------------------------------------------------------
            SET @EtapaAtual = 'Dados das linhas';
            SELECT @MigradoAte = MIN(TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(p.VALOR)), N''), 23))
            FROM SIS.Parametro p
            WHERE p.CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');

            UPDATE r
               SET r.ACHOU = 1, r.ORIGEM_ACCESS = a.ORIGEM_ACCESS, r.CODIGO_ACCESS = a.CODIGO_ACCESS, r.TIPO_LINHA = a.TIPO_LINHA,
                   r.TIPO            = CASE WHEN a.VALOR_DEBITO <> 0 THEN 'P' ELSE 'R' END,
                   r.VALOR           = a.VALOR_DEBITO + a.VALOR_CREDITO,
                   r.PAGO            = v.PAGO,
                   r.ID_CENTRO_CUSTO = COALESCE(r.ID_CENTRO_CUSTO, a.ID_CENTRO_CUSTO),
                   r.ID_PESSOA       = COALESCE(r.ID_PESSOA, a.ID_PESSOA),
                   r.ID_PLANO_CONTA  = COALESCE(r.ID_PLANO_CONTA, a.ID_PLANO_CONTA),
                   r.ID_CONTA        = COALESCE(r.ID_CONTA, a.ID_CONTA),
                   r.DT_EMISSAO      = COALESCE(a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.DT_PAGAMENTO),
                   r.DT_VENCIMENTO   = COALESCE(a.DT_VENCIMENTO, a.DT_MOVIMENTO, a.DT_PAGAMENTO),
                   r.DT_PAGAMENTO    = CASE WHEN v.PAGO = 1 THEN COALESCE(a.DT_PAGAMENTO, a.DT_VENCIMENTO, a.DT_MOVIMENTO) END,
                   r.INTEGRACAO      = CASE WHEN a.INTEGRACAO = '' THEN 'COMPLETA' ELSE a.INTEGRACAO END,
                   r.ID_HISTORICO_PADRAO = h.ID_HISTORICO_PADRAO,
                   r.DOCUMENTO       = LEFT(a.DOCUMENTO, 40),
                   r.HISTORICO       = LEFT(ISNULL(NULLIF(a.COMPLEMENTO, N''), a.HISTORICO), 200),
                   r.OBSERVACAO      = LEFT(CONCAT_WS(N' | ', N'Retornado do arquivo morto (' + a.ORIGEM_ACCESS + N' ' + CONVERT(NVARCHAR(12), a.CODIGO_ACCESS) + N')',
                                                      N'NF: ' + NULLIF(a.NOTA_FISCAL, N''), N'Imóvel: ' + NULLIF(a.IMOVEL, N''), NULLIF(a.OBSERVACAO, N'')), 2000),
                   r.AVISO           = CASE WHEN v.PAGO = 1 AND a.DT_PAGAMENTO IS NULL
                                            THEN N'Paga no Access sem data de pagamento: usa ' + CASE WHEN a.DT_VENCIMENTO IS NOT NULL THEN N'o vencimento.' ELSE N'a data do movimento.' END
                                            ELSE N'' END
            FROM #R r
            INNER JOIN FIN.Arquivo_Morto a ON a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO
            CROSS APPLY (SELECT CAST(CASE WHEN a.CONFIRMADO = 1 OR (a.EFETUADO = 1 AND a.DT_PAGAMENTO IS NOT NULL) THEN 1 ELSE 0 END AS BIT) AS PAGO) v
            OUTER APPLY (SELECT TOP (1) x.ID_HISTORICO_PADRAO FROM FIN.Historico_Padrao x
                         WHERE a.HISTORICO <> N'' AND x.DESCRICAO = a.HISTORICO ORDER BY x.ID_HISTORICO_PADRAO) h;

            -- empresa = a do centro de custo; paga sem conta conhecida = a conta padrão da empresa (só informativa: não há movimento no banco)
            UPDATE r SET r.ID_EMPRESA = c.ID_EMPRESA
            FROM #R r INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO;
            UPDATE r SET r.ID_CONTA = e.ID_CONTA_BANCARIA_PADRAO
            FROM #R r INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = r.ID_EMPRESA
            WHERE r.ID_CONTA IS NULL AND r.PAGO = 1;

            ---------------------------------------------------------------------
            -- 2) O que não volta (a primeira regra que pega é a mostrada)
            ---------------------------------------------------------------------
            SET @EtapaAtual = 'Regras';
            UPDATE r
               SET r.SITUACAO = 'NAO_VOLTA', r.AVISO = n.TEXTO
            FROM #R r
            CROSS APPLY (SELECT CAST(CASE
                    WHEN r.ACHOU = 0 THEN N'Linha não encontrada no arquivo morto.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = r.ORIGEM_ACCESS AND t.CODIGO_ACCESS = r.CODIGO_ACCESS AND t.DESFEITO = 0)
                         THEN N'Esta linha já foi retornada ao movimento.'
                    WHEN r.TIPO_LINHA = 'RESUMO'        THEN N'Resumo de saldo do Access ("Sd Acum"): não é movimento.'
                    WHEN r.TIPO_LINHA = 'CONTRAPARTIDA' THEN N'Contrapartida do Access (contas "Creditos" e "Debitos"): não é conta a pagar nem a receber.'
                    WHEN r.TIPO_LINHA = 'TRANSFERENCIA' THEN N'Movimento entre contas (suprimento de caixa, depósito): não é conta a pagar nem a receber.'
                    WHEN r.TIPO_LINHA = 'PAGTO_LOTE'    THEN N'Total de um pagamento em lote: retorne as contas que ele pagou, não o total.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Arquivo_Morto a WHERE a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO AND a.VALOR_DEBITO <> 0 AND a.VALOR_CREDITO <> 0)
                         THEN N'Linha com débito e crédito juntos: inclua pela tela de contas a pagar ou a receber.'
                    WHEN r.VALOR <= 0 THEN N'Linha sem valor, ou com valor negativo.'
                    WHEN r.DT_EMISSAO IS NULL THEN N'Linha sem nenhuma data.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Lancamento l WHERE l.ORIGEM_ACCESS = r.ORIGEM_ACCESS AND l.CODIGO_ACCESS = r.CODIGO_ACCESS)
                         THEN N'Esta conta do Access já existe no movimento.'
                    WHEN r.DT_PAGAMENTO > @Hoje THEN N'A data do pagamento seria futura.'
                    WHEN r.DT_PAGAMENTO > @MigradoAte THEN N'Pagamento depois de ' + CONVERT(NVARCHAR(10), @MigradoAte, 103) + N' (fim dos dados do Access): mudaria o livro caixa e o custo. Inclua pela tela normal.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Mes_Fechado f
                                 INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = r.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                 WHERE f.ID_EMPRESA = r.ID_EMPRESA AND f.FECHADO = 1
                                   AND f.MES IN (DATEFROMPARTS(YEAR(r.DT_EMISSAO), MONTH(r.DT_EMISSAO), 1), DATEFROMPARTS(YEAR(ISNULL(r.DT_PAGAMENTO, r.DT_EMISSAO)), MONTH(ISNULL(r.DT_PAGAMENTO, r.DT_EMISSAO)), 1)))
                         THEN N'O mês desta conta está fechado nesta empresa (conta contábil).'
                    ELSE N'' END AS NVARCHAR(400)) AS TEXTO) n
            WHERE n.TEXTO <> N'';

            ---------------------------------------------------------------------
            -- 3) O que falta escolher (não existe no cadastro novo, ou está na lixeira)
            ---------------------------------------------------------------------
            UPDATE r
               SET r.CAMPOS = c.LISTA, r.SITUACAO = 'ESCOLHER'
            FROM #R r
            CROSS APPLY (SELECT CAST(CONCAT_WS(',',
                    CASE WHEN r.ID_EMPRESA IS NULL OR SIS.fn_SIS_Na_Lixeira(N'CAD.Centro_Custo', r.ID_CENTRO_CUSTO) = 1 THEN 'CENTRO' END,
                    CASE WHEN NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = r.ID_PESSOA) OR SIS.fn_SIS_Na_Lixeira(N'CAD.Pessoa', r.ID_PESSOA) = 1 THEN 'PESSOA' END,
                    CASE WHEN NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta p WHERE p.ID_PLANO_CONTA = r.ID_PLANO_CONTA) OR SIS.fn_SIS_Na_Lixeira(N'CAD.Plano_Conta', r.ID_PLANO_CONTA) = 1 THEN 'PLANO' END,
                    CASE WHEN r.PAGO = 1 AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = r.ID_CONTA) THEN 'CONTA' END) AS VARCHAR(100)) AS LISTA) c
            WHERE r.SITUACAO = 'PRONTA' AND c.LISTA <> '';

            IF EXISTS (SELECT 1 FROM #R r WHERE r.SITUACAO <> 'PRONTA') SET @Pendente = 1;
            IF @SomenteConferir = 0 AND @Pendente = 1
                SET @Recusa = N'Nada foi gravado: há linha que não pode voltar ou com dado a escolher. Confira a lista.';
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario    = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Descricao  = LEFT(N'Retorno do arquivo morto ao movimento: ' + @Motivo, 400);

            BEGIN TRANSACTION;

            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ARQ_MORTO_RETORNO', @Descricao = @Descricao,
                 @TabelaReferencia = N'FIN.Lancamento', @IdLote = @IdLote OUTPUT;

            MERGE FIN.Lancamento AS d
            USING #R AS s ON 1 = 0
            WHEN NOT MATCHED THEN INSERT (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA,
                                          HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, ID_LOTE, INTEGRACAO, CODIGO_ACCESS, ORIGEM_ACCESS, USUARIO_CRIACAO)
                 VALUES (s.TIPO, s.ID_EMPRESA, s.ID_CENTRO_CUSTO, s.ID_PESSOA, s.ID_PLANO_CONTA, s.ID_HISTORICO_PADRAO, s.DOCUMENTO, s.DT_EMISSAO,
                         DATEFROMPARTS(YEAR(s.DT_EMISSAO), MONTH(s.DT_EMISSAO), 1), s.HISTORICO, s.OBSERVACAO, s.VALOR, 'MIGRACAO', @IdLote, s.INTEGRACAO,
                         s.CODIGO_ACCESS, s.ORIGEM_ACCESS, @Usuario)
            OUTPUT s.ORDEM, inserted.ID_LANCAMENTO INTO #Mapa (ORDEM, ID_LANCAMENTO);

            INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT m.ID_LANCAMENTO, 1, 1, r.DT_VENCIMENTO, r.VALOR, k.ID_CONTA, @IdLote, r.CODIGO_ACCESS, @Usuario
            FROM #R r
            INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM
            LEFT  JOIN BANCO.Conta k ON k.ID_CONTA = r.ID_CONTA AND (r.PAGO = 1 OR k.ATIVO = 1);

            INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, OBSERVACAO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT p.ID_PARCELA, r.DT_PAGAMENTO, r.ID_CONTA, 'OUTRA', r.VALOR, NULL, 1, r.DT_PAGAMENTO,
                   LEFT(N'Retornado do arquivo morto: sem movimento no banco. ' + r.AVISO, 400), @IdLote, r.CODIGO_ACCESS, @Usuario
            FROM #R r
            INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM
            INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = m.ID_LANCAMENTO
            WHERE r.PAGO = 1;

            -- o índice único barra o mesmo retorno feito ao mesmo tempo por outra pessoa
            INSERT INTO FIN.Arquivo_Morto_Retorno (ORIGEM_ACCESS, CODIGO_ACCESS, ID_LANCAMENTO, ID_LOTE, PAGO, MOTIVO, USUARIO_CRIACAO)
            SELECT r.ORIGEM_ACCESS, r.CODIGO_ACCESS, m.ID_LANCAMENTO, @IdLote, r.PAGO, @Motivo, @Usuario
            FROM #R r INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'FIN.Lancamento', m.ID_LANCAMENTO, 'ARQ_MORTO_RETORNO', 'MOTIVO',
                   LEFT(N'Retornado do arquivo morto ' + CASE WHEN r.PAGO = 1 THEN N'como pago em ' + CONVERT(NVARCHAR(10), r.DT_PAGAMENTO, 103) + N'. ' ELSE N'em aberto. ' END + r.AVISO, 400),
                   @Motivo, r.ID_ARQUIVO_MORTO, @IdUsuario, @Usuario
            FROM #R r INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM;

            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
            COMMIT TRANSACTION;
            SET @Gravou = 1;
            EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;

        IF ERROR_NUMBER() IN (2601, 2627)
            SET @Recusa = N'Uma destas linhas acabou de ser retornada por outra pessoa. Nada foi gravado: busque de novo.';
        ELSE
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            SET @Recusa = N'Não foi possível retornar as linhas. Nada foi gravado; o erro foi registrado para análise.';
        END;
        SELECT @Gravou = 0, @IdLote = NULL;
        DELETE FROM #Mapa;
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                     WHEN @Gravou = 1 AND @Qtd = 1 THEN N'1 linha retornada ao movimento.'
                     WHEN @Gravou = 1 THEN CONVERT(NVARCHAR(12), @Qtd) + N' linhas retornadas ao movimento.'
                     ELSE N'Prévia do retorno.' END AS NVARCHAR(400)) AS MENSAGEM,
           @Pendente AS PENDENTE, @IdLote AS ID_LOTE,
           r.ID_ARQUIVO_MORTO, r.SITUACAO, r.CAMPOS, r.AVISO, r.TIPO, r.PAGO, r.VALOR, r.DT_EMISSAO, r.DT_VENCIMENTO, r.DT_PAGAMENTO,
           r.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(200)) AS EMPRESA,
           r.ID_CENTRO_CUSTO, c.DESCRICAO AS CENTRO_CUSTO, r.ID_PESSOA, p.NOME AS PESSOA, r.ID_PLANO_CONTA, r.ID_CONTA, k.DESCRICAO AS CONTA,
           a.PESSOA AS PESSOA_ACCESS, a.OBRA AS OBRA_ACCESS, a.PLANO3 AS PLANO_ACCESS, a.CONTA AS CONTA_ACCESS, r.DOCUMENTO, r.HISTORICO, m.ID_LANCAMENTO
    FROM (SELECT 1 AS UM) u
    LEFT JOIN #R r                ON 1 = 1
    LEFT JOIN #Mapa m             ON m.ORDEM = r.ORDEM
    LEFT JOIN FIN.Arquivo_Morto a ON a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO
    LEFT JOIN CAD.Empresa e       ON e.ID_EMPRESA = r.ID_EMPRESA
    LEFT JOIN CAD.Centro_Custo c  ON c.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO
    LEFT JOIN CAD.Pessoa p        ON p.ID_PESSOA = r.ID_PESSOA
    LEFT JOIN BANCO.Conta k       ON k.ID_CONTA = r.ID_CONTA
    ORDER BY r.ORDEM;

    DROP TABLE IF EXISTS #R;
    DROP TABLE IF EXISTS #Mapa;
END;
GO
