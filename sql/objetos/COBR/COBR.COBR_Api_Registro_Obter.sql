/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Registro_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Corpo do pedido de registro do boleto na API do Sicredi (B7c1), em JSON. Usada só pelo
                serviço, depois de COBR_Api_Pedido_Capturar devolver ACAO = REGISTRAR. Não grava nada.
                Fonte: Manual da API da Cobrança 4.0 (jun/2026), cadastro de boletos.
                - codigoBeneficiario não vem aqui: o programa põe o da conta (no ambiente de testes a
                  conta é a do manual);
                - datas de início da multa e dos juros não vão: com elas o Sicredi registra sem o
                  QR Code. Falta confirmar na homologação desde quando ele conta;
                - juros: percentual ao mês; multa: percentual;
                - nome, endereço e cidade com as mesmas letras do CNAB 240 (o manual da API não diz
                  quais aceita), até 40;
                - validadeAposVencimento: parâmetro COBR_API_QRCODE_DIAS (0 = não vai, e vale o prazo
                  do cadastro no Sicredi).
                Devolve 1 linha. CODIGO: vazio = pode enviar CORPO; NAO_VALE = o pedido não está mais
                esperando este envio (não fazer nada); RECUSA = o boleto não tem como ser registrado,
                com o motivo em MENSAGEM (gravar como RECUSADO, sem falar com o banco).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Registro_Obter]
    @IdPedido      BIGINT,
    @IdRequisicao  UNIQUEIDENTIFIER,
    @Hoje          DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128)  = N'[COBR].[COBR_Api_Registro_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)   = 'Conferência';
    DECLARE @Dias       INT            = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_QRCODE_DIAS'), 0);
    DECLARE @Codigo     VARCHAR(10)    = 'NAO_VALE';
    DECLARE @Mensagem   NVARCHAR(400)  = N'Este pedido não está mais esperando este envio.';
    DECLARE @Corpo      NVARCHAR(4000) = N'';
    DECLARE @IdBoleto   BIGINT, @Nome VARCHAR(40), @Endereco VARCHAR(40), @Cidade VARCHAR(40);

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));

        SELECT @IdBoleto = p.ID_BOLETO
        FROM COBR.Api_Pedido p
        WHERE p.ID_API_PEDIDO = @IdPedido AND p.ID_REQUISICAO = @IdRequisicao AND p.STATUS = 'PROCESSANDO' AND p.ACAO = 'REGISTRAR';

        IF @IdBoleto IS NOT NULL
        BEGIN
            SELECT @Nome     = COBR.fn_COBR_Texto_Cnab(b.PAGADOR_NOME, 40),
                   @Endereco = COBR.fn_COBR_Texto_Cnab(b.PAGADOR_ENDERECO, 40),
                   @Cidade   = COBR.fn_COBR_Texto_Cnab(b.PAGADOR_CIDADE, 40)
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;

            SELECT @Mensagem = CASE
                       WHEN b.DT_VENCIMENTO < @Hoje THEN N'Venceu em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N' sem ir ao banco: emita outro com vencimento novo.'
                       WHEN b.MULTA_PERC <> ROUND(b.MULTA_PERC, 2) OR b.JUROS_MES_PERC <> ROUND(b.JUROS_MES_PERC, 2)
                           THEN N'Multa ou juros com mais de 2 casas decimais: o Sicredi só aceita 2. Acerte no convênio e emita outro.'
                       WHEN b.PAGADOR_CPF_CNPJ LIKE '%[^0-9]%' OR LEN(b.PAGADOR_CPF_CNPJ) NOT IN (11, 14)
                           THEN N'CPF ou CNPJ do cliente fora do formato que o Sicredi aceita (só números). Confira o cadastro ou fale com a cooperativa.'
                       WHEN @Nome = '' OR @Endereco = '' OR @Cidade = '' THEN N'Nome, endereço ou cidade do cliente sem nenhuma letra que o banco aceite: acerte o cadastro e emita outro.'
                       ELSE N'' END
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;
            SET @Codigo = CASE WHEN @Mensagem = N'' THEN '' ELSE 'RECUSA' END;
        END;

        IF @Codigo = ''
        BEGIN
            SET @EtapaAtual = 'Montar o pedido';
            SET @Corpo = ISNULL(
            (
                SELECT CASE b.HIBRIDO WHEN 1 THEN 'HIBRIDO' ELSE 'NORMAL' END                       AS tipoCobranca,
                       b.NOSSO_NUMERO                                                               AS nossoNumero,
                       b.SEU_NUMERO                                                                 AS seuNumero,
                       CASE b.ESPECIE WHEN 'DMI' THEN 'DUPLICATA_MERCANTIL_INDICACAO' WHEN 'DSI' THEN 'DUPLICATA_SERVICO_INDICACAO' WHEN 'NP' THEN 'NOTA_PROMISSORIA'
                                      WHEN 'RC' THEN 'RECIBO' WHEN 'ND' THEN 'NOTA_DEBITO' ELSE 'OUTROS' END AS especieDocumento,
                       CONVERT(CHAR(10), b.DT_VENCIMENTO, 23)                                       AS dataVencimento,
                       b.VALOR                                                                      AS valor,
                       CASE WHEN b.JUROS_MES_PERC > 0 THEN 'PERCENTUAL' END                         AS tipoJuros,
                       CASE WHEN b.JUROS_MES_PERC > 0 THEN 'MENSAL' END                             AS tipoJurosPercentual,
                       CASE WHEN b.JUROS_MES_PERC > 0 THEN CAST(b.JUROS_MES_PERC AS DECIMAL(5,2)) END AS juros,
                       CASE WHEN b.MULTA_PERC > 0 THEN 'PERCENTUAL' END                             AS tipoMulta,
                       CASE WHEN b.MULTA_PERC > 0 THEN CAST(b.MULTA_PERC AS DECIMAL(5,2)) END       AS multa,
                       CASE WHEN b.HIBRIDO = 1 AND @Dias BETWEEN 1 AND 9999 THEN @Dias END          AS validadeAposVencimento,
                       CASE LEN(b.PAGADOR_CPF_CNPJ) WHEN 11 THEN 'PESSOA_FISICA' ELSE 'PESSOA_JURIDICA' END AS [pagador.tipoPessoa],
                       b.PAGADOR_CPF_CNPJ                                                           AS [pagador.documento],
                       @Nome                                                                        AS [pagador.nome],
                       @Endereco                                                                    AS [pagador.endereco],
                       @Cidade                                                                      AS [pagador.cidade],
                       UPPER(b.PAGADOR_UF)                                                          AS [pagador.uf],
                       b.PAGADOR_CEP                                                                AS [pagador.cep]
                FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ), N'');
            IF @Corpo = N'' THROW 50001, N'O pedido de registro saiu vazio.', 1;
        END;

        SELECT @Codigo AS CODIGO, @Mensagem AS MENSAGEM, @Corpo AS CORPO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
