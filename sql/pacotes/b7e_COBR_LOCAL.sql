/*******************************************************************************
  Pacote      : B7e - boleto pela API do Sicredi: consulta dos pagos, gravados pelo caminho do retorno (COBR.Api_Pagos, COBR_Api_Pagos_*, fn_COBR_Retorno_Pagamento, COBR.Retorno v1.1); parametros 215 a 218; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7d ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7e_Homologacao_Api_Pagos.sql, B4a a B4d1, B5e, B7a, P50, P50b2a e, com o rodar.cmd reaberto, sql/local/B7e_Pagos_Do_Comeco_Ao_Fim_LOCAL.sql.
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
                VALOR_PAGO = soma do que o arquivo traz como pago, baixado aqui ou não.
                ARQUIVO = nome como a pessoa escolheu (só informa). O texto fica em
                COBR.Retorno_Arquivo e os títulos em COBR.Retorno_Item.
                ORIGEM: CNAB (o arquivo) ou API (B7e: os pagamentos que o sistema perguntou ao Sicredi; um
                por convênio e dia, NUMERO = aammdd, DT_GERACAO = o dia, sem arquivo guardado).
                NOME: como chamar nos textos ("retorno nº 12", "consulta da API de 24/12/2026").
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (24/12/2026) - B7e: ORIGEM e NOME; número único por origem.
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

IF COL_LENGTH(N'COBR.Retorno', N'ORIGEM') IS NULL
    ALTER TABLE [COBR].[Retorno] ADD ORIGEM VARCHAR(5) NOT NULL CONSTRAINT DF_Retorno_ORIGEM DEFAULT ('CNAB')
        CONSTRAINT CK_Retorno_ORIGEM CHECK (ORIGEM IN ('CNAB', 'API'));
GO

IF COL_LENGTH(N'COBR.Retorno', N'NOME') IS NULL
    ALTER TABLE [COBR].[Retorno] ADD NOME AS (CAST(CASE ORIGEM WHEN 'API' THEN N'consulta da API de ' + CONVERT(NVARCHAR(10), DT_GERACAO, 103) ELSE N'retorno nº ' + CONVERT(NVARCHAR(10), NUMERO) END AS NVARCHAR(40)));
GO

IF NOT EXISTS (SELECT 1 FROM sys.key_constraints k WHERE k.name = N'UQ_Retorno_ORIGEM' AND k.parent_object_id = OBJECT_ID(N'[COBR].[Retorno]'))
BEGIN
    ALTER TABLE [COBR].[Retorno] DROP CONSTRAINT IF EXISTS UQ_Retorno_NUMERO;
    ALTER TABLE [COBR].[Retorno] ADD CONSTRAINT UQ_Retorno_ORIGEM UNIQUE (ID_CONVENIO, HOMOLOGACAO, ORIGEM, NUMERO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Api_Pagos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Api_Pagos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Consulta dos boletos pagos na API do Sicredi (B7e): a situação de cada convênio, uma linha
                por convênio. Os pagamentos em si ficam em COBR.Retorno_Item, como os do arquivo.
                DT_PROXIMA: quando consultar de novo. Na captura vai para 30 minutos à frente: se o
                serviço parar no meio, a consulta volta sozinha.
                DIA_CERTO: até que dia tudo já foi consultado sem erro. Servidor parado por dias: a
                próxima consulta começa daí.
                FALHAS: consultas seguidas com erro (zera quando dá certo).
                ID_REQUISICAO muda a cada captura. Nunca guarda credencial.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pagos]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pagos]
    (
        ID_CONVENIO        INT              NOT NULL,
        ID_REQUISICAO      UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Api_Pagos_ID_REQUISICAO DEFAULT (NEWID()),
        DT_PROXIMA         DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pagos_DT_PROXIMA    DEFAULT ('19000101'),
        DT_CAPTURA         DATETIME2(0)     NULL,
        SERVIDOR           NVARCHAR(128)    NOT NULL CONSTRAINT DF_Api_Pagos_SERVIDOR      DEFAULT (N''),
        DT_ULTIMA_CERTA    DATETIME2(0)     NULL,
        DIA_CERTO          DATE             NULL,
        FALHAS             INT              NOT NULL CONSTRAINT DF_Api_Pagos_FALHAS        DEFAULT (0),
        MENSAGEM           NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pagos_MENSAGEM      DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pagos_DT_CRIACAO    DEFAULT (SYSDATETIME()),
        DT_ALTERACAO       DATETIME2(0)     NULL,
        CONSTRAINT PK_Api_Pagos          PRIMARY KEY CLUSTERED (ID_CONVENIO),
        CONSTRAINT FK_Api_Pagos_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros da cobrança em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Parâmetros do boleto. Só insere o que falta (regra 39): nunca
                sobrescreve o valor que a CMJ já alterou. Os parâmetros de uso têm
                NIVEL_MINIMO 1 (os dois administradores alteram).
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2b): COBR_BOLETO_AVISO_GOLPE.
    v1.1 (22/12/2026) - B2c: COBR_BOLETO_PDF_MAX.
    v1.2 (23/12/2026) - B3c: COBR_REMESSA_HORA_LIMITE.
    v1.3 (23/12/2026) - B6a: textos do e-mail (COBR_EMAIL_*) e COBR_BOLETO_INSTRUCAO,
                        aprovados pelo Celso.
    v1.4 (23/12/2026) - B7a: API do Sicredi (COBR_API_*).
    v1.5 (23/12/2026) - B7c1: COBR_API_QRCODE_DIAS.
    v1.6 (24/12/2026) - B7e: COBR_API_PAGOS_*.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('COBR_BOLETO_AVISO_GOLPE' AS VARCHAR(60)),
         CAST(N'Na tela do seu banco, antes de confirmar, veja se o beneficiário é {BENEFICIARIO}, CNPJ {CNPJ}, e se o banco é Sicredi (748).|Apareceu outro nome? Não pague e fale com a empresa pelos contatos que você já conhece.|Desconfie de boleto trocado por telefone, e-mail ou mensagem.' AS NVARCHAR(4000)),
         CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Boleto: aviso contra golpe impresso no recibo do pagador. A barra | muda de linha. Trocados sozinhos: {BENEFICIARIO} e {CNPJ}. Vazio = sem aviso.' AS NVARCHAR(400)), 1, CAST(N'' AS NVARCHAR(400))),
        ('COBR_BOLETO_PDF_MAX', N'100', 'INTEIRO',
         N'Boleto: máximo de boletos num PDF só (imprimir, baixar ou enviar). 0 = sem limite.', 1, N''),
        ('COBR_REMESSA_HORA_LIMITE', N'19:30', 'TEXTO',
         N'Remessa de boletos: até que horas o arquivo enviado pelo Sicredi Internet é processado no mesmo dia. Usado no lembrete da remessa gerada e ainda não enviada.', 1,
         N'16:00;16:30;17:00;17:30;18:00;18:30;19:00;19:30;20:00;20:30;21:00'),
        ('COBR_EMAIL_ASSUNTO', N'Boleto {EMPRESA} - vencimento {VENCIMENTO}', 'TEXTO',
         N'E-mail do boleto ao cliente: assunto. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO} e {VALOR}.', 1, N''),
        ('COBR_EMAIL_TEXTO', N'Olá, {CLIENTE}.||Segue o seu boleto, também em PDF no anexo:||{BOLETOS}||Antes de pagar, confira se o beneficiário é {EMPRESA}.|Se já pagou, desconsidere este e-mail.', 'TEXTO',
         N'E-mail do boleto ao cliente: mensagem. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS} (de cada boleto: referente, valor, vencimento, linha digitável e PIX).', 1, N''),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', N'Boleto vencido em {VENCIMENTO} - {EMPRESA}', 'TEXTO',
         N'E-mail do boleto vencido: assunto, quando todos os boletos do e-mail estão vencidos. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO} e {VALOR}. Vazio = o assunto do boleto a vencer.', 1, N''),
        ('COBR_EMAIL_VENCIDO_TEXTO', N'Olá, {CLIENTE}.||Ainda não identificamos este pagamento:||{BOLETOS}||O boleto em anexo continua valendo. O banco soma a multa e os juros na hora do pagamento.|Se já pagou, desconsidere este e-mail.', 'TEXTO',
         N'E-mail do boleto vencido: mensagem, quando todos os boletos do e-mail estão vencidos. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS}. Vazio = a mensagem do boleto a vencer.', 1, N''),
        ('COBR_BOLETO_INSTRUCAO', N'Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto: o banco calcula a multa e os juros.', 'TEXTO',
         N'Boleto: instrução impressa quando o convênio da empresa não tem a sua (até 400 letras). A barra | muda de linha. A multa e os juros já saem sozinhos. Vale para os boletos emitidos daqui em diante. Vazio = sem instrução.', 1, N''),
        ('COBR_API_LIGADA', N'N', 'SN',
         N'API do Sicredi: S = o sistema envia e consulta boletos pela internet. N = nada é enviado e os boletos do canal API esperam. Ligar só depois de pôr as credenciais no servidor.', 2, N''),
        ('COBR_API_TENTATIVAS_MAX', N'10', 'INTEIRO',
         N'API do Sicredi: quantas vezes o sistema tenta o mesmo pedido antes de parar e avisar. A espera entre as tentativas cresce de 2 até 60 minutos.', 1, N''),
        ('COBR_API_FALHAS_AVISO', N'3', 'INTEIRO',
         N'API do Sicredi: depois de quantas falhas seguidas do mesmo pedido sai o e-mail de aviso (no máximo um por empresa e dia). 0 = avisa só quando o pedido para de vez.', 1, N''),
        ('COBR_API_MINUTOS_PRESO', N'5', 'INTEIRO',
         N'API do Sicredi: depois de quantos minutos um pedido sem resposta do próprio sistema volta para a fila. Antes de repetir, o banco é consultado. Mínimo 2.', 2, N''),
        ('COBR_API_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'API do Sicredi: grupo de e-mail que recebe os avisos de falha (Sistema › E-mails › Grupos de e-mail). Vazio = não avisa.', 1, N''),
        ('COBR_API_QRCODE_DIAS', N'0', 'INTEIRO',
         N'API do Sicredi: por quantos dias depois do vencimento o QR Code PIX do boleto ainda pode ser pago. Vale para os boletos registrados daqui em diante. 0 = o prazo do cadastro no Sicredi.', 1, N''),
        ('COBR_API_PAGOS_MINUTOS', N'60', 'INTEIRO',
         N'API do Sicredi: de quantos em quantos minutos o sistema pergunta ao banco o que foi pago e baixa no contas a receber. Mínimo 15. 0 = não pergunta.', 1, N''),
        ('COBR_API_PAGOS_INICIO', N'07:00', 'TEXTO',
         N'API do Sicredi: a partir de que horas o sistema pergunta ao banco o que foi pago.', 1, N'06:00;06:30;07:00;07:30;08:00;08:30;09:00'),
        ('COBR_API_PAGOS_FIM', N'20:00', 'TEXTO',
         N'API do Sicredi: até que horas o sistema pergunta ao banco o que foi pago.', 1, N'17:00;18:00;19:00;20:00;21:00;22:00;23:00'),
        ('COBR_API_PAGOS_DIAS', N'5', 'INTEIRO',
         N'API do Sicredi: quantos dias para trás cada consulta de pagos repete, para pegar o que o banco informou depois. De 1 a 30.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'COBR'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
    v1.9 (23/12/2026) - B4d2a (boleto, conciliação): 202 (BANCO_CONCILIA_SOMA_MAX).
    v2.0 (23/12/2026) - R27c: 203 (FIN_REAJUSTE_CONTAS_VENDA).
    v2.1 (23/12/2026) - B6a (e-mail do boleto): 204 a 208.
    v2.2 (23/12/2026) - B7a (API do Sicredi): 209 a 213.
    v2.3 (24/12/2026) - B7c1 (214) e B7e (215 a 218).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201),
        ('BANCO_CONCILIA_SOMA_MAX', 202),
        ('FIN_REAJUSTE_CONTAS_VENDA', 203),
        ('COBR_EMAIL_ASSUNTO', 204),
        ('COBR_EMAIL_TEXTO', 205),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', 206),
        ('COBR_EMAIL_VENCIDO_TEXTO', 207),
        ('COBR_BOLETO_INSTRUCAO', 208),
        ('COBR_API_LIGADA', 209),
        ('COBR_API_TENTATIVAS_MAX', 210),
        ('COBR_API_FALHAS_AVISO', 211),
        ('COBR_API_MINUTOS_PRESO', 212),
        ('COBR_API_AVISO_GRUPO', 213),
        ('COBR_API_QRCODE_DIAS', 214),
        ('COBR_API_PAGOS_MINUTOS', 215),
        ('COBR_API_PAGOS_INICIO', 216),
        ('COBR_API_PAGOS_FIM', 217),
        ('COBR_API_PAGOS_DIAS', 218)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
    v1.12 (23/12/2026) - B6a: COB-0001 com os textos do e-mail e a instrução; COB-0002 com a instrução.
    v1.13 (23/12/2026) - B7a: COB-0001 e COB-0002 com os parâmetros da API do Sicredi.
    v1.14 (24/12/2026) - B7e: COB-0001 com COBR_API_PAGOS_*.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_QRCODE_DIAS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_API_LIGADA COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Outro_Caminho.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Outro_Caminho]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O mesmo pagamento já chegou pelo outro caminho (arquivo de retorno ou API)? Uma linha por
                título gravado com o mesmo nosso número, o mesmo valor pago e data até @Dias. Sem linha =
                não. Vale para boleto do SisCMJ e de fora. Acontece quando a empresa troca de canal ou
                quando alguém importa o arquivo de uma empresa que usa a API.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Outro_Caminho]
(
    @IdConvenio    INT,
    @NossoNumero   VARCHAR(20),
    @Origem        VARCHAR(5),
    @ValorPago     DECIMAL(18,2),
    @DtOcorrencia  DATE,
    @Dias          INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
    WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM <> @Origem AND i.NOSSO_NUMERO = @NossoNumero
      AND i.VALOR_PAGO = @ValorPago AND @ValorPago > 0 AND ABS(DATEDIFF(DAY, i.DT_OCORRENCIA, @DtOcorrencia)) <= @Dias
      AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR')
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Pagamento.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Pagamento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que fazer com o pagamento que o banco informou de um boleto do SisCMJ. Regra única do
                arquivo de retorno (fn_COBR_Retorno_Titulos) e da consulta pela API
                (COBR_Api_Pagos_Gravar), com as regras aprovadas pelo Celso em 23/12/2026.
                Devolve 1 linha: ACAO (PAGAR, INFORMAR ou CONFERIR), CODIGO, TEXTO e AVISO.
                @Origem: por onde a notícia chegou (CNAB ou API). O mesmo pagamento já trazido pelo outro
                caminho (mesmo valor, data até @Dias) é JA_FEITO: não vira pagamento em dobro.
                @Outros: soma de desconto, abatimento, IOF e outros valores (qualquer um = não fecha).
                @Vez: 1 = primeiro pagamento deste boleto na mesma leva.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e), com as regras que estavam na fn_COBR_Retorno_Titulos; JA_FEITO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Pagamento]
(
    @IdBoleto      BIGINT,
    @IdConta       INT,
    @Origem        VARCHAR(5),
    @Homologacao   BIT,
    @Valor         DECIMAL(18,2),
    @Acrescimo     DECIMAL(18,2),
    @Outros        DECIMAL(18,2),
    @ValorPago     DECIMAL(18,2),
    @ValorLiquido  DECIMAL(18,2),
    @DtOcorrencia  DATE,
    @DtCredito     DATE,
    @Vez           INT,
    @Hoje          DATE,
    @Dias          INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(q.ACAO AS VARCHAR(15)) AS ACAO, CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO, CAST(q.AVISO AS NVARCHAR(400)) AS AVISO
    FROM COBR.Boleto b
    CROSS APPLY COBR.fn_COBR_Retorno_Parcela(b.ID_PARCELA, @IdConta, b.VALOR, @ValorPago, @DtCredito, @Dias) g
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS JA_VEIO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Outro_Caminho(b.ID_CONVENIO, b.NOSSO_NUMERO, @Origem, @ValorPago, @DtOcorrencia, @Dias) o) THEN 1 ELSE 0 END AS OUTRO_CAMINHO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto o WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO
                                                                       AND o.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END AS OUTRO_ATIVO) h
    CROSS APPLY
    (VALUES
        (1, CASE WHEN @Homologacao = 1 OR b.HOMOLOGACAO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'HOMOLOGACAO', N' É boleto de homologação: não gera baixa.', N''),
        (1.5, CASE WHEN @Vez = 1 AND h.OUTRO_CAMINHO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO',
            CASE @Origem WHEN 'API' THEN N' O SisCMJ já sabia deste pagamento, pelo arquivo de retorno.' ELSE N' O SisCMJ já sabia deste pagamento, pela API do Sicredi.' END, N''),
        (2, CASE WHEN @Outros <> 0 OR @ValorPago <> @Valor + @Acrescimo OR @ValorLiquido <> @ValorPago THEN 1 ELSE 0 END, 'CONFERIR', 'VALOR_NAO_FECHA',
            N' O valor pago não fecha com o valor do boleto mais juros e multa.', N''),
        (3, CASE WHEN @DtCredito IS NULL OR @DtOcorrencia IS NULL THEN 1 ELSE 0 END, 'CONFERIR', 'SEM_DATA', N' O banco não informou a data do pagamento ou do crédito.', N''),
        (4, CASE WHEN @Acrescimo > 0 AND @DtOcorrencia <= b.DT_VENCIMENTO THEN 1 ELSE 0 END, 'CONFERIR', 'ACRESCIMO_SEM_ATRASO', N' O banco cobrou juros ou multa de boleto pago em dia.', N''),
        (5, CASE WHEN @Vez > 1 OR h.JA_VEIO = 1 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', N''),
        (6, CASE WHEN g.CODIGO <> '' THEN 1 ELSE 0 END, g.ACAO, g.CODIGO, g.TEXTO, g.AVISO),
        (10, 1, 'PAGAR', '', N'',
            CASE WHEN @DtCredito > @Hoje THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), @DtCredito, 103) + N'. ' ELSE N'' END
            + CASE WHEN @Acrescimo = 0 AND DATEDIFF(DAY, b.DT_VENCIMENTO, @DtOcorrencia) > 5 AND b.MULTA_PERC + b.JUROS_MES_PERC > 0 THEN N'Pago com atraso e o banco não cobrou juros nem multa. ' ELSE N'' END
            + CASE WHEN b.SITUACAO IN ('RECUSADO', 'BAIXADO', 'CANCELADO') THEN N'No SisCMJ este boleto já estava encerrado. ' ELSE N'' END
            + CASE WHEN h.OUTRO_ATIVO = 1 THEN N'A parcela tem outro boleto valendo: ele precisa ser baixado no banco.' ELSE N'' END)
    ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
    WHERE b.ID_BOLETO = @IdBoleto AND q.VALE = 1
    ORDER BY q.ORDEM
);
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
    WHERE r.HASH_SHA256 = @Hash OR (r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa AND r.ORIGEM = 'CNAB' AND r.NUMERO = @Numero) ORDER BY r.ID_RETORNO;
    IF @Quando IS NOT NULL
    BEGIN
        SET @Msg = N'O retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' já foi processado em ' + CONVERT(NVARCHAR(10), @Quando, 103) + N' às ' + CONVERT(NVARCHAR(5), @Quando, 108) + N'.';
        GOTO Fim;
    END;

    -- 6) falta algum no meio?
    SELECT @Ultimo = MAX(r.NUMERO) FROM COBR.Retorno r WHERE r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa AND r.ORIGEM = 'CNAB';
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
    v1.1 (23/12/2026) - B4b: o ID do boleto é conferido em todas as ações que gravam; recusa junto com
                        registro ou baixa no mesmo arquivo vai para conferir; código PIX fora do
                        padrão avisa; registro de boleto com a baixa já pedida diz isso.
    v1.2 (23/12/2026) - B4c: as regras da parcela saíram para a fn_COBR_Retorno_Parcela (mesmo resultado).
    v1.3 (24/12/2026) - B7e: as regras do pagamento saíram para a fn_COBR_Retorno_Pagamento, a mesma da
                        consulta pela API; pagamento que já veio pela API = JA_FEITO.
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
    WHERE (t.ACAO IN ('REGISTRAR', 'PAGAR') AND (t.VALOR <> b.VALOR OR ISNULL(t.DT_VENCIMENTO, '19000101') <> b.DT_VENCIMENTO))
       OR (t.ACAO IN ('REGISTRAR', 'PAGAR', 'RECUSAR', 'BAIXAR', 'RECUSA_PEDIDO', 'QRCODE')
           AND t.USO_EMPRESA <> '' AND ISNULL(TRY_CONVERT(BIGINT, t.USO_EMPRESA), -1) <> b.ID_BOLETO);

    ---------------------------------------------------------------------
    -- Registro, recusa, baixa pelo banco e pedido recusado
    ---------------------------------------------------------------------
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = r.AVISO
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO AND h.SITUACAO_DEPOIS = 'REGISTRADO')
                                  OR EXISTS (SELECT 1 FROM @T o WHERE o.ID_BOLETO = b.ID_BOLETO AND o.MOVIMENTO IN ('02', '09')) THEN 1 ELSE 0 END AS JA_FOI,
                        CASE WHEN t.PIX_URL = '' THEN '' ELSE COBR.fn_COBR_Pix_Copia_Cola(t.PIX_URL) END AS PIX,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Remessa_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '02' AND i.ATIVO = 1) THEN 1 ELSE 0 END AS TEM_PEDIDO,
                        CASE WHEN '63' IN (SUBSTRING(t.MOTIVOS, 1, 2), SUBSTRING(t.MOTIVOS, 3, 2), SUBSTRING(t.MOTIVOS, 5, 2), SUBSTRING(t.MOTIVOS, 7, 2), SUBSTRING(t.MOTIVOS, 9, 2)) THEN 1 ELSE 0 END AS REPETIDO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO') THEN 1 ELSE 0 END, 'REGISTRAR', '', N'',
                CASE WHEN b.SITUACAO = 'EMITIDO' THEN N'No SisCMJ ele ainda não constava como enviado. ' ELSE N'' END
                + CASE WHEN b.HIBRIDO = 1 AND t.PIX_URL = '' THEN N'Veio sem o QR Code PIX.'
                       WHEN t.PIX_URL <> '' AND h.PIX = '' THEN N'O código PIX veio fora do padrão: o boleto sai sem o QR Code.' ELSE N'' END),
            (2, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('CANCELADO', 'RECUSADO') THEN 1 ELSE 0 END, 'CONFERIR', 'ATIVO_NO_BANCO',
                N' No SisCMJ ele está encerrado: peça a baixa pelo Sicredi Internet, para o cliente não pagar.', N''),
            (2.5, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END, 'INFORMAR', 'BAIXA_PEDIDA', N' A baixa já foi pedida: falta o banco confirmar.', N''),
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
            (11, CASE WHEN t.ACAO = 'QRCODE' AND h.PIX = '' THEN 1 ELSE 0 END, 'INFORMAR', 'SEM_CODIGO_PIX', CASE WHEN t.PIX_URL = '' THEN N' O código não veio no arquivo.' ELSE N' O código veio fora do padrão.' END, N''),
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
    CROSS APPLY COBR.fn_COBR_Retorno_Pagamento(b.ID_BOLETO, @IdConta, 'CNAB', @Homologacao, t.VALOR, t.ACRESCIMO, ABS(t.DESCONTO) + ABS(t.ABATIMENTO) + ABS(t.IOF) + ABS(t.OUTRAS_DESPESAS) + ABS(t.OUTROS_CREDITOS),
                                               t.VALOR_PAGO, t.VALOR_LIQUIDO, t.DT_OCORRENCIA, t.DT_CREDITO, CONVERT(INT, t.VEZ), @Hoje, @Dias) r;

    -- só separa juros e multa do que vai ser baixado
    UPDATE t SET t.MULTA = 0, t.JUROS = 0 FROM @T t WHERE t.ACAO <> 'PAGAR' AND (t.MULTA <> 0 OR t.JUROS <> 0);
    UPDATE t SET t.MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. ' + t.MENSAGEM, 400) FROM @T t WHERE t.ACAO = 'DE_FORA';
    UPDATE t SET t.ACAO = 'INFORMAR', t.CODIGO = 'JA_FEITO', t.MENSAGEM = LEFT(t.MENSAGEM + N' O SisCMJ já sabia deste pagamento, pela API do Sicredi.', 400)
    FROM @T t WHERE t.ACAO = 'DE_FORA' AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Outro_Caminho(@IdConvenio, t.NOSSO_NUMERO, 'CNAB', t.VALOR_PAGO, t.DT_OCORRENCIA, @Dias) o);

    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_De_Fora_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O pagamento de boleto emitido fora do SisCMJ pode ser baixado? Regra única (B4d1), para
                a lista e para a baixa. Mesmas regras de valor e data da fn_COBR_Retorno_Titulos.
                Devolve 1 linha se o item existe. CODIGO vazio = pode escolher a parcela. Senão:
                NAO_PENDENTE, HOMOLOGACAO, VALOR_NAO_FECHA, SEM_DATA, ACRESCIMO_SEM_ATRASO,
                PAGO_DUAS_VEZES (o mesmo número já foi resolvido em outro retorno), CREDITO_FUTURO.
                MULTA e JUROS: o banco manda um valor só; multa até o percentual do convênio (vazio =
                parâmetro FIN_BAIXA_MULTA_PERC) e o resto é juros. Pela API já vêm separados: valem os do banco.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (24/12/2026) - B7e: NOME; multa e juros já separados pela API.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_De_Fora_Item] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO, r.NOME, r.ID_CONVENIO, c.ID_CONTA, c.ID_EMPRESA, i.NOSSO_NUMERO,
           CAST(CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END AS VARCHAR(20)) AS NOSSO_NUMERO_TEXTO,
           i.PAGADOR_NOME, i.PAGADOR_CPF_CNPJ, i.DT_VENCIMENTO, i.VALOR, i.ACRESCIMO, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
           m.MULTA, CAST(i.ACRESCIMO - m.MULTA AS DECIMAL(18,2)) AS JUROS,
           CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
    CROSS APPLY (SELECT CAST(ROUND(i.VALOR * ISNULL(v.MULTA_PERC, SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC')) / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) h
    CROSS APPLY (SELECT CASE WHEN i.ACRESCIMO > 0 AND i.MULTA + i.JUROS = i.ACRESCIMO THEN i.MULTA WHEN i.ACRESCIMO < h.CHEIA THEN i.ACRESCIMO ELSE h.CHEIA END AS MULTA) m
    CROSS APPLY
    (
        SELECT TOP (1) x.CODIGO, x.TEXTO
        FROM (VALUES
            (1, CASE WHEN i.ACAO <> 'DE_FORA' OR i.SITUACAO <> 'PENDENTE' OR i.VALOR_PAGO <= 0 OR NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() t WHERE t.CODIGO = i.MOVIMENTO AND t.ACAO = 'PAGAR') THEN 1 ELSE 0 END,
                'NAO_PENDENTE', N'Este pagamento não está esperando a escolha da parcela.'),
            (2, CAST(r.HOMOLOGACAO AS INT), 'HOMOLOGACAO', N'É boleto de homologação: não gera baixa.'),
            (3, CASE WHEN i.DESCONTO <> 0 OR i.ABATIMENTO <> 0 OR i.IOF <> 0 OR i.OUTRAS_DESPESAS <> 0 OR i.OUTROS_CREDITOS <> 0
                          OR i.VALOR_PAGO <> i.VALOR + i.ACRESCIMO OR i.VALOR_LIQUIDO <> i.VALOR_PAGO THEN 1 ELSE 0 END,
                'VALOR_NAO_FECHA', N'O valor pago não fecha com o valor do boleto mais juros e multa.'),
            (4, CASE WHEN i.DT_CREDITO IS NULL OR i.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'SEM_DATA', N'O banco não informou a data do pagamento ou do crédito.'),
            (5, CASE WHEN i.ACRESCIMO > 0 AND i.DT_OCORRENCIA <= i.DT_VENCIMENTO THEN 1 ELSE 0 END, 'ACRESCIMO_SEM_ATRASO', N'O banco cobrou juros ou multa de boleto pago em dia.'),
            (6, CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item o INNER JOIN COBR.Retorno s ON s.ID_RETORNO = o.ID_RETORNO
                                  WHERE s.ID_CONVENIO = r.ID_CONVENIO AND s.HOMOLOGACAO = 0 AND o.NOSSO_NUMERO = i.NOSSO_NUMERO AND o.ID_RETORNO_ITEM <> i.ID_RETORNO_ITEM
                                    AND o.ACAO = 'DE_FORA' AND o.ID_PARCELA IS NOT NULL) THEN 1 ELSE 0 END,
                'PAGO_DUAS_VEZES', N'O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.'),
            (7, CASE WHEN i.DT_CREDITO > @Hoje THEN 1 ELSE 0 END, 'CREDITO_FUTURO', N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': escolha a parcela a partir dessa data.'),
            (9, 1, '', N'')
        ) x (ORDEM, VALE, CODIGO, TEXTO)
        WHERE x.VALE = 1 ORDER BY x.ORDEM
    ) q
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Api_Pagos_Ler.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Pagos_Ler]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Lê a lista de pagos que o serviço trouxe da API do Sicredi (JSON; B7e) e diz o que ainda não
                está gravado (NOVO = 1). O banco devolve os mesmos pagamentos a cada consulta: o já
                gravado (mesmo nosso número, valor e data) não entra de novo. Dois iguais na mesma lista
                são dois pagamentos (VEZ 1 e 2).
                direto = true: veio da consulta do boleto, não da lista do dia; só é novo se nenhum
                pagamento dele foi gravado.
                Campos: nossoNumero, seuNumero, tipo, pago, valor, valorPago, juros, multa, desconto,
                abatimento, credito, valorDetalhe, vencimento, documento, nome, direto.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Pagos_Ler] (@IdConvenio INT, @Itens NVARCHAR(MAX))
RETURNS TABLE
AS
RETURN
(
    SELECT v.*, CAST(CASE WHEN v.DIRETO = 1 AND EXISTS (SELECT 1 FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
                                                        WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND i.NOSSO_NUMERO = v.NOSSO_NUMERO AND i.VALOR_PAGO > 0) THEN 0
                          WHEN v.DIRETO = 0 AND v.VEZ <= (SELECT COUNT(*) FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
                                                          WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM = 'API' AND i.NOSSO_NUMERO = v.NOSSO_NUMERO AND i.VALOR_PAGO = v.VALOR_PAGO AND i.DT_OCORRENCIA = v.DT_PAGO) THEN 0
                          ELSE 1 END AS BIT) AS NOVO
    FROM
    (
        SELECT CONVERT(INT, a.[key]) + 1 AS ORDEM, ISNULL(j.nossoNumero, '') AS NOSSO_NUMERO, ISNULL(j.seuNumero, '') AS SEU_NUMERO, ISNULL(j.tipo, N'') AS TIPO, j.pago AS DT_PAGO, ISNULL(j.valor, 0) AS VALOR,
               ISNULL(j.valorPago, 0) AS VALOR_PAGO, ISNULL(j.juros, 0) AS JUROS, ISNULL(j.multa, 0) AS MULTA, ISNULL(j.desconto, 0) AS DESCONTO, ISNULL(j.abatimento, 0) AS ABATIMENTO,
               j.credito AS DT_CREDITO, j.valorDetalhe AS VALOR_DETALHE, j.vencimento AS DT_VENCIMENTO, ISNULL(j.documento, '') AS DOCUMENTO, ISNULL(j.nome, N'') AS NOME, ISNULL(j.direto, 0) AS DIRETO,
               ROW_NUMBER() OVER (PARTITION BY j.nossoNumero, j.valorPago, j.pago ORDER BY CONVERT(INT, a.[key])) AS VEZ
        FROM OPENJSON(CASE WHEN ISJSON(@Itens) = 1 THEN @Itens ELSE N'[]' END) a
        CROSS APPLY OPENJSON(a.[value]) WITH (nossoNumero VARCHAR(20), seuNumero VARCHAR(15), tipo NVARCHAR(60), pago DATE, valor DECIMAL(18,2), valorPago DECIMAL(18,2), juros DECIMAL(18,2), multa DECIMAL(18,2),
                                              desconto DECIMAL(18,2), abatimento DECIMAL(18,2), credito DATE, valorDetalhe DECIMAL(18,2), vencimento DATE, documento VARCHAR(14), nome NVARCHAR(40), direto BIT) j
    ) v
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa no contas a receber os boletos que o banco informou como pagos (B4c; regras aprovadas
                pelo Celso em 23/12/2026). Pega os itens PAGAR ainda PENDENTE de COBR.Retorno_Item com a
                data do crédito já chegada: os do retorno que acabou de entrar e os que esperavam.
                Cada um: boleto LIQUIDADO, FIN.FIN_Baixa_Gravar na DATA DO CRÉDITO, conta do convênio,
                forma BOLETO, valor do boleto + multa e juros do banco, documento = nosso número (um
                movimento por boleto, para conciliar), e o item passa a APLICADO com o ID_BAIXA.
                Tarifa não entra: vem pelo extrato.
                Antes de baixar, confere a parcela de novo (fn_COBR_Retorno_Parcela):
                  JA_BAIXADA        mesmo dinheiro (ex.: entrou pelo extrato): INFORMATIVO, boleto LIQUIDADO
                  PAGO_DUAS_VEZES, SALDO_DIFERENTE, PARCELA_INVALIDA: continua PENDENTE, com o motivo
                Regra do financeiro que recusa (mês fechado, trava de datas, pendência...): o item
                continua PENDENTE com CODIGO BAIXA_RECUSADA e o motivo, e os outros baixam. O que pede
                justificativa sai com @Motivo, para quem tem a permissão.
                Erro técnico: desfaz tudo (regra 16).
                @IdRetorno: só os desse retorno; vazio = todos os pendentes.
                @SomenteConferir = 1: mostra o que aconteceria, sem gravar.
                Usa INSERT ... EXEC por dentro: outra procedure ou teste chama com @SemResultado = 1 e as
                saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_BAIXADOS, VALOR_BAIXADOS, QTD_JA_BAIXADOS, QTD_FORA,
                QTD_ESPERA (crédito futuro), ITENS (JSON: idRetornoItem, retorno, idBoleto, nossoNumero,
                cliente, idLancamento, idParcela, valorPago, multa, juros, credito, resultado = BAIXADO,
                JA_BAIXADO, FORA ou ESPERA, codigo, mensagem, idBaixa).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
    v1.1 (24/12/2026) - B7e: vale também para os pagamentos trazidos pela API do Sicredi (NOME nos textos).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Baixar]
    @IdUsuario        INT,
    @IdRetorno        BIGINT         = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @QtdSaida         INT            = NULL OUTPUT,
    @ValorSaida       DECIMAL(18,2)  = NULL OUTPUT,
    @ItensSaida       NVARCHAR(MAX)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    -- o banco é a fonte: estes avisos da baixa são confirmados e ficam registrados em SIS.Aviso_Confirmado
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO';
    DECLARE @Trava        INT;
    DECLARE @Ordem        INT = 0, @IdItem BIGINT, @IdBoleto BIGINT, @IdParcela BIGINT, @IdConta INT, @Credito DATE, @Pago DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Texto NVARCHAR(400), @Aviso NVARCHAR(400), @Resultado VARCHAR(10), @IdBaixa BIGINT;
    DECLARE @Itens        NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @MotivoBoleto NVARCHAR(400);
    DECLARE @Baixados     INT = 0, @Ja INT = 0, @Fora INT = 0, @Espera INT = 0;
    DECLARE @Total        DECIMAL(18,2) = 0;
    DECLARE @Json         NVARCHAR(MAX) = N'[]';

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    CREATE TABLE #RbItem (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_RETORNO_ITEM BIGINT NOT NULL, NUMERO INT NOT NULL, NOME NVARCHAR(40) NOT NULL, ID_BOLETO BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_CONTA INT NOT NULL,
                          NOSSO_NUMERO VARCHAR(11) NOT NULL, CLIENTE NVARCHAR(150) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, MULTA DECIMAL(18,2) NOT NULL, JUROS DECIMAL(18,2) NOT NULL, VALOR_PAGO DECIMAL(18,2) NOT NULL,
                          DT_OCORRENCIA DATE NOT NULL, DT_CREDITO DATE NOT NULL, RESULTADO VARCHAR(10) NOT NULL DEFAULT ('ESPERA'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_BAIXA BIGINT NULL);
    CREATE TABLE #RbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber. Os pagamentos ficam pendentes no retorno.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RbBaixar;

        SET @EtapaAtual = 'Pagamentos pendentes';
        INSERT INTO #RbItem (ID_RETORNO_ITEM, NUMERO, NOME, ID_BOLETO, ID_PARCELA, ID_LANCAMENTO, ID_CONTA, NOSSO_NUMERO, CLIENTE, VALOR, MULTA, JUROS, VALOR_PAGO, DT_OCORRENCIA, DT_CREDITO)
        SELECT i.ID_RETORNO_ITEM, r.NUMERO, r.NOME, b.ID_BOLETO, b.ID_PARCELA, b.ID_LANCAMENTO, v.ID_CONTA, b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME, i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO AND r.HOMOLOGACAO = 0
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO AND b.HOMOLOGACAO = 0
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno)
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;

        -- mesma ordem do sistema: parcela, boleto; por último o item, que outra pessoa pode ter baixado enquanto esperava
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA IN (SELECT x.ID_PARCELA FROM #RbItem x);
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO IN (SELECT x.ID_BOLETO FROM #RbItem x);
        DELETE x FROM #RbItem x
        WHERE NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = x.ID_RETORNO_ITEM AND i.SITUACAO = 'PENDENTE');

        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @Ordem = x.ORDEM, @IdItem = x.ID_RETORNO_ITEM, @IdBoleto = x.ID_BOLETO, @IdParcela = x.ID_PARCELA, @IdConta = x.ID_CONTA, @Credito = x.DT_CREDITO, @Pago = x.VALOR_PAGO, @Valor = x.VALOR,
                           @Documento = x.NOSSO_NUMERO,
                           @Itens = (SELECT x.ID_PARCELA AS idParcela, x.VALOR AS principal, x.MULTA AS multa, x.JUROS AS juros FOR JSON PATH),
                           @Obs = N'Boleto ' + x.NOSSO_NUMERO + N', ' + x.NOME + N', pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N'.',
                           @MotivoBoleto = UPPER(LEFT(x.NOME, 1)) + SUBSTRING(x.NOME, 2, 40) + N': Pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N', crédito em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103)
                                         + N', R$ ' + FORMAT(x.VALOR_PAGO, 'N2', 'pt-BR') + N'.'
            FROM #RbItem x WHERE x.ORDEM > @Ordem AND x.DT_CREDITO <= @Hoje ORDER BY x.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SET @EtapaAtual = LEFT('Conferir o boleto ' + @Documento, 100);
            SELECT @IdBaixa = NULL, @Resultado = 'BAIXADO';
            SELECT @Codigo = f.CODIGO, @Texto = f.TEXTO, @Aviso = f.AVISO FROM COBR.fn_COBR_Retorno_Parcela(@IdParcela, @IdConta, @Valor, @Pago, @Credito, @Dias) f;
            IF @Codigo <> ''
                SELECT @Resultado = CASE @Codigo WHEN 'JA_BAIXADA' THEN 'JA_BAIXADO' ELSE 'FORA' END,
                       @Texto = LEFT(N'Pago no banco.' + @Texto + CASE WHEN @Aviso <> N'' THEN N' ' + @Aviso ELSE N'' END, 400);
            ELSE
            BEGIN
                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
                IF NOT EXISTS (SELECT 1 FROM #RbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                    SELECT @Resultado = 'FORA', @Codigo = 'BAIXA_RECUSADA',
                           @Texto = LEFT(N'Pago no banco, falta baixar: ' + ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                                                             WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #RbBaixa x), N'a baixa foi recusada.'), 400);
            END;

            IF @Resultado = 'BAIXADO' AND @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = LEFT('Baixar o boleto ' + @Documento, 100);
                -- o item tem de estar PENDENTE e sem CODIGO, e o boleto LIQUIDADO, antes da baixa: é assim que a
                -- tg_FIN_Baixa_Boleto sabe qual boleto foi pago quando a parcela tem outro valendo
                UPDATE COBR.Retorno_Item SET CODIGO = '' WHERE ID_RETORNO_ITEM = @IdItem AND CODIGO <> '';
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
                SELECT TOP (1) @IdBaixa = x.ID FROM #RbBaixa x WHERE x.SUCESSO = 1;
                IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                    THROW 50001, N'A baixa do boleto pago não ficou gravada como o banco informou.', 1;
                SET @Texto = N'Pago no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito.';
            END;

            IF @SomenteConferir = 0
            BEGIN
                IF @Codigo IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES')
                    UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
                UPDATE COBR.Retorno_Item
                   SET SITUACAO = CASE @Resultado WHEN 'BAIXADO' THEN 'APLICADO' WHEN 'JA_BAIXADO' THEN 'INFORMATIVO' ELSE 'PENDENTE' END,
                       CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
                 WHERE ID_RETORNO_ITEM = @IdItem AND (@Resultado <> 'FORA' OR CODIGO <> @Codigo OR MENSAGEM <> @Texto);
            END;
            UPDATE #RbItem SET RESULTADO = @Resultado, CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa WHERE ORDEM = @Ordem;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SELECT @Baixados = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN 1 ELSE 0 END), 0), @Total = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN x.VALOR_PAGO ELSE 0 END), 0),
               @Ja = ISNULL(SUM(CASE x.RESULTADO WHEN 'JA_BAIXADO' THEN 1 ELSE 0 END), 0), @Fora = ISNULL(SUM(CASE x.RESULTADO WHEN 'FORA' THEN 1 ELSE 0 END), 0),
               @Espera = ISNULL(SUM(CASE x.RESULTADO WHEN 'ESPERA' THEN 1 ELSE 0 END), 0)
        FROM #RbItem x;
        SET @Json = ISNULL((SELECT x.ID_RETORNO_ITEM AS idRetornoItem, x.NUMERO AS retorno, x.ID_BOLETO AS idBoleto, x.NOSSO_NUMERO AS nossoNumero, x.CLIENTE AS cliente, x.ID_LANCAMENTO AS idLancamento, x.ID_PARCELA AS idParcela,
                                   x.VALOR_PAGO AS valorPago, x.MULTA AS multa, x.JUROS AS juros, x.DT_CREDITO AS credito, x.RESULTADO AS resultado, x.CODIGO AS codigo,
                                   CASE x.RESULTADO WHEN 'ESPERA' THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103) + N'.' ELSE x.MENSAGEM END AS mensagem, x.ID_BAIXA AS idBaixa
                            FROM #RbItem x ORDER BY CASE x.RESULTADO WHEN 'FORA' THEN 1 WHEN 'JA_BAIXADO' THEN 2 WHEN 'BAIXADO' THEN 3 ELSE 4 END, x.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Sucesso = 1;
        SET @Mensagem = CASE WHEN @Baixados + @Ja + @Fora + @Espera = 0 THEN N'Nenhum pagamento de boleto para baixar.'
                             ELSE CASE WHEN @Baixados = 0 THEN CASE @SomenteConferir WHEN 1 THEN N'Nenhum pagamento para baixar agora.' ELSE N'Nenhum pagamento baixado.' END
                                       ELSE CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' pagamento ' ELSE N' pagamentos ' END
                                          + CASE @SomenteConferir WHEN 1 THEN N'para baixar' ELSE CASE @Baixados WHEN 1 THEN N'baixado' ELSE N'baixados' END END + N' (R$ ' + FORMAT(@Total, 'N2', 'pt-BR') + N').' END
                                  + CASE WHEN @Ja > 0 THEN N' Já estavam baixados: ' + CONVERT(NVARCHAR(10), @Ja) + N'.' ELSE N'' END
                                  + CASE WHEN @Fora > 0 THEN N' Precisam de atenção: ' + CONVERT(NVARCHAR(10), @Fora) + N'.' ELSE N'' END
                                  + CASE WHEN @Espera > 0 THEN N' Esperando a data do crédito: ' + CONVERT(NVARCHAR(10), @Espera) + N'.' ELSE N'' END END;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdSaida = @Baixados, @ValorSaida = @Total, @ItensSaida = @Json;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Baixados AS QTD_BAIXADOS, @Total AS VALOR_BAIXADOS, @Ja AS QTD_JA_BAIXADOS, @Fora AS QTD_FORA, @Espera AS QTD_ESPERA, @Json AS ITENS;
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION RbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
        SELECT @SucessoSaida = 0, @QtdSaida = 0, @ValorSaida = 0, @ItensSaida = N'[]',
               @MensagemSaida = N'Não foi possível baixar os boletos pagos. Nenhum foi baixado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_BAIXADOS, CAST(0 AS INT) AS QTD_JA_BAIXADOS, CAST(0 AS INT) AS QTD_FORA,
                   CAST(0 AS INT) AS QTD_ESPERA, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Pagamentos de boletos emitidos fora do SisCMJ que esperam a escolha da parcela (B4d1).
                @IdRetorno vazio = todos. CODIGO e MENSAGEM vazios = pode escolher.
                ID_PARCELA_SUGERIDA: a mais provável; vazia se nenhuma serve ou se há empate (a pessoa
                olha a lista). A sugestão nunca baixa sozinha.
                PARCELAS (JSON, até 20): idParcela, idLancamento, parcela, qtdParcelas, vencimento, saldo,
                cliente, historico, mesmoCliente, doSite, jaRecebida, pode, motivo.
                Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (23/12/2026) - B5e: doSite nas parcelas (marcada com este nosso número).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Listar]';
    DECLARE @Hoje     DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Dias     INT  = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Pode     BIT  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');

    BEGIN TRY
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        SELECT f.* INTO #DfItem
        FROM COBR.Retorno_Item i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) f
        WHERE @Pode = 1 AND i.ACAO = 'DE_FORA' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno);

        SELECT i.ID_RETORNO_ITEM AS ID_ITEM, p.*, ROW_NUMBER() OVER (PARTITION BY i.ID_RETORNO_ITEM ORDER BY p.PONTOS DESC, p.DT_VENCIMENTO, p.ID_PARCELA) AS ORDEM,
               COUNT(*) OVER (PARTITION BY i.ID_RETORNO_ITEM, p.PONTOS) AS EMPATE
        INTO #DfParcela
        FROM #DfItem i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Parcelas(i.ID_RETORNO_ITEM, NULL, @Dias) p;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, i.NUMERO AS RETORNO, e.RAZAO_SOCIAL AS EMPRESA, i.NOSSO_NUMERO_TEXTO AS NOSSO_NUMERO, i.PAGADOR_NOME AS CLIENTE, i.PAGADOR_CPF_CNPJ AS CPF_CNPJ, i.DT_VENCIMENTO,
               i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO, i.CODIGO, i.TEXTO AS MENSAGEM,
               (SELECT p.ID_PARCELA FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM = 1 AND p.EMPATE = 1 AND p.PODE = 1) AS ID_PARCELA_SUGERIDA,
               CAST(ISNULL((SELECT p.ID_PARCELA AS idParcela, p.ID_LANCAMENTO AS idLancamento, p.NUMERO AS parcela, p.QTD_PARCELAS AS qtdParcelas, p.DT_VENCIMENTO AS vencimento, p.SALDO AS saldo, p.CLIENTE AS cliente,
                                   p.HISTORICO AS historico, p.MESMO_CLIENTE AS mesmoCliente, p.DO_SITE AS doSite, CAST(CASE WHEN p.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS jaRecebida, p.PODE AS pode, LTRIM(p.TEXTO) AS motivo
                            FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM <= 20 ORDER BY p.ORDEM FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS PARCELAS
        FROM #DfItem i INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = i.ID_EMPRESA
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Listar', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa o pagamento de UM boleto emitido fora do SisCMJ na parcela que a pessoa escolheu
                (B4d1, regra 7 aprovada pelo Celso em 23/12/2026). Mesma baixa do boleto do SisCMJ:
                FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio, forma BOLETO, multa e juros
                do banco, documento = nosso número. O item vira APLICADO com ID_PARCELA e ID_BAIXA.
                Parcela já recebida com este mesmo dinheiro (entrou pelo extrato): não baixa de novo, só
                liga o item à baixa que existe (INFORMATIVO).
                Não aceita: parcela de outra empresa, saldo diferente do valor do boleto, paga duas vezes.
                AVISO preenchido (outro cliente, outro vencimento, boleto do SisCMJ valendo...): grava só
                com @Confirmado = 1; sem isso devolve PENDENTE = 1. O que o financeiro só aceita com
                justificativa sai com @Motivo.
                Errou a parcela: estornar a baixa devolve o pagamento para a lista (tg_FIN_Baixa_Boleto).
                @SomenteConferir = 1: prévia. Usa INSERT ... EXEC por dentro: outra procedure ou teste
                chama com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, PENDENTE, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @IdParcela        BIGINT,
    @Confirmado       BIT            = 0,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @AvisoSaida       NVARCHAR(400)  = NULL OUTPUT,
    @PendenteSaida    BIT            = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0, @Pendente BIT = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Aviso        NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO';
    DECLARE @Trava        BIGINT;
    DECLARE @IdConta      INT, @IdBaixa BIGINT, @IdLancamento BIGINT, @Credito DATE, @Pago DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Itens NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @Parcela NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #DbBaixa;
    CREATE TABLE #DbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION DbBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Mensagem = f.TEXTO, @IdConta = f.ID_CONTA, @Credito = f.DT_CREDITO, @Pago = f.VALOR_PAGO, @Documento = f.NOSSO_NUMERO_TEXTO,
               @Itens = (SELECT @IdParcela AS idParcela, f.VALOR AS principal, f.MULTA AS multa, f.JUROS AS juros FOR JSON PATH),
               @Obs = N'Boleto ' + f.NOSSO_NUMERO_TEXTO + N' (de fora do SisCMJ), ' + f.NOME + ISNULL(N', pago em ' + CONVERT(NVARCHAR(10), f.DT_OCORRENCIA, 103), N'') + N'.'
        FROM COBR.fn_COBR_Retorno_De_Fora_Item(@IdRetornoItem, @Hoje) f;
        IF @IdConta IS NULL SET @Mensagem = N'Pagamento não encontrado no retorno do banco.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Conferir a parcela';
            SELECT @Codigo = p.CODIGO, @IdLancamento = p.ID_LANCAMENTO, @IdBaixa = p.ID_BAIXA,
                   @Parcela = p.CLIENTE + N', parcela ' + CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS),
                   @Mensagem = CASE WHEN p.PODE = 0 THEN LTRIM(p.TEXTO) ELSE N'' END,
                   @Aviso = LEFT(LTRIM(CASE WHEN p.MESMO_CLIENTE = 0 THEN CASE WHEN ISNULL(c.CPF_CNPJ, '') = '' THEN N'O cliente da parcela está sem CPF/CNPJ no cadastro: confira se é ' + i.PAGADOR_NOME + N'.'
                                                                             ELSE N'O boleto foi pago em nome de ' + i.PAGADOR_NOME + N', e a parcela é de ' + p.CLIENTE + N'.' END ELSE N'' END
                                 + CASE WHEN p.DIAS > @Dias THEN N' O vencimento do boleto (' + ISNULL(CONVERT(NVARCHAR(10), i.DT_VENCIMENTO, 103), N'sem data') + N') é diferente do da parcela (' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N').' ELSE N'' END
                                 + CASE WHEN p.CODIGO = '' AND EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                        THEN N' A parcela tem um boleto do SisCMJ valendo: ele será cancelado ou irá para o pedido de baixa.' ELSE N'' END
                                 + CASE WHEN p.AVISO <> N'' THEN N' ' + p.AVISO ELSE N'' END), 400)
            FROM COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, @IdParcela, @Dias) p
            INNER JOIN COBR.Retorno_Item i ON i.ID_RETORNO_ITEM = @IdRetornoItem
            LEFT JOIN CAD.Pessoa c ON c.ID_PESSOA = p.ID_PESSOA;
            IF @IdLancamento IS NULL SET @Mensagem = N'Escolha uma parcela a receber, em ordem, da mesma empresa do boleto.';
        END;

        IF @Mensagem = N'' AND @Codigo = ''
        BEGIN
            SET @EtapaAtual = 'Conferir a baixa';
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #DbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #DbBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' SET @IdBaixa = NULL;
        ELSE IF @SomenteConferir = 1 OR (@Aviso <> N'' AND @Confirmado = 0)
        BEGIN
            SELECT @Sucesso = @SomenteConferir, @Pendente = CASE WHEN @Aviso <> N'' AND @Confirmado = 0 THEN 1 ELSE 0 END;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira o aviso antes de confirmar.'
                                 WHEN @Codigo = 'JA_BAIXADA' THEN N'Este dinheiro já está baixado na parcela: o pagamento só será ligado a ela.' ELSE N'Pronto para baixar.' END;
            SET @IdBaixa = NULL;
        END
        ELSE IF @Codigo = 'JA_BAIXADA'
        BEGIN
            SET @EtapaAtual = 'Ligar à baixa que existe';
            UPDATE COBR.Retorno_Item SET SITUACAO = 'INFORMATIVO', CODIGO = 'JA_BAIXADA', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Já estava baixado: ' + @Parcela + N'.', 400), ID_PARCELA = @IdParcela, ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Já estava baixado. O pagamento foi ligado a ' + @Parcela + N'.', 400);
        END
        ELSE
        BEGIN
            SET @EtapaAtual = 'Baixar';
            -- a parcela no item ainda PENDENTE diz à tg_FIN_Baixa_Boleto que quem pagou foi o boleto de fora
            UPDATE COBR.Retorno_Item SET ID_PARCELA = @IdParcela WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            DELETE FROM #DbBaixa;
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
            SELECT TOP (1) @IdBaixa = x.ID FROM #DbBaixa x WHERE x.SUCESSO = 1;
            IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                THROW 50001, N'A baixa do boleto de fora não ficou gravada como o banco informou.', 1;
            UPDATE COBR.Retorno_Item SET SITUACAO = 'APLICADO', CODIGO = '', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N'.', 400), ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N', R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N'.', 400);
        END;
        IF @TranEntrada = 0 COMMIT TRANSACTION;   -- na recusa e na prévia, nada foi gravado
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @AvisoSaida = @Aviso, @PendenteSaida = @Pendente, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Aviso AS AVISO, @Pendente AS PENDENTE, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #DbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION DbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #DbBaixa;
        SELECT @SucessoSaida = 0, @AvisoSaida = N'', @PendenteSaida = 0, @IdBaixaSaida = NULL,
               @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO, CAST(0 AS BIT) AS PENDENTE, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Item_Resolver.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Resolver]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dar por resolvido um título do retorno que o sistema não resolve sozinho (B5e; desenho do B5
                aprovado pelo Celso em 23/12/2026). Tira da lista de pendentes, com motivo obrigatório, quem e
                quando. NÃO baixa nada no contas a receber: se a parcela continua em aberto, a mensagem diz.
                Se o banco recebeu por esse boleto, ele passa a LIQUIDADO, para não ser cobrado nem reimpresso.
                @Reabrir = 1: devolve para os pendentes (o motivo não é pedido). O boleto continua LIQUIDADO.
                Quem pode: fn_COBR_Retorno_Item_Regras. Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Resolver]
    @IdUsuario      INT,
    @IdRetornoItem  BIGINT,
    @Motivo         NVARCHAR(400) = N'',
    @Reabrir        BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Resolver]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @IdBoleto   BIGINT, @IdParcela BIGINT, @IdLancamento BIGINT, @Trava BIGINT;
    DECLARE @Saldo      DECIMAL(18,2) = 0;
    DECLARE @Fim        BIT = 0, @Pago BIT = 0;
    DECLARE @Achou      BIT = 0;
    DECLARE @Resolvido  DATETIME2(0);
    DECLARE @Historia   NVARCHAR(400);

    SET @Motivo  = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
    SET @Reabrir = ISNULL(@Reabrir, 0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Recusa = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF @Reabrir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Escreva o motivo, com pelo menos 5 letras.';

        BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            -- mesma ordem do sistema: parcela, boleto, item
            SET @EtapaAtual = 'Travar';
            SELECT @IdBoleto = i.ID_BOLETO, @IdParcela = b.ID_PARCELA FROM COBR.Retorno_Item i LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Saldo = CASE WHEN p.SITUACAO = 'CANCELADA' THEN 0 ELSE p.SALDO END, @IdLancamento = p.ID_LANCAMENTO FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
            SELECT @Trava = b.ID_BOLETO FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;
            SELECT @Achou = 1, @Resolvido = i.DT_RESOLVIDO FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

            SET @EtapaAtual = 'Regras';
            IF @Achou = 0
                SET @Recusa = N'Título não encontrado no retorno do banco.';
            ELSE IF @Reabrir = 1
                SET @Recusa = CASE WHEN @Resolvido IS NULL THEN N'Este título não foi dado por resolvido: não há o que reabrir.' ELSE N'' END;
            ELSE
                SELECT @Recusa = g.MOTIVO_RESOLVER, @Fim = g.FIM_DO_BOLETO, @Pago = g.PAGO,
                       @Historia = LEFT(UPPER(LEFT(r.NOME, 1)) + SUBSTRING(r.NOME, 2, 40) + N': pago' + ISNULL(N' em ' + CONVERT(NVARCHAR(10), i.DT_OCORRENCIA, 103), N'') + N', R$ ' + FORMAT(i.VALOR_PAGO, 'N2', 'pt-BR') + N'. Dado por resolvido: ' + @Motivo, 400)
                FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
                WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE COBR.Retorno_Item
               SET SITUACAO = CASE @Reabrir WHEN 1 THEN 'PENDENTE' ELSE 'INFORMATIVO' END,
                   MOTIVO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Motivo END,
                   DT_RESOLVIDO = CASE @Reabrir WHEN 1 THEN NULL ELSE @Agora END,
                   USUARIO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Usuario END,
                   DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
             WHERE ID_RETORNO_ITEM = @IdRetornoItem;

            IF @Reabrir = 0 AND @Fim = 1
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @Historia, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         WHEN @Reabrir = 1 THEN N'O título voltou para os pendentes.'
                         ELSE N'Dado por resolvido.' + CASE WHEN @Pago = 1 AND @Saldo > 0 THEN N' Atenção: a parcela continua em aberto (R$ ' + FORMAT(@Saldo, 'N2', 'pt-BR') + N') na conta a receber nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRetornoItem AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRetornoItem AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Títulos do retorno do banco (B5e). @IdRetorno vazio = os pendentes de todos os retornos;
                preenchido = tudo o que aquele retorno trouxe, com o que foi feito.
                O que falta e o que a pessoa pode fazer: fn_COBR_Retorno_Item_Regras. Quem espera a data do
                crédito vem por último. SALDO_PARCELA = quanto a parcela do boleto ainda tem em aberto.
                Permissão: VER em COBR_BOLETO. PODE_* só com IMPORTAR (baixar e escolher a parcela pedem também
                BAIXAR em FIN_RECEBER).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - B7e: RETORNO_NOME.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL,
    @Hoje       DATE   = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Listar]';
    DECLARE @Importa  BIT = 0, @Baixa BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
        SET @Importa = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');
        SET @Baixa = CASE WHEN @Importa = 1 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 1 THEN 1 ELSE 0 END;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO AS RETORNO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, i.ACAO, i.CODIGO, i.SITUACAO, g.TIPO, g.PAGO,
               CAST(CASE WHEN g.TIPO <> '' THEN g.EXPLICACAO ELSE LEFT(i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               i.ID_BOLETO, CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END) AS VARCHAR(20)) AS NOSSO_NUMERO,
               CAST(COALESCE(b.PAGADOR_NOME, i.PAGADOR_NOME) AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, i.DT_VENCIMENTO, i.VALOR, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
               p.ID_LANCAMENTO, p.SALDO AS SALDO_PARCELA, i.MOTIVO_RESOLVIDO, i.DT_RESOLVIDO, i.USUARIO_RESOLVIDO,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_ESCOLHER = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
               CAST(CASE WHEN @Baixa = 1 AND g.TIPO = 'BAIXAR' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR,
               CAST(CASE WHEN @Importa = 1 AND g.MOTIVO_RESOLVER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_RESOLVER,
               CAST(CASE WHEN @Importa = 1 AND i.DT_RESOLVIDO IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS PODE_REABRIR, r.NOME AS RETORNO_NOME
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        LEFT JOIN COBR.Boleto b    ON b.ID_BOLETO = i.ID_BOLETO
        LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = COALESCE(i.ID_PARCELA, b.ID_PARCELA)
        WHERE (@IdRetorno IS NOT NULL AND i.ID_RETORNO = @IdRetorno) OR (@IdRetorno IS NULL AND i.SITUACAO = 'PENDENTE')
        ORDER BY CASE g.TIPO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'BAIXAR' THEN 3 WHEN 'ESPERA' THEN 4 ELSE 5 END, i.ID_RETORNO, i.LINHA
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os títulos do retorno. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Retornos do banco já gravados (B5e), do mais novo para o mais antigo, com a contagem do que
                cada um trouxe. QTD_PENDENTES = títulos que ainda esperam alguém ou a data do crédito.
                VALOR_PAGO = tudo o que o arquivo trouxe como pago, baixado aqui ou não.
                Página do tamanho do parâmetro FIN_LISTA_POR_PAGINA; QTD_TOTAL em cada linha.
                Permissão: VER em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - B7e: ORIGEM e NOME.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Listar]
    @IdUsuario    INT,
    @IdConvenio   INT = NULL,
    @Pagina       INT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Listar]';
    DECLARE @PorPagina  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 50);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE ISNULL(@Pagina, 1) END;
        SET @PorPagina = CASE WHEN @PorPagina < 1 THEN 50 ELSE @PorPagina END;

        SELECT r.ID_RETORNO, r.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.DT_GERACAO, r.DT_CRIACAO, r.USUARIO_CRIACAO,
               r.QTD_TITULOS, r.VALOR_PAGO, q.QTD_REGISTRADOS, q.QTD_RECUSADOS, q.QTD_BAIXADOS, q.QTD_PAGOS, q.QTD_PENDENTES, p.QTD_TOTAL, r.ORIGEM, r.NOME
        FROM (SELECT x.ID_RETORNO, COUNT(*) OVER () AS QTD_TOTAL
              FROM COBR.Retorno x
              WHERE @IdConvenio IS NULL OR x.ID_CONVENIO = @IdConvenio
              ORDER BY x.ID_RETORNO DESC
              OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) p
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = p.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY (SELECT ISNULL(SUM(CASE WHEN i.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0) AS QTD_REGISTRADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0) AS QTD_RECUSADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0) AS QTD_BAIXADOS,
                            ISNULL(SUM(CASE WHEN i.VALOR_PAGO > 0 THEN 1 ELSE 0 END), 0) AS QTD_PAGOS,
                            ISNULL(SUM(CASE WHEN i.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END), 0) AS QTD_PENDENTES
                     FROM COBR.Retorno_Item i WHERE i.ID_RETORNO = r.ID_RETORNO) q
        ORDER BY r.ID_RETORNO DESC;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os retornos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Avisar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Avisar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Aviso por e-mail quando o sistema não consegue perguntar ao Sicredi o que foi pago (B7e,
                regra 7 aprovada pelo Celso em 23/12/2026), ao grupo do parâmetro COBR_API_AVISO_GRUPO.
                Interna: chamada pela COBR_Api_Pagos_Concluir. Um por empresa e dia.
                @Login = 1: o login não entrou (mesma chave do aviso dos pedidos: sai um só por dia).
                Notificação não desfaz nada: erro registra e não relança.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Avisar]
    @IdConvenio  INT,
    @Login       BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Avisar]';
    DECLARE @Grupo    VARCHAR(30)   = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_API_AVISO_GRUPO'), N''))));
    DECLARE @Sistema  NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;

    BEGIN TRY
        IF @Grupo = '' RETURN;
        SET @Para = SIS.fn_SIS_Emails_Do_Grupo(@Grupo);
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Grupo', 0, N'Aviso da API do Sicredi não enviado: o grupo de e-mail do parâmetro COBR_API_AVISO_GRUPO está sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SELECT @Texto = CASE WHEN @Login = 1 THEN N'<p>O sistema <b>não está conseguindo entrar no Sicredi</b> com a conta desta empresa. Alguém precisa acertar.</p>'
                             ELSE N'<p>O sistema <b>não está conseguindo ver no Sicredi quais boletos foram pagos</b>. Ele continua tentando sozinho.</p>' END
                      + N'<p>Empresa: ' + SIS.fn_SIS_Texto_HTML(e.RAZAO_SOCIAL) + N'<br>Cooperativa ' + v.COOPERATIVA + N', beneficiário ' + v.BENEFICIARIO
                      + N'<br>Última consulta certa: ' + ISNULL(CONVERT(NVARCHAR(10), a.DT_ULTIMA_CERTA, 103) + N' às ' + CONVERT(NVARCHAR(5), a.DT_ULTIMA_CERTA, 108), N'nenhuma')
                      + N'<br>Motivo: ' + SIS.fn_SIS_Texto_HTML(a.MENSAGEM) + N'</p>'
                      + CASE WHEN @Login = 1 THEN N'<p>Depois do acerto, use o botão Testar conexão em Convênios de cobrança (COB-0002). O sistema volta sozinho em até 10 minutos.</p>' ELSE N'' END
                      + N'<p>Enquanto isso, os boletos pagos continuam em aberto no contas a receber. Nenhum pagamento se perde: eles entram quando a consulta voltar.</p>',
               @Assunto = LEFT(@Sistema + CASE WHEN @Login = 1 THEN N' - Login no Sicredi não funciona: ' ELSE N' - Falha ao consultar boletos pagos no Sicredi: ' END + e.RAZAO_SOCIAL, 400),
               @Chave = CONCAT(CASE WHEN @Login = 1 THEN N'BOLETO_API_L' ELSE N'BOLETO_API_G' END, v.ID_CONVENIO, N'_', CONVERT(CHAR(8), SYSDATETIME(), 112))
        FROM COBR.Api_Pagos a
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE a.ID_CONVENIO = @IdConvenio;
        IF @Texto IS NULL RETURN;

        SET @Corpo = SIS.fn_SIS_Email_HTML(N'Boletos: comunicação com o Sicredi', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'BOLETO_API', @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Aviso', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Capturar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Capturar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usada só pelo serviço (B7e; regra 3 aprovada pelo Celso em 23/12/2026): o próximo convênio
                que está na hora de perguntar ao Sicredi o que foi pago. Sem linha = nenhum agora.
                Entra o convênio em PRODUCAO no canal API e também o que voltou para o CNAB 240 mas
                ainda tem boleto da API valendo. Homologação não entra (os pagamentos de lá são prontos).
                Hora: parâmetros COBR_API_PAGOS_MINUTOS (0 = não consulta; mínimo 15), _INICIO e _FIM.
                DIA_INICIAL: COBR_API_PAGOS_DIAS atrás ou, se ficou parado mais que isso, o último dia
                certo (até 60 dias).
                DIRETOS: boletos que uma consulta de pedido já mostrou pagos há mais de 4 dias e que a
                lista do dia não trouxe; são consultados um a um. Separados por vírgula.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Capturar]
    @Servidor  NVARCHAR(128) = N'',
    @Agora     DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Capturar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Parâmetros';
    DECLARE @Minutos    INT  = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60);
    DECLARE @Dias       INT  = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_DIAS'), 5);
    DECLARE @Inicio     TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_INICIO')), '07:00');
    DECLARE @Fim        TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_FIM')), '20:00');
    DECLARE @Ambiente   VARCHAR(10) = COBR.fn_COBR_Api_Ambiente(0);
    DECLARE @IdConvenio INT, @Hoje DATE;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @Hoje  = CONVERT(DATE, @Agora);
        SET @Dias  = CASE WHEN @Dias < 1 THEN 1 WHEN @Dias > 30 THEN 30 ELSE @Dias END;
        IF @Minutos <= 0 OR SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 0 OR @Ambiente NOT IN ('PRODUCAO', 'SIMULADOR')
           OR CONVERT(TIME(0), @Agora) NOT BETWEEN @Inicio AND @Fim
           OR NOT EXISTS (SELECT 1 FROM SIS.Modulo m WHERE m.CODIGO = 'COBR' AND m.HABILITADO = 1)
            RETURN;

        SET @EtapaAtual = 'Captura';
        BEGIN TRANSACTION;
        INSERT INTO COBR.Api_Pagos (ID_CONVENIO)
        SELECT v.ID_CONVENIO FROM COBR.Convenio v
        WHERE v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO' AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = v.ID_CONVENIO);

        SELECT TOP (1) @IdConvenio = a.ID_CONVENIO
        FROM COBR.Api_Pagos a WITH (UPDLOCK, READPAST, ROWLOCK)
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        WHERE a.DT_PROXIMA <= @Agora
          AND ((v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO')
               OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')))
        ORDER BY a.DT_PROXIMA, a.ID_CONVENIO;

        UPDATE a SET a.ID_REQUISICAO = NEWID(), a.DT_CAPTURA = @Agora, a.SERVIDOR = LEFT(ISNULL(@Servidor, N''), 128), a.DT_PROXIMA = DATEADD(MINUTE, 30, @Agora), a.DT_ALTERACAO = @Agora
        FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio;
        COMMIT TRANSACTION;

        SET @EtapaAtual = 'Retorno';
        SELECT v.ID_CONVENIO, a.ID_REQUISICAO, @Ambiente AS AMBIENTE, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Hoje AS DIA_FINAL,
               CASE WHEN a.DIA_CERTO < d.DESDE THEN CASE WHEN a.DIA_CERTO < DATEADD(DAY, -60, @Hoje) THEN DATEADD(DAY, -60, @Hoje) ELSE a.DIA_CERTO END ELSE d.DESDE END AS DIA_INICIAL,
               CAST(ISNULL((SELECT STRING_AGG(x.NOSSO_NUMERO, ',') FROM
                            (SELECT TOP (50) b.NOSSO_NUMERO FROM COBR.Boleto b
                             WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
                               AND EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN COBR.Api_Pedido_Log l ON l.ID_API_PEDIDO = p.ID_API_PEDIDO
                                           WHERE p.ID_BOLETO = b.ID_BOLETO AND l.RESULTADO = 'LIQUIDADO' AND l.DT_CRIACAO < DATEADD(DAY, -4, @Agora))
                               AND NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.VALOR_PAGO > 0)
                             ORDER BY b.ID_BOLETO) x), '') AS VARCHAR(600)) AS DIRETOS
        FROM COBR.Api_Pagos a
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        CROSS APPLY (SELECT DATEADD(DAY, -@Dias, @Hoje) AS DESDE) d
        WHERE a.ID_CONVENIO = @IdConvenio;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Novos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Novos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usada só pelo serviço (B7e): da lista de pagos do dia, os boletos que ainda não estão gravados.
                Só esses são consultados um a um no banco, para saber a data do crédito.
                Devolve NOSSO_NUMERO, sem repetir.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Novos]
    @IdConvenio  INT,
    @Itens       NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        SELECT v.NOSSO_NUMERO FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v WHERE v.NOVO = 1 GROUP BY v.NOSSO_NUMERO ORDER BY MIN(v.ORDEM);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[COBR_Api_Pagos_Novos]', 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Grava os pagamentos que a API do Sicredi informou (B7e; regra 3 aprovada pelo Celso em
                23/12/2026), pelo mesmo caminho do arquivo de retorno: COBR.Retorno (ORIGEM = API, um por
                convênio e dia) e COBR.Retorno_Item. Usada só pelo serviço. Tudo ou nada.
                Não mexe no financeiro: quem baixa é a COBR_Retorno_Baixar, pela
                COBR_Retorno_Credito_Processar, que o serviço chama no fim da consulta.
                O que fazer com cada um: fn_COBR_Retorno_Pagamento (a mesma do arquivo). Multa e juros são
                os do banco, já separados. Boleto que não é do SisCMJ fica como DE_FORA.
                Pago sem data de crédito: espera a próxima consulta por 2 dias; depois entra para
                alguém conferir (SEM_DATA).
                valorDetalhe (a consulta do boleto) diferente do valor pago da lista: VALOR_NAO_FECHA.
                @Itens: ver fn_COBR_Api_Pagos_Ler. @Hoje só para teste.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_NOVOS, QTD_PAGOS, VALOR_PAGOS, QTD_CONFERIR, QTD_DE_FORA, QTD_ESPERA.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Gravar]
    @IdConvenio    INT,
    @IdRequisicao  UNIQUEIDENTIFIER,
    @Itens         NVARCHAR(MAX),
    @Hoje          DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Travar';
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Dias       INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Movimento  CHAR(2)       = '06';   -- liquidação, na tabela do banco (fn_COBR_Retorno_Movimentos)
    DECLARE @IdConta    INT, @IdRetorno BIGINT, @Linha INT, @Trava INT, @Numero INT, @Espera INT = 0;
    DECLARE @Novos      INT = 0, @Pagos INT = 0, @Conferir INT = 0, @DeFora INT = 0, @TotalPagos DECIMAL(18,2) = 0;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, @Agora));
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;
        -- criada antes: com SELECT INTO, o SQL Server supõe coluna sem nulo na leitura do JSON e para com o erro 681
        CREATE TABLE #ApItem (ORDEM INT NULL, NOSSO_NUMERO VARCHAR(20) NULL, SEU_NUMERO VARCHAR(15) NULL, TIPO NVARCHAR(60) NULL, DT_PAGO DATE NULL, VALOR DECIMAL(18,2) NULL, VALOR_PAGO DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL,
                              MULTA DECIMAL(18,2) NULL, DESCONTO DECIMAL(18,2) NULL, ABATIMENTO DECIMAL(18,2) NULL, DT_CREDITO DATE NULL, VALOR_DETALHE DECIMAL(18,2) NULL, DT_VENCIMENTO DATE NULL, DOCUMENTO VARCHAR(14) NULL, NOME NVARCHAR(40) NULL,
                              ID_BOLETO BIGINT NULL, VEZ_BOLETO INT NULL, OUTROS_DADOS BIT NULL);

        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = @IdConvenio AND a.ID_REQUISICAO = @IdRequisicao)
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Esta consulta não está mais valendo.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_NOVOS, CAST(0 AS INT) AS QTD_PAGOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_PAGOS,
                   CAST(0 AS INT) AS QTD_CONFERIR, CAST(0 AS INT) AS QTD_DE_FORA, CAST(0 AS INT) AS QTD_ESPERA;
            RETURN;
        END;
        -- consulta demorada: continua sendo desta captura
        UPDATE COBR.Api_Pagos SET DT_PROXIMA = DATEADD(MINUTE, 30, @Agora) WHERE ID_CONVENIO = @IdConvenio;

        -- mesma ordem do sistema: parcela, convênio, boleto
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.ID_PARCELA IN (SELECT b.ID_PARCELA FROM COBR.Boleto b INNER JOIN COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v ON v.NOSSO_NUMERO = b.NOSSO_NUMERO WHERE b.ID_CONVENIO = @IdConvenio);
        SELECT @IdConta = v.ID_CONTA FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK)
        WHERE b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO IN (SELECT v.NOSSO_NUMERO FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v);

        SET @EtapaAtual = 'Ler os pagos';
        INSERT INTO #ApItem (ORDEM, NOSSO_NUMERO, SEU_NUMERO, TIPO, DT_PAGO, VALOR, VALOR_PAGO, JUROS, MULTA, DESCONTO, ABATIMENTO, DT_CREDITO, VALOR_DETALHE, DT_VENCIMENTO, DOCUMENTO, NOME, ID_BOLETO, VEZ_BOLETO, OUTROS_DADOS)
        SELECT v.ORDEM, v.NOSSO_NUMERO, v.SEU_NUMERO, v.TIPO, v.DT_PAGO, v.VALOR, v.VALOR_PAGO, v.JUROS, v.MULTA, v.DESCONTO, v.ABATIMENTO, v.DT_CREDITO, v.VALOR_DETALHE, v.DT_VENCIMENTO, v.DOCUMENTO, v.NOME, b.ID_BOLETO, CASE WHEN b.ID_BOLETO IS NULL THEN 1 ELSE ROW_NUMBER() OVER (PARTITION BY v.NOSSO_NUMERO ORDER BY v.ORDEM) END AS VEZ_BOLETO,
               CAST(CASE WHEN v.VALOR <> b.VALOR OR v.DT_VENCIMENTO <> b.DT_VENCIMENTO OR TRY_CONVERT(BIGINT, NULLIF(v.SEU_NUMERO, '')) <> b.ID_BOLETO THEN 1 ELSE 0 END AS BIT) AS OUTROS_DADOS
        FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v
        LEFT JOIN COBR.Boleto b ON b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO = v.NOSSO_NUMERO
        WHERE v.NOVO = 1 AND v.NOSSO_NUMERO <> '' AND v.VALOR_PAGO > 0;

        DELETE FROM #ApItem WHERE DT_CREDITO IS NULL AND DT_PAGO >= DATEADD(DAY, -2, @Hoje);
        SET @Espera = @@ROWCOUNT;

        SET @EtapaAtual = 'Aplicar as regras';
        SELECT i.ORDEM, CAST(LEFT(x.BASE + r.TEXTO, 400) AS NVARCHAR(400)) AS MENSAGEM, r.ACAO, r.CODIGO, r.AVISO
        INTO #ApRegra
        FROM #ApItem i
        CROSS APPLY (SELECT CASE WHEN i.ID_BOLETO IS NULL THEN N'Boleto emitido fora do SisCMJ. ' ELSE N'' END + N'Pago' + CASE WHEN i.TIPO LIKE N'%PIX%' THEN N' por PIX' ELSE N'' END + N'.' AS BASE) x
        OUTER APPLY (SELECT f.ACAO, f.CODIGO, f.TEXTO, f.AVISO
                     FROM COBR.fn_COBR_Retorno_Pagamento(i.ID_BOLETO, @IdConta, 'API', 0, i.VALOR, i.MULTA + i.JUROS, ABS(i.DESCONTO) + ABS(i.ABATIMENTO), i.VALOR_PAGO, ISNULL(i.VALOR_DETALHE, i.VALOR_PAGO), i.DT_PAGO, i.DT_CREDITO,
                                                         i.VEZ_BOLETO, @Hoje, @Dias) f WHERE i.ID_BOLETO IS NOT NULL) f
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Outro_Caminho(@IdConvenio, i.NOSSO_NUMERO, 'API', i.VALOR_PAGO, i.DT_PAGO, @Dias) o) THEN 1 ELSE 0 END AS OUTRO_CAMINHO) h
        CROSS APPLY (SELECT CAST(CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN 'INFORMAR' WHEN i.ID_BOLETO IS NULL THEN 'DE_FORA'
                                      WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN 'CONFERIR' ELSE f.ACAO END AS VARCHAR(15)) AS ACAO,
                            CAST(CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN 'JA_FEITO' WHEN i.ID_BOLETO IS NULL THEN ''
                                      WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN 'DADOS_NAO_BATEM' ELSE f.CODIGO END AS VARCHAR(40)) AS CODIGO,
                            CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN N' O SisCMJ já sabia deste pagamento, pelo arquivo de retorno.' WHEN i.ID_BOLETO IS NULL THEN N''
                                 WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN N' O número do boleto, o vencimento ou o valor que o banco informou é diferente do que está no SisCMJ.' ELSE f.TEXTO END AS TEXTO,
                            CAST(CASE WHEN i.ID_BOLETO IS NULL OR i.OUTROS_DADOS = 1 THEN N'' ELSE f.AVISO END AS NVARCHAR(400)) AS AVISO) r;

        SELECT @Novos = COUNT(*), @Pagos = ISNULL(SUM(CASE r.ACAO WHEN 'PAGAR' THEN 1 ELSE 0 END), 0), @TotalPagos = ISNULL(SUM(CASE r.ACAO WHEN 'PAGAR' THEN i.VALOR_PAGO ELSE 0 END), 0),
               @Conferir = ISNULL(SUM(CASE r.ACAO WHEN 'CONFERIR' THEN 1 ELSE 0 END), 0), @DeFora = ISNULL(SUM(CASE r.ACAO WHEN 'DE_FORA' THEN 1 ELSE 0 END), 0)
        FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM;

        IF @Novos > 0
        BEGIN
            SET @EtapaAtual = 'Guardar os pagos';
            SET @Numero = CONVERT(INT, CONVERT(CHAR(6), @Hoje, 12));   -- aammdd
            SELECT @IdRetorno = r.ID_RETORNO FROM COBR.Retorno r WITH (UPDLOCK, HOLDLOCK) WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM = 'API' AND r.NUMERO = @Numero;
            IF @IdRetorno IS NULL
            BEGIN
                INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, ORIGEM, NUMERO, ARQUIVO, DT_GERACAO, HASH_SHA256, DT_CRIACAO, USUARIO_CRIACAO)
                VALUES (@IdConvenio, 0, 'API', @Numero, N'', @Hoje, CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT('API|', @IdConvenio, '|', @Numero)), 2), @Agora, N'sistema');
                SET @IdRetorno = CONVERT(BIGINT, SCOPE_IDENTITY());
            END;
            SELECT @Linha = ISNULL(MAX(i.LINHA), 0) FROM COBR.Retorno_Item i WHERE i.ID_RETORNO = @IdRetorno;

            INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO,
                                           VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdRetorno, @Linha + ROW_NUMBER() OVER (ORDER BY i.ORDEM), @Movimento, '', i.NOSSO_NUMERO, i.SEU_NUMERO, '', ISNULL(i.DT_VENCIMENTO, b.DT_VENCIMENTO), i.VALOR, COALESCE(NULLIF(i.DOCUMENTO, ''), b.PAGADOR_CPF_CNPJ, ''),
                   COALESCE(NULLIF(i.NOME, N''), LEFT(b.PAGADOR_NOME, 40), N''), 0, i.MULTA + i.JUROS, i.DESCONTO, i.ABATIMENTO, 0, i.VALOR_PAGO,
                   ISNULL(i.VALOR_DETALHE, i.VALOR_PAGO), 0, 0, i.DT_PAGO, i.DT_CREDITO, '', '', i.ID_BOLETO, r.ACAO, r.CODIGO, r.MENSAGEM, r.AVISO,
                   CASE WHEN r.ACAO IN ('PAGAR', 'DE_FORA') THEN i.MULTA ELSE 0 END, CASE WHEN r.ACAO IN ('PAGAR', 'DE_FORA') THEN i.JUROS ELSE 0 END,
                   CASE WHEN r.ACAO IN ('PAGAR', 'CONFERIR', 'DE_FORA') THEN 'PENDENTE' ELSE 'INFORMATIVO' END, @Agora, N'sistema'
            FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO;

            UPDATE r SET r.QTD_TITULOS = r.QTD_TITULOS + x.QTD, r.VALOR_PAGO = r.VALOR_PAGO + x.VALOR, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Retorno r CROSS JOIN (SELECT COUNT(*) AS QTD, SUM(i.VALOR_PAGO) AS VALOR FROM #ApItem i) x WHERE r.ID_RETORNO = @IdRetorno;

            -- pago no banco, com a parcela já recebida: o boleto acabou (igual ao arquivo)
            SET @EtapaAtual = 'Pagos de parcela já recebida';
            UPDATE b SET b.SITUACAO = 'LIQUIDADO', b.MOTIVO_SITUACAO = LEFT(N'API do Sicredi: ' + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b
            CROSS APPLY (SELECT TOP (1) r.MENSAGEM FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM WHERE i.ID_BOLETO = b.ID_BOLETO AND r.CODIGO IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES') ORDER BY i.ORDEM) x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO <> 'LIQUIDADO' AND p.SALDO <= 0;
        END;
        COMMIT TRANSACTION;
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Novos = 0 THEN N'Nenhum pagamento novo.' ELSE CONVERT(NVARCHAR(10), @Novos) + CASE @Novos WHEN 1 THEN N' pagamento novo.' ELSE N' pagamentos novos.' END END AS NVARCHAR(400)) AS MENSAGEM,
               @Novos AS QTD_NOVOS, @Pagos AS QTD_PAGOS, @TotalPagos AS VALOR_PAGOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA, @Espera AS QTD_ESPERA;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Concluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Concluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fim da consulta dos pagos de um convênio (B7e). Usada só pelo serviço.
                @Resultado:
                  OK           todos os dias foram consultados: próxima em COBR_API_PAGOS_MINUTOS;
                  SEM_LOGIN    o banco não aceitou o login, ou falta a credencial: volta em 10 minutos e
                               avisa (um e-mail por empresa e dia, o mesmo dos pedidos);
                  outro        falha: volta em 10, 20, 30... até 60 minutos; a partir de
                               COBR_API_FALHAS_AVISO seguidas, um e-mail por empresa e dia.
                Os dias já gravados não se perdem: a próxima consulta só repete a pergunta.
                Devolve 1 linha: SUCESSO, FALHAS. @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Concluir]
    @IdConvenio    INT,
    @IdRequisicao  UNIQUEIDENTIFIER,
    @Resultado     VARCHAR(12),
    @Mensagem      NVARCHAR(400) = N'',
    @Agora         DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Concluir]';
    DECLARE @Minutos    INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60);
    DECLARE @AvisoCom   INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_FALHAS_AVISO'), 3);
    DECLARE @Falhas     INT, @Login BIT = 0;

    BEGIN TRY
        SET @Agora     = ISNULL(@Agora, SYSDATETIME());
        SET @Resultado = UPPER(ISNULL(@Resultado, ''));
        SET @Minutos   = CASE WHEN @Minutos < 15 THEN 15 ELSE @Minutos END;
        SET @Mensagem  = LEFT(LTRIM(RTRIM(ISNULL(@Mensagem, N''))), 400);
        SET @Login     = CASE @Resultado WHEN 'SEM_LOGIN' THEN 1 ELSE 0 END;

        UPDATE a
           SET @Falhas = a.FALHAS = CASE @Resultado WHEN 'OK' THEN 0 WHEN 'SEM_LOGIN' THEN a.FALHAS ELSE a.FALHAS + 1 END,
               a.DT_PROXIMA = DATEADD(MINUTE, CASE @Resultado WHEN 'OK' THEN @Minutos WHEN 'SEM_LOGIN' THEN 10 ELSE CASE WHEN a.FALHAS >= 5 THEN 60 ELSE (a.FALHAS + 1) * 10 END END, @Agora),
               a.DT_ULTIMA_CERTA = CASE @Resultado WHEN 'OK' THEN @Agora ELSE a.DT_ULTIMA_CERTA END,
               a.DIA_CERTO = CASE @Resultado WHEN 'OK' THEN CONVERT(DATE, a.DT_CAPTURA) ELSE a.DIA_CERTO END,
               a.MENSAGEM = @Mensagem, a.DT_ALTERACAO = @Agora
        FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio AND a.ID_REQUISICAO = @IdRequisicao;

        IF @Falhas IS NOT NULL AND (@Login = 1 OR (@Resultado <> 'OK' AND @AvisoCom > 0 AND @Falhas >= @AvisoCom))
            EXEC COBR.COBR_Api_Pagos_Avisar @IdConvenio = @IdConvenio, @Login = @Login;

        SELECT CAST(CASE WHEN @Falhas IS NULL THEN 0 ELSE 1 END AS BIT) AS SUCESSO, ISNULL(@Falhas, 0) AS FALHAS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Concluir', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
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
    v1.3 (23/12/2026) - B5a: boleto feito no site.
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
IF OBJECT_ID(N'[COBR].[Boleto_Site]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto_Site', @Criar = 1;
GO

PRINT N'Pacote b7e concluído sem erro.';
GO

SET NOEXEC OFF;
GO
