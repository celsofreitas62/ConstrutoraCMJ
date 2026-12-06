/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Abertura_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Inclui, altera ou exclui (@Excluir = 1) um saldo de abertura do
                livro caixa contábil (P33b3): empresa, conta (vazia = a
                empresa toda), data e valor (pode ser negativo) e observação.
                Um por empresa e um por conta (índices únicos da tabela).
                A conta tem de ser da empresa. A exclusão é física: o antes
                fica na auditoria da tabela (aba Histórico, com desfazer),
                porque é configuração do livro e não movimento.
                Mudar um saldo de abertura deixa desatualizadas as entregas
                que o usam: a rotina LIVRO_ENTREGA_CONFERIR avisa; a mensagem
                diz quantas entregas ativas são afetadas.
                Permissão: ALTERAR em FIN_LIVRO_CAIXA. Devolve 1 linha:
                SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b3).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = 2, @IdEmpresa = 29, @DtAbertura = '2021-12-31', @Valor = 1000;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Abertura_Gravar]
    @IdUsuario   INT,
    @IdAbertura  INT            = NULL,
    @IdEmpresa   INT            = NULL,
    @IdConta     INT            = NULL,
    @DtAbertura  DATE           = NULL,
    @Valor       DECIMAL(18,2)  = NULL,
    @Observacao  NVARCHAR(400)  = N'',
    @Excluir     BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Abertura_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Id INT, @Linhas INT, @QtdEntregas INT, @Msg NVARCHAR(400), @Origem VARCHAR(10);
    DECLARE @EmpresaAtual INT, @ContaAtual INT, @DataAtual DATE;

    BEGIN TRY
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Excluir    = ISNULL(@Excluir, 0);
        IF @IdConta = 0 SET @IdConta = NULL;
        IF @IdAbertura = 0 SET @IdAbertura = NULL;

        IF @IdAbertura IS NOT NULL
            SELECT @Id = a.ID_LIVRO_ABERTURA, @EmpresaAtual = a.ID_EMPRESA, @ContaAtual = a.ID_CONTA, @DataAtual = a.DT_ABERTURA, @Origem = a.ORIGEM
            FROM FIN.Livro_Abertura a WHERE a.ID_LIVRO_ABERTURA = @IdAbertura;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar os saldos de abertura do livro caixa.';
        ELSE IF @IdAbertura IS NOT NULL AND @Id IS NULL
            SET @Recusa = N'Saldo de abertura não encontrado (pode ter sido excluído por outro usuário).';
        ELSE IF @Excluir = 0 AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'Escolha a empresa.';
        ELSE IF @Excluir = 0 AND @IdConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = @IdConta AND k.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'A conta escolhida não é desta empresa.';
        ELSE IF @Excluir = 0 AND @DtAbertura IS NULL
            SET @Recusa = N'Informe a data do saldo de abertura.';
        ELSE IF @Excluir = 0 AND @DtAbertura > CAST(SYSDATETIME() AS DATE)
            SET @Recusa = N'A data do saldo de abertura não pode ser no futuro.';
        ELSE IF @Excluir = 0 AND @Valor IS NULL
            SET @Recusa = N'Informe o valor do saldo de abertura (pode ser zero ou negativo).';
        ELSE IF @Excluir = 0 AND EXISTS (SELECT 1 FROM FIN.Livro_Abertura a
                                         WHERE a.ID_EMPRESA = @IdEmpresa
                                           AND ((@IdConta IS NULL AND a.ID_CONTA IS NULL) OR a.ID_CONTA = @IdConta)
                                           AND (@Id IS NULL OR a.ID_LIVRO_ABERTURA <> @Id))
            SET @Recusa = CASE WHEN @IdConta IS NULL THEN N'Esta empresa já tem saldo de abertura: altere o que existe.'
                               ELSE N'Esta conta já tem saldo de abertura: altere o que existe.' END;
        ELSE IF @Excluir = 1 AND @Id IS NULL
            SET @Recusa = N'Escolha o saldo de abertura a excluir.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;

        IF @Excluir = 1
        BEGIN
            DELETE FROM FIN.Livro_Abertura WHERE ID_LIVRO_ABERTURA = @Id;
            SET @Linhas = @@ROWCOUNT;
        END
        ELSE IF @Id IS NULL
        BEGIN
            INSERT INTO FIN.Livro_Abertura (ID_EMPRESA, ID_CONTA, DT_ABERTURA, VALOR, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpresa, @IdConta, @DtAbertura, ISNULL(@Valor, 0), 'INFORMADO', ISNULL(@Observacao, N''), @Usuario);
            SET @Linhas = @@ROWCOUNT;
            SET @Id = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            UPDATE FIN.Livro_Abertura
               SET ID_EMPRESA = @IdEmpresa, ID_CONTA = @IdConta, DT_ABERTURA = @DtAbertura, VALOR = ISNULL(@Valor, 0),
                   OBSERVACAO = ISNULL(@Observacao, N''), DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_LIVRO_ABERTURA = @Id;
            SET @Linhas = @@ROWCOUNT;
        END;

        SET @EtapaAtual = 'Entregas afetadas';
        SELECT @QtdEntregas = COUNT(*)
        FROM FIN.Livro_Entrega e WITH (NOLOCK)
        WHERE e.SITUACAO = 'ENTREGUE' AND e.MODO = 'INTEGRADOS'
          AND (e.ID_EMPRESA IS NULL OR e.ID_EMPRESA IN (ISNULL(@IdEmpresa, @EmpresaAtual), @EmpresaAtual))
          AND e.DT_ATE >= CASE WHEN @DataAtual IS NOT NULL AND (@DtAbertura IS NULL OR @DataAtual < @DtAbertura) THEN @DataAtual ELSE ISNULL(@DtAbertura, @DataAtual) END;

        SET @Msg = CASE WHEN @Excluir = 1 THEN N'Saldo de abertura excluído.'
                        WHEN @IdAbertura IS NULL THEN N'Saldo de abertura incluído.'
                        ELSE N'Saldo de abertura alterado.' END
                 + CASE WHEN ISNULL(@QtdEntregas, 0) > 0
                        THEN N' Atenção: ' + CAST(@QtdEntregas AS NVARCHAR(10))
                             + CASE WHEN @QtdEntregas = 1 THEN N' entrega já feita à contabilidade ficou desatualizada.'
                                    ELSE N' entregas já feitas à contabilidade ficaram desatualizadas.' END
                        ELSE N'' END;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN @Msg ELSE N'Nada foi gravado: o saldo de abertura mudou enquanto você editava.' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@Id AS INT) AS ID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o saldo de abertura. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID;
    END CATCH;
END;
GO
