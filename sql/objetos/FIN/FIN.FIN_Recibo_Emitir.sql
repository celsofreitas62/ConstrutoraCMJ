/*******************************************************************************
  Objeto      : [FIN].[FIN_Recibo_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite (ou reemite) o recibo de um recebimento (P29, desenho
                aprovado pelo Celso em 22/12/2026). Recebe UMA baixa e devolve
                tudo o que a API precisa para montar o PDF.
                - Várias parcelas do mesmo cliente e da mesma empresa recebidas
                  na mesma gravação (lote BAIXA) saem num recibo só.
                - Já existe recibo dessa baixa: o mesmo número, com os dados do
                  dia da emissão, como 2ª via (3ª, ...).
                - O parceiro do lançamento foi corrigido depois do recibo: o
                  recibo antigo é cancelado e sai um novo, com outro número.
                - Valor: sempre o recebido na baixa (VALOR_LIQUIDO); ninguém
                  digita. Numeração por empresa e ano (FIN.Recibo_Numeracao).
                - Cheque ainda não compensado: aviso FIN_RECIBO_CHEQUE_TEXTO
                  (conferido a cada emissão, não fica guardado).
                Recusa: conta a pagar, estorno, baixa estornada, lançamento só
                contábil, sem parceiro, sem dinheiro recebido.
                @Acao: IMPRIMIR, EXPORTAR (baixar o PDF) ou ENVIAR (e-mail);
                exige VER e a ação em FIN_RECEBER.
                @SomenteConferir = 1: devolve o recibo como sairia, sem gravar
                nada (NUMERO vazio quando ainda não existe).
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO (ex.: falta a cidade na
                ficha da empresa) e os dados do recibo; ITENS em JSON.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
    v1.1 (22/12/2026) - P29d: com @Acao = ENVIAR devolve também EMAIL_PARA (contatos
                        "Recebe cobrança" do cliente; sem eles, o principal; sem
                        ele, o primeiro), EMAIL_ASSUNTO e EMAIL_TEXTO (parâmetros).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Recibo_Emitir @IdUsuario = 2, @IdBaixa = 1, @Acao = 'IMPRIMIR', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Recibo_Emitir]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Acao             VARCHAR(20)  = 'IMPRIMIR',
    @SomenteConferir  BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Recibo_Emitir]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Msg         NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Integracao  VARCHAR(12);
    DECLARE @Estorno     BIGINT;
    DECLARE @IdLote      BIGINT;
    DECLARE @IdRecibo    BIGINT;
    DECLARE @Antigo      BIGINT;
    DECLARE @IdEmpresa   INT;
    DECLARE @IdPessoa    INT;
    DECLARE @Ano         SMALLINT;
    DECLARE @Numero      INT;
    DECLARE @Via         INT = 1;
    DECLARE @DtEmissao   DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @DtPagamento DATE;
    DECLARE @Forma       VARCHAR(12)   = '';
    DECLARE @Valor       DECIMAL(18,2) = 0;
    DECLARE @Extenso     NVARCHAR(600) = N'';
    DECLARE @EmpNome     NVARCHAR(150) = N'';
    DECLARE @EmpCnpj     VARCHAR(14)   = '';
    DECLARE @EmpEndereco NVARCHAR(400) = N'';
    DECLARE @Cidade      NVARCHAR(70)  = N'';
    DECLARE @PesNome     NVARCHAR(150) = N'';
    DECLARE @PesDoc      VARCHAR(14)   = '';
    DECLARE @Ressalva    NVARCHAR(1000) = N'';
    DECLARE @Assinante   NVARCHAR(150) = N'';
    DECLARE @Cheque      NVARCHAR(400) = N'';
    DECLARE @Itens       NVARCHAR(MAX) = N'[]';
    DECLARE @MailPara    NVARCHAR(2000) = N'';
    DECLARE @MailAssunto NVARCHAR(400)  = N'';
    DECLARE @MailTexto   NVARCHAR(4000) = N'';
    DECLARE @I TABLE (ORDEM INT NOT NULL, ID_BAIXA BIGINT NOT NULL PRIMARY KEY, PARCELA SMALLINT NOT NULL, QTD_PARCELAS SMALLINT NOT NULL,
                      DT_VENCIMENTO DATE NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, REFERENTE NVARCHAR(200) NOT NULL,
                      PRINCIPAL DECIMAL(18,2) NOT NULL, ACRESCIMO DECIMAL(18,2) NOT NULL, DESCONTO DECIMAL(18,2) NOT NULL,
                      RETENCAO DECIMAL(18,2) NOT NULL, RECEBIDO DECIMAL(18,2) NOT NULL, PARCIAL BIT NOT NULL);

    BEGIN TRY
        SET @Acao            = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        BEGIN TRANSACTION;

        -- trava a baixa: dois cliques ao mesmo tempo não geram dois recibos
        SELECT @Tipo = l.TIPO, @Integracao = l.INTEGRACAO, @Estorno = b.ID_BAIXA_ESTORNADA, @IdEmpresa = l.ID_EMPRESA, @IdPessoa = l.ID_PESSOA,
               @DtPagamento = b.DT_PAGAMENTO, @Forma = b.FORMA,
               @IdLote = CASE WHEN lo.ORIGEM = 'BAIXA' THEN b.ID_LOTE END
        FROM FIN.Baixa b WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN SIS.Lote lo      ON lo.ID_LOTE = b.ID_LOTE
        WHERE b.ID_BAIXA = @IdBaixa;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver as contas a receber.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', @Acao) = 0
            SET @Msg = CASE @Acao WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir em Contas a receber.'
                                  WHEN 'EXPORTAR' THEN N'Você não tem permissão para baixar arquivos em Contas a receber.'
                                  ELSE N'Você não tem permissão para enviar por e-mail em Contas a receber.' END;
        IF @Msg = N'' AND @Tipo IS NULL
            SET @Msg = N'Recebimento não encontrado.';
        IF @Msg = N'' AND @Tipo <> 'R'
            SET @Msg = N'O recibo é só para contas a receber.';
        IF @Msg = N'' AND @Estorno IS NOT NULL
            SET @Msg = N'Este registro é um estorno: não tem recibo.';
        IF @Msg = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Msg = N'Este recebimento foi estornado: não tem recibo.';
        IF @Msg = N'' AND @Integracao = 'SO_CONTABIL'
            SET @Msg = N'Lançamento só contábil não gera recibo: não houve entrada de dinheiro.';
        IF @Msg = N'' AND @IdPessoa IS NULL
            SET @Msg = N'O lançamento está sem o cliente. Informe o parceiro antes de emitir o recibo.';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Recibo existente';
            SELECT TOP (1) @IdRecibo = r.ID_RECIBO
            FROM FIN.Recibo_Item ri
            INNER JOIN FIN.Recibo r ON r.ID_RECIBO = ri.ID_RECIBO
            WHERE ri.ID_BAIXA = @IdBaixa AND r.SITUACAO = 'EMITIDO'
            ORDER BY r.ID_RECIBO DESC;

            -- parceiro (ou empresa) mudou depois da emissão: o antigo não vale mais
            IF @IdRecibo IS NOT NULL
               AND EXISTS (SELECT 1
                           FROM FIN.Recibo r
                           INNER JOIN FIN.Recibo_Item ri ON ri.ID_RECIBO = r.ID_RECIBO
                           INNER JOIN FIN.Baixa b        ON b.ID_BAIXA = ri.ID_BAIXA
                           INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
                           INNER JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                           WHERE r.ID_RECIBO = @IdRecibo AND (l.ID_EMPRESA <> r.ID_EMPRESA OR ISNULL(l.ID_PESSOA, 0) <> r.ID_PESSOA))
            BEGIN
                SET @Antigo   = @IdRecibo;
                SET @IdRecibo = NULL;
                SET @Aviso    = N'O cliente do lançamento mudou depois do recibo: o recibo antigo é cancelado e sai um novo, com outro número.';
            END;
        END;

        IF @Msg = N'' AND @IdRecibo IS NOT NULL
            SELECT @Ano = r.ANO, @Numero = r.NUMERO, @Via = r.QTD_EMISSOES + 1, @DtEmissao = r.DT_EMISSAO, @DtPagamento = r.DT_PAGAMENTO, @Forma = r.FORMA,
                   @Valor = r.VALOR, @Extenso = r.VALOR_EXTENSO, @EmpNome = r.EMPRESA_NOME, @EmpCnpj = r.EMPRESA_CNPJ, @EmpEndereco = r.EMPRESA_ENDERECO,
                   @Cidade = r.CIDADE, @PesNome = r.PESSOA_NOME, @PesDoc = r.PESSOA_CPF_CNPJ, @Ressalva = r.RESSALVA, @Assinante = r.ASSINANTE
            FROM FIN.Recibo r
            WHERE r.ID_RECIBO = @IdRecibo;

        IF @Msg = N'' AND @IdRecibo IS NULL
        BEGIN
            SET @EtapaAtual = 'Montar o recibo';
            INSERT INTO @I (ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO, DESCONTO, RETENCAO, RECEBIDO, PARCIAL)
            SELECT ROW_NUMBER() OVER (ORDER BY p.DT_VENCIMENTO, b.ID_BAIXA), b.ID_BAIXA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, l.DOCUMENTO,
                   LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.VALOR_PRINCIPAL, b.JUROS + b.MULTA + b.CORRECAO, b.DESCONTO + b.ABATIMENTO, b.RETENCAO, b.VALOR_LIQUIDO,
                   CASE WHEN p.SALDO > 0 THEN 1 ELSE 0 END
            FROM FIN.Baixa b
            INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            LEFT  JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            WHERE (b.ID_BAIXA = @IdBaixa OR (@IdLote IS NOT NULL AND b.ID_LOTE = @IdLote))
              AND l.TIPO = 'R' AND l.INTEGRACAO <> 'SO_CONTABIL' AND l.ID_EMPRESA = @IdEmpresa AND l.ID_PESSOA = @IdPessoa
              AND b.ID_BAIXA_ESTORNADA IS NULL AND b.VALOR_LIQUIDO > 0
              AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
              AND NOT EXISTS (SELECT 1 FROM FIN.Recibo_Item ri INNER JOIN FIN.Recibo r ON r.ID_RECIBO = ri.ID_RECIBO
                              WHERE ri.ID_BAIXA = b.ID_BAIXA AND r.SITUACAO = 'EMITIDO' AND r.ID_RECIBO <> ISNULL(@Antigo, 0));

            IF NOT EXISTS (SELECT 1 FROM @I WHERE ID_BAIXA = @IdBaixa)
                SET @Msg = N'Não houve entrada de dinheiro neste recebimento: não há recibo a emitir.';

            SELECT @Valor = ISNULL(SUM(i.RECEBIDO), 0) FROM @I i;
            SET @Extenso   = SIS.fn_SIS_Valor_Extenso(@Valor);
            SET @Ano       = YEAR(@DtEmissao);
            SET @Ressalva  = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_RESSALVA'), N''))), 1000);
            SET @Assinante = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_ASSINANTE'), N''))), 150);

            SELECT @EmpNome = e.RAZAO_SOCIAL, @EmpCnpj = e.CNPJ,
                   @EmpEndereco = LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END
                                  + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                  + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END, 400),
                   @Cidade = e.CIDADE + CASE WHEN e.CIDADE <> N'' AND e.UF <> '' THEN N'/' + e.UF ELSE N'' END
            FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa;

            SELECT @PesNome = pe.NOME, @PesDoc = pe.CPF_CNPJ FROM CAD.Pessoa pe WHERE pe.ID_PESSOA = @IdPessoa;
        END;

        IF @Msg <> N''
            COMMIT TRANSACTION;   -- recusa: nada foi gravado, só solta a trava
        ELSE
        BEGIN
            IF @Cidade = N'' AND @Aviso = N''
                SET @Aviso = N'Falta a cidade na ficha da empresa (Cadastros › Empresas): o recibo sai sem o lugar do recebimento.';

            IF @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = 'Gravação';
                SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

                IF @Antigo IS NOT NULL
                    UPDATE r
                       SET r.SITUACAO = 'CANCELADO', r.DT_CANCELAMENTO = SYSDATETIME(), r.USUARIO_CANCELAMENTO = @Usuario,
                           r.MOTIVO_CANCELAMENTO = N'Cliente do lançamento corrigido depois da emissão.', r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo r WHERE r.ID_RECIBO = @Antigo;

                IF @IdRecibo IS NOT NULL
                    UPDATE r
                       SET r.QTD_EMISSOES = @Via, r.DT_ULTIMA_EMISSAO = SYSDATETIME(), r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo r WHERE r.ID_RECIBO = @IdRecibo;
                ELSE
                BEGIN
                    UPDATE n
                       SET @Numero = n.ULTIMO_NUMERO = n.ULTIMO_NUMERO + 1, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo_Numeracao n WITH (UPDLOCK, HOLDLOCK)
                    WHERE n.ID_EMPRESA = @IdEmpresa AND n.ANO = @Ano;

                    IF @@ROWCOUNT = 0
                    BEGIN
                        SET @Numero = 1;
                        INSERT INTO FIN.Recibo_Numeracao (ID_EMPRESA, ANO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdEmpresa, @Ano, @Numero, @Usuario);
                    END;

                    INSERT INTO FIN.Recibo (ID_EMPRESA, ANO, NUMERO, ID_PESSOA, DT_EMISSAO, DT_PAGAMENTO, FORMA, VALOR, VALOR_EXTENSO, EMPRESA_NOME, EMPRESA_CNPJ,
                                            EMPRESA_ENDERECO, CIDADE, PESSOA_NOME, PESSOA_CPF_CNPJ, RESSALVA, ASSINANTE, USUARIO_CRIACAO)
                    VALUES (@IdEmpresa, @Ano, @Numero, @IdPessoa, @DtEmissao, @DtPagamento, @Forma, @Valor, @Extenso, @EmpNome, @EmpCnpj,
                            @EmpEndereco, @Cidade, @PesNome, @PesDoc, @Ressalva, @Assinante, @Usuario);
                    SET @IdRecibo = SCOPE_IDENTITY();

                    INSERT INTO FIN.Recibo_Item (ID_RECIBO, ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO,
                                                 DESCONTO, RETENCAO, RECEBIDO, PARCIAL, USUARIO_CRIACAO)
                    SELECT @IdRecibo, i.ORDEM, i.ID_BAIXA, i.PARCELA, i.QTD_PARCELAS, i.DT_VENCIMENTO, i.DOCUMENTO, i.REFERENTE, i.PRINCIPAL, i.ACRESCIMO,
                           i.DESCONTO, i.RETENCAO, i.RECEBIDO, i.PARCIAL, @Usuario
                    FROM @I i;
                END;
            END;

            -- itens: os da emissão (gravados) ou os montados agora (conferência)
            IF NOT EXISTS (SELECT 1 FROM @I)
                INSERT INTO @I (ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO, DESCONTO, RETENCAO, RECEBIDO, PARCIAL)
                SELECT ri.ORDEM, ri.ID_BAIXA, ri.PARCELA, ri.QTD_PARCELAS, ri.DT_VENCIMENTO, ri.DOCUMENTO, ri.REFERENTE, ri.PRINCIPAL, ri.ACRESCIMO,
                       ri.DESCONTO, ri.RETENCAO, ri.RECEBIDO, ri.PARCIAL
                FROM FIN.Recibo_Item ri WHERE ri.ID_RECIBO = @IdRecibo;

            IF EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN @I i ON i.ID_BAIXA = b.ID_BAIXA WHERE b.FORMA = 'CHEQUE' AND b.COMPENSADO = 0)
                SET @Cheque = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_CHEQUE_TEXTO'), N''))), 400);

            SET @Itens = ISNULL((SELECT i.ID_BAIXA AS idBaixa, i.PARCELA AS parcela, i.QTD_PARCELAS AS qtdParcelas, i.DT_VENCIMENTO AS vencimento,
                                        i.DOCUMENTO AS documento, i.REFERENTE AS referente, i.PRINCIPAL AS principal, i.ACRESCIMO AS acrescimo,
                                        i.DESCONTO AS desconto, i.RETENCAO AS retencao, i.RECEBIDO AS recebido, i.PARCIAL AS parcial
                                 FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

            IF @Acao = 'ENVIAR'
            BEGIN
                SET @EtapaAtual = 'E-mail do cliente';
                ;WITH c AS
                (
                    SELECT pc.ID_PESSOA_CONTATO, LTRIM(RTRIM(pc.VALOR)) AS EMAIL,
                           DENSE_RANK() OVER (ORDER BY CASE WHEN pc.RECEBE_COBRANCA = 1 THEN 0 WHEN pc.PRINCIPAL = 1 THEN 1 ELSE 2 + pc.ID_PESSOA_CONTATO END) AS GRUPO
                    FROM CAD.Pessoa_Contato pc
                    WHERE pc.ID_PESSOA = @IdPessoa AND pc.ATIVO = 1 AND pc.TIPO = 'EMAIL' AND SIS.fn_SIS_Email_Valido(pc.VALOR) = 1
                )
                SELECT @MailPara = LEFT(ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), c.EMAIL), N'; ') WITHIN GROUP (ORDER BY c.ID_PESSOA_CONTATO), N''), 2000)
                FROM c WHERE c.GRUPO = 1;

                SET @MailAssunto = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_EMAIL_ASSUNTO'), N''))), 400);
                IF @MailAssunto = N'' SET @MailAssunto = N'Recibo - {EMPRESA}';
                SET @MailTexto   = REPLACE(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_EMAIL_TEXTO'), N''))), N'|', NCHAR(10));
                SELECT @MailAssunto = LEFT(REPLACE(REPLACE(REPLACE(REPLACE(@MailAssunto, N'{VALOR}', v.VALOR), N'{DATA}', v.DATA), N'{EMPRESA}', @EmpNome), N'{CLIENTE}', @PesNome), 200),
                       @MailTexto   = LEFT(REPLACE(REPLACE(REPLACE(REPLACE(@MailTexto,   N'{VALOR}', v.VALOR), N'{DATA}', v.DATA), N'{EMPRESA}', @EmpNome), N'{CLIENTE}', @PesNome), 4000)
                FROM (SELECT ISNULL(SIS.fn_SIS_Formatar_Moeda(@Valor), N'') AS VALOR, ISNULL(SIS.fn_SIS_Formatar_Data(@DtPagamento), N'') AS DATA) v;
            END;
            COMMIT TRANSACTION;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Msg = N'Não foi possível emitir o recibo. O erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Msg = N'' THEN 1 ELSE 0 END AS BIT)                              AS SUCESSO,
           CAST(CASE WHEN @Msg <> N'' THEN @Msg WHEN @SomenteConferir = 1 THEN N'Conferência do recibo.' ELSE N'Recibo emitido.' END AS NVARCHAR(400)) AS MENSAGEM,
           CAST(CASE WHEN @Msg = N'' THEN @Aviso ELSE N'' END AS NVARCHAR(400))             AS AVISO,
           CAST(CASE WHEN @Msg = N'' THEN @IdRecibo END AS BIGINT)                          AS ID_RECIBO,
           CAST(CASE WHEN @Msg = N'' AND @Numero IS NOT NULL THEN RIGHT('000000' + CONVERT(VARCHAR(10), @Numero), CASE WHEN @Numero > 999999 THEN 10 ELSE 6 END)
                     + '/' + CONVERT(VARCHAR(4), @Ano) ELSE '' END AS VARCHAR(20))          AS NUMERO,
           CAST(@Via AS INT)                                                               AS VIA,
           @DtEmissao                                                                      AS DT_EMISSAO,
           @DtPagamento                                                                    AS DT_PAGAMENTO,
           CAST(ISNULL(@Forma, '') AS VARCHAR(12))                                         AS FORMA,
           @Valor                                                                          AS VALOR,
           @Extenso                                                                        AS VALOR_EXTENSO,
           @IdEmpresa                                                                      AS ID_EMPRESA,
           @EmpNome                                                                        AS EMPRESA_NOME,
           CAST(CASE WHEN @EmpCnpj = '' THEN '' ELSE SIS.fn_SIS_Mascarar_CPF_CNPJ(@EmpCnpj, 0) END AS VARCHAR(20)) AS EMPRESA_CNPJ,
           @EmpEndereco                                                                    AS EMPRESA_ENDERECO,
           @Cidade                                                                         AS CIDADE,
           @IdPessoa                                                                       AS ID_PESSOA,
           @PesNome                                                                        AS PESSOA_NOME,
           CAST(CASE WHEN @PesDoc = '' THEN '' ELSE SIS.fn_SIS_Mascarar_CPF_CNPJ(@PesDoc, 0) END AS VARCHAR(20))   AS PESSOA_CPF_CNPJ,
           @Ressalva                                                                       AS RESSALVA,
           @Assinante                                                                      AS ASSINANTE,
           @Cheque                                                                         AS CHEQUE_TEXTO,
           @Itens                                                                          AS ITENS,
           @MailPara                                                                       AS EMAIL_PARA,
           @MailAssunto                                                                    AS EMAIL_ASSUNTO,
           @MailTexto                                                                      AS EMAIL_TEXTO;
END;
GO
