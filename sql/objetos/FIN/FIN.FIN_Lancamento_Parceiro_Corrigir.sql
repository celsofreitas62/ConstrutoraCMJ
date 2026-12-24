/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Parceiro_Corrigir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Corrige o parceiro de um lançamento que já tem pagamento ou
                recebimento, mantendo a baixa (R1, dúvida da Renata de
                21/12/2026: lançamento baixado no parceiro errado, sem estorno).
                Muda só o parceiro do lançamento e o nome dele no histórico dos
                movimentos da conta e dos lotes dessas baixas. Valor, datas,
                parcelas, baixas, saldo e conciliação não mudam.
                Recusa: sem baixa viva (muda na própria ficha), lixeira,
                cancelado, origem de outra rotina, mês fechado na competência ou
                no pagamento (conta contábil), parceiro inativo ou o mesmo, e as
                regras FIN_REGRA_DUPLIC_DOCUMENTO e FIN_REGRA_TIPO_PARCEIRO
                quando estão em BLOQUEIO. Voltar a um parceiro que o lançamento
                já teve (correção errada) nunca é barrado por essas duas regras:
                viram aviso.
                Permissão: ação CORRIGIR_PARCEIRO na tela do tipo (a pagar ou a
                receber) e perfil de administrador. Motivo obrigatório.
                @SomenteConferir = 1: só a prévia, com os avisos.
                Quem, quando, de/para e motivo ficam em SIS.Aviso_Confirmado (a
                ficha mostra) e na auditoria.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (sempre 0) e
                AVISOS (JSON: codigo, nivel, mensagem).

  Changelog:
    v1.0 (21/12/2026) - Criação (R1).
    v1.1 (22/12/2026) - B1c (P16): recusa com boleto ativo em outra parcela.
    v1.2 (24/12/2026) - P09a: o crédito gerado no lançamento acompanha o novo
                        cliente; recusa se há crédito já usado (o que ele gerou
                        ou o que ele recebeu).
    v1.3 (24/12/2026) - P40a: recusa em lançamento com parcela renegociada.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = 2, @IdLancamento = 1, @IdPessoa = 1, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Parceiro_Corrigir]
    @IdUsuario        INT,
    @IdLancamento     BIGINT,
    @IdPessoa         INT            = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Parceiro_Corrigir]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @Origem      VARCHAR(15);
    DECLARE @Integracao  VARCHAR(12);
    DECLARE @Documento   NVARCHAR(40);
    DECLARE @IdEmpresa   INT;
    DECLARE @IdAntigo    INT;
    DECLARE @NomeAntigo  NVARCHAR(150) = N'';
    DECLARE @NomeNovo    NVARCHAR(150) = N'';
    DECLARE @Rotulo      NVARCHAR(20);
    DECLARE @Marca       NVARCHAR(20);
    DECLARE @Nivel       VARCHAR(12);
    DECLARE @MigradoAte  DATE;
    DECLARE @JaFoi       BIT = 0;   -- o lançamento já esteve neste parceiro
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Regra       TABLE (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL);

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        SELECT @Tipo = l.TIPO, @Situacao = l.SITUACAO, @Origem = l.ORIGEM, @Integracao = l.INTEGRACAO, @Documento = l.DOCUMENTO,
               @IdEmpresa = l.ID_EMPRESA, @IdAntigo = l.ID_PESSOA, @NomeAntigo = ISNULL(ISNULL(NULLIF(p.NOME_FANTASIA, N''), p.NOME), N'(sem parceiro)')
        FROM FIN.Lancamento l
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = l.ID_PESSOA
        WHERE l.ID_LANCAMENTO = @IdLancamento;

        SET @Rotulo = CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END;
        SET @Marca  = CASE @Tipo WHEN 'P' THEN N'Pagamento - ' ELSE N'Recebimento - ' END;

        IF @Tipo IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        IF @Recusa = N'' AND (SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'CORRIGIR_PARCEIRO') = 0
                              OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1)
            SET @Recusa = N'Só os administradores podem corrigir o parceiro de um lançamento com pagamento ou recebimento.';
        IF @Recusa = N'' AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira.';
        IF @Recusa = N'' AND @Situacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado.';
        IF @Recusa = N'' AND @Origem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @Origem) + N'): corrija pela tela de origem.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento
                                           AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
            SET @Recusa = N'O lançamento não tem pagamento ou recebimento: troque o parceiro na própria ficha e grave.';

        IF @Recusa = N''
            SELECT TOP 1 @Recusa = b.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b ORDER BY b.ID_BOLETO;   -- P16

        -- P09: crédito usado entre lançamentos do mesmo cliente
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' do cliente já foi usado e envolve este lançamento: estorne antes o uso do crédito.'
            FROM FIN.Credito_Uso u
            INNER JOIN FIN.Credito c     ON c.ID_CREDITO = u.ID_CREDITO
            INNER JOIN FIN.Lancamento lc ON lc.ID_LANCAMENTO = c.ID_LANCAMENTO
            INNER JOIN FIN.Parcela pu    ON pu.ID_PARCELA = u.ID_PARCELA
            WHERE u.SITUACAO = 'ATIVO' AND (pu.ID_LANCAMENTO = @IdLancamento OR (lc.ORIGEM = 'CREDITO' AND lc.ID_ORIGEM = @IdLancamento))
            ORDER BY c.ID_CREDITO;

        -- P40: as parcelas novas da renegociação são do mesmo cliente
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = N'Este lançamento tem parcela na renegociação nº ' + CONVERT(NVARCHAR(10), n.ID_RENEGOCIACAO) + N': desfaça a renegociação antes de corrigir o parceiro.'
            FROM FIN.Renegociacao n
            INNER JOIN FIN.Renegociacao_Origem o ON o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO
            INNER JOIN FIN.Parcela po            ON po.ID_PARCELA = o.ID_PARCELA
            WHERE n.SITUACAO = 'ATIVA' AND po.ID_LANCAMENTO = @IdLancamento
            ORDER BY n.ID_RENEGOCIACAO;

        IF @Recusa = N'' AND @IdPessoa IS NULL
            SET @Recusa = N'Escolha o parceiro certo (' + LOWER(@Rotulo) + N').';
        IF @Recusa = N''
        BEGIN
            SELECT @NomeNovo = ISNULL(NULLIF(p.NOME_FANTASIA, N''), p.NOME)
            FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND p.ATIVO = 1 AND p.DT_EXCLUSAO IS NULL;
            IF ISNULL(@NomeNovo, N'') = N''
                SET @Recusa = N'O parceiro escolhido não existe, está desativado ou na lixeira.';
            ELSE IF @IdPessoa = ISNULL(@IdAntigo, 0)
                SET @Recusa = N'O parceiro escolhido já é o do lançamento.';
        END;

        -- mês fechado (conta contábil): competência ou qualquer pagamento
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                                     INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                     INNER JOIN FIN.Mes_Fechado f  ON f.ID_EMPRESA = l.ID_EMPRESA AND f.FECHADO = 1
                                     WHERE l.ID_LANCAMENTO = @IdLancamento
                                       AND (f.MES = l.DT_COMPETENCIA
                                            OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                                                       WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND f.MES = DATEFROMPARTS(YEAR(b.DT_PAGAMENTO), MONTH(b.DT_PAGAMENTO), 1))))
            SET @Recusa = N'O mês do lançamento ou do pagamento está fechado (conta contábil): reabra o mês antes de corrigir.';

        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo da correção (pelo menos 5 letras).';

        ---------------------------------------------------------------------
        -- Avisos
        ---------------------------------------------------------------------
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Avisos';
            IF EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado a WHERE a.TABELA = N'FIN.Lancamento' AND a.ID_REGISTRO = @IdLancamento
                         AND a.CODIGO_REGRA = 'CORRIGIR_PARCEIRO' AND a.ID_REFERENCIA = @IdPessoa)
                SET @JaFoi = 1;

            SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
            IF @Nivel <> 'NAO' AND @Documento LIKE N'%[0-9]%'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                       N'O documento ' + l.DOCUMENTO + N' já foi lançado para ' + @NomeNovo + N' (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                       + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').'
                FROM FIN.Lancamento l
                WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                  AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> @IdLancamento
                ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

            SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
            IF @Nivel <> 'NAO'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT 'TIPO_PARCEIRO', @Nivel, @NomeNovo + N' não está marcado como ' + @Rotulo + N' no cadastro de parceiros.'
                FROM CAD.Pessoa p
                WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0));

            -- livro caixa já entregue: a rotina diária acusa a mudança
            IF @Integracao <> 'NENHUMA'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'LIVRO_ENTREGUE', 'AVISO',
                       N'O livro caixa de ' + CONVERT(NVARCHAR(10), g.DT_DE, 103) + N' a ' + CONVERT(NVARCHAR(10), g.DT_ATE, 103)
                       + N' já foi entregue à contabilidade com o parceiro antigo: ele vai aparecer como desatualizado.'
                FROM FIN.Livro_Entrega g
                WHERE g.SITUACAO = 'ENTREGUE'
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b
                              INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              INNER JOIN BANCO.Conta c ON c.ID_CONTA = b.ID_CONTA
                              WHERE p.ID_LANCAMENTO = @IdLancamento AND b.DT_PAGAMENTO BETWEEN g.DT_DE AND g.DT_ATE
                                AND (g.ID_EMPRESA IS NULL OR g.ID_EMPRESA IN (@IdEmpresa, c.ID_EMPRESA)))
                ORDER BY g.DT_ATE DESC, g.ID_LIVRO_ENTREGA DESC;

            -- até *_MIGRADO_ATE livro, custo e notas saem das linhas copiadas do Access
            SELECT @MigradoAte = MAX(TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(p.VALOR)), N''), 23))
            FROM SIS.Parametro p
            WHERE p.CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');
            IF EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                       WHERE p.ID_LANCAMENTO = @IdLancamento AND b.DT_PAGAMENTO <= @MigradoAte)
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('PERIODO_ACCESS', 'AVISO', N'Há pagamento até ' + CONVERT(NVARCHAR(10), @MigradoAte, 103)
                        + N': nesse período o livro caixa, o custo e as notas fiscais vêm do Access e continuam com o parceiro antigo.');

            IF @Origem = 'RECORRENTE'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('OCORRENCIA', 'AVISO', N'Este lançamento veio de uma ocorrência mensal: se o parceiro também estiver errado nela, corrija em Ocorrências mensais, senão o próximo mês sai errado de novo.');

            IF @JaFoi = 1
                UPDATE @Regra SET NIVEL = 'AVISO' WHERE NIVEL = 'BLOQUEIO';

            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem
                                  FROM @Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM FOR JSON PATH), N'[]');
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            UPDATE l
               SET l.ID_PESSOA = @IdPessoa, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND ISNULL(l.ID_PESSOA, 0) = ISNULL(@IdAntigo, 0);

            IF @@ROWCOUNT <> 1
                SET @Recusa = N'O lançamento foi alterado por outra pessoa. Abra a ficha de novo.';
            ELSE
            BEGIN
                -- P09: o crédito gerado aqui é do mesmo cliente
                UPDATE lc
                   SET lc.ID_PESSOA = @IdPessoa, lc.DT_ALTERACAO = SYSDATETIME(), lc.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento lc
                WHERE lc.ORIGEM = 'CREDITO' AND lc.ID_ORIGEM = @IdLancamento AND lc.SITUACAO = 'ATIVO';

                -- "Pagamento - NOME - parc. 1/2": troca só o nome (também em "Estorno: " e "Tarifa - ")
                UPDATE m
                   SET m.HISTORICO = LEFT(STUFF(m.HISTORICO, i.INICIO, f.FIM - i.INICIO, @NomeNovo), 200),
                       m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
                FROM BANCO.Movimento m
                CROSS APPLY (SELECT NULLIF(CHARINDEX(@Marca, m.HISTORICO), 0) + DATALENGTH(@Marca) / 2 AS INICIO) i
                CROSS APPLY (SELECT NULLIF(CHARINDEX(N' - parc. ', m.HISTORICO, i.INICIO), 0) AS FIM) f
                WHERE f.FIM >= i.INICIO
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              WHERE p.ID_LANCAMENTO = @IdLancamento
                                AND (b.ID_MOVIMENTO = m.ID_MOVIMENTO OR (m.TIPO = 'TARIFA' AND m.ID_LOTE = b.ID_LOTE)));

                UPDATE t
                   SET t.DESCRICAO = STUFF(t.DESCRICAO, i.INICIO, f.FIM - i.INICIO, @NomeNovo),
                       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
                FROM SIS.Lote t
                CROSS APPLY (SELECT NULLIF(CHARINDEX(@Marca, t.DESCRICAO), 0) + DATALENGTH(@Marca) / 2 AS INICIO) i
                CROSS APPLY (SELECT NULLIF(CHARINDEX(N' - parc. ', t.DESCRICAO, i.INICIO), 0) AS FIM) f
                WHERE f.FIM >= i.INICIO AND t.ORIGEM = 'BAIXA'
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              WHERE p.ID_LANCAMENTO = @IdLancamento AND b.ID_LOTE = t.ID_LOTE);

                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'FIN.Lancamento', @IdLancamento, 'CORRIGIR_PARCEIRO', 'MOTIVO',
                        LEFT(N'Parceiro corrigido: de ' + @NomeAntigo + N' para ' + @NomeNovo + N'.', 400), @Motivo, @IdAntigo, @IdUsuario, @Usuario);
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Recusa = N'Não foi possível corrigir o parceiro. Nada foi gravado; o erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                     WHEN @SomenteConferir = 1 THEN N'Pode corrigir.'
                     ELSE LEFT(N'Parceiro corrigido para ' + @NomeNovo + N'. O pagamento ou recebimento continua como estava.', 400) END AS NVARCHAR(400)) AS MENSAGEM,
           @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
END;
GO
