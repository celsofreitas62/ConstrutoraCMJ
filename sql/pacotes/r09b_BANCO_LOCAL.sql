/*******************************************************************************
  Pacote      : R09b - regra de classificacao do tipo transferencia (Regra_Classificacao v1.1, Regra_Escolher/Gravar/Listar, Lancar_Obter, Lancar, Listar, Transferir v1.1, Regras_Aplicar v1.2); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote r09a ja rodado (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql, 04i4_Homologacao_Lancar_Regras.sql e 04i2_Homologacao_Conciliacao.sql.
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
-- Arquivo: sql/objetos/BANCO/BANCO.Regra_Classificacao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Regra_Classificacao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação das linhas do extrato (etapa 04i4b,
                sugestão aprovada pelo Celso em 30/11/2026 e detalhe em
                02/12/2026): histórico do extrato -> parceiro, centro de custo,
                conta do plano (e histórico e forma, opcionais).
                SINAL: D débito, C crédito. CONDICAO: IGUAL (texto-chave
                inteiro, BANCO.fn_BANCO_Texto_Chave) ou CONTEM (trecho do
                texto-chave). ID_CONTA NULL = vale para todas as contas.
                ORIGEM: APRENDIDA (gravada ao lançar pela linha) ou MANUAL
                (criada ou alterada na aba Regras). HISTORICO vazio = usa o
                do extrato. LANCAR_AUTOMATICO = lança sozinho na importação
                (só com o parâmetro BANCO_REGRA_LANCAR_AUTOMATICO = S e sem
                aviso). DT_EXCLUSAO preenchida = excluída (não volta).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (Renata, M8b): regra do tipo transferência.
                        ID_CONTA_TRANSFERENCIA preenchida = a linha vira uma
                        transferência com essa conta (ex.: resgate da
                        aplicação); aí parceiro, centro e conta do plano
                        ficam vazios. ID_CENTRO_CUSTO e ID_PLANO_CONTA passam a
                        aceitar vazio só nesse caso (CK_..._DESTINO).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Regra_Classificacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Regra_Classificacao]
    (
        ID_REGRA            INT            IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NULL,
        SINAL               CHAR(1)        NOT NULL,
        CONDICAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_CONDICAO   DEFAULT ('IGUAL'),
        TEXTO               NVARCHAR(200)  NOT NULL,
        ID_PESSOA           INT            NULL,
        ID_CENTRO_CUSTO     INT            NOT NULL,
        ID_PLANO_CONTA      INT            NOT NULL,
        HISTORICO           NVARCHAR(200)  NOT NULL CONSTRAINT DF_Regra_Classificacao_HISTORICO  DEFAULT (N''),
        FORMA               VARCHAR(12)    NOT NULL CONSTRAINT DF_Regra_Classificacao_FORMA      DEFAULT (''),
        LANCAR_AUTOMATICO   BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_AUTOMATICO DEFAULT (0),
        ORIGEM              VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_ORIGEM     DEFAULT ('APRENDIDA'),
        QTD_USOS            INT            NOT NULL CONSTRAINT DF_Regra_Classificacao_QTD_USOS   DEFAULT (0),
        DT_ULTIMO_USO       DATETIME2(0)   NULL,
        ATIVO               BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_ATIVO      DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Regra_Classificacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Regra_Classificacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        DT_EXCLUSAO        DATETIME2(0)   NULL,
        USUARIO_EXCLUSAO   NVARCHAR(100)  NULL,
        CONSTRAINT PK_Regra_Classificacao          PRIMARY KEY CLUSTERED (ID_REGRA),
        CONSTRAINT FK_Regra_Classificacao_Conta    FOREIGN KEY (ID_CONTA)        REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT FK_Regra_Classificacao_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Regra_Classificacao_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Regra_Classificacao_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Regra_Classificacao_SINAL    CHECK (SINAL IN ('D', 'C')),
        CONSTRAINT CK_Regra_Classificacao_CONDICAO CHECK (CONDICAO IN ('IGUAL', 'CONTEM')),
        CONSTRAINT CK_Regra_Classificacao_ORIGEM   CHECK (ORIGEM IN ('APRENDIDA', 'MANUAL')),
        CONSTRAINT CK_Regra_Classificacao_TEXTO    CHECK (LEN(TEXTO) > 0)
    );
    CREATE INDEX IX_Regra_Classificacao_TEXTO ON [BANCO].[Regra_Classificacao] (SINAL, TEXTO) WHERE DT_EXCLUSAO IS NULL;
END;
GO

-- v1.1 (R09): regra do tipo transferência
IF COL_LENGTH(N'BANCO.Regra_Classificacao', N'ID_CONTA_TRANSFERENCIA') IS NULL
    ALTER TABLE [BANCO].[Regra_Classificacao] ADD ID_CONTA_TRANSFERENCIA INT NULL
        CONSTRAINT FK_Regra_Classificacao_Transf FOREIGN KEY REFERENCES [BANCO].[Conta] (ID_CONTA);
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'BANCO.Regra_Classificacao') AND name = N'ID_CENTRO_CUSTO' AND is_nullable = 0)
    ALTER TABLE [BANCO].[Regra_Classificacao] ALTER COLUMN ID_CENTRO_CUSTO INT NULL;
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'BANCO.Regra_Classificacao') AND name = N'ID_PLANO_CONTA' AND is_nullable = 0)
    ALTER TABLE [BANCO].[Regra_Classificacao] ALTER COLUMN ID_PLANO_CONTA INT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_Regra_Classificacao_DESTINO')
    ALTER TABLE [BANCO].[Regra_Classificacao] ADD CONSTRAINT CK_Regra_Classificacao_DESTINO
        CHECK (ID_CONTA_TRANSFERENCIA IS NOT NULL OR (ID_CENTRO_CUSTO IS NOT NULL AND ID_PLANO_CONTA IS NOT NULL));
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Regra_Escolher.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Regra_Escolher]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : A regra de classificação que vale para uma linha do extrato
                (etapa 04i4b): ativa e não excluída, mesmo sinal (D débito, C
                crédito), da conta da linha ou de todas as contas, com o
                texto-chave IGUAL ou CONTEM o trecho. Desempate: IGUAL antes
                de CONTEM, regra da conta antes da geral, trecho mais longo,
                mais usada, mais nova. Devolve 0 ou 1 linha.
                Fonte única para a ficha, a lista, o lançamento em lote e o
                lançamento automático. Function em linha.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (M8b): devolve ID_CONTA_TRANSFERENCIA (regra do
                        tipo transferência).
  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Regra_Escolher(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Regra_Escolher] (@IdExtratoLinha BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT TOP 1 r.ID_REGRA, r.ID_CONTA, r.SINAL, r.CONDICAO, r.TEXTO, r.ID_PESSOA, r.ID_CENTRO_CUSTO, r.ID_PLANO_CONTA,
           r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, k.CHAVE AS TEXTO_CHAVE,
           r.ID_CONTA_TRANSFERENCIA
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    CROSS APPLY (SELECT BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS CHAVE) k
    INNER JOIN BANCO.Regra_Classificacao r WITH (NOLOCK)
            ON r.SINAL = CASE WHEN l.VALOR < 0 THEN 'D' ELSE 'C' END
           AND r.ATIVO = 1 AND r.DT_EXCLUSAO IS NULL
           AND (r.ID_CONTA IS NULL OR r.ID_CONTA = l.ID_CONTA)
           AND ((r.CONDICAO = 'IGUAL' AND r.TEXTO = k.CHAVE) OR (r.CONDICAO = 'CONTEM' AND CHARINDEX(r.TEXTO, k.CHAVE) > 0))
    WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha
      AND k.CHAVE <> N''
    ORDER BY CASE r.CONDICAO WHEN 'IGUAL' THEN 0 ELSE 1 END, CASE WHEN r.ID_CONTA IS NULL THEN 1 ELSE 0 END,
             LEN(r.TEXTO) DESC, r.QTD_USOS DESC, r.ID_REGRA DESC;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Regra_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Inclui (@IdRegra NULL) ou altera uma regra de classificação
                do extrato pela aba Regras (etapa 04i4b). A regra gravada aqui
                fica com ORIGEM = MANUAL. O texto é guardado como texto-chave
                (BANCO.fn_BANCO_Texto_Chave), o mesmo usado na comparação.
                Recusa: texto vazio (só números), sinal/condição/forma
                inválidos, centro, conta do plano, parceiro ou conta bancária
                inexistentes ou inativos, regra igual já existente (mesma
                conta, sinal, condição e texto).
                Permissão: INCLUIR (nova) ou ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (M8b): @IdContaTransferencia (regra do tipo
                        transferência: sem parceiro, centro, conta do plano e
                        forma; a conta tem que ser ativa e diferente da conta
                        da regra).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Gravar]
    @IdUsuario         INT,
    @IdRegra           INT            = NULL,
    @IdConta           INT            = NULL,
    @Sinal             CHAR(1)        = NULL,
    @Condicao          VARCHAR(10)    = NULL,
    @Texto             NVARCHAR(400)  = NULL,
    @IdPessoa          INT            = NULL,
    @IdCentroCusto     INT            = NULL,
    @IdPlanoConta      INT            = NULL,
    @Historico         NVARCHAR(200)  = NULL,
    @Forma             VARCHAR(12)    = NULL,
    @LancarAutomatico  BIT            = 0,
    @Ativo             BIT            = 1,
    @IdContaTransferencia INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Chave      NVARCHAR(200);

    BEGIN TRY
        SET @Sinal            = UPPER(LTRIM(RTRIM(ISNULL(@Sinal, ''))));
        SET @Condicao         = UPPER(LTRIM(RTRIM(ISNULL(@Condicao, 'IGUAL'))));
        SET @Chave            = BANCO.fn_BANCO_Texto_Chave(@Texto);
        SET @Historico        = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Forma            = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @LancarAutomatico = ISNULL(@LancarAutomatico, 0);
        SET @Ativo            = ISNULL(@Ativo, 1);
        IF @IdContaTransferencia IS NOT NULL
            SELECT @IdPessoa = NULL, @IdCentroCusto = NULL, @IdPlanoConta = NULL, @Forma = '';

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', CASE WHEN @IdRegra IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar regras da conciliação.';
        IF @Recusa = N'' AND @IdRegra IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Regra_Classificacao r WHERE r.ID_REGRA = @IdRegra AND r.DT_EXCLUSAO IS NULL)
            SET @Recusa = N'Regra não encontrada.';
        IF @Recusa = N'' AND @Sinal NOT IN ('D', 'C')
            SET @Recusa = N'Escolha se a regra vale para débitos (saídas) ou créditos (entradas).';
        IF @Recusa = N'' AND @Condicao NOT IN ('IGUAL', 'CONTEM')
            SET @Recusa = N'Condição inválida.';
        IF @Recusa = N'' AND @Chave = N''
            SET @Recusa = N'Informe o texto do histórico (palavras sem números, ex.: TARIFA PACOTE).';
        IF @Recusa = N'' AND @IdConta IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL)
            SET @Recusa = N'Conta bancária não encontrada ou desativada.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND @IdContaTransferencia IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaTransferencia AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL)
            SET @Recusa = N'Conta da transferência não encontrada ou desativada.';
        IF @Recusa = N'' AND @IdContaTransferencia IS NOT NULL AND @IdContaTransferencia = ISNULL(@IdConta, 0)
            SET @Recusa = N'A conta da transferência tem que ser diferente da conta da regra.';
        IF @Recusa = N'' AND @IdContaTransferencia IS NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.ATIVO = 1)
            SET @Recusa = N'Escolha um centro de custo ativo.';
        IF @Recusa = N'' AND @IdContaTransferencia IS NULL AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta AND c.ATIVO = 1)
            SET @Recusa = N'Escolha uma conta do plano ativa.';
        IF @Recusa = N'' AND @Forma NOT IN ('', 'PIX', 'BOLETO', 'TED', 'DOC', 'DEBITO', 'DINHEIRO', 'CHEQUE', 'PERMUTA', 'CARTAO', 'OUTRA')
            SET @Recusa = N'Forma de pagamento inválida.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM BANCO.Regra_Classificacao r
                                     WHERE r.DT_EXCLUSAO IS NULL AND r.SINAL = @Sinal AND r.CONDICAO = @Condicao AND r.TEXTO = @Chave
                                       AND ISNULL(r.ID_CONTA, 0) = ISNULL(@IdConta, 0) AND r.ID_REGRA <> ISNULL(@IdRegra, 0))
            SET @Recusa = N'Já existe uma regra com este texto para esta conta: altere a que existe.';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdRegra IS NULL
        BEGIN
            INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                   LANCAR_AUTOMATICO, ORIGEM, ATIVO, USUARIO_CRIACAO, ID_CONTA_TRANSFERENCIA)
            VALUES (@IdConta, @Sinal, @Condicao, @Chave, @IdPessoa, @IdCentroCusto, @IdPlanoConta, @Historico, @Forma,
                    @LancarAutomatico, 'MANUAL', @Ativo, ISNULL(@Usuario, N'sistema'), @IdContaTransferencia);
            SET @IdRegra = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE r
               SET r.ID_CONTA = @IdConta, r.SINAL = @Sinal, r.CONDICAO = @Condicao, r.TEXTO = @Chave, r.ID_PESSOA = @IdPessoa,
                   r.ID_CENTRO_CUSTO = @IdCentroCusto, r.ID_PLANO_CONTA = @IdPlanoConta, r.HISTORICO = @Historico, r.FORMA = @Forma,
                   r.LANCAR_AUTOMATICO = @LancarAutomatico, r.ORIGEM = 'MANUAL', r.ATIVO = @Ativo,
                   r.ID_CONTA_TRANSFERENCIA = @IdContaTransferencia,
                   r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Regra_Classificacao r
            WHERE r.ID_REGRA = @IdRegra;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Regra gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a regra. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Regra_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação do extrato (aba Regras da tela Bancos ›
                Conciliação, etapa 04i4b), sem as excluídas. @IdConta: só as
                da conta e as gerais (NULL = todas). @Procurar: texto da regra,
                parceiro, centro ou conta do plano. @SoAtivas = 1 esconde as
                desativadas.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (M8b): regra do tipo transferência (centro e
                        conta do plano vazios); colunas novas no fim:
                        ID_CONTA_TRANSFERENCIA, CONTA_TRANSFERENCIA.
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Regra_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Listar]
    @IdUsuario  INT,
    @IdConta    INT            = NULL,
    @Procurar   NVARCHAR(100)  = NULL,
    @SoAtivas   BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT r.ID_REGRA, r.ID_CONTA, ISNULL(c.DESCRICAO, N'Todas as contas') AS CONTA_DESCRICAO,
               r.SINAL, CASE r.SINAL WHEN 'D' THEN N'Débito (saída)' ELSE N'Crédito (entrada)' END AS SINAL_DESCRICAO,
               r.CONDICAO, r.TEXTO, r.ID_PESSOA, ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS PESSOA,
               r.ID_CENTRO_CUSTO, ISNULL(cc.CODIGO + N' - ' + cc.DESCRICAO, N'') AS CENTRO,
               r.ID_PLANO_CONTA, ISNULL(ISNULL(v.CODIGO + N' - ', N'') + pc.DESCRICAO, N'') AS PLANO,
               r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, r.DT_ULTIMO_USO, r.ATIVO,
               r.DT_CRIACAO, r.USUARIO_CRIACAO, r.DT_ALTERACAO, ISNULL(r.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO,
               r.ID_CONTA_TRANSFERENCIA, ISNULL(ct.DESCRICAO, N'') AS CONTA_TRANSFERENCIA
        FROM BANCO.Regra_Classificacao r WITH (NOLOCK)
        LEFT  JOIN BANCO.Conta ct         WITH (NOLOCK) ON ct.ID_CONTA = r.ID_CONTA_TRANSFERENCIA
        LEFT  JOIN BANCO.Conta c          WITH (NOLOCK) ON c.ID_CONTA = r.ID_CONTA
        LEFT  JOIN CAD.Pessoa pe          WITH (NOLOCK) ON pe.ID_PESSOA = r.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc    WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Plano_Conta pc     WITH (NOLOCK) ON pc.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v WITH (NOLOCK) ON v.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        WHERE r.DT_EXCLUSAO IS NULL
          AND (@IdConta IS NULL OR r.ID_CONTA IS NULL OR r.ID_CONTA = @IdConta)
          AND (@SoAtivas = 0 OR r.ATIVO = 1)
          AND (@Procurar IS NULL OR r.TEXTO LIKE N'%' + @Procurar + N'%' OR pe.NOME LIKE N'%' + @Procurar + N'%'
               OR pe.NOME_FANTASIA LIKE N'%' + @Procurar + N'%' OR cc.DESCRICAO LIKE N'%' + @Procurar + N'%'
               OR pc.DESCRICAO LIKE N'%' + @Procurar + N'%' OR r.HISTORICO LIKE N'%' + @Procurar + N'%'
               OR ct.DESCRICAO LIKE N'%' + @Procurar + N'%')
        ORDER BY r.SINAL, r.TEXTO, r.ID_REGRA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as regras. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Dados para a ficha "Lançar pela linha" da conciliação (etapa
                04i4a): a linha do extrato, o tipo (P débito, R crédito), a
                forma sugerida, o aviso de liquidação de cobrança e o parceiro
                que já vem escolhido (parceiro padrão da conta,
                BANCO.Conta.ID_PESSOA_PADRAO). Conta do plano e centro de custo
                a tela busca pelo padrão do parceiro (FIN_Lancamento_Padroes_Obter).
                PODE_LANCAR = permissões ALTERAR na conciliação, INCLUIR e
                BAIXAR em Contas a pagar (débito) ou a receber (crédito).
                Permissão: VER em BANCO_CONCILIACAO.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.2 (19/12/2026) - R09 (M8b): ID_CONTA_TRANSFERENCIA no fim (a regra
                        da linha é do tipo transferência: a tela abre a
                        transferência em vez do lançamento).
    v1.1 (02/12/2026) - Etapa 04i4b: classificação pela regra que vale para a
                        linha (ID_REGRA, REGRA_TEXTO, REGRA_CONDICAO,
                        REGRA_AUTOMATICA, ID_CENTRO_CUSTO, ID_PLANO_CONTA,
                        HISTORICO_REGRA, FORMA da regra quando houver) e
                        TEXTO_CHAVE (o que a regra aprendida vai guardar).
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conciliacao_Lancar_Obter @IdUsuario = 2, @IdExtratoLinha = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar_Obter]
    @IdUsuario       INT,
    @IdExtratoLinha  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha)
            THROW 50001, N'Linha do extrato não encontrada.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_EXTRATO_LINHA, l.ID_CONTA, c.DESCRICAO AS CONTA_DESCRICAO, c.ID_EMPRESA,
               l.DT_LANCAMENTO, l.VALOR, CAST(ABS(l.VALOR) AS DECIMAL(18,2)) AS VALOR_LANCAMENTO,
               l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.SITUACAO,
               s.TIPO, CAST(ISNULL(NULLIF(g.FORMA, ''), s.FORMA) AS VARCHAR(12)) AS FORMA, s.LIQUIDACAO,
               ISNULL(g.ID_PESSOA, c.ID_PESSOA_PADRAO) AS ID_PESSOA, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA,
               ISNULL(g.HISTORICO, N'') AS HISTORICO_REGRA, g.ID_REGRA, ISNULL(g.TEXTO, N'') AS REGRA_TEXTO,
               ISNULL(g.CONDICAO, '') AS REGRA_CONDICAO, ISNULL(g.LANCAR_AUTOMATICO, 0) AS REGRA_AUTOMATICA,
               BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS TEXTO_CHAVE,
               CAST(CASE WHEN c.DT_SALDO_INICIAL IS NOT NULL AND l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'BAIXAR') = 1
                         THEN 1 ELSE 0 END AS BIT) AS PODE_LANCAR,
               g.ID_CONTA_TRANSFERENCIA
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a linha do extrato. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Linhas do extrato do banco no período, lado esquerdo da tela
                Bancos › Conciliação (etapa 04i2c), com as sugestões de cada
                linha pendente (até 5, pelos PONTOS da
                BANCO.fn_BANCO_Conciliacao_Candidatos), os movimentos já
                ligados (conciliadas) e o par da devolução do banco.
                @Situacao: TODAS (padrão), PENDENTE, SUGESTAO (pendente com
                candidato), SEM_PAR (pendente sem candidato), CONCILIADA,
                IGNORADA. @Procurar: histórico, documento ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
                Colunas: ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, TIPO_OFX,
                DOCUMENTO, HISTORICO, FITID, SITUACAO, MOTIVO, DT_SITUACAO,
                USUARIO_SITUACAO, ID_EXTRATO_ARQUIVO, ARQUIVO, QTD_SUGESTOES,
                SUGESTOES (JSON: idMovimento, data, valor, tipo, historico,
                documento, pessoa, idLancamento, dias, docIgual, pontos,
                confianca), MOVIMENTOS (JSON: idMovimento, data, valor, tipo,
                historico, documento, pessoa, idLancamento),
                ID_DEVOLUCAO_PAR, ANTES_SALDO_INICIAL.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (02/12/2026) - Etapa 04i4b: nas pendentes, LIQUIDACAO (parece
                        liquidação de cobrança) e a regra de classificação que
                        vale para a linha (ID_REGRA, REGRA_AUTOMATICA e
                        REGRA_RESUMO: parceiro · conta do plano · centro).
    v1.2 (19/12/2026) - R05 parte 2 (M6): linha conciliada junto com outra
                        (ID_LINHA_PRINCIPAL) mostra os movimentos da principal.
    v1.3 (19/12/2026) - R09 (M8b): REGRA_RESUMO da regra do tipo
                        transferência ("Transferência · conta").

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = 2, @IdConta = 1, @Situacao = 'PENDENTE';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Listar]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Situacao   VARCHAR(10)   = 'TODAS',
    @Procurar   NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Listar]';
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

        SET @Situacao = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Situacao)), ''), 'TODAS'));
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #LC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                          PONTOS INT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #LC (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL, PONTOS, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL, c.PONTOS, c.CONFIANCA
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        CREATE TABLE #LD (ID_A BIGINT NOT NULL, ID_B BIGINT NOT NULL);
        INSERT INTO #LD (ID_A, ID_B)
        SELECT d.ID_EXTRATO_LINHA_SAIDA, d.ID_EXTRATO_LINHA_VOLTA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d
        UNION ALL
        SELECT d.ID_EXTRATO_LINHA_VOLTA, d.ID_EXTRATO_LINHA_SAIDA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d;

        SELECT l.ID_EXTRATO_LINHA, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS DT_LANCAMENTO, l.VALOR, l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.FITID,
               l.SITUACAO, l.MOTIVO, ISNULL(CONVERT(VARCHAR(19), l.DT_SITUACAO, 120), '') AS DT_SITUACAO, ISNULL(l.USUARIO_SITUACAO, N'') AS USUARIO_SITUACAO,
               l.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO AS ARQUIVO,
               (SELECT COUNT(*) FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA) AS QTD_SUGESTOES,
               ISNULL((SELECT TOP 5 m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento,
                              x.DIAS AS dias, x.DOC_IGUAL AS docIgual, x.PONTOS AS pontos, x.CONFIANCA AS confianca
                       FROM #LC x
                       INNER JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = x.ID_MOVIMENTO
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                       ORDER BY x.PONTOS DESC, m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS SUGESTOES,
               ISNULL((SELECT m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento
                       FROM BANCO.Movimento m WITH (NOLOCK)
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE m.ID_EXTRATO_LINHA = ISNULL(l.ID_LINHA_PRINCIPAL, l.ID_EXTRATO_LINHA) AND l.SITUACAO = 'CONCILIADA'
                       ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS MOVIMENTOS,
               (SELECT TOP 1 d.ID_B FROM #LD d WHERE d.ID_A = l.ID_EXTRATO_LINHA) AS ID_DEVOLUCAO_PAR,
               CAST(CASE WHEN l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN l.SITUACAO = 'PENDENTE' THEN s.LIQUIDACAO ELSE 0 END AS BIT) AS LIQUIDACAO,
               g.ID_REGRA, CAST(ISNULL(g.LANCAR_AUTOMATICO, 0) AS BIT) AS REGRA_AUTOMATICA,
               CASE WHEN g.ID_REGRA IS NULL THEN N''
                    WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(rct.DESCRICAO, N'')
                    ELSE ISNULL(ISNULL(NULLIF(rp.NOME_FANTASIA, N''), rp.NOME) + N' · ', N'') + rpc.DESCRICAO + N' · ' + rcc.DESCRICAO END AS REGRA_RESUMO
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        INNER JOIN BANCO.Extrato_Arquivo a WITH (NOLOCK) ON a.ID_EXTRATO_ARQUIVO = l.ID_EXTRATO_ARQUIVO
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY (SELECT x.ID_REGRA, x.LANCAR_AUTOMATICO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.ID_CONTA_TRANSFERENCIA
                     FROM BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) x WHERE l.SITUACAO = 'PENDENTE') g
        LEFT  JOIN BANCO.Conta rct      WITH (NOLOCK) ON rct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
        LEFT  JOIN CAD.Pessoa rp        WITH (NOLOCK) ON rp.ID_PESSOA = g.ID_PESSOA
        LEFT  JOIN CAD.Plano_Conta rpc  WITH (NOLOCK) ON rpc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo rcc WITH (NOLOCK) ON rcc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
        WHERE l.ID_CONTA = @IdConta
          AND l.DT_LANCAMENTO BETWEEN @De AND @Ate
          AND (@Situacao = 'TODAS'
               OR (@Situacao IN ('PENDENTE', 'CONCILIADA', 'IGNORADA') AND l.SITUACAO = @Situacao)
               OR (@Situacao = 'SUGESTAO' AND l.SITUACAO = 'PENDENTE' AND EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA))
               OR (@Situacao = 'SEM_PAR' AND l.SITUACAO = 'PENDENTE' AND NOT EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
          AND (@Procurar IS NULL OR l.HISTORICO LIKE N'%' + @Procurar + N'%' OR l.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR (@ProcValor IS NOT NULL AND ABS(l.VALOR) = ABS(@ProcValor)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;

        DROP TABLE IF EXISTS #LC; DROP TABLE IF EXISTS #LD;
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
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Transferir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Transferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Lança pela linha do extrato uma transferência entre contas
                (R09 da Renata, M8): ex.: resgate de aplicação (crédito na
                corrente vindo da aplicação), aplicação, transferência entre
                contas do grupo. Numa só transação:
                  1) grava a transferência (FIN.FIN_Transferencia_Gravar), na
                     data e no valor da linha: linha de saída = esta conta é a
                     origem e @IdOutraConta o destino; linha de entrada = o
                     contrário;
                  2) concilia a linha com o movimento desta conta.
                As regras da transferência são as da própria procedure
                (avisos e motivo pelos mesmos @AvisosConfirmados e @Motivo;
                SALDO_INSUFICIENTE costuma aparecer na aplicação, que não tem
                os rendimentos lançados).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL); outra conta
                            igual a esta ou não informada (OUTRA_CONTA).
                @SomenteConferir = 1: prévia (regras daqui + prévia da
                transferência). Dentro de transação aberta por quem chama,
                desfaz só o que fez (SAVE TRANSACTION, regra 17); testes e
                rotinas chamam com @SemResultado = 1 e as saídas.
                Permissão: ALTERAR em BANCO_CONCILIACAO (e INCLUIR em
                BANCO_TRANSFERENCIA, conferida pela transferência).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha),
                ID_TRANSFERENCIA, ID_MOVIMENTO, PENDENTE, AVISOS (JSON).
  Changelog:
    v1.0 (19/12/2026) - Criação (R09, M8a).
    v1.1 (19/12/2026) - M8b: @LembrarRegra = 1 grava (ou atualiza) a regra
                        IGUAL desta conta para o texto-chave do histórico,
                        do tipo transferência com a outra conta (ORIGEM
                        APRENDIDA), para as próximas linhas iguais.
  Homologação (LOCAL): ver sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Transferir]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @IdOutraConta        INT             = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @LembrarRegra        BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdTransferenciaSaida BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Transferir]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @HistLinha    NVARCHAR(255);
    DECLARE @Origem       INT;
    DECLARE @Destino      INT;
    DECLARE @IdTransf     BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
    CREATE TABLE #CtRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #CtTransf (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @DtSaldoIni = c.DT_SALDO_INICIAL, @DocLinha = LEFT(l.DOCUMENTO, 40), @HistLinha = l.HISTORICO
        FROM BANCO.Extrato_Linha l INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @Valor     = ABS(@ValorLinha);
        SET @Historico = LEFT(ISNULL(NULLIF(LTRIM(RTRIM(@Historico)), N''), LEFT(@HistLinha, 200)), 200);
        SELECT @Origem  = CASE WHEN @ValorLinha < 0 THEN @IdConta ELSE @IdOutraConta END,
               @Destino = CASE WHEN @ValorLinha < 0 THEN @IdOutraConta ELSE @IdConta END;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Linha anterior ao saldo inicial da conta (só histórico).');
        IF @IdOutraConta IS NULL OR @IdOutraConta = @IdConta
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('OUTRA_CONTA', 'BLOQUEIO', N'Escolha a outra conta da transferência (diferente desta).', 'idOutraConta');

        IF EXISTS (SELECT 1 FROM #CtRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #CtRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #CtRegra r ORDER BY r.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            GOTO Fim;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia da transferência';
            INSERT INTO #CtTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtLinha, @IdContaOrigem = @Origem,
                 @IdContaDestino = @Destino, @Valor = @Valor, @Historico = @Historico, @Documento = @DocLinha,
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 1;
            SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]'),
                         @Mensagem = CASE WHEN ISNULL(x.SUCESSO, 0) = 0 THEN ISNULL(x.MENSAGEM, N'A transferência foi recusada.')
                                          WHEN ISNULL(x.PENDENTE, 0) = 1 THEN x.MENSAGEM
                                          ELSE N'Pronto para transferir e conciliar.' END
            FROM #CtTransf x;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CtTransferir;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação da transferência';
        INSERT INTO #CtTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtLinha, @IdContaOrigem = @Origem,
             @IdContaDestino = @Destino, @Valor = @Valor, @Historico = @Historico, @Documento = @DocLinha,
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;

        SELECT TOP 1 @IdTransf = x.ID FROM #CtTransf x WHERE x.SUCESSO = 1;
        IF @IdTransf IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A transferência foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]')
            FROM #CtTransf x;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        SELECT @IdMovimento = m.ID_MOVIMENTO FROM BANCO.Movimento m WHERE m.ID_TRANSFERENCIA = @IdTransf AND m.ID_CONTA = @IdConta AND m.SITUACAO = 'ATIVO';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Transferência lançada pela conciliação.',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'O movimento da transferência não bate com a linha do extrato. Nada foi gravado.';
            SELECT @IdTransf = NULL, @IdMovimento = NULL;
            GOTO Fim;
        END;

        -- regra do tipo transferência (M8b)
        IF @LembrarRegra = 1
        BEGIN
            SET @EtapaAtual = 'Regra';
            DECLARE @Chave NVARCHAR(200) = BANCO.fn_BANCO_Texto_Chave(@HistLinha);
            DECLARE @Sinal CHAR(1) = CASE WHEN @ValorLinha < 0 THEN 'D' ELSE 'C' END;
            IF @Chave <> N''
            BEGIN
                UPDATE r
                   SET r.ID_CONTA_TRANSFERENCIA = @IdOutraConta, r.ID_PESSOA = NULL, r.ID_CENTRO_CUSTO = NULL, r.ID_PLANO_CONTA = NULL,
                       r.FORMA = '', r.ORIGEM = 'APRENDIDA', r.ATIVO = 1, r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora,
                       r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
                FROM BANCO.Regra_Classificacao r
                WHERE r.DT_EXCLUSAO IS NULL AND r.ID_CONTA = @IdConta AND r.SINAL = @Sinal AND r.CONDICAO = 'IGUAL' AND r.TEXTO = @Chave;
                IF @@ROWCOUNT = 0
                    INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                           LANCAR_AUTOMATICO, ORIGEM, QTD_USOS, DT_ULTIMO_USO, USUARIO_CRIACAO, ID_CONTA_TRANSFERENCIA)
                    VALUES (@IdConta, @Sinal, 'IGUAL', @Chave, NULL, NULL, NULL, N'', '', 0, 'APRENDIDA', 1, @Agora, @Usuario, @IdOutraConta);
            END;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Transferência lançada e linha conciliada.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdTransferenciaSaida = @IdTransf;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdTransf AS BIGINT) AS ID_TRANSFERENCIA, CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível lançar a transferência. O erro foi registrado para análise.', @IdTransferenciaSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_TRANSFERENCIA, CAST(NULL AS BIGINT) AS ID_MOVIMENTO,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança de uma vez as linhas pendentes do extrato que têm regra
                de classificação (etapa 04i4b, aprovado em 02/12/2026), cada
                uma pela BANCO_Conciliacao_Lancar (mesmas regras do lançamento
                e da baixa; cada linha é tudo-ou-nada: as outras seguem).
                Dois usos:
                  - "Lançar as selecionadas" (@Linhas = IDs separados por
                    vírgula; NULL = todas as pendentes da conta com regra);
                  - lançamento automático depois da importação
                    (@SoAutomaticas = 1): só com o parâmetro
                    BANCO_REGRA_LANCAR_AUTOMATICO = S e só regras marcadas
                    "lançar sozinho"; ficam de fora as linhas com par possível
                    no sistema e as que parecem liquidação de cobrança.
                Linha com aviso ou motivo a confirmar não é lançada em lote
                (fica PENDENTE para lançar uma a uma, com a confirmação).
                @SomenteConferir = 1: prévia de cada linha, nada gravado.
                Laço por linha (exceção à regra 6: cada linha passa por todas
                as regras do FIN; volume pequeno, dezenas por mês).
                Quem chama de dentro de outra rotina ou de um teste usa
                @SemResultado = 1 e as saídas (a Lancar usa INSERT ... EXEC).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD (linhas com regra),
                QTD_OK (lançadas, ou prontas na prévia), QTD_PENDENTES,
                QTD_RECUSADAS, LINHAS (JSON: idLinha, data, valor, historico,
                idRegra, regra, resultado OK/PENDENTE/RECUSADA, mensagem,
                idLancamento).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R09 (M8b): linha com regra do tipo transferência vai
                        pela BANCO_Conciliacao_Transferir (a outra conta é a
                        da regra; soma um uso na regra ao gravar).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
    @IdUsuario         INT,
    @IdConta           INT,
    @Linhas            NVARCHAR(MAX)  = NULL,
    @SoAutomaticas     BIT            = 0,
    @SomenteConferir   BIT            = 1,
    @SemResultado      BIT            = 0,
    @QtdSaida          INT            = NULL OUTPUT,
    @QtdOkSaida        INT            = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Regras_Aplicar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Ordem       INT = 0;
    DECLARE @IdLinha     BIGINT;
    DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT, @IdRg INT, @ContaTransf INT, @IdTr BIGINT;
    DECLARE @Qtd INT = 0, @QtdOk INT = 0, @QtdPen INT = 0, @QtdRec INT = 0;

    DROP TABLE IF EXISTS #RaLinha;
    CREATE TABLE #RaLinha (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL, ID_REGRA INT NOT NULL,
                           RESULTADO VARCHAR(10) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_LANCAMENTO BIGINT NULL);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem = N'' AND @SoAutomaticas = 1 AND ISNULL(SIS.fn_SIS_Parametro('BANCO_REGRA_LANCAR_AUTOMATICO'), N'N') <> N'S'
        BEGIN
            SET @Sucesso = 1;
            SET @Mensagem = N'Lançamento automático pelas regras desligado (parâmetro BANCO_REGRA_LANCAR_AUTOMATICO).';
        END;
        IF @Mensagem <> N''
            GOTO Fim;

        INSERT INTO #RaLinha (ID_EXTRATO_LINHA, ID_REGRA)
        SELECT l.ID_EXTRATO_LINHA, g.ID_REGRA
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE'
          AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND (@Linhas IS NULL OR l.ID_EXTRATO_LINHA IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(x.value))) FROM STRING_SPLIT(@Linhas, N',') x))
          AND (@SoAutomaticas = 0
               OR (g.LANCAR_AUTOMATICO = 1 AND s.LIQUIDACAO = 0
                   AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) k WHERE k.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;
        SET @Qtd = @@ROWCOUNT;

        SET @EtapaAtual = CASE WHEN @SomenteConferir = 1 THEN 'Prévia' ELSE 'Lançamento' END;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = r.ORDEM, @IdLinha = r.ID_EXTRATO_LINHA, @IdRg = r.ID_REGRA FROM #RaLinha r WHERE r.ORDEM > @Ordem ORDER BY r.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @Suc = NULL, @Pen = NULL, @Msg = NULL, @IdLanc = NULL, @IdTr = NULL;
            SET @ContaTransf = (SELECT g.ID_CONTA_TRANSFERENCIA FROM BANCO.Regra_Classificacao g WHERE g.ID_REGRA = @IdRg);
            IF @ContaTransf IS NOT NULL
            BEGIN
                EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @IdOutraConta = @ContaTransf,
                     @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                     @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @IdTr OUTPUT;
                IF @SomenteConferir = 0 AND ISNULL(@Suc, 0) = 1 AND ISNULL(@Pen, 0) = 0
                    UPDATE BANCO.Regra_Classificacao SET QTD_USOS = QTD_USOS + 1, DT_ULTIMO_USO = SYSDATETIME() WHERE ID_REGRA = @IdRg;
            END
            ELSE
            EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @LembrarRegra = 1,
                 @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                 @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
            UPDATE #RaLinha
               SET RESULTADO = CASE WHEN ISNULL(@Pen, 0) = 1 THEN 'PENDENTE' WHEN ISNULL(@Suc, 0) = 1 THEN 'OK' ELSE 'RECUSADA' END,
                   MENSAGEM = ISNULL(@Msg, N''), ID_LANCAMENTO = @IdLanc
            WHERE ORDEM = @Ordem;
        END;

        SELECT @QtdOk = SUM(CASE WHEN RESULTADO = 'OK' THEN 1 ELSE 0 END), @QtdPen = SUM(CASE WHEN RESULTADO = 'PENDENTE' THEN 1 ELSE 0 END),
               @QtdRec = SUM(CASE WHEN RESULTADO = 'RECUSADA' THEN 1 ELSE 0 END)
        FROM #RaLinha;
        SELECT @QtdOk = ISNULL(@QtdOk, 0), @QtdPen = ISNULL(@QtdPen, 0), @QtdRec = ISNULL(@QtdRec, 0);

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma linha pendente com regra para lançar.'
                             WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) prontas para lançar.'
                             ELSE CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) lançadas e conciliadas.' END
                        + CASE WHEN @QtdPen > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdPen) + N' pedem confirmação: lance uma a uma.' ELSE N'' END
                        + CASE WHEN @QtdRec > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdRec) + N' recusadas (veja o motivo).' ELSE N'' END;

Fim:
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, @QtdOk AS QTD_OK, @QtdPen AS QTD_PENDENTES,
               @QtdRec AS QTD_RECUSADAS,
               CAST(ISNULL((SELECT r.ID_EXTRATO_LINHA AS idLinha, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS data, l.VALOR AS valor,
                                   l.HISTORICO AS historico, r.ID_REGRA AS idRegra,
                                   CASE WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(ct.DESCRICAO, N'')
                                        ELSE ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) + N' · ', N'') + pc.DESCRICAO + N' · ' + cc.DESCRICAO END AS regra,
                                   r.RESULTADO AS resultado, r.MENSAGEM AS mensagem, r.ID_LANCAMENTO AS idLancamento
                            FROM #RaLinha r
                            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = r.ID_EXTRATO_LINHA
                            INNER JOIN BANCO.Regra_Classificacao g ON g.ID_REGRA = r.ID_REGRA
                            LEFT  JOIN CAD.Pessoa pe ON pe.ID_PESSOA = g.ID_PESSOA
                            LEFT  JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
                            LEFT  JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
                            LEFT  JOIN BANCO.Conta ct ON ct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
                            ORDER BY r.ORDEM
                            FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS LINHAS;

        DROP TABLE IF EXISTS #RaLinha;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RaLinha;
        END;
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar pelas regras. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD, @QtdOk AS QTD_OK, 0 AS QTD_PENDENTES, 0 AS QTD_RECUSADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS LINHAS;
    END CATCH;
END;
GO

PRINT N'Pacote r09b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
