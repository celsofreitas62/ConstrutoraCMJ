/*******************************************************************************
  Pacote      : R24 - cheque em transito: emitido antes do saldo inicial e ainda nao descontado conta no saldo e entra na conciliacao (BANCO.Movimento.EM_TRANSITO); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b1c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R24_Homologacao_Cheque_Transito.sql, P49, 04i1, 04i2, 04i4, R05b, R06, R09, BA, 04g, 04g2, 04g4 e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/BANCO/BANCO.Movimento.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Movimento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : O que passa em cada conta (banco, caixa, permuta). VALOR positivo
                entrou, negativo saiu. Gerado pelas rotinas (baixa, transferência,
                tarifa, ajuste, saldo inicial), nunca digitado solto. Um pagamento
                em lote (várias baixas) gera UM movimento pelo total, para bater com
                o extrato. CONCILIADO + ID_EXTRATO_LINHA: conciliação (fase 4).
                Saldo da conta = SALDO_INICIAL da conta + soma dos movimentos.

                EM_TRANSITO (R24): cheque emitido antes do saldo inicial da conta e
                ainda não descontado no banco. A data não muda (é a da
                contabilidade), mas ele conta no saldo a partir do saldo inicial e
                entra na conciliação. Só a BANCO_Movimento_Transito_Gravar marca.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (22/12/2026) - R24: EM_TRANSITO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Movimento]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Movimento]
    (
        ID_MOVIMENTO        BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NOT NULL,
        DT_MOVIMENTO        DATE           NOT NULL,
        VALOR               DECIMAL(18,2)  NOT NULL,
        TIPO                VARCHAR(15)    NOT NULL,
        HISTORICO           NVARCHAR(200)  NOT NULL CONSTRAINT DF_Movimento_HISTORICO  DEFAULT (N''),
        DOCUMENTO           NVARCHAR(40)   NOT NULL CONSTRAINT DF_Movimento_DOCUMENTO  DEFAULT (N''),
        ID_TRANSFERENCIA    BIGINT         NULL,
        CONCILIADO          BIT            NOT NULL CONSTRAINT DF_Movimento_CONCILIADO DEFAULT (0),
        ID_EXTRATO_LINHA    BIGINT         NULL,
        SITUACAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Movimento_SITUACAO   DEFAULT ('ATIVO'),
        ID_LOTE             BIGINT         NULL,
        CODIGO_ACCESS       INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Movimento_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Movimento_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Movimento               PRIMARY KEY CLUSTERED (ID_MOVIMENTO),
        CONSTRAINT FK_Movimento_Conta         FOREIGN KEY (ID_CONTA)         REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT FK_Movimento_Transferencia FOREIGN KEY (ID_TRANSFERENCIA) REFERENCES [FIN].[Transferencia] (ID_TRANSFERENCIA),
        CONSTRAINT FK_Movimento_Extrato_Linha FOREIGN KEY (ID_EXTRATO_LINHA) REFERENCES [BANCO].[Extrato_Linha] (ID_EXTRATO_LINHA),
        CONSTRAINT FK_Movimento_Lote          FOREIGN KEY (ID_LOTE)          REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Movimento_TIPO          CHECK (TIPO IN ('BAIXA', 'TRANSFERENCIA', 'TARIFA', 'AJUSTE', 'SALDO_INICIAL')),
        CONSTRAINT CK_Movimento_SITUACAO      CHECK (SITUACAO IN ('ATIVO', 'ESTORNADO')),
        CONSTRAINT CK_Movimento_CONCILIADO    CHECK (CONCILIADO = 0 OR ID_EXTRATO_LINHA IS NOT NULL)
    );
    CREATE INDEX IX_Movimento_CONTA_DATA ON [BANCO].[Movimento] (ID_CONTA, DT_MOVIMENTO) INCLUDE (VALOR, CONCILIADO, SITUACAO);
    CREATE INDEX IX_Movimento_LOTE       ON [BANCO].[Movimento] (ID_LOTE) WHERE ID_LOTE IS NOT NULL;
END;
GO
IF COL_LENGTH(N'BANCO.Movimento', N'EM_TRANSITO') IS NULL
    ALTER TABLE [BANCO].[Movimento] ADD EM_TRANSITO BIT NOT NULL CONSTRAINT DF_Movimento_EM_TRANSITO DEFAULT (0);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conta_Saldo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conta_Saldo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Saldo de cada conta no fim do dia @Data (etapa 04g2). Fonte
                única do saldo: transferência (aviso de saldo), extrato,
                saldos por conta e fechamento de caixa chamam esta função.
                Regra (aprovada em 19/11/2026): SALDO_INICIAL é o saldo de
                abertura do dia DT_SALDO_INICIAL; movimento com data anterior
                nunca altera o saldo (é histórico), salvo o cheque em trânsito
                (EM_TRANSITO = 1, R24), que conta desde o saldo inicial. Movimentos estornados
                entram (o par original + inverso zera).
                @IdConta NULL = todas as contas.
                TEM_SALDO = 0 quando @Data é anterior ao saldo inicial (a
                conta ainda não tinha saldo oficial nessa data).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (22/12/2026) - R24: cheque em trânsito conta no saldo.
  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Conta_Saldo(NULL, '2026-11-27');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conta_Saldo] (@IdConta INT, @Data DATE)
RETURNS TABLE
AS
RETURN
    SELECT c.ID_CONTA,
           CAST(CASE WHEN c.DT_SALDO_INICIAL IS NULL OR @Data >= c.DT_SALDO_INICIAL THEN c.SALDO_INICIAL + ISNULL(m.TOTAL, 0) ELSE 0 END AS DECIMAL(18,2)) AS SALDO,
           CAST(ISNULL(m.TOTAL, 0) AS DECIMAL(18,2)) AS TOTAL_MOVIMENTOS,
           c.SALDO_INICIAL,
           c.DT_SALDO_INICIAL,
           c.LIMITE_CREDITO,
           CAST(CASE WHEN c.DT_SALDO_INICIAL IS NULL OR @Data >= c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS TEM_SALDO
    FROM BANCO.Conta c WITH (NOLOCK)
    OUTER APPLY (SELECT SUM(x.VALOR) AS TOTAL
                 FROM BANCO.Movimento x WITH (NOLOCK)
                 WHERE x.ID_CONTA = c.ID_CONTA
                   AND x.DT_MOVIMENTO <= @Data
                   AND (c.DT_SALDO_INICIAL IS NULL OR x.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR x.EM_TRANSITO = 1)) m
    WHERE (@IdConta IS NULL OR c.ID_CONTA = @IdConta);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Candidatos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Candidatos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Pares possíveis entre as linhas PENDENTES do extrato de uma
                conta e os movimentos do sistema ainda não conciliados (etapa
                04i2a, desenho aprovado em 30/11/2026). Fonte única: a
                conciliação automática, as sugestões da tela e o "aceitar
                todas as de alta confiança" usam esta função.
                Regras do par:
                  - mesma conta, VALOR exato e com o mesmo sinal;
                  - data do movimento dentro de ± @Tolerancia dias da data
                    do extrato (parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA);
                  - movimento ATIVO (estornado não entra), não conciliado,
                    que não seja SALDO_INICIAL e não anterior ao saldo
                    inicial da conta (movimento anterior é só histórico,
                    decisão de 19/11/2026).
                DOC_IGUAL: documento do extrato = documento do movimento,
                comparando só os números, sem zeros à esquerda (sem número
                nunca é igual).
                PONTOS = 100 - 10 por dia de diferença + 30 se o documento
                bate (ordena as sugestões).
                CONFIANCA: ALTA = mesma data ou mesmo documento; MEDIA = o
                resto. A conciliação sozinha não olha a confiança: só o par
                único dos dois lados (BANCO_Conciliacao_Auto_Aplicar).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).
    v1.1 (30/11/2026) - Achado nos OFX reais do Sicredi: o número do cheque
                        vem com letras (CHECKNUM "ANI000469"); o documento é
                        comparado só pelos números, sem zeros à esquerda
                        ("ANI000469" = "469" = "Cheque 469").

    v1.2 (22/12/2026) - R24: cheque em trânsito também é par; com o mesmo número
                        do cheque vale em qualquer data a partir da emissão
                        (o banco pode descontar semanas depois).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- SELECT * FROM BANCO.fn_BANCO_Conciliacao_Candidatos(1, 3);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Candidatos] (@IdConta INT, @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Lin AS
    (
        SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(l.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE l.ID_CONTA = @IdConta
          AND l.SITUACAO = 'PENDENTE'
    ),
    Mov AS
    (
        SELECT m.ID_MOVIMENTO, m.DT_MOVIMENTO, m.VALOR, m.EM_TRANSITO,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(m.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE m.ID_CONTA = @IdConta
          AND m.SITUACAO = 'ATIVO'
          AND m.CONCILIADO = 0
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR m.EM_TRANSITO = 1)
    )
    SELECT x.ID_EXTRATO_LINHA, x.ID_MOVIMENTO, x.DIAS, x.DOC_IGUAL,
           CAST(100 - 10 * x.DIAS + 30 * x.DOC_IGUAL AS INT) AS PONTOS,
           CAST(CASE WHEN x.DIAS = 0 OR x.DOC_IGUAL = 1 THEN 'ALTA' ELSE 'MEDIA' END AS VARCHAR(5)) AS CONFIANCA
    FROM
    (
        SELECT l.ID_EXTRATO_LINHA, m.ID_MOVIMENTO,
               DIAS = ABS(DATEDIFF(DAY, l.DT_LANCAMENTO, m.DT_MOVIMENTO)),
               DOC_IGUAL = CAST(CASE WHEN l.DOC <> N'' AND l.DOC = m.DOC THEN 1 ELSE 0 END AS BIT)
        FROM Lin l
        INNER JOIN Mov m
                ON m.VALOR = l.VALOR
               AND (   m.DT_MOVIMENTO BETWEEN DATEADD(DAY, -ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
                                          AND DATEADD(DAY,  ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
                    OR (m.EM_TRANSITO = 1 AND l.DOC <> N'' AND l.DOC = m.DOC AND l.DT_LANCAMENTO >= m.DT_MOVIMENTO))
    ) x;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Movimento_Transito_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Movimento_Transito_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Marca (ou desmarca) um pagamento como cheque em trânsito (R24, da
                dúvida da Renata de 22/12/2026): emitido antes do saldo inicial da
                conta e ainda não descontado no banco. A data, a baixa, o livro
                caixa e a contabilidade não mudam. Marcado, ele conta no saldo a
                partir do saldo inicial e entra na conciliação.
                Só serve quando o saldo inicial é o do extrato do banco; se o
                cheque já foi descontado do saldo inicial, marcar conta duas vezes
                (por isso a prévia mostra o saldo de hoje antes e depois).
                Recusa: conta sem banco ou sem data de saldo inicial; movimento
                que não é saída de baixa ou transferência, estornado, conciliado
                ou que já conta no saldo; mês fechado a partir do saldo inicial.
                @SomenteConferir = 1: prévia (não pede motivo e não grava).
                Trilha: SIS.Auditoria e SIS.Aviso_Confirmado (motivo).
                Permissão: SALDO_INICIAL em BANCO_CONTA (mexe no saldo como a
                correção do saldo inicial).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, VALOR, HOJE_ANTES,
                HOJE_DEPOIS (saldo de hoje da conta) e AVISO (forma do
                pagamento diferente de cheque).
  Changelog:
    v1.0 (22/12/2026) - Criação (R24).

  Homologação (LOCAL): sql/testes/BANCO/R24_Homologacao_Cheque_Transito.sql
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Movimento_Transito_Gravar]
    @IdUsuario        INT,
    @IdMovimento      BIGINT,
    @EmTransito       BIT            = 1,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Movimento_Transito_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @IdConta INT, @IdEmpresa INT, @IdBanco INT, @DtIni DATE, @DtMov DATE, @Tipo VARCHAR(15), @Situacao VARCHAR(10);
    DECLARE @Valor DECIMAL(18,2), @Conciliado BIT, @Atual BIT, @MesFechado DATE, @Forma VARCHAR(20);
    DECLARE @HojeAntes DECIMAL(18,2) = 0, @HojeDepois DECIMAL(18,2) = 0;
    DECLARE @Gravou BIT = 0;

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SET @EmTransito      = ISNULL(@EmTransito, 1);

        SELECT @IdConta = m.ID_CONTA, @IdEmpresa = c.ID_EMPRESA, @IdBanco = c.ID_BANCO, @DtIni = c.DT_SALDO_INICIAL, @DtMov = m.DT_MOVIMENTO,
               @Tipo = m.TIPO, @Situacao = m.SITUACAO, @Valor = m.VALOR, @Conciliado = m.CONCILIADO, @Atual = m.EM_TRANSITO
        FROM BANCO.Movimento m
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA AND c.DT_EXCLUSAO IS NULL
        WHERE m.ID_MOVIMENTO = @IdMovimento;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'SALDO_INICIAL') = 0
            SET @Recusa = N'Você não tem permissão para marcar cheque em trânsito.';
        ELSE IF @IdConta IS NULL
            SET @Recusa = N'Movimento não encontrado.';
        ELSE IF @IdBanco IS NULL
            SET @Recusa = N'Esta conta não tem banco: só pagamento por conta bancária fica em trânsito.';
        ELSE IF @Situacao <> 'ATIVO'
            SET @Recusa = N'Este movimento está estornado.';
        ELSE IF @Conciliado = 1
            SET @Recusa = N'Este movimento já foi conciliado com o extrato: desfaça a conciliação antes.';
        ELSE IF @Tipo NOT IN ('BAIXA', 'TRANSFERENCIA') OR @Valor >= 0
            SET @Recusa = N'Só uma saída (pagamento ou transferência) pode ficar em trânsito.';
        ELSE IF @DtIni IS NULL OR @DtMov >= @DtIni
            SET @Recusa = N'Este movimento já conta no saldo e na conciliação: não precisa marcar.';
        ELSE IF @Atual = @EmTransito
            SET @Recusa = CASE WHEN @EmTransito = 1 THEN N'Este movimento já está em trânsito.' ELSE N'Este movimento não está em trânsito.' END;

        IF @Recusa = N''
        BEGIN
            SELECT @MesFechado = MAX(f.MES) FROM FIN.Mes_Fechado f WHERE f.ID_EMPRESA = @IdEmpresa AND f.FECHADO = 1 AND EOMONTH(f.MES) >= @DtIni;
            IF @MesFechado IS NOT NULL
                SET @Recusa = N'O mês ' + RIGHT(CONVERT(NVARCHAR(10), @MesFechado, 103), 7) + N' está fechado nesta empresa: reabra o mês antes, porque o saldo da conta muda.';
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Prévia';
            SELECT @HojeAntes = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@IdConta, @Hoje) s;
            SET @HojeDepois = @HojeAntes + CASE WHEN @EmTransito = 1 THEN @Valor ELSE -@Valor END;

            IF @EmTransito = 1 AND @Tipo = 'BAIXA' AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_MOVIMENTO = @IdMovimento AND b.FORMA = 'CHEQUE')
            BEGIN
                SELECT TOP 1 @Forma = b.FORMA FROM FIN.Baixa b WHERE b.ID_MOVIMENTO = @IdMovimento ORDER BY b.ID_BAIXA;
                SET @Aviso = CASE WHEN ISNULL(@Forma, 'OUTRA') = 'OUTRA' THEN N'A baixa não diz se foi em cheque (veio do Access ou está como Outra): confira.'
                                  ELSE N'Atenção: esta baixa não está como cheque. Confira se é este o pagamento.' END;
            END;
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

            BEGIN TRANSACTION;
            UPDATE m
               SET m.EM_TRANSITO = @EmTransito, m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m
            WHERE m.ID_MOVIMENTO = @IdMovimento AND m.EM_TRANSITO = @Atual AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO';

            IF @@ROWCOUNT = 1
            BEGIN
                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'BANCO.Movimento', @IdMovimento, 'CHEQUE_TRANSITO', 'MOTIVO',
                        CASE WHEN @EmTransito = 1 THEN N'Marcado como cheque em trânsito.' ELSE N'Tirado do trânsito.' END, @Motivo, @IdUsuario, @Usuario);
                COMMIT TRANSACTION;
                SET @Gravou = 1;
            END
            ELSE
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Recusa = N'Este movimento acabou de ser alterado por outra pessoa. Atualize a tela.';
            END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SET @Gravou = 0;
        SET @Recusa = N'Não foi possível marcar o cheque em trânsito. O erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Gravou = 0 THEN N'Prévia.'
                     WHEN @EmTransito = 1 THEN N'Marcado como cheque em trânsito.' ELSE N'O cheque saiu do trânsito.' END AS NVARCHAR(400)) AS MENSAGEM,
           @IdMovimento AS ID, CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR,
           CAST(@HojeAntes AS DECIMAL(18,2)) AS HOJE_ANTES, CAST(@HojeDepois AS DECIMAL(18,2)) AS HOJE_DEPOIS, @Aviso AS AVISO;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Extrato_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Extrato de uma conta no período (tela Bancos › Extrato e
                saldos, etapa 04g2). A 1ª linha é sempre o SALDO ANTERIOR
                (fim do dia anterior a @DtDe); se o saldo inicial da conta cai
                dentro do período, entra uma linha SALDO_INICIAL nessa data.
                Depois cada movimento, em ordem de data e de inclusão, com o
                SALDO_ACUMULADO. Regra de 19/11/2026: movimento com data
                anterior ao saldo inicial aparece como histórico
                (CONTA_SALDO = 0) e não mexe no saldo. Estornos entram (o par
                original + inverso zera); @OcultarEstornados = 1 só esconde
                as linhas (o saldo continua contando tudo).
                Origem de cada linha: baixa (lançamento, parceiro, quantas
                parcelas no pagamento em lote), transferência (a outra conta)
                ou o tipo do movimento.
                ENTRADA/SAIDA e os totais só contam os movimentos (o saldo
                inicial não é entrada). Todas as linhas trazem SALDO_ANTERIOR, TOTAL_ENTRADAS,
                TOTAL_SAIDAS e SALDO_FINAL do período.
                Período obrigatório, até BANCO_EXTRATO_MAX_DIAS dias.
                Permissão: VER em BANCO_EXTRATO (recusa por THROW 50001).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (22/12/2026) - R24: cheque em trânsito (EM_TRANSITO) aparece com a data
                        dele logo depois do saldo inicial e conta no saldo;
                        PODE_TRANSITO = dá para marcar ou desmarcar.

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = 2, @IdConta = 1, @DtDe = '2026-11-01', @DtAte = '2026-11-30';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Listar]
    @IdUsuario          INT,
    @IdConta            INT,
    @DtDe               DATE           = NULL,
    @DtAte              DATE           = NULL,
    @OcultarEstornados  BIT            = 0,
    @Texto              NVARCHAR(100)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias      INT;
    DECLARE @DtSaldoIni   DATE;
    DECLARE @SaldoIni     DECIMAL(18,2);
    DECLARE @SaldoAnt     DECIMAL(18,2);
    DECLARE @DtAnterior   DATE;
    DECLARE @PodeTransito BIT = 0;

    DROP TABLE IF EXISTS #L;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_EXTRATO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o extrato das contas.', 1;

        SELECT @DtSaldoIni = c.DT_SALDO_INICIAL, @SaldoIni = c.SALDO_INICIAL FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        IF @SaldoIni IS NULL
            THROW 50001, N'Escolha a conta.', 1;

        SET @DtAte   = ISNULL(@DtAte, CONVERT(DATE, SYSDATETIME()));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o extrato: escolha no máximo o número de dias do parâmetro BANCO_EXTRATO_MAX_DIAS.', 1;

        SET @Texto      = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');
        SET @DtAnterior = DATEADD(DAY, -1, @DtDe);

        IF @DtSaldoIni IS NOT NULL
           AND EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.ID_BANCO IS NOT NULL AND c.DT_EXCLUSAO IS NULL)
            SET @PodeTransito = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'SALDO_INICIAL');

        SET @EtapaAtual = 'Saldo anterior';
        SELECT @SaldoAnt = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@IdConta, @DtAnterior) s;
        SET @SaldoAnt = ISNULL(@SaldoAnt, 0);

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT            NOT NULL,
            DT_MOVIMENTO      DATE           NOT NULL,
            DT_ORDEM          DATE           NOT NULL,
            EM_TRANSITO       BIT            NOT NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO              VARCHAR(15)    NOT NULL,
            HISTORICO         NVARCHAR(200)  NOT NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            CONTA_SALDO       BIT            NOT NULL,
            SITUACAO          VARCHAR(10)    NOT NULL,
            CONCILIADO        BIT            NOT NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_LOTE           BIGINT         NULL,
            USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL
        );

        INSERT INTO #L (SEQ, DT_MOVIMENTO, DT_ORDEM, EM_TRANSITO, ID_MOVIMENTO, TIPO, HISTORICO, DOCUMENTO, VALOR, CONTA_SALDO, SITUACAO, CONCILIADO, ID_TRANSFERENCIA, ID_LOTE, USUARIO_CRIACAO)
        SELECT 0, @DtAnterior, @DtAnterior, 0, NULL, 'SALDO_ANTERIOR', N'Saldo anterior', N'', @SaldoAnt, 0, 'ATIVO', 0, NULL, NULL, N''
        UNION ALL
        SELECT 1, @DtSaldoIni, @DtSaldoIni, 0, NULL, 'SALDO_INICIAL', N'Saldo inicial da conta', N'', @SaldoIni, 1, 'ATIVO', 0, NULL, NULL, N''
        WHERE @DtSaldoIni BETWEEN @DtDe AND @DtAte
        UNION ALL
        SELECT 2, m.DT_MOVIMENTO, CASE WHEN t.TRANSITO = 1 AND @DtSaldoIni <= @DtAte THEN @DtSaldoIni ELSE m.DT_MOVIMENTO END, t.TRANSITO, m.ID_MOVIMENTO, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.VALOR,
               CAST(CASE WHEN @DtSaldoIni IS NULL OR m.DT_MOVIMENTO >= @DtSaldoIni OR (t.TRANSITO = 1 AND @DtSaldoIni <= @DtAte) THEN 1 ELSE 0 END AS BIT),
               m.SITUACAO, m.CONCILIADO, m.ID_TRANSFERENCIA, m.ID_LOTE, m.USUARIO_CRIACAO
        FROM BANCO.Movimento m WITH (NOLOCK)
        CROSS APPLY (SELECT CAST(CASE WHEN m.EM_TRANSITO = 1 AND m.DT_MOVIMENTO < @DtSaldoIni THEN 1 ELSE 0 END AS BIT) AS TRANSITO) t
        WHERE m.ID_CONTA = @IdConta
          AND (m.DT_MOVIMENTO BETWEEN @DtDe AND @DtAte OR (t.TRANSITO = 1 AND @DtSaldoIni BETWEEN @DtDe AND @DtAte));

        SET @EtapaAtual = 'Consulta';
        ;WITH a AS
        (
            SELECT l.*,
                   CAST(@SaldoAnt + SUM(CASE WHEN l.SEQ > 0 AND l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                        OVER (ORDER BY l.DT_ORDEM, l.SEQ, l.ID_MOVIMENTO ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_ACUMULADO,
                   CAST(SUM(CASE WHEN l.SEQ = 2 AND l.CONTA_SALDO = 1 AND l.VALOR > 0 THEN l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS TOTAL_ENTRADAS,
                   CAST(SUM(CASE WHEN l.SEQ = 2 AND l.CONTA_SALDO = 1 AND l.VALOR < 0 THEN -l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS TOTAL_SAIDAS,
                   CAST(@SaldoAnt + SUM(CASE WHEN l.SEQ > 0 AND l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS SALDO_FINAL
            FROM #L l
        )
        SELECT a.DT_MOVIMENTO, a.ID_MOVIMENTO, a.TIPO, a.HISTORICO, a.DOCUMENTO, a.VALOR,
               CAST(CASE WHEN a.SEQ = 2 AND a.VALOR > 0 THEN a.VALOR ELSE 0 END AS DECIMAL(18,2)) AS ENTRADA,
               CAST(CASE WHEN a.SEQ = 2 AND a.VALOR < 0 THEN -a.VALOR ELSE 0 END AS DECIMAL(18,2)) AS SAIDA,
               a.SALDO_ACUMULADO, a.CONTA_SALDO, a.SITUACAO, a.CONCILIADO, a.ID_TRANSFERENCIA, a.ID_LOTE, a.USUARIO_CRIACAO,
               ISNULL(b.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(b.LANC_TIPO, '') AS LANCAMENTO_TIPO, ISNULL(b.PESSOA, N'') AS PESSOA,
               ISNULL(b.QTD, 0) AS QTD_BAIXAS, ISNULL(oc.DESCRICAO, N'') AS OUTRA_CONTA,
               CAST(@SaldoAnt AS DECIMAL(18,2)) AS SALDO_ANTERIOR, a.TOTAL_ENTRADAS, a.TOTAL_SAIDAS, a.SALDO_FINAL,
               a.EM_TRANSITO,
               CAST(CASE WHEN @PodeTransito = 1 AND a.SEQ = 2 AND a.TIPO IN ('BAIXA', 'TRANSFERENCIA') AND a.VALOR < 0 AND a.SITUACAO = 'ATIVO'
                              AND a.CONCILIADO = 0 AND a.DT_MOVIMENTO < @DtSaldoIni THEN 1 ELSE 0 END AS BIT) AS PODE_TRANSITO
        FROM a
        OUTER APPLY (SELECT TOP 1 l.ID_LANCAMENTO, l.TIPO AS LANC_TIPO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA,
                            COUNT(*) OVER () AS QTD
                     FROM FIN.Baixa bx WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
                     WHERE a.ID_MOVIMENTO IS NOT NULL AND bx.ID_MOVIMENTO = a.ID_MOVIMENTO
                     ORDER BY bx.ID_BAIXA) b
        OUTER APPLY (SELECT TOP 1 c.DESCRICAO
                     FROM FIN.Transferencia t WITH (NOLOCK)
                     INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = CASE WHEN t.ID_CONTA_ORIGEM = @IdConta THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END
                     WHERE a.ID_TRANSFERENCIA IS NOT NULL AND t.ID_TRANSFERENCIA = a.ID_TRANSFERENCIA
                     ORDER BY t.ID_TRANSFERENCIA) oc
        WHERE a.SEQ < 2
           OR ((ISNULL(@OcultarEstornados, 0) = 0 OR a.SITUACAO = 'ATIVO')
               AND (@Texto IS NULL OR a.HISTORICO LIKE N'%' + @Texto + N'%' OR a.DOCUMENTO LIKE N'%' + @Texto + N'%'
                    OR ISNULL(b.PESSOA, N'') LIKE N'%' + @Texto + N'%'))
        ORDER BY a.DT_ORDEM, a.SEQ, a.ID_MOVIMENTO;

        DROP TABLE IF EXISTS #L;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o extrato. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Saldo_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Saldo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Saldos por conta numa data (tela Bancos › Extrato e saldos,
                etapa 04g2). Por padrão só as contas ativas marcadas "mostra
                saldo"; @Todas = 1 traz também as outras ativas e
                @IncluirInativas = 1 as desativadas. Saldo pela
                BANCO.fn_BANCO_Conta_Saldo (fonte única), disponível = saldo +
                limite, último movimento, movimentos não conciliados (contas
                que conciliam) e, para os tipos de FIN_CAIXA_FECHAMENTO_TIPOS,
                o último fechamento e se está atrasado (movimento em dia
                ainda não fechado há mais de FIN_CAIXA_FECHAMENTO_ATRASO_DIAS
                dias; 0 = não avisa).
                Permissão: VER em BANCO_EXTRATO ou BANCO_CAIXA (recusa por
                THROW 50001).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (30/11/2026) - Etapa 04i2c: aviso de conta sem conciliar (sugestão
                        aprovada na 04i): DT_PRIMEIRO_SEM_CONCILIAR (linha do
                        extrato pendente ou movimento não conciliado mais
                        antigos, até hoje) e CONCILIACAO_ATRASADA (conta que
                        concilia, há BANCO_CONCILIA_ATRASO_DIAS dias ou mais;
                        0 = não avisa); QTD_EXTRATO_PENDENTES.

    v1.2 (22/12/2026) - R24: cheque em trânsito entra em QTD_NAO_CONCILIADOS (não
                        deixa a conciliação atrasada).

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Saldo_Listar @IdUsuario = 2, @Data = '2026-11-27';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Saldo_Listar]
    @IdUsuario        INT,
    @Data             DATE  = NULL,
    @IdEmpresa        INT   = NULL,
    @Todas            BIT   = 0,
    @IncluirInativas  BIT   = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Saldo_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Tipos       NVARCHAR(400);
    DECLARE @Atraso      INT;
    DECLARE @AtrasoConc  INT;
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_EXTRATO', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os saldos das contas.', 1;

        SET @Data   = ISNULL(@Data, @Hoje);
        SET @Tipos  = N',' + REPLACE(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_CAIXA_FECHAMENTO_TIPOS'), N'')), N' ', N'') + N',';
        SET @Atraso = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS'), 1);
        SET @AtrasoConc = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_ATRASO_DIAS'), 7);

        SET @EtapaAtual = 'Consulta';
        SELECT c.ID_CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA,
               c.DESCRICAO, c.TIPO, ISNULL(b.NOME, N'') AS BANCO, c.AGENCIA, c.NUMERO, c.ORDEM, c.ATIVO, c.MOSTRA_SALDO, c.CONCILIA,
               s.SALDO, s.LIMITE_CREDITO, CAST(s.SALDO + s.LIMITE_CREDITO AS DECIMAL(18,2)) AS DISPONIVEL, s.TEM_SALDO,
               ISNULL(CONVERT(VARCHAR(10), s.DT_SALDO_INICIAL, 23), '') AS DT_SALDO_INICIAL,
               ISNULL(CONVERT(VARCHAR(10), um.DT, 23), '') AS DT_ULTIMO_MOVIMENTO,
               CAST(CASE WHEN c.CONCILIA = 1 THEN ISNULL(nc.QTD, 0) ELSE 0 END AS INT) AS QTD_NAO_CONCILIADOS,
               CAST(CASE WHEN CHARINDEX(N',' + c.TIPO + N',', @Tipos) > 0 THEN 1 ELSE 0 END AS BIT) AS USA_FECHAMENTO,
               ISNULL(CONVERT(VARCHAR(10), f.DT_FECHAMENTO, 23), '') AS DT_ULTIMO_FECHAMENTO,
               CAST(CASE WHEN CHARINDEX(N',' + c.TIPO + N',', @Tipos) > 0 AND @Atraso > 0 AND pf.DT IS NOT NULL
                              AND DATEDIFF(DAY, pf.DT, @Hoje) >= @Atraso THEN 1 ELSE 0 END AS BIT) AS FECHAMENTO_ATRASADO,
               ISNULL(CONVERT(VARCHAR(10), pf.DT, 23), '') AS DT_PRIMEIRO_SEM_FECHAR,
               CAST(CASE WHEN c.CONCILIA = 1 THEN ISNULL(ep.QTD, 0) ELSE 0 END AS INT) AS QTD_EXTRATO_PENDENTES,
               CASE WHEN c.CONCILIA = 1 THEN ISNULL(CONVERT(VARCHAR(10), psc.DT, 23), '') ELSE '' END AS DT_PRIMEIRO_SEM_CONCILIAR,
               CAST(CASE WHEN c.CONCILIA = 1 AND @AtrasoConc > 0 AND psc.DT IS NOT NULL AND DATEDIFF(DAY, psc.DT, @Hoje) >= @AtrasoConc THEN 1 ELSE 0 END AS BIT) AS CONCILIACAO_ATRASADA
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, @Data) s
        OUTER APPLY (SELECT MAX(m.DT_MOVIMENTO) AS DT FROM BANCO.Movimento m WITH (NOLOCK) WHERE m.ID_CONTA = c.ID_CONTA AND m.DT_MOVIMENTO <= @Data) um
        OUTER APPLY (SELECT COUNT(*) AS QTD FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO <= @Data
                       AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR m.EM_TRANSITO = 1)) nc
        OUTER APPLY (SELECT MAX(x.DT_FECHAMENTO) AS DT_FECHAMENTO FROM BANCO.Caixa_Fechamento x WITH (NOLOCK)
                     WHERE x.ID_CONTA = c.ID_CONTA AND x.SITUACAO = 'FECHADO') f
        OUTER APPLY (SELECT MIN(m.DT_MOVIMENTO) AS DT FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.DT_MOVIMENTO < @Hoje
                       AND (f.DT_FECHAMENTO IS NULL OR m.DT_MOVIMENTO > f.DT_FECHAMENTO)
                       AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) pf
        OUTER APPLY (SELECT COUNT(*) AS QTD, MIN(l.DT_LANCAMENTO) AS DT FROM BANCO.Extrato_Linha l WITH (NOLOCK)
                     WHERE l.ID_CONTA = c.ID_CONTA AND l.SITUACAO = 'PENDENTE') ep
        OUTER APPLY (SELECT MIN(x.DT) AS DT
                     FROM (SELECT ep.DT AS DT
                           UNION ALL
                           SELECT MIN(m.DT_MOVIMENTO) FROM BANCO.Movimento m WITH (NOLOCK)
                           WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL'
                             AND m.DT_MOVIMENTO <= @Hoje
                             AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) x) psc
        WHERE c.DT_EXCLUSAO IS NULL
          AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa)
          AND (c.ATIVO = 1 OR ISNULL(@IncluirInativas, 0) = 1)
          AND (c.MOSTRA_SALDO = 1 OR ISNULL(@Todas, 0) = 1 OR ISNULL(@IncluirInativas, 0) = 1)
        ORDER BY ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), c.ORDEM, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os saldos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conta_Saldo_Inicial_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conta_Saldo_Inicial_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Corrige o saldo inicial (valor e data) de uma conta que já tem
                movimento (P49, pedido do Celso de 20/12/2026: a
                responsabilidade e o controle são da administradora).
                O BANCO_Conta_Gravar continua travando; só esta rotina muda.
                Regras: motivo obrigatório; data obrigatória e não futura;
                recusa se houver caixa fechado (BANCO.Caixa_Fechamento) ou mês
                fechado (FIN.Mes_Fechado) a partir da MENOR das duas datas (a
                de hoje e a nova): dali em diante o saldo já foi conferido.
                Movimento anterior à data do saldo inicial é só histórico
                (fn_BANCO_Conta_Saldo): mudar a data põe ou tira movimento da
                conta do saldo, e a prévia mostra quantos.
                @SomenteConferir = 1: prévia (não pede motivo e não grava).
                Trilha: SIS.Auditoria (trigger da BANCO.Conta, antes/depois) e
                SIS.Aviso_Confirmado (motivo). E-mail ao grupo
                BANCO_SALDO_INICIAL_AVISO_GRUPO depois de gravar; falha no
                e-mail não desfaz a correção (regra 18). No LOCAL e no ambiente
                de teste o SIS_Email_Enfileirar desvia para o e-mail de teste.
                Permissão: SALDO_INICIAL em BANCO_CONTA.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SALDO_ANTES, DATA_ANTES,
                SALDO_DEPOIS, DATA_DEPOIS, HOJE_ANTES, HOJE_DEPOIS (saldo de
                hoje), QTD_ENTRAM e QTD_SAEM (movimentos).

  Changelog:
    v1.0 (21/12/2026) - Criação (P49).
    v1.1 (22/12/2026) - R24: a prévia conta o cheque em trânsito.

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @IdUsuario = 2, @IdConta = 1, @SaldoInicial = 100.00, @DtSaldoInicial = '2026-12-21', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conta_Saldo_Inicial_Gravar]
    @IdUsuario        INT,
    @IdConta          INT,
    @SaldoInicial     DECIMAL(18,2)  = NULL,
    @DtSaldoInicial   DATE           = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conta_Saldo_Inicial_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @IdEmpresa   INT;
    DECLARE @Conta       NVARCHAR(60);
    DECLARE @Empresa     NVARCHAR(200);
    DECLARE @SaldoAntes  DECIMAL(18,2);
    DECLARE @DataAntes   DATE;
    DECLARE @HojeAntes   DECIMAL(18,2) = 0;
    DECLARE @HojeDepois  DECIMAL(18,2) = 0;
    DECLARE @QtdEntram   INT = 0;
    DECLARE @QtdSaem     INT = 0;
    DECLARE @Desde       DATE;
    DECLARE @CaixaAte    DATE;
    DECLARE @MesFechado  DATE;
    DECLARE @Linhas      INT = 0;
    DECLARE @Gravou      BIT = 0;
    DECLARE @Resumo      NVARCHAR(400);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @IdEmail BIGINT;

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        SELECT @IdEmpresa = c.ID_EMPRESA, @Conta = c.DESCRICAO, @SaldoAntes = c.SALDO_INICIAL, @DataAntes = c.DT_SALDO_INICIAL,
               @Empresa = ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)
        FROM BANCO.Conta c
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE c.ID_CONTA = @IdConta;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'SALDO_INICIAL') = 0
            SET @Recusa = N'Você não tem permissão para corrigir o saldo inicial das contas.';
        IF @Recusa = N'' AND @IdEmpresa IS NULL
            SET @Recusa = N'Conta não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Na_Lixeira(N'BANCO.Conta', @IdConta) = 1
            SET @Recusa = N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @SaldoInicial IS NULL
            SET @Recusa = N'Informe o saldo inicial (zero, se a conta começou zerada).';
        IF @Recusa = N'' AND @DtSaldoInicial IS NULL
            SET @Recusa = N'Informe a data do saldo inicial.';
        IF @Recusa = N'' AND @DtSaldoInicial < '19000101'
            SET @Recusa = N'Data do saldo inicial inválida.';
        IF @Recusa = N'' AND @DtSaldoInicial > @Hoje
            SET @Recusa = N'A data do saldo inicial não pode ser futura.';
        IF @Recusa = N'' AND @SaldoInicial = @SaldoAntes AND @DtSaldoInicial = @DataAntes
            SET @Recusa = N'O saldo inicial e a data já são estes: nada a corrigir.';

        IF @Recusa = N''
        BEGIN
            -- sem data hoje = todo o movimento conta: a mudança alcança o começo de tudo
            SET @Desde = CASE WHEN @DataAntes IS NULL THEN '19000101' WHEN @DataAntes < @DtSaldoInicial THEN @DataAntes ELSE @DtSaldoInicial END;

            SELECT @CaixaAte = MAX(f.DT_FECHAMENTO)
            FROM BANCO.Caixa_Fechamento f
            WHERE f.ID_CONTA = @IdConta AND f.SITUACAO = 'FECHADO' AND f.DT_FECHAMENTO >= @Desde;

            SELECT @MesFechado = MAX(f.MES)
            FROM FIN.Mes_Fechado f
            WHERE f.ID_EMPRESA = @IdEmpresa AND f.FECHADO = 1 AND EOMONTH(f.MES) >= @Desde;

            IF @CaixaAte IS NOT NULL
                SET @Recusa = N'O caixa desta conta está fechado até ' + CONVERT(NVARCHAR(10), @CaixaAte, 103)
                            + N': reabra o fechamento (Bancos › Fechamento de caixa) antes de corrigir o saldo inicial.';
            ELSE IF @MesFechado IS NOT NULL
                SET @Recusa = N'O mês ' + RIGHT(CONVERT(NVARCHAR(10), @MesFechado, 103), 7)
                            + N' está fechado nesta empresa: reabra o mês antes de corrigir o saldo inicial.';
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo da correção (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Prévia';
            SELECT @HojeAntes = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@IdConta, @Hoje) s;

            SELECT @HojeDepois = @SaldoInicial + ISNULL(SUM(CASE WHEN (m.DT_MOVIMENTO >= @DtSaldoInicial OR m.EM_TRANSITO = 1) AND m.DT_MOVIMENTO <= @Hoje THEN m.VALOR ELSE 0 END), 0),
                   @QtdEntram  = ISNULL(SUM(CASE WHEN m.DT_MOVIMENTO >= @DtSaldoInicial AND m.DT_MOVIMENTO < @DataAntes AND m.EM_TRANSITO = 0 THEN 1 ELSE 0 END), 0),
                   @QtdSaem    = ISNULL(SUM(CASE WHEN m.DT_MOVIMENTO < @DtSaldoInicial AND (@DataAntes IS NULL OR m.DT_MOVIMENTO >= @DataAntes) AND m.EM_TRANSITO = 0 THEN 1 ELSE 0 END), 0)
            FROM BANCO.Movimento m
            WHERE m.ID_CONTA = @IdConta;
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Resumo  = N'Saldo inicial de ' + FORMAT(@SaldoAntes, 'N2', 'pt-BR') + N' em ' + ISNULL(CONVERT(NVARCHAR(10), @DataAntes, 103), N'(sem data)')
                         + N' para ' + FORMAT(@SaldoInicial, 'N2', 'pt-BR') + N' em ' + CONVERT(NVARCHAR(10), @DtSaldoInicial, 103) + N'.';

            BEGIN TRANSACTION;

            -- só grava se ninguém mudou o saldo inicial entre a leitura e agora
            UPDATE c
               SET c.SALDO_INICIAL = @SaldoInicial, c.DT_SALDO_INICIAL = @DtSaldoInicial,
                   c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Conta c WITH (UPDLOCK, HOLDLOCK)
            WHERE c.ID_CONTA = @IdConta
              AND c.SALDO_INICIAL = @SaldoAntes
              AND ISNULL(c.DT_SALDO_INICIAL, '19000101') = ISNULL(@DataAntes, '19000101');
            SET @Linhas = @@ROWCOUNT;

            IF @Linhas = 1
            BEGIN
                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'BANCO.Conta', @IdConta, 'SALDO_INICIAL', 'MOTIVO', @Resumo, @Motivo, @IdUsuario, @Usuario);
                COMMIT TRANSACTION;
                SET @Gravou = 1;
            END
            ELSE
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Recusa = N'O saldo inicial desta conta acabou de ser mudado por outra pessoa. Abra a ficha de novo.';
            END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SET @Gravou = 0;
        SET @Recusa = N'Não foi possível corrigir o saldo inicial. O erro foi registrado para análise.';
    END CATCH;

    -- Aviso por e-mail (bloco independente: a correção já está gravada)
    IF @Gravou = 1
    BEGIN
        BEGIN TRY
            SET @EtapaAtual = 'Aviso';
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('BANCO_SALDO_INICIAL_AVISO_GRUPO'), N''))));
            IF @Grupo <> ''
            BEGIN
                SET @Para = SIS.fn_SIS_Emails_Do_Grupo(@Grupo);
                IF ISNULL(@Para, N'') = N''
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de saldo inicial corrigido não enviado: o grupo de e-mail do parâmetro BANCO_SALDO_INICIAL_AVISO_GRUPO está sem destinatário.', 0, SYSDATETIME());
                ELSE
                BEGIN
                    SET @Texto = N'<p>O saldo inicial da conta <b>' + SIS.fn_SIS_Texto_HTML(@Conta) + N'</b> (' + SIS.fn_SIS_Texto_HTML(@Empresa) + N') foi corrigido.</p>'
                               + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th></th><th>Antes</th><th>Depois</th></tr>'
                               + N'<tr><td>Saldo inicial</td><td align="right">' + FORMAT(@SaldoAntes, 'N2', 'pt-BR') + N'</td><td align="right">' + FORMAT(@SaldoInicial, 'N2', 'pt-BR') + N'</td></tr>'
                               + N'<tr><td>Data</td><td align="right">' + ISNULL(CONVERT(NVARCHAR(10), @DataAntes, 103), N'(sem data)') + N'</td><td align="right">' + CONVERT(NVARCHAR(10), @DtSaldoInicial, 103) + N'</td></tr>'
                               + N'<tr><td>Saldo de hoje</td><td align="right">' + FORMAT(@HojeAntes, 'N2', 'pt-BR') + N'</td><td align="right">' + FORMAT(@HojeDepois, 'N2', 'pt-BR') + N'</td></tr></table>'
                               + N'<p>Motivo: ' + SIS.fn_SIS_Texto_HTML(@Motivo) + N'<br>Quem corrigiu: ' + SIS.fn_SIS_Texto_HTML(@Usuario) + N'</p>'
                               + N'<p>Para conferir: <b>Bancos › Contas bancárias</b>, aba Histórico da conta.</p>';
                    SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Saldo inicial de conta corrigido', 'INFO', @Texto, @NomeProc, @Grupo, 0);
                    SET @Assunto = LEFT(ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ') + N' - Saldo inicial corrigido: ' + @Conta + N' (' + @Empresa + N')', 400);
                    EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SALDO_INICIAL',
                         @Origem = @NomeProc, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
                END;
            END;
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> -1
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END CATCH;
    END;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Gravou = 1 THEN N'Saldo inicial corrigido.' ELSE N'Prévia da correção.' END AS NVARCHAR(400)) AS MENSAGEM,
           @IdConta AS ID,
           CAST(ISNULL(@SaldoAntes, 0) AS DECIMAL(18,2)) AS SALDO_ANTES, ISNULL(CONVERT(VARCHAR(10), @DataAntes, 23), '') AS DATA_ANTES,
           CAST(ISNULL(@SaldoInicial, 0) AS DECIMAL(18,2)) AS SALDO_DEPOIS, ISNULL(CONVERT(VARCHAR(10), @DtSaldoInicial, 23), '') AS DATA_DEPOIS,
           CAST(ISNULL(@HojeAntes, 0) AS DECIMAL(18,2)) AS HOJE_ANTES, CAST(ISNULL(@HojeDepois, 0) AS DECIMAL(18,2)) AS HOJE_DEPOIS,
           ISNULL(@QtdEntram, 0) AS QTD_ENTRAM, ISNULL(@QtdSaem, 0) AS QTD_SAEM;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Movimentos_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Movimentos do sistema da conta no período, lado direito da tela
                Bancos › Conciliação (etapa 04i2c): por padrão só os ainda não
                conciliados (@SoNaoConciliados = 1), ativos, sem o saldo
                inicial e não anteriores a ele. Origem como no extrato
                (lançamento e parceiro da baixa, quantidade de baixas do lote,
                outra conta da transferência) e quantas linhas do extrato
                servem para cada um (QTD_LINHAS_CANDIDATAS).
                @Procurar: histórico, documento, parceiro ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (22/12/2026) - R24: cheque em trânsito ainda não conciliado aparece
                        sempre, mesmo emitido antes do período; EM_TRANSITO.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Movimentos_Listar @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
    @IdUsuario         INT,
    @IdConta           INT,
    @De                DATE          = NULL,
    @Ate               DATE          = NULL,
    @SoNaoConciliados  BIT           = 1,
    @Procurar          NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Movimentos_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #MC (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, QTD INT NOT NULL);
        INSERT INTO #MC (ID_MOVIMENTO, QTD)
        SELECT c.ID_MOVIMENTO, COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c GROUP BY c.ID_MOVIMENTO;

        SELECT m.ID_MOVIMENTO, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS DT_MOVIMENTO, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO,
               m.SITUACAO, m.CONCILIADO, m.ID_EXTRATO_LINHA, m.ID_TRANSFERENCIA, m.ID_LOTE,
               ISNULL(o.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(o.LANC_TIPO, '') AS LANCAMENTO_TIPO, ISNULL(o.PESSOA, N'') AS PESSOA,
               ISNULL(o.QTD, 0) AS QTD_BAIXAS, ISNULL(oc.DESCRICAO, N'') AS OUTRA_CONTA,
               ISNULL(mc.QTD, 0) AS QTD_LINHAS_CANDIDATAS,
               CAST(CASE WHEN m.EM_TRANSITO = 1 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS EM_TRANSITO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        LEFT  JOIN #MC mc ON mc.ID_MOVIMENTO = m.ID_MOVIMENTO
        OUTER APPLY (SELECT TOP 1 l.ID_LANCAMENTO, l.TIPO AS LANC_TIPO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA,
                            COUNT(*) OVER () AS QTD
                     FROM FIN.Baixa bx WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
                     WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO
                     ORDER BY bx.ID_BAIXA) o
        OUTER APPLY (SELECT TOP 1 k.DESCRICAO
                     FROM FIN.Transferencia t WITH (NOLOCK)
                     INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = CASE WHEN t.ID_CONTA_ORIGEM = @IdConta THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END
                     WHERE m.ID_TRANSFERENCIA IS NOT NULL AND t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA) oc
        WHERE m.ID_CONTA = @IdConta
          AND (m.DT_MOVIMENTO BETWEEN @De AND @Ate OR (m.EM_TRANSITO = 1 AND m.CONCILIADO = 0 AND m.DT_MOVIMENTO <= @Ate))
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR m.EM_TRANSITO = 1)
          AND (ISNULL(@SoNaoConciliados, 1) = 0 OR (m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO'))
          AND (@Procurar IS NULL OR m.HISTORICO LIKE N'%' + @Procurar + N'%' OR m.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR o.PESSOA LIKE N'%' + @Procurar + N'%' OR (@ProcValor IS NOT NULL AND ABS(m.VALOR) = ABS(@ProcValor)))
        ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO;

        DROP TABLE IF EXISTS #MC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Confirmar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Conciliação manual de uma linha do extrato com um ou mais
                movimentos do sistema (etapa 04i2b, aprovado em 30/11/2026):
                ex.: um depósito do banco = vários cheques recebidos.
                @Movimentos: IDs separados por vírgula. Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO); movimento
                            de outra conta (OUTRA_CONTA), estornado
                            (ESTORNADO), já conciliado (JA_CONCILIADO),
                            saldo inicial ou anterior ao saldo inicial da
                            conta (ANTES_SALDO_INICIAL); soma dos movimentos
                            diferente do valor da linha (SOMA_DIFERENTE);
                  AVISO     movimento com data além da tolerância
                            (DATA_DISTANTE, parâmetro
                            BANCO_CONCILIA_DIAS_TOLERANCIA).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Linha). Uma conciliação por conta de cada vez
                (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), QTD_MOVIMENTOS,
                SOMA, VALOR_LINHA, PENDENTE, AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R05 parte 2 (Renata, M6): @LinhasExtras, outras linhas
                        pendentes do extrato da mesma conta conciliadas junto
                        (várias linhas = um ou mais movimentos; ex.: lote
                        antigo com uma saída só pelo total). A soma das
                        linhas tem que bater com a dos movimentos; as linhas
                        extras ficam CONCILIADA com ID_LINHA_PRINCIPAL.
                        BLOQUEIO LINHA_EXTRA (inexistente, de outra conta ou
                        não pendente). VALOR_LINHA devolvido = soma das linhas.

    v1.3 (22/12/2026) - R24: cheque em trânsito concilia mesmo anterior ao saldo
                        inicial, sem o aviso DATA_DISTANTE.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Confirmar]
    @IdUsuario          INT,
    @IdExtratoLinha     BIGINT,
    @Movimentos         NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0,
    @LinhasExtras       NVARCHAR(MAX)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Confirmar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @DtLinha     DATE;
    DECLARE @ValorLinha  DECIMAL(18,2);
    DECLARE @Soma        DECIMAL(18,2) = 0;
    DECLARE @Qtd         INT = 0;
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #CM (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #EL (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
    DECLARE @QtdExtras INT = 0;
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR
        FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';

        IF @Mensagem = N''
            INSERT INTO #CM (ID_MOVIMENTO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
            FROM STRING_SPLIT(ISNULL(@Movimentos, N''), N',') s
            WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM #CM)
            SET @Mensagem = N'Escolha pelo menos um movimento do sistema.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #CM c WHERE NOT EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = c.ID_MOVIMENTO))
            SET @Mensagem = N'Movimento do sistema não encontrado.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(m.VALOR), 0)
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO;

        -- R05 parte 2: outras linhas do extrato conciliadas junto
        INSERT INTO #EL (ID_EXTRATO_LINHA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@LinhasExtras, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL
          AND TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0
          AND TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) <> @IdExtratoLinha;
        SET @QtdExtras = (SELECT COUNT(*) FROM #EL);
        IF @QtdExtras > 0
        BEGIN
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
            SELECT TOP 1 'LINHA_EXTRA', 'BLOQUEIO',
                   CASE WHEN l.ID_EXTRATO_LINHA IS NULL THEN N'Linha do extrato escolhida para juntar não encontrada.'
                        WHEN l.ID_CONTA <> @IdConta THEN N'Há linha de outra conta na escolha para juntar.'
                        ELSE N'Há linha escolhida para juntar que não está pendente (' + LOWER(l.SITUACAO) + N').' END, e.ID_EXTRATO_LINHA
            FROM #EL e LEFT JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA
            WHERE l.ID_EXTRATO_LINHA IS NULL OR l.ID_CONTA <> @IdConta OR l.SITUACAO <> 'PENDENTE';
            SELECT @ValorLinha = @ValorLinha + ISNULL(SUM(l.VALOR), 0)
            FROM #EL e INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA;
        END;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'OUTRA_CONTA', 'BLOQUEIO', N'Há movimento de outra conta na escolha.', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.ID_CONTA <> @IdConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ESTORNADO', 'BLOQUEIO', N'Há movimento estornado na escolha (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.SITUACAO <> 'ATIVO';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'JA_CONCILIADO', 'BLOQUEIO', N'Há movimento que já foi conciliado com outra linha do extrato (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Há movimento de saldo inicial ou anterior ao saldo inicial da conta (só histórico).', m.ID_MOVIMENTO
        FROM #CM c
        INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        INNER JOIN BANCO.Conta k ON k.ID_CONTA = m.ID_CONTA
        WHERE m.TIPO = 'SALDO_INICIAL' OR (m.DT_MOVIMENTO < k.DT_SALDO_INICIAL AND m.EM_TRANSITO = 0);

        IF @Soma <> @ValorLinha
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'A soma dos movimentos escolhidos (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor '
                    + CASE WHEN @QtdExtras > 0 THEN N'das linhas do extrato escolhidas (' ELSE N'da linha do extrato (' END
                    + FORMAT(@ValorLinha, 'N2', 'pt-BR') + N'). Diferença: ' + FORMAT(@ValorLinha - @Soma, 'N2', 'pt-BR') + N'.');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
        SELECT TOP 1 'DATA_DISTANTE', 'AVISO',
               N'Há movimento com ' + CONVERT(NVARCHAR(10), MAX(ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO))) OVER ()) + N' dias de diferença da data do extrato (tolerância: '
               + CONVERT(NVARCHAR(10), @Tolerancia) + N' dias). Confira se é o mesmo lançamento.'
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        WHERE ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO)) > @Tolerancia
          AND NOT (m.EM_TRANSITO = 1 AND @DtLinha >= m.DT_MOVIMENTO);

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de conciliar.' ELSE N'Pronto para conciliar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada manualmente com ' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' movimento' ELSE N' movimentos' END
                       + CASE WHEN @QtdExtras > 0 THEN N', junto com mais ' + CONVERT(NVARCHAR(10), @QtdExtras) + CASE WHEN @QtdExtras = 1 THEN N' linha do extrato.' ELSE N' linhas do extrato.' END ELSE N'.' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        IF @QtdExtras > 0
        BEGIN
            UPDATE l
            SET l.SITUACAO = 'CONCILIADA', l.ID_LINHA_PRINCIPAL = @IdExtratoLinha,
                l.MOTIVO = N'Conciliada junto com a linha de ' + CONVERT(NVARCHAR(10), @DtLinha, 103) + N' (' + FORMAT(p.VALOR, 'N2', 'pt-BR') + N'): '
                           + LEFT(p.HISTORICO, 200) + N'.',
                l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Extrato_Linha l
            INNER JOIN #EL e ON e.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
            CROSS JOIN (SELECT VALOR, HISTORICO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @IdExtratoLinha) p
            WHERE l.SITUACAO = 'PENDENTE' AND l.ID_CONTA = @IdConta;
            IF @@ROWCOUNT <> @QtdExtras
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Mensagem = N'Alguma linha do extrato acabou de ser alterada por outra pessoa. Atualize a tela.';
                GOTO Fim;
            END;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        INNER JOIN #CM c ON c.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.ID_CONTA = @IdConta;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Algum movimento acabou de ser alterado por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'AVISO';

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @QtdExtras > 0 THEN CONVERT(NVARCHAR(10), @QtdExtras + 1) + N' linhas conciliadas juntas.' ELSE N'Linha conciliada.' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@Qtd AS INT) AS QTD_MOVIMENTOS, CAST(@Soma AS DECIMAL(18,2)) AS SOMA, CAST(@ValorLinha AS DECIMAL(18,2)) AS VALOR_LINHA,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #EL; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #EL; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(0 AS INT) AS QTD_MOVIMENTOS, CAST(NULL AS DECIMAL(18,2)) AS SOMA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_LINHA, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Cabeçalho da tela Bancos › Conciliação (etapa 04i2c): contadores
                das linhas do extrato no período (pendentes, com sugestão, sem
                par, conciliadas, ignoradas), sugestões de alta confiança
                aceitáveis, devoluções em par, movimentos do sistema sem
                conciliar no período, último arquivo importado (saldo do
                banco × saldo do sistema na mesma data), primeiro item sem
                conciliar e se a conta está atrasada (parâmetro
                BANCO_CONCILIA_ATRASO_DIAS; 0 = não avisa), parâmetros e
                permissões da tela.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (22/12/2026) - R24: cheque em trânsito entra nos movimentos sem conciliar,
                        mas não deixa a conta atrasada (esperar é normal).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Resumo @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Resumo]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE = NULL,
    @Ate        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Resumo]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @Atraso INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_ATRASO_DIAS'), 7);

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #RC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL,
                          PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #RC (ID_EXTRATO_LINHA, ID_MOVIMENTO, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.CONFIANCA FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        SELECT c.ID_CONTA, c.DESCRICAO, c.CONCILIA, ISNULL(b.NOME, N'') AS BANCO, c.AGENCIA, c.NUMERO, c.NUMERO_DV,
               ISNULL(CONVERT(VARCHAR(10), c.DT_SALDO_INICIAL, 23), '') AS DT_SALDO_INICIAL,
               CONVERT(VARCHAR(10), @De, 23) AS DE, CONVERT(VARCHAR(10), @Ate, 23) AS ATE,
               ISNULL(q.QTD_PENDENTES, 0) AS QTD_PENDENTES, ISNULL(q.QTD_SUGESTAO, 0) AS QTD_SUGESTAO, ISNULL(q.QTD_SEM_PAR, 0) AS QTD_SEM_PAR,
               ISNULL(q.QTD_CONCILIADAS, 0) AS QTD_CONCILIADAS, ISNULL(q.QTD_IGNORADAS, 0) AS QTD_IGNORADAS,
               ISNULL(q.TOTAL_PENDENTE, 0) AS TOTAL_PENDENTE,
               ISNULL(al.QTD, 0) AS QTD_ALTAS,
               (SELECT COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia)) AS QTD_DEVOLUCOES,
               ISNULL(mv.QTD, 0) AS QTD_MOV_SEM_CONCILIAR, ISNULL(mv.TOTAL, 0) AS TOTAL_MOV_SEM_CONCILIAR,
               ISNULL(ua.ID_EXTRATO_ARQUIVO, 0) AS ID_ULTIMO_ARQUIVO, ISNULL(ua.NOME_ARQUIVO, N'') AS ULTIMO_ARQUIVO,
               ISNULL(CONVERT(VARCHAR(19), ua.DT_CRIACAO, 120), '') AS DT_ULTIMA_IMPORTACAO, ISNULL(ua.USUARIO_CRIACAO, N'') AS USUARIO_ULTIMA_IMPORTACAO,
               ISNULL(CONVERT(VARCHAR(10), ua.DT_FIM, 23), '') AS ULTIMO_ARQUIVO_ATE,
               ua.SALDO_FINAL AS SALDO_BANCO, ISNULL(CONVERT(VARCHAR(10), ua.DT_SALDO_FINAL, 23), '') AS DT_SALDO_BANCO,
               sb.SALDO_SISTEMA, CAST(ua.SALDO_FINAL - sb.SALDO_SISTEMA AS DECIMAL(18,2)) AS DIFERENCA_SALDO,
               ISNULL(CONVERT(VARCHAR(10), ps.DT, 23), '') AS DT_PRIMEIRO_SEM_CONCILIAR,
               CAST(CASE WHEN c.CONCILIA = 1 AND @Atraso > 0 AND ps.DT IS NOT NULL AND DATEDIFF(DAY, ps.DT, @Hoje) >= @Atraso THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
               @Atraso AS ATRASO_DIAS, @Tolerancia AS TOLERANCIA_DIAS,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS AUTOMATICA,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') AS PODE_IMPORTAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR')  AS PODE_ALTERAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'INCLUIR')  AS PODE_INCLUIR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'EXPORTAR') AS PODE_EXPORTAR
        FROM BANCO.Conta c WITH (NOLOCK)
        LEFT JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        OUTER APPLY (SELECT SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END) AS QTD_PENDENTES,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NOT NULL THEN 1 ELSE 0 END) AS QTD_SUGESTAO,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NULL THEN 1 ELSE 0 END) AS QTD_SEM_PAR,
                            SUM(CASE WHEN l.SITUACAO = 'CONCILIADA' THEN 1 ELSE 0 END) AS QTD_CONCILIADAS,
                            SUM(CASE WHEN l.SITUACAO = 'IGNORADA' THEN 1 ELSE 0 END) AS QTD_IGNORADAS,
                            CAST(SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS TOTAL_PENDENTE
                     FROM BANCO.Extrato_Linha l WITH (NOLOCK)
                     LEFT JOIN (SELECT DISTINCT x.ID_EXTRATO_LINHA FROM #RC x) r ON r.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                     WHERE l.ID_CONTA = c.ID_CONTA AND l.DT_LANCAMENTO BETWEEN @De AND @Ate) q
        OUTER APPLY (SELECT COUNT(*) AS QTD
                     FROM (SELECT a.ID_EXTRATO_LINHA, a.ID_MOVIMENTO FROM #RC a WHERE a.CONFIANCA = 'ALTA') a
                     WHERE NOT EXISTS (SELECT 1 FROM #RC x WHERE x.CONFIANCA = 'ALTA' AND x.ID_EXTRATO_LINHA = a.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> a.ID_MOVIMENTO)
                       AND NOT EXISTS (SELECT 1 FROM #RC y WHERE y.CONFIANCA = 'ALTA' AND y.ID_MOVIMENTO = a.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> a.ID_EXTRATO_LINHA)) al
        OUTER APPLY (SELECT COUNT(*) AS QTD, CAST(SUM(m.VALOR) AS DECIMAL(18,2)) AS TOTAL
                     FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL'
                       AND (   (m.DT_MOVIMENTO BETWEEN @De AND @Ate AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL))
                            OR (m.EM_TRANSITO = 1 AND m.DT_MOVIMENTO <= @Ate))) mv
        OUTER APPLY (SELECT TOP 1 a.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO, a.DT_CRIACAO, a.USUARIO_CRIACAO, a.DT_FIM, a.SALDO_FINAL, a.DT_SALDO_FINAL
                     FROM BANCO.Extrato_Arquivo a WITH (NOLOCK) WHERE a.ID_CONTA = c.ID_CONTA
                     ORDER BY ISNULL(a.DT_FIM, '19000101') DESC, a.ID_EXTRATO_ARQUIVO DESC) ua
        OUTER APPLY (SELECT CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END AS SALDO_SISTEMA
                     FROM BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, ua.DT_SALDO_FINAL) s WHERE ua.DT_SALDO_FINAL IS NOT NULL) sb
        OUTER APPLY (SELECT MIN(x.DT) AS DT
                     FROM (SELECT MIN(l.DT_LANCAMENTO) AS DT FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_CONTA = c.ID_CONTA AND l.SITUACAO = 'PENDENTE'
                           UNION ALL
                           SELECT MIN(m.DT_MOVIMENTO) FROM BANCO.Movimento m WITH (NOLOCK)
                           WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL' AND m.DT_MOVIMENTO <= @Hoje
                             AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) x) ps
        WHERE c.ID_CONTA = @IdConta;

        DROP TABLE IF EXISTS #RC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Estornar.sql
-- =============================================================================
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
    @SomenteConferir  BIT            = 0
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

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @DtEstorno = ISNULL(@DtEstorno, CONVERT(DATE, SYSDATETIME()));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;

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

        IF @Qtd > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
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

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.EM_TRANSITO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
            VALUES (s.ID_CONTA, @DtEstorno, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'), s.EM_TRANSITO)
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

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Transferencia_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Transferencia_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Estorna uma transferência (etapa 04g2). Nada é apagado: os
                dois movimentos ganham um movimento inverso na data do estorno
                (lote ESTORNO_TRANSFERENCIA); originais e inversos ficam
                ESTORNADO (o saldo soma os quatro e zera) e a transferência
                fica ESTORNADA com data, motivo e quem estornou.
                @DtEstorno (padrão hoje): nas duas contas valem a trava de
                datas (motivo com LANCAR_RETROATIVO), o caixa fechado e o mês
                fechado da empresa. Movimento já conciliado bloqueia (desfazer
                a conciliação antes). Motivo obrigatório.
                @SomenteConferir = 1: prévia, sem gravar.
                Permissão: ESTORNAR em BANCO_TRANSFERENCIA.
                Devolve SUCESSO, MENSAGEM, ID, VALOR, PENDENTE, AVISOS.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (22/12/2026) - R24: o inverso herda a marca de cheque em trânsito.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = 2, @IdTransferencia = 1, @Motivo = N'Conta errada', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Transferencia_Estornar]
    @IdUsuario        INT,
    @IdTransferencia  BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Transferencia_Estornar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @Valor       DECIMAL(18,2);
    DECLARE @IdLote      BIGINT;
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Linhas      INT;

    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_CONTA INT NOT NULL, ID_EMPRESA INT NOT NULL, DESCRICAO NVARCHAR(60) NOT NULL, CONCILIADO BIT NOT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @DtEstorno = ISNULL(@DtEstorno, CONVERT(DATE, SYSDATETIME()));

        SELECT @Situacao = t.SITUACAO, @Valor = t.VALOR FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar transferências.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Transferência não encontrada.';
        IF @Recusa = N'' AND @Situacao = 'ESTORNADA'
            SET @Recusa = N'Esta transferência já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa = N''
            INSERT INTO #M (ID_MOVIMENTO, ID_CONTA, ID_EMPRESA, DESCRICAO, CONCILIADO)
            SELECT m.ID_MOVIMENTO, m.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, m.CONCILIADO
            FROM BANCO.Movimento m
            INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA
            WHERE m.ID_TRANSFERENCIA = @IdTransferencia AND m.SITUACAO = 'ATIVO';

        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM #M)
            SET @Recusa = N'A transferência não tem movimentos ativos para estornar.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Regras na data do estorno, nas duas contas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CONCILIADO', 'BLOQUEIO', N'O movimento na conta ' + m.DESCRICAO + N' já foi conciliado com o extrato do banco: desfaça a conciliação antes de estornar.',
               m.ID_CONTA, ''
        FROM #M m WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno), m.ID_CONTA, 'dtEstorno'
        FROM #M m WHERE BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno) <> N'';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(f.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(f.MES))
               + N' está fechado na empresa da conta ' + m.DESCRICAO + N'.', m.ID_CONTA, 'dtEstorno'
        FROM #M m
        INNER JOIN FIN.Mes_Fechado f ON f.ID_EMPRESA = m.ID_EMPRESA AND f.FECHADO = 1
                                    AND f.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1);

        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_ESTORNO',
                    CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), N'de pagamento', N'do estorno'), 'dtEstorno');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
                   CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        BEGIN TRANSACTION;

        -- concorrência: alguém estornou no meio
        UPDATE t
           SET t.SITUACAO = 'ESTORNADA', t.DT_ESTORNO = @DtEstorno, t.MOTIVO_ESTORNO = @Motivo, t.USUARIO_ESTORNO = @Usuario,
               t.DT_HORA_ESTORNO = SYSDATETIME(), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Transferencia t WITH (UPDLOCK, HOLDLOCK)
        WHERE t.ID_TRANSFERENCIA = @IdTransferencia AND t.SITUACAO = 'ATIVA';
        SET @Linhas = @@ROWCOUNT;

        IF @Linhas = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A transferência foi estornada por outra pessoa. Abra a lista de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdTransferencia AS ID, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_TRANSFERENCIA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Transferencia', @IdReferencia = @IdTransferencia, @IdLote = @IdLote OUTPUT;

        UPDATE t SET t.ID_LOTE_ESTORNO = @IdLote FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_TRANSFERENCIA, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
        SELECT m.ID_CONTA, @DtEstorno, -m.VALOR, m.TIPO, LEFT(N'Estorno: ' + m.HISTORICO, 200), m.DOCUMENTO, m.ID_TRANSFERENCIA, 'ESTORNADO', @IdLote, @Usuario, m.EM_TRANSITO
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Transferencia', @IdTransferencia, 'ESTORNO', 'MOTIVO', N'Transferência estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.',
               @Motivo, NULL, @IdUsuario, @Usuario
        UNION ALL
        SELECT N'FIN.Transferencia', @IdTransferencia, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Transferência estornada.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdTransferencia AS ID, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do FIN e do BANCO (03c)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de negócio da 03c. Não
                entram: Arquivo_Morto (só consulta, carga da migração) e as linhas
                do extrato (vêm do arquivo do banco). CAD.Empresa é regerada por
                causa da coluna nova PASTA_OFX.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): FIN.Pendencia_Tipo e
                        FIN.Lancamento_Pendencia.
    v1.2 (26/11/2026) - Etapa 04g: BANCO.Caixa_Fechamento.
    v1.3 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao.
    v1.4 (05/12/2026) - P02a: FIN.Ocorrencia (o controle da geração,
                        ULTIMA_COMPETENCIA e QTD_GERADAS, fica no registro da
                        própria geração).
    v1.5 (06/12/2026) - P33a1: FIN.Parcela_Reajuste.
    v1.6 (06/12/2026) - P33a2: FIN.Reajuste (os itens não mudam depois de gravados).
    v1.7 (06/12/2026) - P33b1: FIN.Livro_Abertura. P33b2: FIN.Livro_Entrega.
    v1.8 (22/12/2026) - P29a: FIN.Recibo (os itens não mudam depois de gravados).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Historico_Padrao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Mes_Fechado',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Transferencia',    @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Movimento',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Baixa',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Pendencia_Tipo',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento_Pendencia', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Caixa_Fechamento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Regra_Classificacao', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Ocorrencia', @Criar = 1, @CamposIgnorados = N'ULTIMA_COMPETENCIA,QTD_GERADAS';
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela_Reajuste', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Abertura', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Entrega', @Criar = 1, @CamposIgnorados = N'DT_AVISO_DESATUALIZADA';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Recibo', @Criar = 1;
GO

PRINT N'Pacote r24 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
