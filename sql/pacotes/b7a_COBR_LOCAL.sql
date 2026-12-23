/*******************************************************************************
  Pacote      : B7a - boleto pela API do Sicredi: fila de pedidos, captura, resposta e avisos (COBR.Api_Pedido, tg_COBR_Boleto_Api, COBR_Api_Pedido_*, COBR_Boleto_Cancelar v1.2, COBR_Convenio_Gravar v1.3, parametros 209 a 213); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b6c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7a_Homologacao_Api_Fila.sql, B1a a B1c, B3a, B5b, B5c2, B5d, P50, P50b2a, P50b2b e as telas.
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
-- Arquivo: sql/objetos/COBR/COBR.Api_Pedido.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Api_Pedido]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fila de pedidos à API de Cobrança do Sicredi (B7a, regra 53; desenho aprovado pelo Celso
                em 23/12/2026). Quem chama o banco é o serviço do sistema; o SQL só enfileira e
                aplica a resposta.
                TIPO: REGISTRAR (o boleto novo) ou BAIXAR (o pedido de baixa).
                ACAO: o que a última captura mandou fazer (REGISTRAR, BAIXAR ou CONSULTAR).
                CONSULTAR_ANTES = 1: antes de mandar (de novo), perguntar ao banco.
                TEVE_INCERTO = 1: alguma tentativa pode ter chegado ao banco sem resposta.
                RECUSA_BANCO: recusa que ainda falta conferir por consulta.
                DT_ACEITE: quando o banco aceitou o pedido de baixa (ele conclui depois).
                ID_REQUISICAO muda a cada captura: resposta atrasada não vale mais.
                Nunca guarda credencial, token nem cabeçalho.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pedido]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pedido]
    (
        ID_API_PEDIDO      BIGINT           IDENTITY(1,1) NOT NULL,
        ID_BOLETO          BIGINT           NOT NULL,
        TIPO               VARCHAR(10)      NOT NULL,
        STATUS             VARCHAR(12)      NOT NULL CONSTRAINT DF_Api_Pedido_STATUS            DEFAULT ('PENDENTE'),
        ACAO               VARCHAR(10)      NOT NULL CONSTRAINT DF_Api_Pedido_ACAO              DEFAULT (''),
        ID_REQUISICAO      UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Api_Pedido_ID_REQUISICAO     DEFAULT (NEWID()),
        CONSULTAR_ANTES    BIT              NOT NULL CONSTRAINT DF_Api_Pedido_CONSULTAR_ANTES   DEFAULT (0),
        TEVE_INCERTO       BIT              NOT NULL CONSTRAINT DF_Api_Pedido_TEVE_INCERTO      DEFAULT (0),
        RECUSA_BANCO       NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pedido_RECUSA_BANCO      DEFAULT (N''),
        DT_ACEITE          DATETIME2(0)     NULL,
        TENTATIVAS         INT              NOT NULL CONSTRAINT DF_Api_Pedido_TENTATIVAS        DEFAULT (0),
        PROXIMA_TENTATIVA  DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pedido_PROXIMA_TENTATIVA DEFAULT (SYSDATETIME()),
        DT_CAPTURA         DATETIME2(0)     NULL,
        SERVIDOR           NVARCHAR(128)    NOT NULL CONSTRAINT DF_Api_Pedido_SERVIDOR          DEFAULT (N''),
        MENSAGEM           NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pedido_MENSAGEM          DEFAULT (N''),
        DT_CONCLUSAO       DATETIME2(0)     NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Api_Pedido_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Api_Pedido_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Api_Pedido        PRIMARY KEY CLUSTERED (ID_API_PEDIDO),
        CONSTRAINT FK_Api_Pedido_Boleto FOREIGN KEY (ID_BOLETO) REFERENCES [COBR].[Boleto] (ID_BOLETO),
        CONSTRAINT CK_Api_Pedido_TIPO   CHECK (TIPO IN ('REGISTRAR', 'BAIXAR')),
        CONSTRAINT CK_Api_Pedido_ACAO   CHECK (ACAO IN ('', 'REGISTRAR', 'BAIXAR', 'CONSULTAR')),
        CONSTRAINT CK_Api_Pedido_STATUS CHECK (STATUS IN ('PENDENTE', 'PROCESSANDO', 'CONCLUIDO', 'RECUSADO', 'ERRO', 'CANCELADO'))
    );
    CREATE UNIQUE INDEX UX_Api_Pedido_ABERTO ON [COBR].[Api_Pedido] (ID_BOLETO, TIPO) WHERE STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO');
    CREATE INDEX IX_Api_Pedido_STATUS ON [COBR].[Api_Pedido] (STATUS, PROXIMA_TENTATIVA);
    CREATE INDEX IX_Api_Pedido_BOLETO ON [COBR].[Api_Pedido] (ID_BOLETO, ID_API_PEDIDO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Api_Pedido_Log.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Api_Pedido_Log]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada tentativa de um pedido à API do Sicredi (B7a): o que foi feito, o resultado e a
                mensagem do banco. Sem credencial, token nem cabeçalho.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pedido_Log]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pedido_Log]
    (
        ID_API_PEDIDO_LOG  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_API_PEDIDO      BIGINT         NOT NULL,
        TENTATIVA          INT            NOT NULL,
        ACAO               VARCHAR(10)    NOT NULL,
        RESULTADO          VARCHAR(12)    NOT NULL,
        HTTP_STATUS        INT            NOT NULL CONSTRAINT DF_Api_Pedido_Log_HTTP_STATUS DEFAULT (0),
        MENSAGEM           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Api_Pedido_Log_MENSAGEM    DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Api_Pedido_Log_DT_CRIACAO  DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Api_Pedido_Log        PRIMARY KEY CLUSTERED (ID_API_PEDIDO_LOG),
        CONSTRAINT FK_Api_Pedido_Log_Pedido FOREIGN KEY (ID_API_PEDIDO) REFERENCES [COBR].[Api_Pedido] (ID_API_PEDIDO)
    );
    CREATE INDEX IX_Api_Pedido_Log_PEDIDO ON [COBR].[Api_Pedido_Log] (ID_API_PEDIDO, ID_API_PEDIDO_LOG);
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
         N'API do Sicredi: grupo de e-mail que recebe os avisos de falha (Sistema › E-mails › Grupos de e-mail). Vazio = não avisa.', 1, N'')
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
        ('COBR_API_AVISO_GRUPO', 213)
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
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração dos tipos de e-mail que o sistema manda
                (aparecem nos e-mails do ambiente de teste). Só insere o que
                falta (PADRAO_SQL regra 39). Tipo de e-mail novo: acrescentar
                aqui a linha dele.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2): todos (*), ALERTA, ALERTA_EMAIL,
                        NOTA_VERSAO, LIXEIRA_AVISO, COMUNICADO e COMUNICADO_PREVIA.
    v1.1 (05/12/2026) - P01b: CALENDARIO_AVISO.
    v1.2 (06/12/2026) - P02e1: OCORRENCIA_AUTOMATICA.
    v1.3 (06/12/2026) - P33b2: LIVRO_ENTREGA_AVISO e LIVRO_CAIXA (envio do livro ao contador).
    v1.4 (21/12/2026) - P49: SALDO_INICIAL.
    v1.5 (21/12/2026) - P50b-2b: SAUDE_DIARIA e os parâmetros citados no rodapé
                        de cada tipo (PARAMETROS; aqui a carga é a dona e
                        acerta também as linhas que já existem).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Email_Tipo_Dica (TIPO, NOME, DICAS)
SELECT v.TIPO, v.NOME, v.DICAS
FROM (VALUES
        ('*', N'Todos os e-mails',
         N'Nome do sistema no remetente e nos textos: parâmetro SISTEMA_NOME (Sistema › Configuração › Parâmetros).|Logomarca e cores do e-mail: parâmetros EMPRESA_LOGO_EMAIL, EMPRESA_COR_PRINCIPAL e EMAIL_COR_ALERTA.|CNPJ no rodapé dos e-mails a clientes e terceiros: parâmetro EMAIL_RODAPE_CNPJ.|Ver tudo o que o sistema mandou, reenviar ou cancelar: Sistema › E-mails › E-mails enviados.'),
        ('ALERTA', N'Alerta técnico (backup, atualização, restauração)',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Quando o atraso do backup vira alerta: parâmetros BACKUP_HORAS_ALERTA_COMPLETO, BACKUP_HORAS_ALERTA_LOG e BACKUP_DIAS_ALERTA_TESTE.|Situação dos backups e restauração: Sistema › Backups.'),
        ('ALERTA_EMAIL', N'Aviso de e-mail que não saiu',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Reenviar ou cancelar o e-mail com problema: Sistema › E-mails › E-mails enviados.'),
        ('NOTA_VERSAO', N'Nota de versão nova instalada',
         N'Quem recebe: o grupo de e-mail do parâmetro VERSAO_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Ligar ou desligar este e-mail: parâmetro VERSAO_AVISO_EMAIL_ATIVO.|Janela "O que há de novo" nas telas: parâmetros NOVIDADES_AVISO_ATIVO e NOVIDADES_VERSOES_MAX. Todas as notas: Sistema › Versões.'),
        ('LIXEIRA_AVISO', N'Aviso do que vai ser apagado da lixeira',
         N'Quem recebe: o grupo de e-mail do parâmetro LIXEIRA_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Com quantos dias de antecedência avisa: parâmetro LIXEIRA_AVISO_DIAS.|Quanto tempo fica guardado: parâmetro LIXEIRA_DIAS_GUARDA ou o prazo de cada tela (Sistema › Lixeira › aba Prazos).'),
        ('COMUNICADO', N'Comunicado (boletim)',
         N'Quem recebe: os grupos de e-mail do comunicado (Sistema › E-mails › Grupos de e-mail).|Conta de envio: a Externa, quando existir o e-mail do domínio da empresa; até lá sai pela conta interna.'),
        ('COMUNICADO_PREVIA', N'Prévia de comunicado para aprovar',
         N'Quem recebe a prévia: o grupo de aprovação do comunicado (Sistema › E-mails › Grupos de e-mail).|O comunicado só sai para os destinatários depois de aprovado.'),
        ('CALENDARIO_AVISO', N'Aviso do calendário de dias úteis',
         N'Quem recebe: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO; Sistema › E-mails › Grupos de e-mail).|Quando avisa: falha da rotina "Calendário: estender" ou calendário pronto com menos anos à frente que o parâmetro CALENDARIO_AVISO_ANOS.|Situação e botão Refazer calendário: Cadastros › Feriados.'),
        ('OCORRENCIA_AUTOMATICA', N'Geração automática das ocorrências mensais',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_OCORRENCIA_AUTO_GRUPO (fábrica: SISTEMA_AVISO).|Quando avisa: no dia em que a rotina "Ocorrências mensais: gerar" lança algo (resumo) ou deixa ocorrências de fora (ALERTA, repete a cada dia até serem geradas).|Liga e desliga: parâmetro FIN_OCORRENCIA_AUTO_ATIVA; lotes gerados em Financeiro › Ocorrências mensais › Lotes.'),
        ('LIVRO_ENTREGA_AVISO', N'Livro caixa alterado depois de entregue',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO (fábrica: SISTEMA_AVISO).|Quando avisa: a rotina "Livro caixa: conferir entregas" achou lançamentos alterados depois da entrega (cada entrega é avisada uma vez); quantos meses para trás: FIN_LIVRO_CONFERIR_MESES.|Onde ver: Financeiro › Livro caixa contábil, aba Entregas.'),
        ('LIVRO_CAIXA', N'Livro caixa contábil enviado ao contador',
         N'Quem recebe: os e-mails escolhidos na hora do envio (já vêm os do grupo do parâmetro FIN_LIVRO_ENTREGA_GRUPO, fábrica: CONTABILIDADE).|Vai com a planilha do livro em anexo; cada envio fica registrado em Financeiro › Livro caixa contábil, aba Entregas.')
        ,('SALDO_INICIAL', N'Saldo inicial de conta corrigido',
         N'Quem recebe: o grupo de e-mail do parâmetro BANCO_SALDO_INICIAL_AVISO_GRUPO (fábrica: SISTEMA_AVISO; vazio = não avisa).|Quando avisa: a cada correção do saldo inicial (valor ou data) em Bancos › Contas bancárias.|Quem pode corrigir: a ação "Corrigir o saldo inicial da conta" em Sistema › Perfis (os administradores já têm).')
        ,('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Quem recebe: o grupo de e-mail do parâmetro SAUDE_DIARIA_GRUPO (Sistema › E-mails › Grupos de e-mail).|Mandar todo dia ou só quando houver erro: parâmetro SAUDE_DIARIA_SEM_NOVIDADE.')
        ,('DOCUMENTO_AVISO', N'Documentos: notas fiscais que faltam e anexos a vencer',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_DOCS_AVISO_GRUPO (fábrica: SISTEMA_AVISO; vazio = não manda).|Quantos dias antes do vencimento da conta: parâmetro FIN_PEND_SEM_NF_DIAS; antes da validade do anexo: FIN_DOCS_VALIDADE_DIAS.|Despesa que não tem nota: marcar "Dispensa nota fiscal" na conta, em Cadastros › Plano de contas.')
        ,('BOLETO_API', N'Boletos: falha na comunicação com o Sicredi',
         N'Quem recebe: o grupo de e-mail do parâmetro COBR_API_AVISO_GRUPO (fábrica: SISTEMA_AVISO; vazio = não avisa).|Quando avisa: depois de COBR_API_FALHAS_AVISO falhas seguidas e quando o pedido para de vez (COBR_API_TENTATIVAS_MAX).')
     ) v (TIPO, NOME, DICAS)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Email_Tipo_Dica d WHERE d.TIPO = v.TIPO);
GO

/* Parâmetros citados no rodapé (P50b-2b). Só e-mail interno: tipo que vai a cliente ou terceiro (COMUNICADO, LIVRO_CAIXA) fica vazio. */
UPDATE d
   SET d.PARAMETROS        = ISNULL(v.PARAMETROS, ''),
       d.DT_ALTERACAO      = SYSDATETIME(),
       d.USUARIO_ALTERACAO = N'carga P50b'
