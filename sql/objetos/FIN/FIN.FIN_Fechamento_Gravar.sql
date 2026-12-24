/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fecha ou reabre o mês contábil de uma empresa (P31). Fechado
                (FIN.Mes_Fechado), as travas que já existem passam a valer:
                lançamento, baixa, estorno e transferência com data no mês são
                recusados nas contas contábeis.
                FECHAR   só mês terminado; com pendência na conferência, só com
                         @Confirmado = 1 e motivo (fica em OBSERVACAO, com o que
                         faltava). Mês anterior aberto só avisa.
                REABRIR  motivo obrigatório; mês seguinte fechado impede (reabrir
                         antes o mais novo, porque o saldo dele parte deste).
                @SomenteConferir = 1: prévia, sem gravar.
                Permissão em FIN_FECHAMENTO: INCLUIR (fechar) e REABRIR.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE (falta confirmar),
                QTD_PENDENCIAS, AVISO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Gravar]
    @IdUsuario        INT,
    @IdEmpresa        INT,
    @Mes              DATE,
    @Acao             VARCHAR(10),
    @Motivo           NVARCHAR(400) = NULL,
    @Confirmado       BIT           = 0,
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Falta       NVARCHAR(400) = N'';
    DECLARE @Empresa     NVARCHAR(150);
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Id          INT;
    DECLARE @Fechado     BIT;
    DECLARE @Outro       DATE;
    DECLARE @Qtd         INT = 0;
    DECLARE @Pendente    BIT = 0;
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();
    DECLARE @Texto       NVARCHAR(7);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Mes    = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Texto  = RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7);
        SELECT @Empresa = ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1;
        SELECT @Id = m.ID_MES_FECHADO, @Fechado = m.FECHADO FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes;

        IF @Acao NOT IN ('FECHAR', 'REABRIR')
            SET @Recusa = N'Ação inválida.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', CASE @Acao WHEN 'FECHAR' THEN 'INCLUIR' ELSE 'REABRIR' END) = 0
            SET @Recusa = CASE @Acao WHEN 'FECHAR' THEN N'Você não tem permissão para fechar o mês.' ELSE N'Você não tem permissão para reabrir o mês.' END;
        ELSE IF @Mes IS NULL OR @Empresa IS NULL
            SET @Recusa = N'Escolha o mês e uma empresa que vai para a contabilidade.';
        ELSE IF @Acao = 'FECHAR' AND ISNULL(@Fechado, 0) = 1
            SET @Recusa = N'O mês ' + @Texto + N' de ' + @Empresa + N' já está fechado.';
        ELSE IF @Acao = 'FECHAR' AND EOMONTH(@Mes) >= CONVERT(DATE, @Agora)
            SET @Recusa = N'O mês ' + @Texto + N' ainda não terminou.';
        ELSE IF @Acao = 'REABRIR' AND ISNULL(@Fechado, 0) = 0
            SET @Recusa = N'O mês ' + @Texto + N' de ' + @Empresa + N' está aberto.';

        IF @Recusa = N'' AND @Acao = 'REABRIR'
        BEGIN
            SELECT @Outro = MAX(m.MES) FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.FECHADO = 1 AND m.MES > @Mes;
            IF @Outro IS NOT NULL
                SET @Recusa = N'Reabra antes o mês ' + RIGHT(CONVERT(NVARCHAR(10), @Outro, 103), 7) + N': o saldo dele parte deste.';
        END;

        IF @Recusa = N'' AND @Acao = 'FECHAR'
        BEGIN
            SET @EtapaAtual = 'Conferência';
            SELECT @Qtd = ISNULL(SUM(x.QTD), 0), @Falta = LEFT(ISNULL(STRING_AGG(x.TEXTO, N'; ') WITHIN GROUP (ORDER BY x.ITEM), N''), 400)
            FROM (SELECT c.ITEM, COUNT(*) AS QTD,
                         CONVERT(NVARCHAR(10), COUNT(*)) + N' ' + CASE c.ITEM WHEN 'EXTRATO_PENDENTE' THEN N'linha(s) do extrato sem tratar' WHEN 'SEM_EXTRATO' THEN N'conta(s) sem extrato' WHEN 'SEM_CONCILIAR' THEN N'movimento(s) sem conciliar'
                              WHEN 'CAIXA_ABERTO' THEN N'caixa(s) sem fechar' WHEN 'SEM_NOTA' THEN N'pagamento(s) sem nota' ELSE N'livro caixa sem entrega' END AS TEXTO
                  FROM FIN.fn_FIN_Fechamento_Conferencia(@IdEmpresa, @Mes) c WHERE c.NIVEL = 'PENDENCIA' GROUP BY c.ITEM) x
            OPTION (RECOMPILE);
            IF NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = DATEADD(MONTH, -1, @Mes) AND m.FECHADO = 1)
               AND EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES < @Mes AND m.FECHADO = 1)
                SET @Aviso = N'O mês anterior está aberto: quem mudar algo nele muda o saldo deste.';
            IF @Qtd > 0 AND (@Confirmado = 0 OR LEN(@Motivo) < 5) SET @Pendente = 1;
        END;
        IF @Recusa = N'' AND @Acao = 'REABRIR' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo da reabertura (pelo menos 5 letras).';

        IF @Recusa <> N'' OR @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @Recusa = N'' AND @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Pendente = 1 THEN N'Ainda falta: ' + @Falta + N'.' ELSE N'Pronto para ' + LOWER(@Acao) + N'.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Id AS ID, @Pendente AS PENDENTE, @Qtd AS QTD_PENDENCIAS, @Aviso AS AVISO;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        BEGIN TRANSACTION;

        IF @Acao = 'FECHAR'
        BEGIN
            IF @Qtd > 0 SET @Motivo = LEFT(@Motivo + N' (faltava: ' + @Falta + N')', 400);
            UPDATE m
               SET m.FECHADO = 1, m.OBSERVACAO = @Motivo, m.DT_FECHAMENTO = @Agora, m.USUARIO_FECHAMENTO = @Usuario, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Mes_Fechado m WITH (UPDLOCK, HOLDLOCK)
            WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes AND m.FECHADO = 0;
            IF @@ROWCOUNT = 0
                INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO, OBSERVACAO, DT_FECHAMENTO, USUARIO_FECHAMENTO, USUARIO_CRIACAO)
                SELECT @IdEmpresa, @Mes, 1, @Motivo, @Agora, @Usuario, @Usuario
                WHERE NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes);
        END
        ELSE
            UPDATE m
               SET m.FECHADO = 0, m.DT_REABERTURA = @Agora, m.USUARIO_REABERTURA = @Usuario, m.MOTIVO_REABERTURA = @Motivo, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Mes_Fechado m
            WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes AND m.FECHADO = 1;

        SELECT @Id = m.ID_MES_FECHADO FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes;
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
        VALUES (N'FIN.Mes_Fechado', @Id, CASE @Acao WHEN 'FECHAR' THEN 'MES_FECHAR' ELSE 'MES_REABRIR' END, 'MOTIVO',
                CASE @Acao WHEN 'FECHAR' THEN N'Mês ' + @Texto + N' fechado.' ELSE N'Mês ' + @Texto + N' reaberto.' END, @Motivo, @IdUsuario, @Usuario);

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Mês ' + @Texto + N' de ' + @Empresa + CASE @Acao WHEN 'FECHAR' THEN N' fechado.' ELSE N' reaberto.' END AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, CAST(0 AS BIT) AS PENDENTE, @Qtd AS QTD_PENDENCIAS, @Aviso AS AVISO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível concluir o fechamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, CAST(0 AS BIT) AS PENDENTE, 0 AS QTD_PENDENCIAS, CAST(N'' AS NVARCHAR(400)) AS AVISO;
    END CATCH;
END;
GO
