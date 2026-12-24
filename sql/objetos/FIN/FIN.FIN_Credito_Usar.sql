/*******************************************************************************
  Objeto      : [FIN].[FIN_Credito_Usar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usa um crédito de cliente numa parcela em aberto (P09; regras
                aprovadas pelo Celso em 24/12/2026): uma baixa só de abatimento,
                sem dinheiro, pela FIN_Baixa_Gravar (valem as regras dela), na
                conta em que o crédito entrou. Tudo-ou-nada.
                Regras daqui: crédito ativo e com saldo; parcela a receber do
                mesmo cliente e da mesma empresa; data nunca antes do crédito;
                parcela com boleto valendo não recebe crédito (o valor do boleto
                ficaria errado). Boleto feito no site do banco: aviso
                BOLETO_SITE, para confirmar.
                @Valor vazio = o menor entre o saldo do crédito e o da parcela.
                @SomenteConferir = 1: prévia. Desfazer: FIN_Baixa_Estornar da
                baixa do uso. Chama a baixa por INSERT ... EXEC: outra procedure
                ou teste usa @SemResultado = 1 e as saídas.
                Permissão: BAIXAR em FIN_RECEBER.
                Devolve 1 linha, igual à da baixa: SUCESSO, MENSAGEM, ID (da
                baixa), ID_MOVIMENTO (vazio), ID_LOTE, PENDENTE, AVISOS.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Credito_Usar]
    @IdUsuario          INT,
    @IdCredito          INT,
    @IdParcela          BIGINT,
    @Valor              DECIMAL(18,2)   = NULL,
    @DtUso              DATE            = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @Motivo             NVARCHAR(400)   = NULL,
    @SomenteConferir    BIT             = 0,
    @SemResultado       BIT             = 0,
    @SucessoSaida       BIT             = NULL OUTPUT,
    @MensagemSaida      NVARCHAR(400)   = NULL OUTPUT,
    @IdBaixaSaida       BIGINT          = NULL OUTPUT,
    @PendenteSaida      BIT             = NULL OUTPUT,
    @AvisosSaida        NVARCHAR(MAX)   = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Credito_Usar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Pendente     BIT           = 0;
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Trava        BIGINT;
    DECLARE @SaldoCred    DECIMAL(18,2), @DtCredito DATE, @SitCred VARCHAR(10), @PesCred INT, @EmpCred INT, @IdConta INT;
    DECLARE @SaldoParc    DECIMAL(18,2), @Tipo CHAR(1), @PesParc INT, @EmpParc INT, @Boleto NVARCHAR(40), @Site NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(MAX), @Obs NVARCHAR(400), @Confirmados NVARCHAR(1200), @IdBaixa BIGINT, @IdLote BIGINT;

    SET @DtUso  = ISNULL(@DtUso, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
    -- a conta é só a referência do crédito (não passa dinheiro): estes dois avisos da baixa não se aplicam
    SET @Confirmados = ISNULL(NULLIF(@AvisosConfirmados, N'') + N',', N'') + N'CONTA_OUTRA_EMPRESA,BAIXA_ANTES_SALDO';

    DROP TABLE IF EXISTS #CuBaixa;
    CREATE TABLE #CuBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
        BEGIN
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
            GOTO Fim;
        END;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CuUsar;

        -- trava a parcela e o crédito: dois usos ao mesmo tempo não passam do saldo
        SET @EtapaAtual = 'Travar';
        SELECT @SaldoParc = CASE WHEN p.SITUACAO = 'CANCELADA' THEN 0 ELSE p.SALDO END, @Tipo = l.TIPO, @PesParc = l.ID_PESSOA, @EmpParc = l.ID_EMPRESA
        FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = c.ID_CREDITO FROM FIN.Credito c WITH (UPDLOCK, HOLDLOCK) WHERE c.ID_CREDITO = @IdCredito;
        SELECT @SaldoCred = c.SALDO, @DtCredito = c.DT_CREDITO, @SitCred = c.SITUACAO, @PesCred = c.ID_PESSOA, @EmpCred = c.ID_EMPRESA, @IdConta = c.ID_CONTA
        FROM FIN.vw_FIN_Credito c WHERE c.ID_CREDITO = @IdCredito;
        -- a conta do crédito pode ter sido desativada depois: usa outra ativa da empresa
        SELECT TOP 1 @IdConta = k.ID_CONTA FROM BANCO.Conta k WHERE k.ATIVO = 1 AND k.DT_EXCLUSAO IS NULL AND (k.ID_CONTA = @IdConta OR k.ID_EMPRESA = @EmpCred)
        ORDER BY CASE WHEN k.ID_CONTA = @IdConta THEN 0 ELSE 1 END, k.ID_CONTA;
        SELECT TOP 1 @Boleto = b.NOSSO_NUMERO_TEXTO FROM COBR.Boleto b WHERE b.ID_PARCELA = @IdParcela AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC;
        SET @Valor = ISNULL(@Valor, CASE WHEN @SaldoCred < @SaldoParc THEN @SaldoCred ELSE @SaldoParc END);

        SET @EtapaAtual = 'Regras';
        SET @Mensagem = CASE
            WHEN @SitCred IS NULL THEN N'Crédito não encontrado.'
            WHEN @SitCred <> 'ATIVO' THEN N'Este crédito não vale mais: o recebimento dele foi estornado.'
            WHEN @SaldoCred <= 0 THEN N'Este crédito já foi todo usado.'
            WHEN @SaldoParc IS NULL THEN N'Parcela não encontrada.'
            WHEN @Tipo <> 'R' THEN N'O crédito do cliente só pode ser usado em contas a receber.'
            WHEN ISNULL(@PesParc, 0) <> @PesCred THEN N'O crédito é de outro cliente.'
            WHEN @EmpParc <> @EmpCred THEN N'O crédito é de outra empresa: só pode ser usado em parcela da mesma empresa.'
            WHEN @SaldoParc <= 0 THEN N'Esta parcela não tem saldo em aberto.'
            WHEN @Valor <= 0 THEN N'Informe quanto do crédito vai usar.'
            WHEN @Valor > @SaldoCred THEN N'O valor passa do saldo do crédito (' + FORMAT(@SaldoCred, 'N2', 'pt-BR') + N').'
            WHEN @Valor > @SaldoParc THEN N'O valor passa do saldo da parcela (' + FORMAT(@SaldoParc, 'N2', 'pt-BR') + N').'
            WHEN @DtUso < @DtCredito THEN N'A data do uso não pode ser anterior à do crédito (' + CONVERT(NVARCHAR(10), @DtCredito, 103) + N').'
            WHEN @Boleto IS NOT NULL THEN N'A parcela tem o boleto ' + @Boleto + N' valendo, e o valor dele ficaria errado. Cancele o boleto (Cobrança › Boletos) antes de usar o crédito.'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;

        SET @Itens = (SELECT @IdParcela AS idParcela, @Valor AS principal, @Valor AS abatimento FOR JSON PATH);
        SET @Obs   = N'Uso do crédito nº ' + CONVERT(NVARCHAR(10), @IdCredito) + N' do cliente, de ' + CONVERT(NVARCHAR(10), @DtCredito, 103) + N'.';

        SET @EtapaAtual = 'Prévia da baixa';
        INSERT INTO #CuBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtUso, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs,
             @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 1;
        SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Mensagem = ISNULL(x.MENSAGEM, N''), @Avisos = ISNULL(x.AVISOS, N'[]') FROM #CuBaixa x;
        SET @Avisos = ISNULL((SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, j.campo
                              FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12), mensagem NVARCHAR(400), idReferencia BIGINT, campo VARCHAR(40)) j
                              WHERE j.codigo NOT IN ('CONTA_OUTRA_EMPRESA', 'BAIXA_ANTES_SALDO') FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        IF @Sucesso = 1 AND EXISTS (SELECT 1 FROM COBR.Boleto_Site s WHERE s.ID_PARCELA = @IdParcela AND s.ATIVO = 1)
        BEGIN
            SET @Site = N'Esta parcela tem boleto feito no site do Sicredi, com o valor antigo. Cancele ou refaça o boleto lá, senão o cliente paga a mais.';
            SET @Avisos = JSON_MODIFY(@Avisos, 'append $', JSON_QUERY((SELECT 'BOLETO_SITE' AS codigo, 'AVISO' AS nivel, @Site AS mensagem, @IdParcela AS idReferencia, '' AS campo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)));
            IF NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@Confirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = N'BOLETO_SITE')
                SELECT @Pendente = 1, @Mensagem = N'Confira os avisos antes de gravar.';
        END;
        IF @Sucesso = 0 OR @Pendente = 1 OR @SomenteConferir = 1
        BEGIN
            SET @Sucesso = CASE WHEN @SomenteConferir = 1 THEN @Sucesso ELSE 0 END;
            GOTO Desfaz;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Sucesso = 0;
        DELETE FROM #CuBaixa;
        INSERT INTO #CuBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtUso, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs,
             @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP 1 @IdBaixa = x.ID, @IdLote = x.ID_LOTE FROM #CuBaixa x WHERE x.SUCESSO = 1;
        IF @IdBaixa IS NULL
            THROW 50001, N'A baixa do uso do crédito foi recusada depois da prévia.', 1;

        INSERT INTO FIN.Credito_Uso (ID_CREDITO, ID_PARCELA, ID_BAIXA, DT_USO, VALOR, USUARIO_CRIACAO)
        VALUES (@IdCredito, @IdParcela, @IdBaixa, @DtUso, @Valor, @Usuario);
        IF @Site IS NOT NULL
            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Baixa', @IdBaixa, 'BOLETO_SITE', 'AVISO', @Site, N'', @IdParcela, @IdUsuario, @Usuario);

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Mensagem = N'Crédito usado: ' + FORMAT(@Valor, 'N2', 'pt-BR') + N' abatidos da parcela.'
               + CASE WHEN @SaldoCred > @Valor THEN N' Restam ' + FORMAT(@SaldoCred - @Valor, 'N2', 'pt-BR') + N' no crédito nº ' + CONVERT(NVARCHAR(10), @IdCredito) + N'.' ELSE N' O crédito foi todo usado.' END;
        GOTO Fim;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CuUsar;   -- recusa ou prévia: só solta as travas
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @IdBaixaSaida = @IdBaixa, @PendenteSaida = @Pendente, @AvisosSaida = @Avisos;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdBaixa AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(@IdLote AS BIGINT) AS ID_LOTE,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
        DROP TABLE IF EXISTS #CuBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #CuBaixa;
        END;

        SELECT @Sucesso = 0, @Pendente = 0, @Avisos = N'[]', @IdBaixa = NULL, @IdLote = NULL, @Mensagem = N'Não foi possível usar o crédito. Nada foi gravado; o erro foi registrado para análise.';
        SELECT @SucessoSaida = 0, @MensagemSaida = @Mensagem, @IdBaixaSaida = NULL, @PendenteSaida = 0, @AvisosSaida = N'[]';
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdBaixa AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(@IdLote AS BIGINT) AS ID_LOTE,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