FROM SIS.Email_Tipo_Dica d
LEFT JOIN (VALUES
        (CAST('ALERTA' AS VARCHAR(30)), CAST('EMAIL_ADMIN_ALERTA' AS VARCHAR(400))),   -- o backup atrasado manda a lista dele
        ('ALERTA_EMAIL',          'EMAIL_ADMIN_ALERTA EMAIL_TENTATIVAS_MAX'),
        ('NOTA_VERSAO',           'VERSAO_AVISO_GRUPO VERSAO_AVISO_EMAIL_ATIVO'),
        ('LIXEIRA_AVISO',         'LIXEIRA_AVISO_GRUPO LIXEIRA_AVISO_DIAS LIXEIRA_DIAS_GUARDA'),
        ('CALENDARIO_AVISO',      'CALENDARIO_AVISO_GRUPO CALENDARIO_AVISO_ANOS'),
        ('OCORRENCIA_AUTOMATICA', 'FIN_OCORRENCIA_AUTO_GRUPO FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_MESES_FRENTE'),
        ('LIVRO_ENTREGA_AVISO',   'FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CONFERIR_MESES FIN_LIVRO_ENTREGA_DIA_LIMITE'),
        ('SALDO_INICIAL',         'BANCO_SALDO_INICIAL_AVISO_GRUPO'),
        ('SAUDE_DIARIA',          'SAUDE_DIARIA_GRUPO SAUDE_DIARIA_SEM_NOVIDADE'),
        ('DOCUMENTO_AVISO',       'FIN_DOCS_AVISO_GRUPO FIN_PEND_SEM_NF_DIAS FIN_DOCS_VALIDADE_DIAS'),
        ('BOLETO_API',            'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_TENTATIVAS_MAX')
     ) v (TIPO, PARAMETROS) ON v.TIPO = d.TIPO
