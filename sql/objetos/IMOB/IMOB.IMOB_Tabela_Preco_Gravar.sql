/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Cria a primeira tabela de preços da obra (@IdTabela vazio), em rascunho e sem preços, ou
                altera o mês-base e a observação de um rascunho. Com tabela em vigor, a próxima nasce
                pela IMOB_Tabela_Preco_Reajustar. Um rascunho por obra.
                O mês-base do reajuste pelo índice não muda: o fator foi calculado com ele.
                Permissão: INCLUIR ou ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @MesBase = '2026-12-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Gravar]
    @IdUsuario         INT,
    @IdTabela          INT             = NULL,
    @IdEmpreendimento  INT             = NULL,
    @MesBase           DATE,
    @Observacao        NVARCHAR(1000)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Nova BIT = CASE WHEN @IdTabela IS NULL THEN 1 ELSE 0 END, @Situacao VARCHAR(10), @Origem VARCHAR(10), @MesAntes DATE;

    BEGIN TRY
        SET @MesBase = DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1);
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));

        BEGIN TRANSACTION;
        IF @Nova = 0
            SELECT @Situacao = t.SITUACAO, @Origem = t.ORIGEM, @MesAntes = t.MES_BASE, @IdEmpreendimento = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', CASE WHEN @Nova = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0 THEN N'Você não tem permissão para gravar tabelas de preços.'
            WHEN @Nova = 0 AND @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Nova = 0 AND @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar preços, crie outra tabela.'
            WHEN @MesBase IS NULL THEN N'Informe o mês-base da tabela.'
            WHEN @MesBase < '2000-01-01' OR @MesBase > DATEADD(MONTH, 12, SYSDATETIME()) THEN N'Confira o mês-base: está fora do esperado.'
            WHEN @Origem = 'INDICE' AND @MesBase <> @MesAntes THEN N'O reajuste foi calculado com o índice deste mês-base. Descarte o rascunho e refaça o reajuste.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Nova = 1 AND EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'RASCUNHO') THEN N'A obra já tem uma tabela em rascunho: termine ou descarte antes.'
            WHEN @Nova = 1 AND EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'VIGENTE') THEN N'A obra já tem tabela em vigor: a próxima é feita pelo reajuste.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        IF @Nova = 1
        BEGIN
            INSERT INTO IMOB.Tabela_Preco (ID_EMPREENDIMENTO, MES_BASE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO) VALUES (@IdEmpreendimento, @MesBase, 'MANUAL', @Observacao, @Usuario);
            SET @IdTabela = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE t SET t.MES_BASE = @MesBase, t.OBSERVACAO = @Observacao, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Nova = 1 THEN N'Tabela criada em rascunho: informe os preços e a condição de pagamento.' ELSE N'Tabela gravada.' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Outra pessoa acabou de criar uma tabela em rascunho para esta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a tabela de preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO
