/*******************************************************************************
  Pacote      : B4a - boleto Sicredi, retorno CNAB 240: leitura do arquivo e previa, sem gravar (COBR.Retorno, fn_COBR_Retorno_Abrir, fn_COBR_Retorno_Titulos); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b3c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B4a_Homologacao_Retorno_Previa.sql, B3c, B3b e B1c.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Retorno.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Retorno]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Arquivo de retorno do CNAB 240 já confirmado (B4a; gravado a partir do B4b). Um por
                convênio, ambiente e NUMERO (a sequência que o Sicredi dá aos arquivos dele): é o que
                impede processar o mesmo arquivo duas vezes e mostra se falta algum no meio.
                ARQUIVO = nome como a pessoa escolheu (só informa). O texto fica em
                COBR.Retorno_Arquivo e os títulos em COBR.Retorno_Item.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno]
    (
        ID_RETORNO         BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL CONSTRAINT DF_Retorno_HOMOLOGACAO DEFAULT (0),
        NUMERO             INT            NOT NULL,
        ARQUIVO            NVARCHAR(260)  NOT NULL CONSTRAINT DF_Retorno_ARQUIVO     DEFAULT (N''),
        DT_GERACAO         DATETIME2(0)   NOT NULL,
        QTD_TITULOS        INT            NOT NULL CONSTRAINT DF_Retorno_QTD_TITULOS DEFAULT (0),
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Retorno_VALOR_PAGO  DEFAULT (0),
        HASH_SHA256        CHAR(64)       NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno          PRIMARY KEY CLUSTERED (ID_RETORNO),
        CONSTRAINT UQ_Retorno_NUMERO   UNIQUE (ID_CONVENIO, HOMOLOGACAO, NUMERO),
        CONSTRAINT UQ_Retorno_HASH     UNIQUE (HASH_SHA256),
        CONSTRAINT FK_Retorno_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Retorno_NUMERO   CHECK (NUMERO BETWEEN 1 AND 999999)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Retorno_Arquivo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Retorno_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Texto do arquivo de retorno, como veio do banco (B4a). No banco de dados, e não em
                pasta, pelo mesmo motivo da remessa (decisão do Celso, 22/12/2026): é pequeno, entra
                no backup e é gravado junto. Separado para não ir para a auditoria.
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno_Arquivo]
    (
        ID_RETORNO         BIGINT         NOT NULL,
        CONTEUDO           VARCHAR(MAX)   NOT NULL,
        QTD_LINHAS         INT            NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Retorno_Arquivo         PRIMARY KEY CLUSTERED (ID_RETORNO),
        CONSTRAINT FK_Retorno_Arquivo_Retorno FOREIGN KEY (ID_RETORNO) REFERENCES [COBR].[Retorno] (ID_RETORNO)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Retorno_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Retorno_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada título de um retorno confirmado (B4a; gravado a partir do B4b): os campos como vieram
                do banco (segmentos T, U e Y04) e o que o sistema decidiu (ACAO, CODIGO, MENSAGEM, AVISO;
                regra única em COBR.fn_COBR_Retorno_Titulos). ID_BOLETO vazio = boleto emitido fora
                do SisCMJ. LINHA = linha do segmento T no arquivo.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno_Item]
    (
        ID_RETORNO_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_RETORNO         BIGINT         NOT NULL,
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno_Item         PRIMARY KEY CLUSTERED (ID_RETORNO_ITEM),
        CONSTRAINT UQ_Retorno_Item_LINHA   UNIQUE (ID_RETORNO, LINHA),
        CONSTRAINT FK_Retorno_Item_Retorno FOREIGN KEY (ID_RETORNO) REFERENCES [COBR].[Retorno] (ID_RETORNO),
        CONSTRAINT FK_Retorno_Item_Boleto  FOREIGN KEY (ID_BOLETO)  REFERENCES [COBR].[Boleto] (ID_BOLETO)
    );
    CREATE INDEX IX_Retorno_Item_BOLETO ON [COBR].[Retorno_Item] (ID_BOLETO, ACAO) WHERE ID_BOLETO IS NOT NULL;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Linhas de um arquivo de retorno, com 240 posições cada (B4a). Aceita fim de linha do
                Windows ou só LF, linha sem os espaços do fim e o caractere de fim de arquivo.
                TAMANHO = tamanho da linha como veio.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Linhas]
(
    @Conteudo  VARCHAR(MAX)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(ROW_NUMBER() OVER (ORDER BY s.ordinal) AS INT) AS N, CAST(s.value AS CHAR(240)) AS T, CAST(DATALENGTH(s.value) AS INT) AS TAMANHO
    FROM STRING_SPLIT(REPLACE(REPLACE(ISNULL(@Conteudo, ''), CHAR(13), ''), CHAR(26), ''), CHAR(10), 1) s
    WHERE s.value <> ''
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Movimentos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Movimentos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Movimentos do retorno CNAB 240 (manual do Sicredi v2.9, item 7.1), com o nome que aparece
                na tela e a ACAO de partida (B4a). Quem decide a ação final é a
                fn_COBR_Retorno_Titulos. GRUPO = tabela de motivos do item 7.2.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Movimentos] ()
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(v.CODIGO AS CHAR(2)) AS CODIGO, CAST(v.NOME AS NVARCHAR(80)) AS NOME, CAST(v.ACAO AS VARCHAR(15)) AS ACAO, CAST(v.GRUPO AS CHAR(1)) AS GRUPO
    FROM (VALUES
        ('02', N'Registrado no banco',                       'REGISTRAR',     'A'),
        ('03', N'Registro recusado',                         'RECUSAR',       'A'),
        ('06', N'Pago',                                      'PAGAR',         'C'),
        ('07', N'Desconto aceito',                           'INFORMAR',      ''),
        ('08', N'Cancelamento do desconto aceito',           'INFORMAR',      ''),
        ('09', N'Baixado sem pagamento',                     'BAIXAR',        'C'),
        ('12', N'Abatimento aceito',                         'INFORMAR',      ''),
        ('13', N'Cancelamento do abatimento aceito',         'INFORMAR',      ''),
        ('14', N'Mudança de vencimento aceita',              'INFORMAR',      ''),
        ('17', N'Pago depois de baixado ou sem registro',    'PAGAR',         'C'),
        ('19', N'Pedido de protesto aceito',                 'INFORMAR',      ''),
        ('20', N'Cancelamento do protesto aceito',           'INFORMAR',      ''),
        ('23', N'Enviado ao cartório',                       'INFORMAR',      ''),
        ('24', N'Retirado do cartório',                      'INFORMAR',      ''),
        ('26', N'Pedido recusado',                           'RECUSA_PEDIDO', 'A'),
        ('27', N'Alteração de dados aceita',                 'INFORMAR',      'D'),
        ('28', N'Tarifa cobrada',                            'INFORMAR',      'B'),
        ('30', N'Alteração de dados recusada',               'RECUSA_PEDIDO', 'A'),
        ('36', N'Pedido de baixa recusado',                  'RECUSA_PEDIDO', 'A'),
        ('51', N'Reconhecido pelo cliente no DDA',           'INFORMAR',      ''),
        ('52', N'Não reconhecido pelo cliente no DDA',       'INFORMAR',      ''),
        ('61', N'Pago pelo PIX',                             'PAGAR',         ''),
        ('78', N'Pedido de negativação recebido',            'INFORMAR',      ''),
        ('79', N'Pedido para tirar a negativação recebido',  'INFORMAR',      ''),
        ('80', N'Negativação feita',                         'INFORMAR',      ''),
        ('81', N'Negativação recusada',                      'INFORMAR',      'F'),
        ('82', N'Negativação retirada',                      'INFORMAR',      ''),
        ('83', N'Retirada da negativação recusada',          'INFORMAR',      'F'),
        ('84', N'Negativação retirada por outro motivo',     'INFORMAR',      'E'),
        ('85', N'Informação do banco',                       'INFORMAR',      'E'),
        ('91', N'Cliente avisou que vai pagar',              'INFORMAR',      ''),
        ('P1', N'QR Code PIX criado',                        'QRCODE',        ''),
        ('P2', N'Registrado sem o QR Code PIX',              'INFORMAR',      ''),
        ('P3', N'Chave PIX recusada pelo banco',             'INFORMAR',      ''),
        ('P6', N'Código PIX repetido ou inválido',           'INFORMAR',      '')
    ) v (CODIGO, NOME, ACAO, GRUPO)
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Motivo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Motivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Motivos do retorno em português (manual do Sicredi v2.9, item 7.2). O arquivo traz até
                cinco códigos de duas posições; o significado depende do GRUPO do movimento
                (fn_COBR_Retorno_Movimentos). Código que não está no manual sai com o número. "00"
                só quer dizer algo no pagamento, e na primeira posição (B4a).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Motivo]
(
    @Grupo    CHAR(1),
    @Motivos  VARCHAR(10)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(ISNULL(STRING_AGG(ISNULL(m.NOME, N'motivo ' + c.CODIGO + N' do banco'), N'; ') WITHIN GROUP (ORDER BY p.P), N'') AS NVARCHAR(300)) AS TEXTO
    FROM (VALUES (1), (3), (5), (7), (9)) p (P)
    CROSS APPLY (SELECT SUBSTRING(CAST(ISNULL(@Motivos, '') AS CHAR(10)), p.P, 2) AS CODIGO) c
    LEFT JOIN
    (
        VALUES
            ('A', '01', N'Código do banco inválido'),
            ('A', '02', N'Código do registro inválido'),
            ('A', '03', N'Segmento inválido'),
            ('A', '04', N'Movimento não permitido para a carteira'),
            ('A', '05', N'Movimento inválido'),
            ('A', '06', N'CPF ou CNPJ da empresa inválido'),
            ('A', '07', N'Cooperativa ou conta inválida'),
            ('A', '08', N'Nosso número inválido'),
            ('A', '09', N'Nosso número repetido'),
            ('A', '10', N'Carteira inválida'),
            ('A', '11', N'Forma de cadastro inválida'),
            ('A', '12', N'Tipo de documento inválido'),
            ('A', '13', N'Tipo de emissão inválido'),
            ('A', '14', N'Tipo de entrega inválido'),
            ('A', '15', N'Características da cobrança incompatíveis'),
            ('A', '16', N'Vencimento inválido'),
            ('A', '17', N'Vencimento anterior à emissão'),
            ('A', '18', N'Vencimento fora do prazo aceito'),
            ('A', '20', N'Valor inválido'),
            ('A', '21', N'Espécie do documento inválida'),
            ('A', '22', N'Espécie não aceita na carteira'),
            ('A', '23', N'Aceite inválido'),
            ('A', '24', N'Data de emissão inválida'),
            ('A', '25', N'Emissão posterior à entrada no banco'),
            ('A', '26', N'Tipo de juros inválido'),
            ('A', '27', N'Taxa de juros inválida'),
            ('A', '28', N'Tipo de desconto inválido'),
            ('A', '29', N'Desconto maior ou igual ao valor'),
            ('A', '30', N'Desconto não confere'),
            ('A', '31', N'Já existe desconto'),
            ('A', '33', N'Abatimento inválido'),
            ('A', '34', N'Abatimento maior ou igual ao valor'),
            ('A', '35', N'Valor a conceder não confere'),
            ('A', '36', N'Já existe abatimento'),
            ('A', '37', N'Código de protesto inválido'),
            ('A', '38', N'Prazo de protesto inválido'),
            ('A', '39', N'Protesto não permitido'),
            ('A', '40', N'Boleto já com ordem de protesto'),
            ('A', '41', N'Boleto sem pedido de protesto'),
            ('A', '44', N'Moeda inválida'),
            ('A', '45', N'Falta o nome do cliente'),
            ('A', '46', N'CPF ou CNPJ do cliente inválido'),
            ('A', '47', N'Falta o endereço do cliente'),
            ('A', '48', N'CEP inválido'),
            ('A', '53', N'CPF ou CNPJ do beneficiário final inválido'),
            ('A', '54', N'Falta o beneficiário final'),
            ('A', '55', N'Falta o nosso número no banco correspondente'),
            ('A', '56', N'Falta o banco correspondente'),
            ('A', '57', N'Tipo de multa inválido'),
            ('A', '58', N'Data da multa inválida'),
            ('A', '59', N'Multa inválida'),
            ('A', '60', N'Boleto não cadastrado no banco'),
            ('A', '61', N'Pago pelo PIX'),
            ('A', '62', N'Tipo de impressão inválido'),
            ('A', '63', N'Boleto já cadastrado no banco'),
            ('A', '64', N'Número da linha inválido'),
            ('A', '79', N'Data dos juros inválida'),
            ('A', '80', N'Data do desconto inválida'),
            ('A', '84', N'Autorização inexistente'),
            ('A', '85', N'Boleto com pagamento vinculado'),
            ('A', '86', N'Seu número inválido'),
            ('A', '87', N'Código de protesto inválido'),
            ('A', 'A4', N'Cliente usa DDA'),
            ('A', 'CZ', N'Instrução inválida'),
            ('A', 'L6', N'Instrução inválida para pessoa física'),
            ('B', '01', N'Extrato de posição'),
            ('B', '02', N'Manutenção de boleto vencido'),
            ('B', '03', N'Sustação de protesto'),
            ('B', '04', N'Protesto'),
            ('B', '05', N'Outras instruções'),
            ('B', '06', N'Outras ocorrências'),
            ('B', '08', N'Custas de protesto'),
            ('B', '09', N'Custas de sustação'),
            ('B', '10', N'Custas do distribuidor'),
            ('B', '11', N'Custas de edital'),
            ('B', '12', N'Devolução de boleto vencido'),
            ('B', '13', N'Registro, cobrado na baixa ou no pagamento'),
            ('B', '17', N'Mudança de vencimento'),
            ('B', '18', N'Abatimento ou desconto'),
            ('B', '19', N'Arquivo mensal'),
            ('B', '20', N'Boleto emitido pelo banco'),
            ('B', 'S4', N'Negativação'),
            ('B', 'S5', N'Retirada da negativação'),
            ('C', '00', N'Na rede do banco'),
            ('C', '01', N'Por saldo'),
            ('C', '02', N'Por conta'),
            ('C', '03', N'No banco, em dinheiro'),
            ('C', '04', N'Compensação eletrônica'),
            ('C', '05', N'Compensação convencional'),
            ('C', '06', N'Por meio eletrônico'),
            ('C', '07', N'Depois de feriado local'),
            ('C', '08', N'Em cartório'),
            ('C', '09', N'Pedido pelo banco'),
            ('C', '10', N'Pedido da empresa, por arquivo'),
            ('C', '11', N'Pedido da empresa, pelo site'),
            ('C', '12', N'Fim do prazo definido pela empresa'),
            ('C', '13', N'Fim do prazo do banco'),
            ('C', '14', N'Protestado'),
            ('C', '15', N'Boleto excluído'),
            ('C', '30', N'No banco, em cheque'),
            ('C', '31', N'Em correspondente'),
            ('C', '61', N'PIX'),
            ('D', '01', N'Mudança de carteira'),
            ('E', 'N1', N'Fim do prazo'),
            ('E', 'N2', N'Ordem judicial'),
            ('E', 'N3', N'Pedido da empresa'),
            ('E', 'N4', N'Carta devolvida pelo correio'),
            ('E', 'N5', N'Diversos'),
            ('F', 'S1', N'Recusado pela empresa de negativação')
    ) m (GRUPO, CODIGO, NOME) ON m.GRUPO = @Grupo AND m.CODIGO = c.CODIGO
    WHERE @Grupo <> '' AND c.CODIGO <> '' AND (c.CODIGO <> '00' OR (@Grupo = 'C' AND p.P = 1))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Ler.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Ler]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Lê os títulos de um arquivo de retorno CNAB 240 (manual do Sicredi v2.9, itens 9.4 a 9.6),
                uma linha por segmento T, com os valores do U e o PIX do Y04 (B4a). Só lê: não
                consulta boleto nem decide nada. Chamar depois da fn_COBR_Retorno_Abrir, que confere
                se o arquivo está inteiro e se os campos são legíveis.
                NOSSO_NUMERO: 9 dígitos, venha o campo alinhado à esquerda ou com zeros na frente.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Ler]
(
    @Conteudo  VARCHAR(MAX)
)
RETURNS @Titulos TABLE
(
        LINHA              INT            NOT NULL PRIMARY KEY,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL
)
AS
BEGIN
    DECLARE @L TABLE (N INT NOT NULL PRIMARY KEY, T CHAR(240) NOT NULL, SEG CHAR(1) NOT NULL, BLOCO INT NOT NULL);

    INSERT INTO @L (N, T, SEG, BLOCO)
    SELECT l.N, l.T, SUBSTRING(l.T, 14, 1), ISNULL(MAX(CASE WHEN SUBSTRING(l.T, 14, 1) = 'T' THEN l.N END) OVER (ORDER BY l.N ROWS UNBOUNDED PRECEDING), 0)
    FROM COBR.fn_COBR_Retorno_Linhas(@Conteudo) l
    WHERE SUBSTRING(l.T, 8, 1) = '3';

    INSERT INTO @Titulos (LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA,
                          ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID)
    SELECT t.N, SUBSTRING(t.T, 16, 2), RTRIM(SUBSTRING(t.T, 214, 10)),
           CASE WHEN LEN(n.NN) = 20 AND LEFT(n.NN, 11) = REPLICATE('0', 11) THEN RIGHT(n.NN, 9)
                WHEN LEN(n.NN) = 20 AND RIGHT(n.NN, 11) = REPLICATE('0', 11) THEN LEFT(n.NN, 9) ELSE n.NN END,
           LTRIM(RTRIM(SUBSTRING(t.T, 59, 15))), LTRIM(RTRIM(SUBSTRING(t.T, 106, 25))),
           TRY_CONVERT(DATE, SUBSTRING(t.T, 78, 4) + SUBSTRING(t.T, 76, 2) + SUBSTRING(t.T, 74, 2), 112),
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(t.T, 82, 15)), 0) / 100.0,
           LTRIM(RTRIM(CASE SUBSTRING(t.T, 133, 1) WHEN '1' THEN SUBSTRING(t.T, 138, 11) WHEN '2' THEN SUBSTRING(t.T, 135, 14) ELSE '' END)),
           LTRIM(RTRIM(SUBSTRING(t.T, 149, 40))),
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(t.T, 199, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 18, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 33, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 48, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 63, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 78, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 93, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 108, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 123, 15)), 0) / 100.0,
           TRY_CONVERT(DATE, SUBSTRING(u.T, 142, 4) + SUBSTRING(u.T, 140, 2) + SUBSTRING(u.T, 138, 2), 112),
           TRY_CONVERT(DATE, SUBSTRING(u.T, 150, 4) + SUBSTRING(u.T, 148, 2) + SUBSTRING(u.T, 146, 2), 112),
           ISNULL(LTRIM(RTRIM(SUBSTRING(y.T, 82, 77))), ''), ISNULL(LTRIM(RTRIM(SUBSTRING(y.T, 159, 35))), '')
    FROM @L t
    CROSS APPLY (SELECT LTRIM(RTRIM(SUBSTRING(t.T, 38, 20))) AS NN) n
    LEFT JOIN @L u ON u.N = t.N + 1 AND u.SEG = 'U'
    OUTER APPLY (SELECT TOP (1) x.T FROM @L x WHERE x.BLOCO = t.N AND x.SEG = 'Y' AND SUBSTRING(x.T, 18, 2) = '04' ORDER BY x.N) y
    WHERE t.SEG = 'T';

    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Abrir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Abrir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Confere o arquivo de retorno inteiro antes de olhar os títulos (B4a). Regra única da prévia
                e da gravação. Devolve sempre 1 linha; MENSAGEM vazia = pode seguir.
                Recusa: sem permissão (IMPORTAR em COBR_BOLETO), vazio, CNAB 400, remessa, outro
                banco, incompleto, campo ilegível, empresa sem convênio, arquivo já processado
                (mesmo texto ou mesmo número).
                A empresa vem do arquivo (CNPJ, cooperativa e conta ou beneficiário), não da tela.
                AVISO: falta retorno no meio da sequência do banco, ou o arquivo é antigo.
                HOMOLOGACAO = situação do convênio hoje. Convênio desligado também lê: o banco pode
                responder depois.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Abrir]
(
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX)
)
RETURNS @R TABLE (MENSAGEM NVARCHAR(400) NOT NULL, AVISO NVARCHAR(400) NOT NULL, ID_CONVENIO INT NULL, HOMOLOGACAO BIT NOT NULL, NUMERO INT NOT NULL, DT_GERACAO DATETIME2(0) NULL,
                  QTD_LINHAS INT NOT NULL, QTD_TITULOS INT NOT NULL, HASH_SHA256 CHAR(64) NOT NULL)
AS
BEGIN
    DECLARE @L TABLE (N INT NOT NULL PRIMARY KEY, T CHAR(240) NOT NULL, TAMANHO INT NOT NULL, TIPO CHAR(1) NOT NULL, SEG CHAR(1) NOT NULL);
    DECLARE @Msg    NVARCHAR(400) = N'', @Aviso NVARCHAR(400) = N'';
    DECLARE @H      CHAR(240), @Qtd INT, @Titulos INT = 0, @N INT, @Numero INT = 0, @Geracao DATETIME2(0), @Convenio INT, @Homologa BIT = 0;
    DECLARE @Hash   CHAR(64) = CONVERT(CHAR(64), HASHBYTES('SHA2_256', ISNULL(@Conteudo, '')), 2);
    DECLARE @Quando DATETIME2(0), @Ultimo INT;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
    BEGIN
        SET @Msg = N'Você não tem permissão para importar o retorno do banco.';
        GOTO Fim;
    END;

    INSERT INTO @L (N, T, TAMANHO, TIPO, SEG)
    SELECT l.N, l.T, l.TAMANHO, SUBSTRING(l.T, 8, 1), SUBSTRING(l.T, 14, 1) FROM COBR.fn_COBR_Retorno_Linhas(@Conteudo) l;
    SELECT @Qtd = COUNT(*), @Titulos = ISNULL(SUM(CASE WHEN l.TIPO = '3' AND l.SEG = 'T' THEN 1 ELSE 0 END), 0) FROM @L l;
    SELECT @H = l.T FROM @L l WHERE l.N = 1;

    -- 1) é um retorno CNAB 240 do Sicredi?
    IF @Qtd = 0
        SET @Msg = N'O arquivo está vazio.';
    ELSE IF LEFT(@H, 9) = '02RETORNO'
        SET @Msg = N'Este retorno está no formato CNAB 400. Peça à cooperativa o retorno no CNAB 240.';
    ELSE IF LEFT(@H, 8) <> '74800000' OR SUBSTRING(@H, 143, 1) NOT IN ('1', '2')
        SET @Msg = N'Este não é um arquivo de retorno do Sicredi (CNAB 240).';
    ELSE IF SUBSTRING(@H, 143, 1) = '1'
        SET @Msg = N'Este é um arquivo de remessa, o que vai para o banco. Escolha o de retorno, que normalmente termina em .CRT.';
    IF @Msg <> N'' GOTO Fim;

    -- 2) está inteiro?
    IF NOT EXISTS (SELECT 1 FROM @L l WHERE l.N = @Qtd AND LEFT(l.T, 8) = '74899999' AND TRY_CONVERT(INT, SUBSTRING(l.T, 24, 6)) = @Qtd)
        SET @Msg = N'O arquivo está incompleto: a quantidade de linhas não confere com o fim do arquivo. Baixe de novo no Sicredi Internet.';
    ELSE
    BEGIN
        SELECT TOP (1) @N = l.N
        FROM @L l
        LEFT JOIN @L a ON a.N = l.N - 1
        LEFT JOIN @L d ON d.N = l.N + 1
        WHERE l.TAMANHO > 240 OR LEFT(l.T, 3) <> '748'
           OR (l.N BETWEEN 2 AND @Qtd - 1 AND l.TIPO NOT IN ('1', '3', '5'))
           OR (l.TIPO = '1' AND SUBSTRING(l.T, 9, 1) <> 'T')
           OR (l.TIPO = '3' AND l.SEG NOT IN ('T', 'U', 'Y'))
           OR (l.TIPO = '3' AND l.SEG = 'T' AND NOT (ISNULL(d.TIPO, '') = '3' AND ISNULL(d.SEG, '') = 'U' AND SUBSTRING(d.T, 16, 2) = SUBSTRING(l.T, 16, 2)))
           OR (l.TIPO = '3' AND l.SEG = 'U' AND NOT (ISNULL(a.TIPO, '') = '3' AND ISNULL(a.SEG, '') = 'T'))
           OR (l.TIPO = '3' AND l.SEG = 'Y' AND NOT (ISNULL(a.TIPO, '') = '3' AND ISNULL(a.SEG, '') IN ('U', 'Y')))
        ORDER BY l.N;
        IF @N IS NOT NULL
            SET @Msg = N'O arquivo está fora do padrão do Sicredi na linha ' + CONVERT(NVARCHAR(10), @N) + N'. Baixe de novo; se continuar, avise o suporte.';
    END;
    IF @Msg <> N'' GOTO Fim;

    -- 3) valores e datas legíveis (em branco vale zero)
    SELECT TOP (1) @N = l.N
    FROM @L l
    WHERE (l.TIPO = '3' AND l.SEG = 'T'
           AND (   SUBSTRING(l.T, 82, 15) LIKE '%[^0-9]%' OR (SUBSTRING(l.T, 199, 15) <> '' AND SUBSTRING(l.T, 199, 15) LIKE '%[^0-9]%')
                OR (SUBSTRING(l.T, 74, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 78, 4) + SUBSTRING(l.T, 76, 2) + SUBSTRING(l.T, 74, 2), 112) IS NULL)))
       OR (l.TIPO = '3' AND l.SEG = 'U'
           AND (   EXISTS (SELECT 1 FROM (VALUES (18), (33), (48), (63), (78), (93), (108), (123)) p (P) WHERE SUBSTRING(l.T, p.P, 15) <> '' AND SUBSTRING(l.T, p.P, 15) LIKE '%[^0-9]%')
                OR (SUBSTRING(l.T, 138, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 142, 4) + SUBSTRING(l.T, 140, 2) + SUBSTRING(l.T, 138, 2), 112) IS NULL)
                OR (SUBSTRING(l.T, 146, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 150, 4) + SUBSTRING(l.T, 148, 2) + SUBSTRING(l.T, 146, 2), 112) IS NULL)))
    ORDER BY l.N;
    SET @Numero  = ISNULL(TRY_CONVERT(INT, SUBSTRING(@H, 158, 6)), 0);
    SET @Geracao = TRY_CONVERT(DATETIME2(0), SUBSTRING(@H, 148, 4) + '-' + SUBSTRING(@H, 146, 2) + '-' + SUBSTRING(@H, 144, 2) + 'T'
                               + SUBSTRING(@H, 152, 2) + ':' + SUBSTRING(@H, 154, 2) + ':' + SUBSTRING(@H, 156, 2), 126);
    IF @N IS NULL AND (@Numero < 1 OR @Geracao IS NULL) SET @N = 1;
    IF @N IS NOT NULL
    BEGIN
        SET @Msg = N'Há número ou data que não dá para ler na linha ' + CONVERT(NVARCHAR(10), @N) + N' do arquivo. Baixe de novo; se continuar, avise o suporte.';
        GOTO Fim;
    END;

    -- 4) de quem é
    SELECT TOP (1) @Convenio = v.ID_CONVENIO, @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
    FROM COBR.Convenio v
    INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
    CROSS APPLY (SELECT CASE WHEN TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12)) = TRY_CONVERT(BIGINT, REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '')) THEN 1 ELSE 0 END AS PELA_CONTA) x
    WHERE TRY_CONVERT(BIGINT, SUBSTRING(@H, 19, 14)) = TRY_CONVERT(BIGINT, e.CNPJ)
      AND TRY_CONVERT(INT, SUBSTRING(@H, 53, 5)) = TRY_CONVERT(INT, v.COOPERATIVA)
      AND (x.PELA_CONTA = 1 OR TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12)) = TRY_CONVERT(BIGINT, v.BENEFICIARIO))
    ORDER BY x.PELA_CONTA DESC, v.ID_CONVENIO;
    IF @Convenio IS NULL
    BEGIN
        SET @Msg = N'O arquivo é de uma conta sem convênio de cobrança no SisCMJ: ' + ISNULL(NULLIF(LTRIM(RTRIM(SUBSTRING(@H, 73, 30))), ''), 'sem nome')
                 + N', CNPJ ' + SUBSTRING(@H, 19, 14) + N', conta ' + ISNULL(CONVERT(NVARCHAR(20), TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12))), N'?') + N'.';
        GOTO Fim;
    END;

    -- 5) já veio?
    SELECT TOP (1) @Quando = r.DT_CRIACAO FROM COBR.Retorno r
    WHERE r.HASH_SHA256 = @Hash OR (r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa AND r.NUMERO = @Numero) ORDER BY r.ID_RETORNO;
    IF @Quando IS NOT NULL
    BEGIN
        SET @Msg = N'O retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' já foi processado em ' + CONVERT(NVARCHAR(10), @Quando, 103) + N' às ' + CONVERT(NVARCHAR(5), @Quando, 108) + N'.';
        GOTO Fim;
    END;

    -- 6) falta algum no meio?
    SELECT @Ultimo = MAX(r.NUMERO) FROM COBR.Retorno r WHERE r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa;
    IF @Numero > @Ultimo + 1
        SET @Aviso = CASE WHEN @Numero = @Ultimo + 2 THEN N'Falta o retorno nº ' + CONVERT(NVARCHAR(10), @Ultimo + 1)
                          ELSE N'Faltam os retornos nº ' + CONVERT(NVARCHAR(10), @Ultimo + 1) + N' a ' + CONVERT(NVARCHAR(10), @Numero - 1) END
                   + N': baixe no Sicredi Internet, que guarda por 90 dias.';
    ELSE IF @Numero < @Ultimo
        SET @Aviso = N'Este arquivo é anterior ao último processado (nº ' + CONVERT(NVARCHAR(10), @Ultimo) + N').';

Fim:
    INSERT INTO @R (MENSAGEM, AVISO, ID_CONVENIO, HOMOLOGACAO, NUMERO, DT_GERACAO, QTD_LINHAS, QTD_TITULOS, HASH_SHA256)
    VALUES (@Msg, @Aviso, @Convenio, ISNULL(@Homologa, 0), @Numero, @Geracao, ISNULL(@Qtd, 0), @Titulos, @Hash);
    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Titulos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única do que fazer com cada título do retorno (B4a), usada pela prévia e pela
                gravação. Não grava nada. Regras aprovadas pelo Celso em 23/12/2026.
                ACAO:
                  REGISTRAR      o banco aceitou o boleto
                  RECUSAR        o banco recusou o registro; a parcela fica livre
                  PAGAR          baixar a parcela, com MULTA e JUROS separados
                  BAIXAR         o banco baixou sem pagamento; a parcela continua em aberto
                  RECUSA_PEDIDO  o pedido de baixa não foi aceito e pode ir de novo
                  QRCODE         só o código PIX chegou
                  INFORMAR       nada a fazer
                  CONFERIR       não fecha: a pessoa resolve (CODIGO diz o quê)
                  DE_FORA        boleto que não saiu do SisCMJ
                Pago: data do crédito; valor pago = valor do boleto + acréscimo. Multa até o
                percentual do boleto; o resto é juros. Homologação nunca vira PAGAR.
                Parcela já recebida: JA_BAIXADA quando é o mesmo dinheiro (forma Boleto, ou mesma
                conta e valor com data próxima do crédito, parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA:
                o extrato pode ter chegado antes); senão PAGO_DUAS_VEZES.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Titulos]
(
    @Conteudo     VARCHAR(MAX),
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS @T TABLE
(
        LINHA              INT            NOT NULL PRIMARY KEY,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
)
AS
BEGIN
    DECLARE @IdConta INT = (SELECT v.ID_CONTA FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio);
    DECLARE @Dias    INT = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);

    INSERT INTO @T (LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID,
                    ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS)
    SELECT t.LINHA, t.MOVIMENTO, t.MOTIVOS, t.NOSSO_NUMERO, t.SEU_NUMERO, t.USO_EMPRESA, t.DT_VENCIMENTO, t.VALOR, t.PAGADOR_CPF_CNPJ, t.PAGADOR_NOME, t.TARIFA, t.ACRESCIMO, t.DESCONTO, t.ABATIMENTO, t.IOF, t.VALOR_PAGO, t.VALOR_LIQUIDO, t.OUTRAS_DESPESAS, t.OUTROS_CREDITOS, t.DT_OCORRENCIA, t.DT_CREDITO, t.PIX_URL, t.PIX_TXID,
           b.ID_BOLETO,
           CASE WHEN m.CODIGO IS NULL THEN 'CONFERIR' WHEN b.ID_BOLETO IS NULL AND t.NOSSO_NUMERO NOT IN ('', REPLICATE('0', 20)) THEN 'DE_FORA' ELSE m.ACAO END,
           CASE WHEN m.CODIGO IS NULL THEN 'MOVIMENTO_NOVO' ELSE '' END,
           CASE WHEN m.CODIGO IS NULL THEN N'Movimento ' + t.MOVIMENTO + N' não está no manual do banco. Avise o suporte.'
                ELSE m.NOME + CASE WHEN x.TEXTO <> N'' THEN N': ' + x.TEXTO ELSE N'' END + N'.' END,
           N'', 0, 0
    FROM COBR.fn_COBR_Retorno_Ler(@Conteudo) t
    LEFT JOIN COBR.fn_COBR_Retorno_Movimentos() m ON m.CODIGO = t.MOVIMENTO
    OUTER APPLY COBR.fn_COBR_Retorno_Motivo(m.GRUPO, t.MOTIVOS) x
    LEFT JOIN COBR.Boleto b ON b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO = t.NOSSO_NUMERO;

    -- o banco e o SisCMJ têm de falar do mesmo boleto
    UPDATE t SET t.ACAO = 'CONFERIR', t.CODIGO = 'DADOS_NAO_BATEM',
                 t.MENSAGEM = LEFT(t.MENSAGEM + N' O número do boleto, o vencimento ou o valor do arquivo é diferente do que está no SisCMJ.', 400)
    FROM @T t INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    WHERE t.ACAO IN ('REGISTRAR', 'PAGAR')
      AND (t.VALOR <> b.VALOR OR ISNULL(t.DT_VENCIMENTO, '19000101') <> b.DT_VENCIMENTO
           OR (t.USO_EMPRESA <> '' AND ISNULL(TRY_CONVERT(BIGINT, t.USO_EMPRESA), -1) <> b.ID_BOLETO));

    ---------------------------------------------------------------------
    -- Registro, recusa, baixa pelo banco e pedido recusado
    ---------------------------------------------------------------------
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = r.AVISO
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO AND h.SITUACAO_DEPOIS = 'REGISTRADO') THEN 1 ELSE 0 END AS JA_FOI,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Remessa_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '02' AND i.ATIVO = 1) THEN 1 ELSE 0 END AS TEM_PEDIDO,
                        CASE WHEN '63' IN (SUBSTRING(t.MOTIVOS, 1, 2), SUBSTRING(t.MOTIVOS, 3, 2), SUBSTRING(t.MOTIVOS, 5, 2), SUBSTRING(t.MOTIVOS, 7, 2), SUBSTRING(t.MOTIVOS, 9, 2)) THEN 1 ELSE 0 END AS REPETIDO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO') THEN 1 ELSE 0 END, 'REGISTRAR', '', N'',
                CASE WHEN b.SITUACAO = 'EMITIDO' THEN N'No SisCMJ ele ainda não constava como enviado. ' ELSE N'' END
                + CASE WHEN b.HIBRIDO = 1 AND t.PIX_URL = '' THEN N'Veio sem o QR Code PIX.' ELSE N'' END),
            (2, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('CANCELADO', 'RECUSADO') THEN 1 ELSE 0 END, 'CONFERIR', 'ATIVO_NO_BANCO',
                N' No SisCMJ ele está encerrado: peça a baixa pelo Sicredi Internet, para o cliente não pagar.', N''),
            (3, CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (4, CASE WHEN t.ACAO = 'RECUSAR' AND b.SITUACAO = 'RECUSADO' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (5, CASE WHEN t.ACAO = 'RECUSAR' AND (h.JA_FOI = 1 OR h.REPETIDO = 1 OR b.SITUACAO NOT IN ('EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END, 'CONFERIR', 'RECUSA_DUVIDOSA',
                N' O boleto pode estar valendo no banco: confira no Sicredi Internet antes de emitir outro.', N''),
            (6, CASE WHEN t.ACAO = 'RECUSAR' THEN 1 ELSE 0 END, 'RECUSAR', '', N' A parcela fica livre para outro boleto.', N''),
            (7, CASE WHEN t.ACAO = 'BAIXAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') THEN 1 ELSE 0 END, 'BAIXAR', '', N'',
                CASE WHEN b.SITUACAO <> 'BAIXA_PEDIDA' THEN N'A baixa não foi pedida pelo SisCMJ. A parcela continua em aberto.' ELSE N'' END),
            (8, CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (9, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' AND b.SITUACAO = 'BAIXA_PEDIDA' AND h.TEM_PEDIDO = 1 THEN 1 ELSE 0 END, 'RECUSA_PEDIDO', '', N' O pedido pode ir de novo na próxima remessa.', N''),
            (10, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' THEN 1 ELSE 0 END, 'CONFERIR', 'PEDIDO_DESCONHECIDO', N' Não há pedido do SisCMJ para este boleto.', N''),
            (11, CASE WHEN t.ACAO = 'QRCODE' AND t.PIX_URL = '' THEN 1 ELSE 0 END, 'INFORMAR', 'SEM_CODIGO_PIX', N' O código não veio no arquivo.', N''),
            (12, CASE WHEN t.ACAO = 'QRCODE' THEN 1 ELSE 0 END, 'QRCODE', '', N'', N'')
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    ---------------------------------------------------------------------
    -- Pagamento
    ---------------------------------------------------------------------
    UPDATE t SET t.MULTA = m.MULTA, t.JUROS = t.ACRESCIMO - m.MULTA
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CAST(ROUND(b.VALOR * b.MULTA_PERC / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) c
    CROSS APPLY (SELECT CASE WHEN t.ACRESCIMO < c.CHEIA THEN t.ACRESCIMO ELSE c.CHEIA END AS MULTA) m
    WHERE t.ACAO = 'PAGAR';

    WITH P AS
    (
        SELECT t.*, ROW_NUMBER() OVER (PARTITION BY t.ID_BOLETO ORDER BY t.LINHA) AS VEZ
        FROM @T t WHERE t.ACAO = 'PAGAR' AND t.ID_BOLETO IS NOT NULL
    )
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = LEFT(r.AVISO, 400)
    FROM P t
    INNER JOIN COBR.Boleto b     ON b.ID_BOLETO = t.ID_BOLETO
    LEFT JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
    LEFT JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(b.ID_PARCELA) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = t.VALOR_PAGO AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, t.DT_CREDITO)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS JA_VEIO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto o WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO
                                                                       AND o.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END AS OUTRO_ATIVO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN @Homologacao = 1 OR b.HOMOLOGACAO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'HOMOLOGACAO', N' É boleto de homologação: não gera baixa.', N''),
            (2, CASE WHEN t.DESCONTO <> 0 OR t.ABATIMENTO <> 0 OR t.IOF <> 0 OR t.OUTRAS_DESPESAS <> 0 OR t.OUTROS_CREDITOS <> 0
                          OR t.VALOR_PAGO <> t.VALOR + t.ACRESCIMO OR t.VALOR_LIQUIDO <> t.VALOR_PAGO THEN 1 ELSE 0 END, 'CONFERIR', 'VALOR_NAO_FECHA',
                N' O valor pago não fecha com o valor do boleto mais juros e multa.', N''),
            (3, CASE WHEN t.DT_CREDITO IS NULL OR t.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'CONFERIR', 'SEM_DATA', N' O banco não informou a data do pagamento ou do crédito.', N''),
            (4, CASE WHEN t.ACRESCIMO > 0 AND t.DT_OCORRENCIA <= b.DT_VENCIMENTO THEN 1 ELSE 0 END, 'CONFERIR', 'ACRESCIMO_SEM_ATRASO', N' O banco cobrou juros ou multa de boleto pago em dia.', N''),
            (5, CASE WHEN t.VEZ > 1 OR h.JA_VEIO = 1 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', N''),
            (6, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
                N' A parcela deste boleto não existe mais ou está cancelada.', N''),
            (7, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR f.FORMA = 'BOLETO') THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
                N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
                CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
            (8, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida de outra forma: o cliente pode ter pago duas vezes.', N''),
            (9, CASE WHEN p.SALDO <> b.VALOR THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
            (10, 1, 'PAGAR', '', N'',
                CASE WHEN t.DT_CREDITO > @Hoje THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), t.DT_CREDITO, 103) + N'. ' ELSE N'' END
                + CASE WHEN t.ACRESCIMO = 0 AND DATEDIFF(DAY, b.DT_VENCIMENTO, t.DT_OCORRENCIA) > 5 AND b.MULTA_PERC + b.JUROS_MES_PERC > 0 THEN N'Pago com atraso e o banco não cobrou juros nem multa. ' ELSE N'' END
                + CASE WHEN b.SITUACAO IN ('RECUSADO', 'BAIXADO', 'CANCELADO') THEN N'No SisCMJ este boleto já estava encerrado. ' ELSE N'' END
                + CASE WHEN h.OUTRO_ATIVO = 1 THEN N'A parcela tem outro boleto valendo: ele precisa ser baixado no banco.' ELSE N'' END)
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    -- só separa juros e multa do que vai ser baixado
    UPDATE t SET t.MULTA = 0, t.JUROS = 0 FROM @T t WHERE t.ACAO <> 'PAGAR' AND (t.MULTA <> 0 OR t.JUROS <> 0);
    UPDATE t SET t.MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. ' + t.MENSAGEM, 400) FROM @T t WHERE t.ACAO = 'DE_FORA';

    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Previa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Prévia do retorno do banco (B4a): lê o texto do arquivo e mostra o que vai acontecer com
                cada boleto. Não grava nada. Regras: fn_COBR_Retorno_Abrir (arquivo) e
                fn_COBR_Retorno_Titulos (boletos), as mesmas da gravação.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve os dados gerais repetidos em cada linha (sempre ao menos 1 linha) e um
                título por linha: primeiro o que a pessoa precisa conferir. HASH_SHA256 volta na
                gravação, para confirmar que é o mesmo arquivo da prévia.
                VALOR_TARIFAS só informa: a tarifa entra pelo extrato.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Previa_Listar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Previa_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferir o arquivo';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Aviso      NVARCHAR(400) = N'';
    DECLARE @Remessas   NVARCHAR(400);
    DECLARE @Empresa    NVARCHAR(150) = N'';
    DECLARE @Hash       CHAR(64)      = '';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Geracao    DATETIME2(0);
    DECLARE @IdConvenio INT;
    DECLARE @Sucesso    BIT = 0, @Homologa BIT = 0;
    DECLARE @Numero     INT = 0, @Qtd INT = 0, @Pagos INT = 0, @Registros INT = 0, @Recusas INT = 0, @Baixados INT = 0, @Conferir INT = 0, @DeFora INT = 0;
    DECLARE @Valor      DECIMAL(18,2) = 0, @Tarifas DECIMAL(18,2) = 0;

    DROP TABLE IF EXISTS #T;
    CREATE TABLE #T
    (
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
    );

    BEGIN TRY
        SELECT @Msg = a.MENSAGEM, @Aviso = a.AVISO, @IdConvenio = a.ID_CONVENIO, @Homologa = a.HOMOLOGACAO, @Numero = a.NUMERO, @Geracao = a.DT_GERACAO, @Hash = a.HASH_SHA256
        FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        SELECT @Empresa = e.RAZAO_SOCIAL
        FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Montar a prévia';
            INSERT INTO #T SELECT t.* FROM COBR.fn_COBR_Retorno_Titulos(@Conteudo, @IdConvenio, @Homologa, @Hoje) t;

            SELECT @Qtd       = COUNT(*),
                   @Pagos     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN 1 ELSE 0 END), 0),
                   @Valor     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Registros = ISNULL(SUM(CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0),
                   @Recusas   = ISNULL(SUM(CASE WHEN t.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0),
                   @Baixados  = ISNULL(SUM(CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0),
                   @Conferir  = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora    = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0),
                   @Tarifas   = ISNULL(SUM(CASE WHEN t.MOVIMENTO = '28' THEN t.TARIFA ELSE 0 END), 0)
            FROM #T t;

            -- resposta de boleto de remessa ainda não marcada: ela foi enviada, e a gravação marca sozinha
            SELECT @Remessas = STRING_AGG(N'nº ' + CONVERT(NVARCHAR(10), r.NUMERO), N', ') WITHIN GROUP (ORDER BY r.NUMERO)
            FROM COBR.Remessa r
            WHERE r.ID_CONVENIO = @IdConvenio AND r.SITUACAO = 'GERADA'
              AND EXISTS (SELECT 1 FROM COBR.Remessa_Item i INNER JOIN #T t ON t.ID_BOLETO = i.ID_BOLETO WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1
                                 AND ((i.MOVIMENTO = '01' AND t.ACAO IN ('REGISTRAR', 'RECUSAR', 'PAGAR')) OR (i.MOVIMENTO = '02' AND t.ACAO = 'RECUSA_PEDIDO')));
            IF @Remessas IS NOT NULL
                SET @Aviso = LEFT(@Aviso + CASE WHEN @Aviso <> N'' THEN N' ' ELSE N'' END + N'O banco já respondeu a remessa ' + @Remessas + N': ela será marcada como enviada.', 400);

            SET @Sucesso = 1;
            SET @Msg = CASE WHEN @Qtd = 0 THEN N'O banco não informou nenhum boleto neste arquivo.'
                            ELSE N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N': '
                               + CONVERT(NVARCHAR(10), @Pagos) + CASE @Pagos WHEN 1 THEN N' pagamento' ELSE N' pagamentos' END + N' (R$ ' + FORMAT(@Valor, 'N2', 'pt-BR') + N'), '
                               + CONVERT(NVARCHAR(10), @Registros) + CASE @Registros WHEN 1 THEN N' registrado' ELSE N' registrados' END
                               + CASE WHEN @Recusas > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Recusas) + CASE @Recusas WHEN 1 THEN N' recusado' ELSE N' recusados' END ELSE N'' END
                               + CASE WHEN @Baixados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' baixado' ELSE N' baixados' END ELSE N'' END
                               + CASE WHEN @DeFora > 0 THEN N', ' + CONVERT(NVARCHAR(10), @DeFora) + N' de fora do SisCMJ' ELSE N'' END
                               + CASE WHEN @Conferir > 0 THEN N'. Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) ELSE N'' END + N'.' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Aviso = N'', @Qtd = 0, @Pagos = 0, @Valor = 0, @Registros = 0, @Recusas = 0, @Baixados = 0, @Conferir = 0, @DeFora = 0, @Tarifas = 0,
               @Msg = N'Não foi possível ler o retorno do banco. O erro foi registrado para análise.';
        IF OBJECT_ID(N'tempdb..#T') IS NOT NULL DELETE FROM #T;
    END CATCH;

    SELECT CAST(@Sucesso AS BIT) AS SUCESSO_GERAL, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM_GERAL, CAST(@Aviso AS NVARCHAR(400)) AS AVISO_GERAL, @IdConvenio AS ID_CONVENIO, CAST(@Empresa AS NVARCHAR(150)) AS EMPRESA, @Homologa AS HOMOLOGACAO,
           @Numero AS NUMERO, @Geracao AS DT_GERACAO, @Qtd AS QTD_TITULOS, @Pagos AS QTD_PAGOS, @Valor AS VALOR_PAGOS, @Registros AS QTD_REGISTRADOS, @Recusas AS QTD_RECUSADOS,
           @Baixados AS QTD_BAIXADOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA, @Tarifas AS VALOR_TARIFAS, @Hash AS HASH_SHA256,
           t.LINHA, CAST(ISNULL(t.ACAO, '') AS VARCHAR(15)) AS ACAO, CAST(ISNULL(t.CODIGO, '') AS VARCHAR(40)) AS CODIGO, CAST(ISNULL(t.MENSAGEM, N'') AS NVARCHAR(400)) AS MENSAGEM,
           CAST(ISNULL(t.AVISO, N'') AS NVARCHAR(400)) AS AVISO, CAST(ISNULL(t.MOVIMENTO, '') AS CHAR(2)) AS MOVIMENTO, t.ID_BOLETO, b.ID_LANCAMENTO, b.ID_PARCELA,
           CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, t.NOSSO_NUMERO, '') AS VARCHAR(20)) AS NOSSO_NUMERO, CAST(COALESCE(b.PAGADOR_NOME, t.PAGADOR_NOME, N'') AS NVARCHAR(150)) AS CLIENTE,
           CAST(ISNULL(t.PAGADOR_CPF_CNPJ, '') AS VARCHAR(14)) AS CPF_CNPJ, b.PARCELA, b.QTD_PARCELAS, t.DT_VENCIMENTO, t.VALOR, t.MULTA, t.JUROS, t.VALOR_PAGO, t.DT_OCORRENCIA, t.DT_CREDITO, t.TARIFA
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN #T t          ON 1 = 1
    LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    ORDER BY CASE t.ACAO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'RECUSAR' THEN 3 WHEN 'RECUSA_PEDIDO' THEN 4 WHEN 'PAGAR' THEN 5 WHEN 'BAIXAR' THEN 6 WHEN 'REGISTRAR' THEN 7 WHEN 'QRCODE' THEN 8 ELSE 9 END, t.LINHA;
    DROP TABLE IF EXISTS #T;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do COBR
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas da cobrança.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: remessa.
    v1.2 (23/12/2026) - B4a: retorno.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Convenio',     @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Nosso_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa_Numero]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Retorno]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Retorno', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Retorno_Item]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Retorno_Item', @Criar = 1;
GO

PRINT N'Pacote b4a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
