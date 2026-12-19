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
