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