WHERE d.PARAMETROS <> ISNULL(v.PARAMETROS, '');
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Api_Ambiente.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Ambiente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Com qual Sicredi o sistema pode falar (B7a, regra 6 aprovada pelo Celso em 23/12/2026):
                SIMULADOR  qualquer banco de dados que não seja o SISTEMACMJ (ex.: _LOCAL);
                TESTE      ambiente de testes do Sicredi: boleto de homologação ou sistema
                           com AMBIENTE diferente de PRODUCAO;
                PRODUCAO   só boleto de verdade, no sistema oficial.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Ambiente] (@Homologacao BIT)
RETURNS VARCHAR(10)
AS
BEGIN
    IF DB_NAME() <> N'SISTEMACMJ' RETURN 'SIMULADOR';
    IF ISNULL(@Homologacao, 1) = 1 OR UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'')))) <> N'PRODUCAO' RETURN 'TESTE';
    RETURN 'PRODUCAO';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.tg_COBR_Boleto_Api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[tg_COBR_Boleto_Api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Põe na fila da API do Sicredi o que o boleto do canal API precisa (B7a), qualquer que seja
                o caminho da mudança (tela, recebimento por fora, estorno):
                - boleto novo: pedido REGISTRAR;
                - BAIXA_PEDIDA: pedido BAIXAR; registro parado com erro volta para a fila, para se
                  saber se o banco tem o boleto;
                - encerrado: os pedidos que esperavam são cancelados.
                Boleto do canal CNAB 240 não passa por aqui.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [COBR].[tg_COBR_Boleto_Api]
ON [COBR].[Boleto]
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(SITUACAO) OR NOT EXISTS (SELECT 1 FROM inserted i WHERE i.CANAL = 'API') RETURN;

    BEGIN TRY
        INSERT INTO COBR.Api_Pedido (ID_BOLETO, TIPO)
        SELECT i.ID_BOLETO, 'REGISTRAR'
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'EMITIDO' AND d.ID_BOLETO IS NULL
        ORDER BY i.ID_BOLETO;

        UPDATE p
           SET p.STATUS = 'PENDENTE', p.CONSULTAR_ANTES = p.TEVE_INCERTO, p.PROXIMA_TENTATIVA = SYSDATETIME(), p.DT_ALTERACAO = SYSDATETIME(),
               p.TENTATIVAS = CASE WHEN p.STATUS = 'ERRO' THEN 0 ELSE p.TENTATIVAS END
        FROM COBR.Api_Pedido p
        INNER JOIN inserted i ON i.ID_BOLETO = p.ID_BOLETO
        INNER JOIN deleted d  ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'BAIXA_PEDIDA' AND d.SITUACAO <> i.SITUACAO AND p.TIPO = 'REGISTRAR' AND p.STATUS IN ('PENDENTE', 'ERRO');

        INSERT INTO COBR.Api_Pedido (ID_BOLETO, TIPO)
        SELECT i.ID_BOLETO, 'BAIXAR'
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'BAIXA_PEDIDA' AND ISNULL(d.SITUACAO, '') <> i.SITUACAO
          AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido x WHERE x.ID_BOLETO = i.ID_BOLETO AND x.TIPO = 'BAIXAR' AND x.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO'))
        ORDER BY i.ID_BOLETO;

        UPDATE p
           SET p.STATUS = 'CANCELADO', p.MENSAGEM = N'Boleto encerrado antes deste pedido.', p.DT_CONCLUSAO = SYSDATETIME(), p.DT_ALTERACAO = SYSDATETIME()
        FROM COBR.Api_Pedido p
        INNER JOIN inserted i ON i.ID_BOLETO = p.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO IN ('RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO') AND p.STATUS IN ('PENDENTE', 'ERRO');
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[tg_COBR_Boleto_Api]', N'Fila da API do Sicredi', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Capturar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Capturar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Usada só pelo serviço do sistema (B7a). Em ordem:
                1) boleto com baixa pedida que com certeza nunca chegou ao banco: CANCELADO aqui
                   mesmo, sem falar com o banco (funciona também com a API parada);
                2) pedido preso em PROCESSANDO há mais de COBR_API_MINUTOS_PRESO: não se sabe se
                   chegou, então volta para a fila para consultar antes;
                3) com COBR_API_LIGADA = S, pega até @Quantidade pedidos no horário (UPDLOCK +
                   READPAST: dois serviços nunca pegam o mesmo) e marca PROCESSANDO. O boleto
                   que vai ser registrado passa a ENVIADO: daqui em diante só o banco diz se ele
                   existe. A baixa espera o registro terminar.
                Devolve uma linha por pedido: ACAO diz o que fazer (REGISTRAR, BAIXAR ou
                CONSULTAR) e AMBIENTE com qual Sicredi falar. Depois, o serviço chama
                COBR_Api_Pedido_Resultado_Gravar com o mesmo ID_REQUISICAO.
                @Agora só para teste.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Capturar]
    @Servidor    NVARCHAR(128) = N'',
    @Quantidade  INT           = 20,
    @Agora       DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET DEADLOCK_PRIORITY LOW;   -- na disputa com a tela, quem espera é a fila

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Capturar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Boletos que não chegaram ao banco';
    DECLARE @Minutos    INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_MINUTOS_PRESO'), 5);
    DECLARE @Pegos      TABLE (ID_API_PEDIDO BIGINT PRIMARY KEY, ID_BOLETO BIGINT, ACAO VARCHAR(10));
    DECLARE @Soltos     TABLE (ID_API_PEDIDO BIGINT PRIMARY KEY, TENTATIVAS INT, ACAO VARCHAR(10));

    BEGIN TRY
        SET @Agora      = ISNULL(@Agora, SYSDATETIME());
        SET @Quantidade = CASE WHEN ISNULL(@Quantidade, 0) NOT BETWEEN 1 AND 100 THEN 20 ELSE @Quantidade END;
        IF @Minutos < 2 SET @Minutos = 2;

        UPDATE b
           SET b.SITUACAO = 'CANCELADO', b.MOTIVO_SITUACAO = LEFT(N'Cancelado antes de chegar ao banco. ' + b.MOTIVO_SITUACAO, 400),
               b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
        FROM COBR.Boleto b
        WHERE b.CANAL = 'API' AND b.SITUACAO = 'BAIXA_PEDIDA'
          AND EXISTS (SELECT 1 FROM COBR.Api_Pedido p WHERE p.ID_BOLETO = b.ID_BOLETO AND p.TIPO = 'REGISTRAR' AND p.STATUS IN ('PENDENTE', 'ERRO') AND p.TEVE_INCERTO = 0);

        SET @EtapaAtual = 'Pedidos presos';
        BEGIN TRANSACTION;
        UPDATE p
           SET p.STATUS = 'PENDENTE', p.CONSULTAR_ANTES = 1, p.TEVE_INCERTO = CASE WHEN p.ACAO = 'CONSULTAR' THEN p.TEVE_INCERTO ELSE 1 END,
               p.PROXIMA_TENTATIVA = @Agora, p.MENSAGEM = N'O serviço parou no meio do pedido: consultar o banco antes de repetir.', p.DT_ALTERACAO = @Agora
        OUTPUT inserted.ID_API_PEDIDO, inserted.TENTATIVAS, deleted.ACAO INTO @Soltos (ID_API_PEDIDO, TENTATIVAS, ACAO)
        FROM COBR.Api_Pedido p WITH (UPDLOCK, READPAST, ROWLOCK)
        WHERE p.STATUS = 'PROCESSANDO' AND p.DT_CAPTURA < DATEADD(MINUTE, -@Minutos, @Agora);

        INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, MENSAGEM)
        SELECT s.ID_API_PEDIDO, s.TENTATIVAS, s.ACAO, 'PRESO', N'O serviço parou no meio do pedido.' FROM @Soltos s;
        COMMIT TRANSACTION;

        IF SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 1
        BEGIN
            SET @EtapaAtual = 'Captura';
            BEGIN TRANSACTION;
            WITH c AS
            (
                SELECT TOP (@Quantidade) p.*
                FROM COBR.Api_Pedido p WITH (UPDLOCK, READPAST, ROWLOCK)
                INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
                WHERE p.STATUS = 'PENDENTE' AND p.PROXIMA_TENTATIVA <= @Agora
                  AND (   (p.TIPO = 'REGISTRAR' AND (p.CONSULTAR_ANTES = 1 OR b.SITUACAO <> 'BAIXA_PEDIDA'))
                       OR (p.TIPO = 'BAIXAR' AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido r WHERE r.ID_BOLETO = p.ID_BOLETO AND r.TIPO = 'REGISTRAR' AND r.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO'))))
                ORDER BY p.PROXIMA_TENTATIVA, p.ID_API_PEDIDO
            )
            UPDATE c
               SET c.STATUS = 'PROCESSANDO', c.TENTATIVAS = c.TENTATIVAS + 1, c.DT_CAPTURA = @Agora, c.SERVIDOR = LEFT(ISNULL(@Servidor, N''), 128),
                   c.ID_REQUISICAO = NEWID(), c.ACAO = CASE WHEN c.CONSULTAR_ANTES = 1 THEN 'CONSULTAR' ELSE c.TIPO END, c.DT_ALTERACAO = @Agora
            OUTPUT inserted.ID_API_PEDIDO, inserted.ID_BOLETO, inserted.ACAO INTO @Pegos (ID_API_PEDIDO, ID_BOLETO, ACAO);

            UPDATE b
               SET b.SITUACAO = 'ENVIADO', b.MOTIVO_SITUACAO = N'Enviado ao Sicredi pela API.', b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b INNER JOIN @Pegos g ON g.ID_BOLETO = b.ID_BOLETO
            WHERE g.ACAO = 'REGISTRAR' AND b.SITUACAO = 'EMITIDO';
            COMMIT TRANSACTION;
        END;

        SET @EtapaAtual = 'Retorno';
        SELECT p.ID_API_PEDIDO, p.ID_REQUISICAO, p.TIPO, p.ACAO, p.TENTATIVAS, b.ID_BOLETO, b.ID_CONVENIO, COBR.fn_COBR_Api_Ambiente(b.HOMOLOGACAO) AS AMBIENTE,
               b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.NOSSO_NUMERO, b.SEU_NUMERO
        FROM @Pegos g
        INNER JOIN COBR.Api_Pedido p ON p.ID_API_PEDIDO = g.ID_API_PEDIDO
        INNER JOIN COBR.Boleto b     ON b.ID_BOLETO = p.ID_BOLETO
        ORDER BY p.ID_API_PEDIDO;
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Avisar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Avisar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Aviso por e-mail de falha na API do Sicredi (B7a, regra 7 aprovada pelo Celso em
                23/12/2026), ao grupo do parâmetro COBR_API_AVISO_GRUPO. Interna: chamada pela
                COBR_Api_Pedido_Resultado_Gravar.
                @Parou = 1: o pedido parou e espera alguém (um aviso por pedido e dia).
                @Parou = 0: falhas seguidas, ainda tentando (um aviso por empresa e dia).
                Notificação não desfaz nada: erro registra e não relança.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Avisar]
    @IdPedido  BIGINT,
    @Parou     BIT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Avisar]';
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

        SELECT @Texto = N'<p>' + CASE WHEN @Parou = 1 THEN N'Um pedido ao Sicredi <b>parou</b> e precisa de alguém.'
                                      ELSE N'O sistema <b>não está conseguindo falar com o Sicredi</b>. Ele continua tentando sozinho.' END + N'</p>'
                      + N'<p>Empresa: ' + SIS.fn_SIS_Texto_HTML(b.BENEFICIARIO_NOME) + N'<br>Boleto: ' + b.NOSSO_NUMERO_TEXTO + N'<br>Cliente: ' + SIS.fn_SIS_Texto_HTML(b.PAGADOR_NOME)
                      + N'<br>Vencimento: ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N'<br>Valor: ' + SIS.fn_SIS_Formatar_Moeda(b.VALOR)
                      + N'<br>Pedido: ' + CASE p.TIPO WHEN 'REGISTRAR' THEN N'registrar o boleto' ELSE N'baixar o boleto' END
                      + N'<br>Tentativas: ' + CONVERT(NVARCHAR(10), p.TENTATIVAS) + N'<br>Motivo: ' + SIS.fn_SIS_Texto_HTML(p.MENSAGEM) + N'</p>'
                      + CASE WHEN p.TIPO = 'REGISTRAR' THEN N'<p>O cliente ainda não pode receber este boleto.</p>' ELSE N'<p>O boleto pode continuar valendo no banco.</p>' END,
               @Assunto = LEFT(@Sistema + CASE WHEN @Parou = 1 THEN N' - Boleto parado no envio ao Sicredi: ' + b.NOSSO_NUMERO_TEXTO ELSE N' - Falha na comunicação com o Sicredi: ' + b.BENEFICIARIO_NOME END, 400),
               @Chave = CONCAT(N'BOLETO_API_', CASE WHEN @Parou = 1 THEN CONCAT(N'P', p.ID_API_PEDIDO) ELSE CONCAT(N'C', b.ID_CONVENIO) END, N'_', CONVERT(CHAR(8), SYSDATETIME(), 112))
        FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
        WHERE p.ID_API_PEDIDO = @IdPedido;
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Resultado_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Resultado_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Aplica a resposta do Sicredi a um pedido capturado (B7a). Usada só pelo serviço.
                @Resultado:
                  REGISTRADO   o banco tem o boleto (resposta do registro ou da consulta);
                  ACEITO       pedido de baixa recebido: o banco conclui depois, falta confirmar;
                  EM_CARTEIRA, LIQUIDADO, BAIXADO  o que a consulta mostrou;
                  RECUSADO     regra do banco (400 ou 422), com o motivo;
                  NAO_EXISTE   a consulta não achou o boleto;
                  INCERTO      sem resposta certa (tempo esgotado, erro do banco): pode ter chegado;
                  NAO_ENVIADO  com certeza não chegou (sem internet, login, limite de pedidos).
                Regras aprovadas pelo Celso em 23/12/2026: sem resposta certa, consulta antes de
                repetir; recusa mostra o motivo e libera a parcela. Recusa depois de uma tentativa
                incerta também é conferida, porque o boleto pode ter entrado na primeira.
                Dados do banco diferentes dos nossos: não vira REGISTRADO; para e avisa.
                Espera entre tentativas: 2, 4, 8, 16, 32 e depois 60 minutos. Passou de
                COBR_API_TENTATIVAS_MAX: ERRO e e-mail. Baixa aceita é confirmada de hora em hora,
                por até 3 dias.
                Pagamento (LIQUIDADO) não é baixado aqui: é o B7e.
                Devolve 1 linha: SUCESSO, MENSAGEM, STATUS, SITUACAO (do boleto).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Resultado_Gravar]
    @IdPedido        BIGINT,
    @IdRequisicao    UNIQUEIDENTIFIER,
    @Resultado       VARCHAR(12),
    @HttpStatus      INT            = 0,
    @Mensagem        NVARCHAR(400)  = N'',
    @NossoNumero     VARCHAR(20)    = '',
    @LinhaDigitavel  VARCHAR(60)    = '',
    @PixCopiaCola    NVARCHAR(500)  = N'',
    @Agora           DATETIME2(0)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Resultado_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Max        INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_TENTATIVAS_MAX'), 10);
    DECLARE @AvisoCom   INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_FALHAS_AVISO'), 3);
    DECLARE @IdBoleto BIGINT, @Situacao VARCHAR(12), @Homologa BIT, @Hibrido BIT, @NossoBol CHAR(9), @LinhaBol CHAR(47), @MotivoBol NVARCHAR(400);
    DECLARE @Tipo VARCHAR(10), @Acao VARCHAR(10), @Status VARCHAR(12), @Consultar BIT, @Teve BIT, @Recusa NVARCHAR(400), @Aceite DATETIME2(0), @Tentativas INT, @Req UNIQUEIDENTIFIER;
    DECLARE @Nova VARCHAR(12) = '', @Novo VARCHAR(12) = 'PENDENTE', @Espera INT = 0, @Motivo NVARCHAR(400) = N'', @Falha BIT = 0, @Parou BIT = 0;

    BEGIN TRY
        SET @Agora          = ISNULL(@Agora, SYSDATETIME());
        SET @Resultado      = UPPER(LTRIM(RTRIM(ISNULL(@Resultado, ''))));
        SET @Mensagem       = LEFT(LTRIM(RTRIM(ISNULL(@Mensagem, N''))), 400);
        SET @NossoNumero    = REPLACE(REPLACE(REPLACE(ISNULL(@NossoNumero, ''), '/', ''), '-', ''), ' ', '');
        SET @LinhaDigitavel = REPLACE(REPLACE(ISNULL(@LinhaDigitavel, ''), '.', ''), ' ', '');
        SET @PixCopiaCola   = LTRIM(RTRIM(ISNULL(@PixCopiaCola, N'')));
        IF @Resultado NOT IN ('REGISTRADO', 'ACEITO', 'EM_CARTEIRA', 'LIQUIDADO', 'BAIXADO', 'RECUSADO', 'NAO_EXISTE', 'INCERTO', 'NAO_ENVIADO')
            THROW 50001, N'Resultado da API desconhecido.', 1;

        BEGIN TRANSACTION;
        SELECT @IdBoleto = p.ID_BOLETO FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido;
        -- mesma ordem da tela: primeiro o boleto, depois o pedido
        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO, @Hibrido = b.HIBRIDO, @NossoBol = b.NOSSO_NUMERO, @LinhaBol = b.LINHA_DIGITAVEL, @MotivoBol = b.MOTIVO_SITUACAO
        FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;
        SELECT @Tipo = p.TIPO, @Acao = p.ACAO, @Status = p.STATUS, @Consultar = p.CONSULTAR_ANTES, @Teve = p.TEVE_INCERTO, @Recusa = p.RECUSA_BANCO,
               @Aceite = p.DT_ACEITE, @Tentativas = p.TENTATIVAS, @Req = p.ID_REQUISICAO
        FROM COBR.Api_Pedido p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_API_PEDIDO = @IdPedido;

        IF ISNULL(@Status, '') <> 'PROCESSANDO' OR @Req <> @IdRequisicao OR @IdRequisicao IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este pedido não está mais esperando esta resposta.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(ISNULL(@Status, '') AS VARCHAR(12)) AS STATUS, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
            RETURN;
        END;

        INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, HTTP_STATUS, MENSAGEM)
        VALUES (@IdPedido, @Tentativas, @Acao, @Resultado, ISNULL(@HttpStatus, 0), @Mensagem);

        SET @EtapaAtual = 'Regras';
        -- respostas que não combinam com a pergunta não decidem nada
        IF @Acao = 'CONSULTAR' AND @Resultado IN ('RECUSADO', 'ACEITO') SET @Resultado = 'NAO_ENVIADO';
        IF @Acao <> 'CONSULTAR' AND @Resultado IN ('NAO_EXISTE', 'EM_CARTEIRA', 'LIQUIDADO') SET @Resultado = 'INCERTO';
        IF (@Acao = 'REGISTRAR' AND @Resultado = 'ACEITO') OR (@Acao = 'BAIXAR' AND @Resultado = 'REGISTRADO') SET @Resultado = 'INCERTO';
        IF @Tipo = 'REGISTRAR' AND @Resultado IN ('EM_CARTEIRA', 'LIQUIDADO') SET @Resultado = 'REGISTRADO';
        IF @Tipo = 'BAIXAR' AND @Resultado = 'REGISTRADO' SET @Resultado = 'EM_CARTEIRA';
        IF @Tipo = 'REGISTRAR' AND @Resultado = 'REGISTRADO' AND @NossoNumero = '' AND @Homologa = 0 SET @Resultado = 'INCERTO';

        IF @Resultado IN ('INCERTO', 'NAO_ENVIADO')
        BEGIN
            SELECT @Falha = 1, @Espera = CASE WHEN @Tentativas >= 6 THEN 60 ELSE POWER(2, @Tentativas) END;
            IF @Resultado = 'INCERTO'
                SELECT @Consultar = 1, @Teve = CASE WHEN @Acao = 'CONSULTAR' THEN @Teve ELSE 1 END;
            IF @Mensagem = N'' SET @Mensagem = CASE @Resultado WHEN 'INCERTO' THEN N'O Sicredi não deu uma resposta certa.' ELSE N'Não foi possível falar com o Sicredi.' END;
            IF @Tentativas >= @Max SELECT @Novo = 'ERRO', @Parou = 1;
        END;
        ELSE IF @Resultado = 'BAIXADO'
            SELECT @Novo = 'CONCLUIDO', @Nova = 'BAIXADO', @Motivo = N'Baixa confirmada pelo Sicredi.';
        ELSE IF @Tipo = 'REGISTRAR'
        BEGIN
            IF @Resultado = 'REGISTRADO' AND @Homologa = 0 AND (@NossoNumero <> @NossoBol OR (@LinhaDigitavel <> '' AND @LinhaDigitavel <> @LinhaBol))
                SELECT @Novo = 'ERRO', @Parou = 1, @Consultar = 1, @Teve = 1,
                       @Mensagem = LEFT(N'O Sicredi respondeu com dados diferentes dos deste boleto (nosso número ' + @NossoNumero + N'). Não envie ao cliente e confira com o banco.', 400);
            ELSE IF @Resultado = 'REGISTRADO'
                SELECT @Novo = 'CONCLUIDO', @Nova = CASE WHEN @Situacao = 'BAIXA_PEDIDA' THEN '' ELSE 'REGISTRADO' END,
                       @Motivo = N'Registrado no Sicredi pela API.' + CASE WHEN @Hibrido = 1 AND @PixCopiaCola = N'' THEN N' Veio sem o QR Code PIX.' ELSE N'' END;
            ELSE IF @Resultado = 'RECUSADO' AND @Teve = 1
                SELECT @Consultar = 1, @Espera = 2, @Recusa = CASE WHEN @Mensagem = N'' THEN N'Recusado pelo Sicredi.' ELSE @Mensagem END;
            ELSE IF @Resultado = 'RECUSADO' OR @Recusa <> N''
                SELECT @Novo = 'RECUSADO', @Nova = CASE WHEN @Situacao = 'BAIXA_PEDIDA' THEN 'CANCELADO' ELSE 'RECUSADO' END,
                       @Mensagem = CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Mensagem = N'' THEN N'Recusado pelo Sicredi.' ELSE @Mensagem END,
                       @Motivo = LEFT(N'Sicredi: ' + CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Mensagem = N'' THEN N'recusado, sem dizer o motivo.' ELSE @Mensagem END, 400);
            ELSE IF @Situacao = 'BAIXA_PEDIDA'   -- NAO_EXISTE
                SELECT @Novo = 'CANCELADO', @Nova = 'CANCELADO', @Motivo = LEFT(N'O Sicredi não tem este boleto. ' + @MotivoBol, 400);
            ELSE
                SELECT @Consultar = 0;           -- NAO_EXISTE: agora pode mandar de novo
        END;
        ELSE   -- BAIXAR
        BEGIN
            IF @Resultado = 'ACEITO'
                SELECT @Aceite = @Agora, @Consultar = 1, @Espera = 10, @Recusa = N'';
            ELSE IF @Resultado = 'LIQUIDADO'
                SELECT @Novo = 'CONCLUIDO', @Mensagem = N'O boleto foi pago antes da baixa.';
            ELSE IF @Resultado = 'RECUSADO' AND @Recusa = N''
                SELECT @Consultar = 1, @Espera = 2, @Recusa = CASE WHEN @Mensagem = N'' THEN N'Baixa recusada pelo Sicredi.' ELSE @Mensagem END;
            ELSE IF @Resultado = 'EM_CARTEIRA' AND @Aceite >= DATEADD(DAY, -3, @Agora)
                SELECT @Espera = 60, @Mensagem = N'Baixa aceita: falta o Sicredi concluir.';
            ELSE IF @Resultado = 'EM_CARTEIRA' AND @Aceite IS NULL AND @Recusa = N''
                SELECT @Consultar = 0;
            ELSE
                SELECT @Novo = 'ERRO', @Parou = 1,
                       @Mensagem = LEFT(CASE WHEN @Resultado = 'NAO_EXISTE' THEN N'O Sicredi não achou este boleto para baixar.'
                                             WHEN @Recusa <> N'' THEN N'O Sicredi recusou a baixa: ' + @Recusa
                                             WHEN @Resultado = 'RECUSADO' THEN N'O Sicredi recusou a baixa: ' + @Mensagem
                                             ELSE N'O Sicredi aceitou a baixa, mas o boleto continua valendo depois de 3 dias.' END, 400);
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE p
           SET p.STATUS = @Novo, p.CONSULTAR_ANTES = @Consultar, p.TEVE_INCERTO = @Teve, p.RECUSA_BANCO = @Recusa, p.DT_ACEITE = @Aceite,
               p.TENTATIVAS = CASE WHEN @Resultado = 'ACEITO' THEN 0 WHEN @Tipo = 'BAIXAR' AND @Resultado = 'EM_CARTEIRA' AND @Aceite IS NOT NULL THEN 0 ELSE p.TENTATIVAS END,
               p.PROXIMA_TENTATIVA = DATEADD(MINUTE, @Espera, @Agora), p.MENSAGEM = @Mensagem,
               p.DT_CONCLUSAO = CASE WHEN @Novo IN ('CONCLUIDO', 'RECUSADO', 'CANCELADO') THEN @Agora ELSE NULL END, p.DT_ALTERACAO = @Agora, p.USUARIO_ALTERACAO = N'sistema'
        FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido;

        -- boleto encerrado no meio do caminho (ex.: recebido) não volta
        IF @Situacao IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
            UPDATE b
               SET b.SITUACAO        = CASE WHEN @Nova <> '' THEN @Nova ELSE b.SITUACAO END,
                   b.MOTIVO_SITUACAO = CASE WHEN @Nova <> '' THEN @Motivo ELSE b.MOTIVO_SITUACAO END,
                   b.PIX_COPIA_COLA  = CASE WHEN @Tipo = 'REGISTRAR' AND @Novo = 'CONCLUIDO' AND @PixCopiaCola <> N'' THEN @PixCopiaCola ELSE b.PIX_COPIA_COLA END,
                   b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b
            WHERE b.ID_BOLETO = @IdBoleto AND (@Nova <> '' OR (@Tipo = 'REGISTRAR' AND @Novo = 'CONCLUIDO' AND @PixCopiaCola <> N''));
        COMMIT TRANSACTION;

        SET @EtapaAtual = 'Aviso';
        IF @Parou = 1 OR (@Falha = 1 AND @Tentativas = @AvisoCom)
            EXEC COBR.COBR_Api_Pedido_Avisar @IdPedido = @IdPedido, @Parou = @Parou;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Novo AS STATUS,
               (SELECT b.SITUACAO FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto) AS SITUACAO;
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Reenviar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Reenviar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Põe de novo na fila o pedido à API do Sicredi que parou com erro (B7a). Se houve alguma
                tentativa incerta, o sistema consulta o banco antes de mandar.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Reenviar]
    @IdUsuario  INT,
    @IdPedido   BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Reenviar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE p
               SET p.STATUS = 'PENDENTE', p.TENTATIVAS = 0, p.PROXIMA_TENTATIVA = SYSDATETIME(), p.RECUSA_BANCO = N'', p.DT_ACEITE = NULL,
                   p.CONSULTAR_ANTES = CASE WHEN p.TIPO = 'BAIXAR' THEN 1 ELSE p.TEVE_INCERTO END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema')
            FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido AND p.STATUS = 'ERRO';
            IF @@ROWCOUNT = 0 SET @Recusa = N'Este pedido não está parado com erro: não há o que reenviar.';
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Pedido de volta na fila: o sistema tenta de novo em instantes.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdPedido AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível reenviar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdPedido AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o boleto que ainda não foi ao banco (ou de homologação) ou pede
                a baixa do que já foi (B1b). O pedido de baixa entra na próxima remessa
                (B3) ou vai pela API (B7); a parcela só destrava quando o banco confirma.
                Motivo obrigatório. Permissão: CANCELAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SITUACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5c2: recusa o boleto que o banco já informou como pago e que
                        ainda não foi baixado (não há o que cancelar no banco).
    v1.2 (23/12/2026) - B7a: mensagem do canal API (o pedido vai sozinho, sem remessa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Cancelar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Nova       VARCHAR(12)   = '';
    DECLARE @Homologa   BIT;
    DECLARE @Canal      VARCHAR(10);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        BEGIN TRANSACTION;

        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO, @Canal = b.CANAL FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar boletos.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Boleto não encontrado.';
        IF @Recusa = N'' AND @Situacao = 'BAIXA_PEDIDA'
            SET @Recusa = N'A baixa deste boleto já foi pedida: falta o banco confirmar.';
        IF @Recusa = N'' AND @Situacao NOT IN ('EMITIDO', 'ENVIADO', 'REGISTRADO')
            SET @Recusa = N'Este boleto já está encerrado.';
        IF @Recusa = N''
            SELECT @Recusa = N'Este boleto já foi pago e não pode ser cancelado. ' + LEFT(pg.TEXTO, 300) FROM COBR.fn_COBR_Boleto_Pago_Pendente(@IdBoleto) pg;
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Nova = CASE WHEN @Situacao = 'EMITIDO' OR @Homologa = 1 THEN 'CANCELADO' ELSE 'BAIXA_PEDIDA' END;
            UPDATE b SET b.SITUACAO = @Nova, b.MOTIVO_SITUACAO = @Motivo, b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Nova = 'CANCELADO' THEN N'Boleto cancelado.'
                         WHEN @Canal = 'API' THEN N'Pedido de baixa registrado: o sistema envia ao Sicredi e espera a confirmação.'
                         ELSE N'Pedido de baixa registrado: vai ao banco na próxima remessa.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBoleto AS ID, CAST(ISNULL(NULLIF(@Nova, ''), ISNULL(@Situacao, '')) AS VARCHAR(12)) AS SITUACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o boleto. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBoleto AS ID, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Gravar.sql
-- =============================================================================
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

PRINT N'Pacote b7a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
