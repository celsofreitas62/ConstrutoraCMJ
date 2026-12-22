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
