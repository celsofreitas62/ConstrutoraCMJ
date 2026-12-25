/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdVaga vazio) ou altera uma vaga, e liga a vaga a uma unidade
                (@IdUnidade) ou a deixa livre (vazio). A vaga de uma unidade não passa direto
                para outra: primeiro fica livre. Tirar a vaga de unidade vendida ou permutada
                pede motivo. Permissão: INCLUIR ou ALTERAR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Numero = '6', @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Gravar]
    @IdUsuario         INT,
    @IdVaga            INT            = NULL,
    @IdEmpreendimento  INT,
    @IdBloco           INT            = NULL,
    @Numero            VARCHAR(10),
    @LocalVaga         NVARCHAR(60)   = NULL,
    @Coberta           BIT            = 1,
    @Area              DECIMAL(12,4)  = NULL,
    @IdUnidade         INT            = NULL,
    @Observacao        NVARCHAR(400)  = NULL,
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @Motivo            NVARCHAR(400)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @Obra INT, @UnidadeAntes INT, @Nome NVARCHAR(40), @Situacao VARCHAR(12);

    BEGIN TRY
        SET @Numero = UPPER(LTRIM(RTRIM(ISNULL(@Numero, ''))));
        SET @LocalVaga = LTRIM(RTRIM(ISNULL(@LocalVaga, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        BEGIN TRANSACTION;
        SELECT @Obra = v.ID_EMPREENDIMENTO, @UnidadeAntes = v.ID_UNIDADE, @Nome = IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO), @Situacao = u.SITUACAO
        FROM IMOB.Vaga v WITH (UPDLOCK, HOLDLOCK) LEFT JOIN IMOB.Unidade u ON u.ID_UNIDADE = v.ID_UNIDADE WHERE v.ID_VAGA = @IdVaga;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', CASE WHEN @IdVaga IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar vagas.';
        ELSE
            SET @Recusa = CASE
                WHEN @IdVaga IS NOT NULL AND @Obra IS NULL THEN N'Vaga não encontrada.'
                WHEN @IdVaga IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'IMOB.Vaga', @IdVaga) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
                WHEN @Obra <> ISNULL(@IdEmpreendimento, 0) THEN N'A vaga não pode trocar de obra.'
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Numero = '' THEN N'Informe o número da vaga.'
                WHEN @Area <= 0 THEN N'A área tem de ser maior que zero.'
                WHEN EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(v.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND v.NUMERO = @Numero AND v.ID_VAGA <> ISNULL(@IdVaga, 0))
                     THEN N'Já existe a vaga ' + CONVERT(NVARCHAR(10), @Numero) + N' nesta obra (veja também a lixeira).'
                WHEN @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1) THEN N'A unidade escolhida não é desta obra ou está desativada.'
                WHEN @IdUnidade IS NOT NULL AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdVaga AND v.ATIVO = 0) THEN N'A vaga está desativada: reative antes de ligar a uma unidade.'
                WHEN @UnidadeAntes <> @IdUnidade THEN N'A vaga ' + CONVERT(NVARCHAR(10), @Numero) + N' já é da unidade ' + @Nome + N'. Deixe-a livre antes de passar para outra.'
                ELSE N'' END;
        IF @Recusa <> N'' COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF @UnidadeAntes IS NOT NULL AND @IdUnidade IS NULL AND @Situacao IN ('VENDIDA', 'PERMUTADA')
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('VAGA_VENDIDA', 'MOTIVO', N'A vaga é da unidade ' + @Nome + N', que está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(@Situacao)) + N'. Informe o motivo para deixá-la livre.', 'idUnidade');
        IF EXISTS (SELECT 1 FROM @Regra) AND LEN(@Motivo) < 5 COMMIT TRANSACTION;

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdVaga IS NULL
        BEGIN
            INSERT INTO IMOB.Vaga (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO, LOCAL_VAGA, COBERTA, AREA, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpreendimento, @IdBloco, @Numero, @LocalVaga, ISNULL(@Coberta, 1), @Area, @IdUnidade, @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdVaga = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_BLOCO = @IdBloco, v.NUMERO = @Numero, v.LOCAL_VAGA = @LocalVaga, v.COBERTA = ISNULL(@Coberta, 1), v.AREA = @Area, v.ID_UNIDADE = @IdUnidade,
                   v.OBSERVACAO = @Observacao, v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Vaga v
            WHERE v.ID_VAGA = @IdVaga;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Vaga', @IdVaga, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Vaga gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este número acabou de ser usado em outra vaga desta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a vaga. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
