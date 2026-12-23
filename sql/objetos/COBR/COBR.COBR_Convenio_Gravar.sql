/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Inclui (@IdConvenio NULL) ou altera um convênio de cobrança do Sicredi.
                Recusa: conta que não é corrente ativa do banco 748; códigos fora do
                tamanho; conta ou beneficiário já usados em outro convênio; bytes
                iguais ou fora de 2 a 9; ligar sem espécie, sem CNPJ válido ou sem
                endereço da empresa; PRODUCAO sem a data da homologação; mudar conta,
                cooperativa, posto ou beneficiário de convênio que já tem boleto.
                Ao ligar, ou passar da homologação para a produção, @QtdSemBoleto é a
                quantidade de parcelas em aberto sem boleto e sem marca que a pessoa
                conferiu com o site do Sicredi: se houver alguma e o número não vier ou não
                bater, recusa (regra 4 do desenho do B5).
                Permissão: INCLUIR ou ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: @ChavePix (chave aleatória; NULL = não muda).
    v1.2 (23/12/2026) - B5b: @QtdSemBoleto, conferência com o site antes de ligar (regra 4).
    v1.3 (23/12/2026) - B7a: canal só muda sem boleto a caminho do banco; canal API só liga com
                        COBR_API_LIGADA = S.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Gravar]
    @IdUsuario      INT,
    @IdConvenio     INT            = NULL,
    @IdConta        INT            = NULL,
    @Cooperativa    VARCHAR(10)    = NULL,
    @Posto          VARCHAR(10)    = NULL,
    @Beneficiario   VARCHAR(10)    = NULL,
    @Canal          VARCHAR(10)    = 'CNAB240',
    @Situacao       VARCHAR(12)    = 'DESLIGADO',
    @ByteCnab       TINYINT        = 2,
    @ByteApi        TINYINT        = 3,
    @Hibrido        BIT            = 1,
    @Especie        VARCHAR(3)     = '',
    @Aceite         BIT            = 0,
    @MultaPerc      DECIMAL(9,4)   = NULL,
    @JurosMesPerc   DECIMAL(9,4)   = NULL,
    @Instrucao      NVARCHAR(400)  = N'',
    @DtHomologacao  DATE           = NULL,
    @ChavePix       VARCHAR(100)   = NULL,
    @QtdSemBoleto   INT            = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Banco      VARCHAR(10);
    DECLARE @TipoConta  VARCHAR(10);
    DECLARE @EmpresaOk  BIT = 0;
    DECLARE @IdEmpresa  INT, @SemBoleto INT = 0;

    BEGIN TRY
        SET @Cooperativa  = RIGHT('0000' + LTRIM(RTRIM(ISNULL(@Cooperativa, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Cooperativa, '')))) BETWEEN 1 AND 4 THEN 4 ELSE 10 END);
        SET @Posto        = LTRIM(RTRIM(ISNULL(@Posto, '')));
        SET @Beneficiario = RIGHT('00000' + LTRIM(RTRIM(ISNULL(@Beneficiario, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Beneficiario, '')))) BETWEEN 1 AND 5 THEN 5 ELSE 10 END);
        SET @Canal        = UPPER(LTRIM(RTRIM(ISNULL(@Canal, ''))));
        SET @Situacao     = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Especie      = UPPER(LTRIM(RTRIM(ISNULL(@Especie, ''))));
        SET @Instrucao    = LTRIM(RTRIM(ISNULL(@Instrucao, N'')));
        SET @ChavePix     = LOWER(LTRIM(RTRIM(@ChavePix)));

        SELECT @TipoConta = c.TIPO, @Banco = b.CODIGO, @IdEmpresa = c.ID_EMPRESA,
               @EmpresaOk = CASE WHEN d.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END
        FROM BANCO.Conta c
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) d
        WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', CASE WHEN @IdConvenio IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar convênios de cobrança.';
        IF @Recusa = N'' AND @IdConvenio IS NOT NULL AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND (ISNULL(@TipoConta, '') <> 'CORRENTE' OR ISNULL(@Banco, '') <> '748')
            SET @Recusa = N'Escolha uma conta corrente ativa do Sicredi (banco 748).';
        IF @Recusa = N'' AND (LEN(@Cooperativa) <> 4 OR @Cooperativa LIKE '%[^0-9]%')
            SET @Recusa = N'Cooperativa: informe os 4 números (ex.: 0217).';
        IF @Recusa = N'' AND (LEN(@Posto) <> 2 OR @Posto LIKE '%[^0-9]%')
            SET @Recusa = N'Posto: informe os 2 números (ex.: 55).';
        IF @Recusa = N'' AND (LEN(@Beneficiario) <> 5 OR @Beneficiario LIKE '%[^0-9]%')
            SET @Recusa = N'Código do beneficiário: informe os 5 números, sem o posto e sem o dígito da conta.';
        IF @Recusa = N'' AND @Canal NOT IN ('CNAB240', 'API')
            SET @Recusa = N'Canal inválido: escolha CNAB 240 (arquivo) ou API.';
        IF @Recusa = N'' AND @Situacao NOT IN ('DESLIGADO', 'HOMOLOGACAO', 'PRODUCAO')
            SET @Recusa = N'Situação inválida.';
        IF @Recusa = N'' AND (ISNULL(@ByteCnab, 0) NOT BETWEEN 2 AND 9 OR ISNULL(@ByteApi, 0) NOT BETWEEN 2 AND 9 OR @ByteCnab = @ByteApi)
            SET @Recusa = N'Byte do nosso número: use de 2 a 9, diferente em cada canal.';
        IF @Recusa = N'' AND @Especie NOT IN ('', 'DMI', 'DSI', 'NP', 'RC', 'ND', 'OS')
            SET @Recusa = N'Espécie do documento inválida.';
        IF @Recusa = N'' AND (ISNULL(@MultaPerc, 0) NOT BETWEEN 0 AND 20 OR ISNULL(@JurosMesPerc, 0) NOT BETWEEN 0 AND 20)
            SET @Recusa = N'Multa e juros: informe de 0 a 20%.';
        IF @Recusa = N'' AND @ChavePix <> '' AND (LEN(@ChavePix) <> 36 OR TRY_CONVERT(UNIQUEIDENTIFIER, @ChavePix) IS NULL)
            SET @Recusa = N'Chave PIX: use a chave aleatória da conta no Sicredi (36 letras e números, com os traços).';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @Especie = ''
            SET @Recusa = N'Antes de ligar o convênio, informe a espécie do documento (confirme com o contador).';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @EmpresaOk = 0
            SET @Recusa = N'Antes de ligar o convênio, preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).';
        IF @Recusa = N'' AND @Situacao = 'PRODUCAO' AND @DtHomologacao IS NULL
            SET @Recusa = N'Só passa para produção depois que o Sicredi aprovar a homologação: informe a data.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO <> ISNULL(@IdConvenio, 0)
                                       AND (v.ID_CONTA = @IdConta OR (v.COOPERATIVA = @Cooperativa AND v.POSTO = @Posto AND v.BENEFICIARIO = @Beneficiario)))
            SET @Recusa = N'Já existe um convênio com esta conta ou com este beneficiário.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v
                                     WHERE v.ID_CONVENIO = @IdConvenio
                                       AND (v.ID_CONTA <> @IdConta OR v.COOPERATIVA <> @Cooperativa OR v.POSTO <> @Posto OR v.BENEFICIARIO <> @Beneficiario)
                                       AND EXISTS (SELECT 1 FROM COBR.Nosso_Numero n WHERE n.ID_CONVENIO = v.ID_CONVENIO AND n.ULTIMO_NUMERO > 0))
            SET @Recusa = N'Este convênio já numerou boletos: a conta e os códigos do Sicredi não podem mudar.';

        IF @Recusa = N'' AND @Canal = 'API' AND @Situacao <> 'DESLIGADO' AND SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 0
           AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio AND v.CANAL = 'API' AND v.SITUACAO <> 'DESLIGADO')
            SET @Recusa = SIS.fn_SIS_Parametro_Numerar(N'A API do Sicredi está desligada neste sistema (parâmetro COBR_API_LIGADA). Ligue a API antes ou use o canal CNAB 240.');
        -- regra 4 do B7: o boleto termina no canal em que nasceu. Baixa pedida pela API segue sozinha; a do CNAB depende da próxima remessa
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v INNER JOIN COBR.Boleto b ON b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = v.CANAL
                                     WHERE v.ID_CONVENIO = @IdConvenio AND v.CANAL <> @Canal
                                       AND (b.SITUACAO IN ('EMITIDO', 'ENVIADO') OR (b.SITUACAO = 'BAIXA_PEDIDA' AND b.CANAL = 'CNAB240')))
            SET @Recusa = N'O canal não pode mudar agora: há boleto a caminho do banco. Espere a resposta do Sicredi ou cancele esses boletos na tela Boletos.';

        -- regra 4 do B5: antes de ligar, conferir com o site as parcelas sem boleto e sem marca
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio AND v.SITUACAO IN (@Situacao, 'PRODUCAO'))
        BEGIN
            SET @SemBoleto = (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@IdEmpresa));
            IF @SemBoleto > 0 AND @QtdSemBoleto IS NULL
                SET @Recusa = N'Antes de ligar, confira com o site do Sicredi as ' + CONVERT(NVARCHAR(10), @SemBoleto) + N' parcela(s) em aberto sem boleto e marque as que já têm boleto no site.';
            ELSE IF @SemBoleto > 0 AND @QtdSemBoleto <> @SemBoleto
                SET @Recusa = N'A lista de parcelas sem boleto mudou (agora são ' + CONVERT(NVARCHAR(10), @SemBoleto) + N'). Confira de novo antes de ligar.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        IF @IdConvenio IS NULL
        BEGIN
            INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, BYTE_CNAB, BYTE_API, HIBRIDO, ESPECIE, ACEITE,
                                       MULTA_PERC, JUROS_MES_PERC, INSTRUCAO, DT_HOMOLOGACAO, CHAVE_PIX, USUARIO_CRIACAO)
            VALUES (@IdConta, @Cooperativa, @Posto, @Beneficiario, @Canal, @Situacao, @ByteCnab, @ByteApi, ISNULL(@Hibrido, 1), @Especie, ISNULL(@Aceite, 0),
                    @MultaPerc, @JurosMesPerc, @Instrucao, @DtHomologacao, ISNULL(@ChavePix, ''), @Usuario);
            SET @IdConvenio = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_CONTA = @IdConta, v.COOPERATIVA = @Cooperativa, v.POSTO = @Posto, v.BENEFICIARIO = @Beneficiario, v.CANAL = @Canal,
                   v.SITUACAO = @Situacao, v.BYTE_CNAB = @ByteCnab, v.BYTE_API = @ByteApi, v.HIBRIDO = ISNULL(@Hibrido, 1), v.ESPECIE = @Especie,
                   v.ACEITE = ISNULL(@Aceite, 0), v.MULTA_PERC = @MultaPerc, v.JUROS_MES_PERC = @JurosMesPerc, v.INSTRUCAO = @Instrucao,
                   v.DT_HOMOLOGACAO = @DtHomologacao, v.CHAVE_PIX = ISNULL(@ChavePix, v.CHAVE_PIX), v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Convenio v
            WHERE v.ID_CONVENIO = @IdConvenio;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Convênio gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o convênio. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO
