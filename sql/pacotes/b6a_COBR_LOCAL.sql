/*******************************************************************************
  Pacote      : B6a - boleto por e-mail: textos em parametros (204 a 208), COBR_Boleto_Email_Listar, fn_COBR_Boleto_Encargos, fn_COBR_Boleto_Saida_Regra, fn_CAD_Pessoa_Emails_Cobranca, SIS_Saida_Gravar v1.3, FIN_Recibo_Emitir v1.2, COBR_Boleto_Emitir v1.3, COBR_Boleto_Impressao_Listar v1.2, COBR_Boleto_Saida_Gravar v1.1; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b5f ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B6a_Homologacao_Boleto_Email.sql, B1b, B2b, B2c, B5a, B5c2, P29a, P29d, P39a, P50, P50b2a e as telas (com o rodar.cmd reaberto).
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
         N'Boleto: instrução impressa quando o convênio da empresa não tem a sua (até 400 letras). A barra | muda de linha. A multa e os juros já saem sozinhos. Vale para os boletos emitidos daqui em diante. Vazio = sem instrução.', 1, N'')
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
        ('COBR_BOLETO_INSTRUCAO', 208)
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
        ('COB-0001', 'BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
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
-- Arquivo: sql/objetos/CAD/CAD.fn_CAD_Pessoa_Emails_Cobranca.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[fn_CAD_Pessoa_Emails_Cobranca]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA de para quem vai o e-mail de cobrança do parceiro (recibo e boleto):
                os contatos ativos marcados "Recebe cobrança"; sem eles, o principal; sem ele, o
                primeiro. EMAILS com "; " entre os endereços; '' = nenhum e-mail válido.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).

  Homologação (LOCAL):
    -- SELECT * FROM CAD.fn_CAD_Pessoa_Emails_Cobranca(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [CAD].[fn_CAD_Pessoa_Emails_Cobranca] (@IdPessoa INT)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(LEFT(ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), c.EMAIL), N'; ') WITHIN GROUP (ORDER BY c.ID_PESSOA_CONTATO), N''), 2000) AS NVARCHAR(2000)) AS EMAILS
    FROM (SELECT pc.ID_PESSOA_CONTATO, LTRIM(RTRIM(pc.VALOR)) AS EMAIL,
                 DENSE_RANK() OVER (ORDER BY CASE WHEN pc.RECEBE_COBRANCA = 1 THEN 0 WHEN pc.PRINCIPAL = 1 THEN 1 ELSE 2 + pc.ID_PESSOA_CONTATO END) AS GRUPO
          FROM CAD.Pessoa_Contato pc
          WHERE pc.ID_PESSOA = @IdPessoa AND pc.ATIVO = 1 AND pc.TIPO = 'EMAIL' AND SIS.fn_SIS_Email_Valido(pc.VALOR) = 1) c
    WHERE c.GRUPO = 1
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Boleto_Encargos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Encargos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA da conta da segunda via (B6, regra 6): quanto o cliente paga pelo boleto
                numa data (@Data NULL = hoje), com os percentuais gravados no boleto. Multa uma
                vez; juros por dia corrido desde o vencimento (mês de 30 dias), como na baixa.
                Vencimento em dia sem expediente bancário pago até o próximo dia útil
                (DT_LIMITE): sem multa nem juros, e VENCIDO = 0. Quem cobra o valor certo é o
                banco, na hora do pagamento: esta conta é para mostrar ao cliente.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Encargos(1, NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Encargos] (@IdBoleto BIGINT, @Data DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT x.ID_BOLETO, x.DT_PAGAMENTO, x.DT_LIMITE, x.VENCIDO, x.DIAS_ATRASO, x.VALOR, c.MULTA, c.JUROS,
           CAST(x.VALOR + c.MULTA + c.JUROS AS DECIMAL(18,2)) AS TOTAL
    FROM (SELECT b.ID_BOLETO, d.DT_PAGAMENTO, l.DT_LIMITE, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC,
                 CAST(CASE WHEN d.DT_PAGAMENTO > l.DT_LIMITE THEN 1 ELSE 0 END AS BIT) AS VENCIDO,
                 CASE WHEN d.DT_PAGAMENTO > l.DT_LIMITE THEN DATEDIFF(DAY, b.DT_VENCIMENTO, d.DT_PAGAMENTO) ELSE 0 END AS DIAS_ATRASO
          FROM COBR.Boleto b
          CROSS APPLY (SELECT ISNULL(@Data, CONVERT(DATE, SYSDATETIME())) AS DT_PAGAMENTO) d
          CROSS APPLY (SELECT SIS.fn_SIS_Dia_Util_Ajustar(b.DT_VENCIMENTO, 'BANCO', 'PROXIMO') AS DT_LIMITE) l
          WHERE b.ID_BOLETO = @IdBoleto) x
    CROSS APPLY (SELECT CAST(CASE WHEN x.VENCIDO = 1 THEN ROUND(x.VALOR * x.MULTA_PERC / 100.0, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                        CAST(CASE WHEN x.VENCIDO = 1 THEN ROUND(x.VALOR * x.JUROS_MES_PERC / 100.0 / 30.0 * x.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS) c
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Boleto_Saida_Regra.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Saida_Regra]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra completa de uma saída do boleto: a da impressão (fn_COBR_Boleto_Impressao) e,
                no e-mail ao cliente (@Acao = ENVIAR), também não sai o que o banco já informou
                como pago e ainda não foi baixado (B6, regra 1). Usada na prévia do e-mail, na
                lista do PDF e no registro da saída. CODIGO vazio = pode.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Saida_Regra] (@IdBoleto BIGINT, @Situacao VARCHAR(12), @Homologacao BIT, @Conferencia BIT, @Acao VARCHAR(20))
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(CASE WHEN r.CODIGO = '' AND pg.TEXTO IS NOT NULL THEN 'PAGO_NO_BANCO' ELSE r.CODIGO END AS VARCHAR(40)) AS CODIGO,
           CAST(CASE WHEN r.CODIGO = '' AND pg.TEXTO IS NOT NULL THEN LEFT(N'Já foi pago: não vai ao cliente. ' + pg.TEXTO, 400) ELSE r.MENSAGEM END AS NVARCHAR(400)) AS MENSAGEM
    FROM COBR.fn_COBR_Boleto_Impressao(@Situacao, @Homologacao, @Conferencia, @Acao) r
    OUTER APPLY (SELECT p.TEXTO FROM COBR.fn_COBR_Boleto_Pago_Pendente(@IdBoleto) p WHERE @Acao = 'ENVIAR') pg
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Saida_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Segundo passo de toda saída do menu "Saídas" (P42, conversa
                P39): registra a saída em SIS.Saida e, no envio por e-mail,
                põe o e-mail na fila com o arquivo anexado (o serviço envia).
                Confere de novo VER e a ação na tela (@Tela = caminho do menu).
                Envio por e-mail (@Acao = ENVIAR):
                  - @Para e @Cc com ";" ou "," entre os endereços; todos têm
                    de ser válidos (recusa e diz qual está errado) e no
                    máximo SAIDA_EMAIL_MAX_DESTINATARIOS ao todo;
                  - @CopiaParaMim = 1 põe o e-mail do usuário em cópia;
                  - @Caminho = arquivo já gravado pela API na pasta dos
                    anexos; nome que o destinatário vê = @Arquivo;
                  - corpo na moldura padrão (fn_SIS_Email_HTML, rodapé
                    externo: o e-mail pode ir para fora da empresa), com a
                    mensagem digitada e quem enviou; conta do parâmetro
                    SAIDA_EMAIL_CONTA;
                  - no ambiente de teste a fila desvia para os endereços de
                    teste (SIS_Email_Enfileirar), como todo e-mail.
                Tudo numa transação: sem e-mail na fila, nada é registrado.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_SAIDA, ID_EMAIL.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
    v1.1 (22/12/2026) - P11: @IdEmpresa (filtro da tela) para os contatos no
                        fim do e-mail.
    v1.2 (22/12/2026) - P29d: @AoCliente = 1 (documento a cliente, ex.: recibo):
                        corpo só com a mensagem e o anexo, sem tela, filtros e
                        quem enviou; @Severidade (cor do título do e-mail);
                        @SomenteConferir = 1 valida permissão e destinatários
                        sem gravar nada (antes de emitir o documento).
    v1.3 (23/12/2026) - B6a: @Mensagem sem o limite de 4000 (vários boletos num e-mail);
                        mudança de linha com <br> (o Outlook ignora pre-line) e quebra
                        do código PIX comprido.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Gravar @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR', @Formato = 'XLSX',
    --      @Titulo = N'Teste', @Filtros = N'', @QtdLinhas = 1, @Arquivo = N'Teste.xlsx', @Tamanho = 1, @Hash = '';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Gravar]
    @IdUsuario     INT,
    @Tela          VARCHAR(200),
    @Acao          VARCHAR(20),
    @Formato       VARCHAR(10),
    @Titulo        NVARCHAR(200),
    @Filtros       NVARCHAR(1000) = N'',
    @QtdLinhas     INT            = 0,
    @Arquivo       NVARCHAR(200)  = N'',
    @Tamanho       BIGINT         = 0,
    @Hash          VARCHAR(64)    = '',
    @Para          NVARCHAR(2000) = N'',
    @Cc            NVARCHAR(2000) = N'',
    @CopiaParaMim  BIT            = 0,
    @Assunto       NVARCHAR(400)  = N'',
    @Mensagem      NVARCHAR(MAX)  = N'',
    @Caminho       NVARCHAR(400)  = N'',
    @IdEmpresa     INT            = NULL,
    @AoCliente     BIT            = 0,
    @Severidade    VARCHAR(10)    = 'INFO',
    @SomenteConferir BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[SIS].[SIS_Saida_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Msg          NVARCHAR(400) = N'';
    DECLARE @IdItem       INT;
    DECLARE @Item         VARCHAR(40);
    DECLARE @TelaNome     NVARCHAR(80)  = N'';
    DECLARE @Codigo       VARCHAR(10)   = '';
    DECLARE @IdSaida      BIGINT;
    DECLARE @IdEmail      BIGINT;
    DECLARE @Max          INT;
    DECLARE @Invalido     NVARCHAR(256);
    DECLARE @Qtd          INT           = 0;
    DECLARE @UsuNome      NVARCHAR(100) = N'';
    DECLARE @UsuEmail     NVARCHAR(200) = N'';
    DECLARE @Login        NVARCHAR(100);
    DECLARE @Corpo        NVARCHAR(MAX);
    DECLARE @Conteudo     NVARCHAR(MAX);
    DECLARE @Anexos       NVARCHAR(MAX);
    DECLARE @Conta        VARCHAR(10);
    DECLARE @Destinos     NVARCHAR(2000) = N'';
    DECLARE @Origem       NVARCHAR(256);

    BEGIN TRY
        SET @Tela         = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));
        SET @Acao         = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Formato      = UPPER(LTRIM(RTRIM(ISNULL(@Formato, ''))));
        SET @Titulo       = LTRIM(RTRIM(ISNULL(@Titulo, N'')));
        SET @Filtros      = LTRIM(RTRIM(ISNULL(@Filtros, N'')));
        SET @QtdLinhas    = ISNULL(@QtdLinhas, 0);
        SET @Arquivo      = LTRIM(RTRIM(ISNULL(@Arquivo, N'')));
        SET @Tamanho      = ISNULL(@Tamanho, 0);
        SET @Hash         = LTRIM(RTRIM(ISNULL(@Hash, '')));
        SET @Para         = LTRIM(RTRIM(ISNULL(@Para, N'')));
        SET @Cc           = LTRIM(RTRIM(ISNULL(@Cc, N'')));
        SET @CopiaParaMim = ISNULL(@CopiaParaMim, 0);
        SET @Assunto      = LTRIM(RTRIM(ISNULL(@Assunto, N'')));
        SET @Mensagem     = LTRIM(RTRIM(ISNULL(@Mensagem, N'')));
        SET @Caminho      = LTRIM(RTRIM(ISNULL(@Caminho, N'')));
        SET @AoCliente    = ISNULL(@AoCliente, 0);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        SELECT TOP (1) @IdItem = i.ID_ITEM, @Item = i.CODIGO, @TelaNome = i.NOME, @Codigo = ISNULL(i.CODIGO_CURTO, '')
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        SELECT @UsuNome = u.NOME, @UsuEmail = LTRIM(RTRIM(u.EMAIL))
        FROM SIS.Usuario u WITH (NOLOCK)
        WHERE u.ID_USUARIO = @IdUsuario;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR') OR @Formato NOT IN ('PDF', 'XLSX')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND @IdItem IS NULL
            SET @Msg = N'Esta tela não tem saídas (impressão, Excel, PDF ou e-mail).';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver esta tela.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, @Acao) = 0
            SET @Msg = CASE @Acao
                           WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir nesta tela.'
                           WHEN 'EXPORTAR' THEN N'Você não tem permissão para exportar (Excel ou PDF) nesta tela.'
                           ELSE N'Você não tem permissão para enviar por e-mail nesta tela.'
                       END;

        IF @Msg <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
            RETURN;
        END;

        IF @Acao = 'ENVIAR'
        BEGIN
            SET @EtapaAtual = 'Destinatários';
            DROP TABLE IF EXISTS #Destino;
            CREATE TABLE #Destino (TIPO CHAR(2) NOT NULL, EMAIL NVARCHAR(256) NOT NULL);

            INSERT INTO #Destino (TIPO, EMAIL)
            SELECT d.TIPO, d.EMAIL
            FROM (SELECT CAST('TO' AS CHAR(2)) AS TIPO, LTRIM(RTRIM(s.value)) AS EMAIL
                  FROM STRING_SPLIT(REPLACE(@Para, N',', N';'), N';') s
                  UNION ALL
                  SELECT 'CC', LTRIM(RTRIM(s.value))
                  FROM STRING_SPLIT(REPLACE(@Cc, N',', N';'), N';') s
                  UNION ALL
                  SELECT 'CC', @UsuEmail WHERE @CopiaParaMim = 1) d
            WHERE d.EMAIL <> N'';

            -- o mesmo endereço uma vez só (fica no "Para" se estiver nos dois)
            ;WITH r AS (SELECT ROW_NUMBER() OVER (PARTITION BY LOWER(EMAIL) ORDER BY TIPO DESC) AS N FROM #Destino)
            DELETE FROM r WHERE N > 1;

            SET @Max = ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_EMAIL_MAX_DESTINATARIOS'), 10);
            SELECT @Qtd = COUNT(*) FROM #Destino;
            SELECT TOP (1) @Invalido = d.EMAIL FROM #Destino d WHERE SIS.fn_SIS_Email_Valido(d.EMAIL) = 0 ORDER BY d.EMAIL;

            IF NOT EXISTS (SELECT 1 FROM #Destino WHERE TIPO = 'TO')
                SET @Msg = N'Informe pelo menos um destinatário no campo "Para".';
            IF @Msg = N'' AND @CopiaParaMim = 1 AND SIS.fn_SIS_Email_Valido(@UsuEmail) = 0
                SET @Msg = N'Seu usuário não tem e-mail cadastrado para receber a cópia. Desmarque "Cópia para mim" ou peça ao administrador para cadastrar o e-mail.';
            IF @Msg = N'' AND @Invalido IS NOT NULL
                SET @Msg = N'O endereço "' + LEFT(@Invalido, 120) + N'" não é um e-mail válido. Corrija e envie de novo.';
            IF @Msg = N'' AND @Qtd > @Max
                SET @Msg = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' destinatários por envio (você colocou ' + CONVERT(NVARCHAR(10), @Qtd) + N').';
            IF @Msg = N'' AND @SomenteConferir = 0 AND (@Caminho = N'' OR @Arquivo = N'')
                SET @Msg = N'O arquivo para anexar não foi gerado.';

            IF @Msg <> N''
            BEGIN
                DROP TABLE IF EXISTS #Destino;
                SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                RETURN;
            END;

            SELECT @Para = STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; ') FROM #Destino d WHERE d.TIPO = 'TO';
            SELECT @Cc   = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; '), N'') FROM #Destino d WHERE d.TIPO = 'CC';
            SET @Destinos = LEFT(N'Para: ' + @Para + CASE WHEN @Cc <> N'' THEN N' | Cc: ' + @Cc ELSE N'' END, 2000);
            DROP TABLE IF EXISTS #Destino;

            IF @SomenteConferir = 1
            BEGIN
                SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Conferido.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                RETURN;
            END;

            SET @EtapaAtual = 'Montar o e-mail';
            IF @Assunto = N'' SET @Assunto = @Titulo;
            IF @Assunto = N'' SET @Assunto = @TelaNome;
            SET @Conteudo =
                  CASE WHEN @Mensagem <> N''
                       THEN N'<p style="word-break:break-word;overflow-wrap:anywhere">' + REPLACE(REPLACE(SIS.fn_SIS_Texto_HTML(@Mensagem), NCHAR(13), N''), NCHAR(10), N'<br>') + N'</p>'
                       ELSE N'' END
                + N'<p>Segue em anexo: <b>' + SIS.fn_SIS_Texto_HTML(@Arquivo) + N'</b>'
                + CASE WHEN @QtdLinhas > 0 AND @AoCliente = 0 THEN N' (' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linha' + CASE WHEN @QtdLinhas = 1 THEN N'' ELSE N's' END + N')' ELSE N'' END
                + N'.</p>'
                + CASE WHEN @Filtros <> N'' AND @AoCliente = 0 THEN N'<p style="color:#666;font-size:13px">' + SIS.fn_SIS_Texto_HTML(@Filtros) + N'</p>' ELSE N'' END
                + CASE WHEN @AoCliente = 1 THEN N'' ELSE
                  N'<p style="color:#666;font-size:13px">Enviado por ' + SIS.fn_SIS_Texto_HTML(ISNULL(@UsuNome, N''))
                + N' pelo sistema, tela ' + SIS.fn_SIS_Texto_HTML(@TelaNome)
                + CASE WHEN @Codigo <> '' THEN N' (' + CONVERT(NVARCHAR(10), @Codigo) + N')' ELSE N'' END + N'.</p>' END;
            SET @Corpo  = SIS.fn_SIS_Email_HTML(@Assunto, @Severidade, @Conteudo, @NomeProc, '', 1);
            SET @Anexos = (SELECT @Caminho AS caminho, @Arquivo AS nome, N'' AS cid FOR JSON PATH);
            SET @Conta  = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SAIDA_EMAIL_CONTA'), N''), N'INTERNA'))));
            SET @Origem = LEFT(@NomeProc + N' ' + CONVERT(NVARCHAR(200), @Tela), 256);
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Conferido.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Login = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        BEGIN TRANSACTION;

            IF @Acao = 'ENVIAR'
            BEGIN
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SAIDA',
                     @Origem = @Origem, @Cc = @Cc, @Conta = @Conta, @Anexos = @Anexos, @IdEmpresa = @IdEmpresa, @IdEmail = @IdEmail OUTPUT;
                IF @IdEmail IS NULL
                BEGIN
                    ROLLBACK TRANSACTION;
                    SELECT CAST(0 AS BIT) AS SUCESSO,
                           CAST(N'Não foi possível colocar o e-mail na fila de envio. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
                           CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                    RETURN;
                END;
            END;

            INSERT INTO SIS.Saida (ID_USUARIO, ID_ITEM, TELA, ACAO, FORMATO, TITULO, FILTROS, QTD_LINHAS, ARQUIVO, TAMANHO, HASH,
                                   DESTINATARIOS, ASSUNTO, ID_EMAIL, USUARIO_CRIACAO)
            VALUES (@IdUsuario, @IdItem, @Tela, @Acao, @Formato, LEFT(@Titulo, 200), LEFT(@Filtros, 1000), @QtdLinhas, LEFT(@Arquivo, 200),
                    @Tamanho, LEFT(@Hash, 64), @Destinos, CASE WHEN @Acao = 'ENVIAR' THEN @Assunto ELSE N'' END, @IdEmail,
                    ISNULL(@Login, N''));
            SET @IdSaida = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Acao = 'ENVIAR' THEN N'E-mail colocado na fila de envio.' ELSE N'Saída registrada.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdSaida AS ID_SAIDA, @IdEmail AS ID_EMAIL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Destino;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível concluir a saída. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Recibo_Emitir.sql
-- =============================================================================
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
    v1.2 (23/12/2026) - B6a: EMAIL_PARA pela fn_CAD_Pessoa_Emails_Cobranca, a mesma
                        do boleto (resultado igual).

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
                SELECT @MailPara = m.EMAILS FROM CAD.fn_CAD_Pessoa_Emails_Cobranca(@IdPessoa) m;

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

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Emitir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite boletos Sicredi de uma ou várias parcelas a receber (B1b, desenho
                aprovado pelo Celso em 22/12/2026). @Parcelas: JSON com os números das
                parcelas, ex.: [101,102].
                @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                Na gravação saem todas as que estão em ordem, de uma vez (tudo ou
                nada); as outras ficam de fora com o motivo.
                Valor = saldo em aberto da parcela. O convênio é o da empresa do
                lançamento (o da conta prevista da parcela tem preferência).
                RECUSA: conta a pagar, cancelada, na lixeira, previsão, só contábil, sem
                saldo, vencida, sem cliente, boleto ativo na parcela, empresa sem
                convênio ligado ou sem CNPJ e endereço, cadastro do cliente irregular
                (P10; CPF/CNPJ, CEP, endereço, cidade e UF são sempre exigidos, porque o
                Sicredi recusa sem eles).
                AVISO (sai só com o código em @AvisosConfirmados): REAJUSTE_PENDENTE =
                falta aplicar o índice que vale para o mês do vencimento (com boleto
                ativo a parcela fica fora do reajuste).
                Permissão: INCLUIR em COBR_BOLETO.
                Devolve uma linha por parcela, com SUCESSO_GERAL e MENSAGEM_GERAL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5a: RECUSA BOLETO_NO_SITE (parcela com a marca "Boleto feito no
                        site do Sicredi"), para o cliente não receber dois boletos.
    v1.2 (23/12/2026) - B5c2: @QtdPrevia e @TotalPrevia (o que a pessoa viu na prévia): se
                        mudou, recusa tudo. NULL não compara; a API sempre manda.
    v1.3 (23/12/2026) - B6a: convênio sem instrução própria usa a do parâmetro
                        COBR_BOLETO_INSTRUCAO (fica gravada no boleto).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Emitir @IdUsuario = 2, @Parcelas = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Emitir]
    @IdUsuario         INT,
    @Parcelas          NVARCHAR(MAX),
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @SomenteConferir   BIT            = 1,
    @QtdPrevia         INT            = NULL,
    @TotalPrevia       DECIMAL(18,2)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Emitir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Ano        SMALLINT      = YEAR(SYSDATETIME());
    DECLARE @MesesApos  INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
    DECLARE @Multa      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0);
    DECLARE @Juros      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0);
    DECLARE @Instrucao  NVARCHAR(400) = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_BOLETO_INSTRUCAO'), N''))), 400);
    DECLARE @Qtd        INT;

    CREATE TABLE #B (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, ID_EMPRESA INT NULL, ID_PESSOA INT NULL, ID_CONVENIO INT NULL,
                     PARCELA SMALLINT NULL, QTD_PARCELAS SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     REFERENTE NVARCHAR(200) NULL, CLIENTE NVARCHAR(150) NULL, SITUACAO VARCHAR(8) NOT NULL DEFAULT ('OK'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), NOSSO_NUMERO CHAR(9) NULL, ID_BOLETO BIGINT NULL);
    CREATE TABLE #N (ID_CONVENIO INT NOT NULL PRIMARY KEY, BYTE_GERACAO TINYINT NOT NULL, QTD INT NOT NULL, ANTERIOR INT NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @SomenteConferir   = ISNULL(@SomenteConferir, 1);
        SET @AvisosConfirmados = UPPER(ISNULL(@AvisosConfirmados, N''));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Msg = N'Você não tem permissão para emitir boletos.';
        IF @Msg = N'' AND ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Msg = N'Escolha pelo menos uma parcela.';

        IF @Msg = N''
        BEGIN
            INSERT INTO #B (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Msg = N'Escolha pelo menos uma parcela.';
        END;

        IF @Msg = N''
        BEGIN
            BEGIN TRANSACTION;   -- trava as parcelas: dois cliques não geram dois boletos

            SET @EtapaAtual = 'Montar os boletos';
            UPDATE b
               SET b.ID_LANCAMENTO = l.ID_LANCAMENTO, b.ID_EMPRESA = l.ID_EMPRESA, b.ID_PESSOA = l.ID_PESSOA, b.PARCELA = p.NUMERO, b.QTD_PARCELAS = p.QTD_PARCELAS,
                   b.DT_VENCIMENTO = p.DT_VENCIMENTO, b.VALOR = p.SALDO, b.DOCUMENTO = l.DOCUMENTO, b.CLIENTE = pe.NOME, b.ID_CONVENIO = v.ID_CONVENIO,
                   b.REFERENTE = LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.SITUACAO = CASE WHEN r.CODIGO <> '' THEN 'RECUSA' ELSE 'OK' END, b.CODIGO = r.CODIGO, b.MENSAGEM = r.MENSAGEM
            FROM #B b
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l     ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e        ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT  JOIN CAD.Pessoa pe        ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT  JOIN CAD.Plano_Conta pc   ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            OUTER APPLY (SELECT TOP (1) x.ID_CONVENIO
                         FROM COBR.Convenio x INNER JOIN BANCO.Conta c ON c.ID_CONTA = x.ID_CONTA
                         WHERE c.ID_EMPRESA = l.ID_EMPRESA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND x.SITUACAO <> 'DESLIGADO'
                         ORDER BY CASE WHEN x.ID_CONTA = p.ID_CONTA_PREVISTA THEN 0 ELSE 1 END, x.ID_CONVENIO) v
            OUTER APPLY (SELECT TOP (1) a.NOSSO_NUMERO_TEXTO FROM COBR.Boleto a WHERE a.ID_PARCELA = p.ID_PARCELA AND a.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY a.ID_BOLETO DESC) ja
            LEFT JOIN COBR.Boleto_Site st ON st.ID_PARCELA = p.ID_PARCELA AND st.ATIVO = 1
            OUTER APPLY CAD.fn_CAD_Pessoa_Pendencia_Cobranca(l.ID_PESSOA) ap
            OUTER APPLY CAD.fn_CAD_Documento_Checar(pe.CPF_CNPJ) dp
            OUTER APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) de
            CROSS APPLY (SELECT CAST(CASE WHEN l.TIPO <> 'R' THEN 'A_PAGAR'
                                          WHEN l.SITUACAO = 'CANCELADO' OR p.SITUACAO = 'CANCELADA' OR l.DT_EXCLUSAO IS NOT NULL THEN 'CANCELADA'
                                          WHEN l.PREVISAO = 1 THEN 'PREVISAO'
                                          WHEN l.INTEGRACAO = 'SO_CONTABIL' THEN 'SO_CONTABIL'
                                          WHEN ja.NOSSO_NUMERO_TEXTO IS NOT NULL THEN 'JA_TEM_BOLETO'
                                          WHEN st.ID_BOLETO_SITE IS NOT NULL THEN 'BOLETO_NO_SITE'
                                          WHEN p.SALDO <= 0 THEN 'SEM_SALDO'
                                          WHEN p.SALDO > 99999999.99 THEN 'VALOR_ALTO'
                                          WHEN p.DT_VENCIMENTO < @Hoje THEN 'VENCIDA'
                                          WHEN v.ID_CONVENIO IS NULL THEN 'SEM_CONVENIO'
                                          WHEN de.VALIDO = 0 OR LEN(e.CNPJ) <> 14 OR e.LOGRADOURO = N'' OR e.CIDADE = N'' OR LEN(e.UF) <> 2 THEN 'EMPRESA_INCOMPLETA'
                                          WHEN l.ID_PESSOA IS NULL THEN 'SEM_CLIENTE'
                                          WHEN ap.APTO = 0 THEN 'CADASTRO_IRREGULAR'
                                          WHEN dp.VALIDO = 0 OR LEN(pe.CEP) <> 8 OR pe.LOGRADOURO = N'' OR pe.CIDADE = N'' OR LEN(pe.UF) <> 2 THEN 'CADASTRO_MINIMO'
                                          ELSE '' END AS VARCHAR(40)) AS CODIGO) k
            CROSS APPLY (SELECT k.CODIGO, CAST(CASE k.CODIGO
                                    WHEN 'A_PAGAR'            THEN N'Boleto é só para contas a receber.'
                                    WHEN 'CANCELADA'          THEN N'A parcela ou o lançamento está cancelado ou na lixeira.'
                                    WHEN 'PREVISAO'           THEN N'O lançamento é uma previsão: tire a marca de previsão antes.'
                                    WHEN 'SO_CONTABIL'        THEN N'Lançamento só contábil não gera boleto.'
                                    WHEN 'JA_TEM_BOLETO'      THEN N'A parcela já tem o boleto ' + ja.NOSSO_NUMERO_TEXTO + N'.'
                                    WHEN 'BOLETO_NO_SITE'     THEN N'A parcela já tem boleto feito no site do Sicredi' + CASE WHEN st.NOSSO_NUMERO <> '' THEN N' (' + st.NOSSO_NUMERO + N')' ELSE N'' END
                                                                   + N'. Para emitir pelo SisCMJ, cancele o do site e tire a marca na ficha do lançamento (Boleto do site).'
                                    WHEN 'SEM_SALDO'          THEN N'A parcela não tem saldo em aberto.'
                                    WHEN 'VALOR_ALTO'         THEN N'O valor passa do limite do boleto (R$ 99.999.999,99).'
                                    WHEN 'VENCIDA'            THEN N'A parcela já venceu: o banco não registra boleto com vencimento passado.'
                                    WHEN 'SEM_CONVENIO'       THEN N'A empresa não tem convênio de cobrança ligado (Cobrança › Convênios de cobrança).'
                                    WHEN 'EMPRESA_INCOMPLETA' THEN N'Preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).'
                                    WHEN 'SEM_CLIENTE'        THEN N'O lançamento está sem o cliente.'
                                    WHEN 'CADASTRO_IRREGULAR' THEN N'Cadastro do cliente irregular para boleto: ' + ISNULL(ap.PENDENCIA, N'') + N'.'
                                    WHEN 'CADASTRO_MINIMO'    THEN N'O Sicredi exige CPF/CNPJ válido, CEP, endereço, cidade e UF do cliente.'
                                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM) r;

            UPDATE #B SET SITUACAO = 'RECUSA', CODIGO = 'NAO_ENCONTRADA', MENSAGEM = N'Parcela não encontrada.' WHERE ID_LANCAMENTO IS NULL;

            -- reajuste que vale para o mês do vencimento ainda não aplicado (com boleto ativo a parcela fica fora do reajuste)
            UPDATE b
               SET b.SITUACAO = CASE WHEN EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = N'REAJUSTE_PENDENTE') THEN 'OK' ELSE 'AVISO' END,
                   b.CODIGO = 'REAJUSTE_PENDENTE',
                   b.MENSAGEM = N'Falta aplicar o ' + ix.CODIGO + N' de ' + RIGHT(CONVERT(NVARCHAR(10), m.MES, 103), 7)
                              + N', que vale para este vencimento. Com o boleto emitido, a parcela fica fora do reajuste.'
            FROM #B b
            INNER JOIN FIN.Parcela_Reajuste pr ON pr.ID_PARCELA = b.ID_PARCELA AND pr.SOFRE_REAJUSTE = 1
            INNER JOIN CAD.Indice ix           ON ix.ID_INDICE = pr.ID_INDICE
            CROSS APPLY (SELECT DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(b.DT_VENCIMENTO), MONTH(b.DT_VENCIMENTO), 1)) AS MES) m
            WHERE b.SITUACAO = 'OK'
              AND ISNULL(pr.ULTIMO_MES_INDICE, '19000101') < m.MES
              AND ISNULL(pr.MES_BASE, '19000101') < m.MES
              AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste rj WHERE rj.ID_INDICE = pr.ID_INDICE AND rj.SITUACAO = 'APLICADO' AND rj.MES_INDICE >= m.MES
                                AND (rj.ID_EMPRESA IS NULL OR rj.ID_EMPRESA = b.ID_EMPRESA));

            SET @Qtd = (SELECT COUNT(*) FROM #B WHERE SITUACAO = 'OK');

            IF @SomenteConferir = 0
               AND (@QtdPrevia <> @Qtd OR @TotalPrevia <> (SELECT ISNULL(SUM(b.VALOR), 0) FROM #B b WHERE b.SITUACAO = 'OK'))
                SET @Msg = N'As parcelas mudaram depois da conferência. Nada foi emitido: confira de novo.';

            IF @SomenteConferir = 0 AND @Qtd > 0 AND @Msg = N''
            BEGIN
                SET @EtapaAtual = 'Nosso número';
                INSERT INTO #N (ID_CONVENIO, BYTE_GERACAO, QTD)
                SELECT v.ID_CONVENIO, CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END, COUNT(*)
                FROM #B b INNER JOIN COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) ON v.ID_CONVENIO = b.ID_CONVENIO
                WHERE b.SITUACAO = 'OK'
                GROUP BY v.ID_CONVENIO, v.CANAL, v.BYTE_API, v.BYTE_CNAB;

                -- o convênio está travado: ninguém mais numera nele até o fim desta gravação
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
                SELECT n.ID_CONVENIO, @Ano, n.BYTE_GERACAO, 0, @Usuario
                FROM #N n
                WHERE NOT EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) WHERE x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO);

                UPDATE n SET n.ANTERIOR = x.ULTIMO_NUMERO
                FROM #N n INNER JOIN COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                IF EXISTS (SELECT 1 FROM #N WHERE ANTERIOR + QTD > 99999)
                    SET @Msg = N'O nosso número deste ano acabou neste byte: troque o byte de geração no convênio.';
                ELSE
                BEGIN
                    UPDATE x SET x.ULTIMO_NUMERO = n.ANTERIOR + n.QTD, x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                    FROM COBR.Nosso_Numero x INNER JOIN #N n ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                    UPDATE b SET b.NOSSO_NUMERO = COBR.fn_COBR_Nosso_Numero(v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Ano, n.BYTE_GERACAO, n.ANTERIOR + o.SEQ)
                    FROM #B b
                    INNER JOIN (SELECT y.ID_PARCELA, ROW_NUMBER() OVER (PARTITION BY y.ID_CONVENIO ORDER BY y.DT_VENCIMENTO, y.ID_PARCELA) AS SEQ FROM #B y WHERE y.SITUACAO = 'OK') o ON o.ID_PARCELA = b.ID_PARCELA
                    INNER JOIN #N n            ON n.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO;

                    SET @EtapaAtual = 'Gravação';
                    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE,
                                             DT_EMISSAO, DT_VENCIMENTO, VALOR, MULTA_PERC, JUROS_MES_PERC, ESPECIE, ACEITE, HIBRIDO, INSTRUCAO, COOPERATIVA, POSTO, BENEFICIARIO,
                                             BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
                                             PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL, USUARIO_CRIACAO)
                    SELECT b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, v.CANAL, CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, b.NOSSO_NUMERO,
                           ISNULL(b.DOCUMENTO, N''), b.PARCELA, b.QTD_PARCELAS, ISNULL(b.REFERENTE, N''), @Hoje, b.DT_VENCIMENTO, b.VALOR,
                           ISNULL(v.MULTA_PERC, @Multa), ISNULL(v.JUROS_MES_PERC, @Juros), v.ESPECIE, v.ACEITE, v.HIBRIDO, ISNULL(NULLIF(LTRIM(RTRIM(v.INSTRUCAO)), N''), @Instrucao), v.COOPERATIVA, v.POSTO, v.BENEFICIARIO,
                           e.RAZAO_SOCIAL, e.CNPJ,
                           LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END + N' - ' + e.CIDADE + N'/' + e.UF, 400),
                           pe.NOME, pe.CPF_CNPJ,
                           LEFT(pe.LOGRADOURO + CASE WHEN pe.NUMERO <> N'' THEN N', ' + pe.NUMERO ELSE N'' END + CASE WHEN pe.COMPLEMENTO <> N'' THEN N', ' + pe.COMPLEMENTO ELSE N'' END, 250),
                           pe.BAIRRO, pe.CEP, pe.CIDADE, pe.UF, c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, @Usuario
                    FROM #B b
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = b.ID_EMPRESA
                    INNER JOIN CAD.Pessoa pe   ON pe.ID_PESSOA = b.ID_PESSOA
                    CROSS APPLY COBR.fn_COBR_Boleto_Codigo(b.NOSSO_NUMERO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, b.VALOR, b.DT_VENCIMENTO) c
                    WHERE b.SITUACAO = 'OK'
                    ORDER BY b.ID_CONVENIO, b.NOSSO_NUMERO;

                    IF @@ROWCOUNT <> @Qtd
                        THROW 50001, N'Quantidade de boletos gravados diferente da conferida.', 1;

                    UPDATE b SET b.ID_BOLETO = x.ID_BOLETO, b.SITUACAO = 'EMITIDO'
                    FROM #B b INNER JOIN COBR.Boleto x ON x.ID_CONVENIO = b.ID_CONVENIO AND x.NOSSO_NUMERO = b.NOSSO_NUMERO;

                    INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                    SELECT N'COBR.Boleto', b.ID_BOLETO, b.CODIGO, 'AVISO', b.MENSAGEM, N'', b.ID_PARCELA, @IdUsuario, @Usuario
                    FROM #B b WHERE b.SITUACAO = 'EMITIDO' AND b.CODIGO <> '';
                END;
            END;
            COMMIT TRANSACTION;

            IF @Msg = N''
                SELECT @Sucesso = CASE WHEN @Qtd > 0 THEN 1 ELSE 0 END,
                       @Msg = CASE WHEN @Qtd = 0 THEN N'Nenhum boleto pode ser emitido: veja o motivo de cada parcela.'
                                   WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) prontos para emitir.'
                                   ELSE CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) emitido(s).' END
                            + CASE WHEN @Qtd > 0 AND EXISTS (SELECT 1 FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))
                                   THEN N' ' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))) + N' de fora: veja o motivo.' ELSE N'' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Msg = N'Não foi possível emitir os boletos. Nada foi gravado; o erro foi registrado para análise.';
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('ERRO' AS VARCHAR(8)) AS SITUACAO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST('' AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL;
        RETURN;
    END CATCH;

    IF NOT EXISTS (SELECT 1 FROM #B) INSERT INTO #B (ID_PARCELA, SITUACAO) VALUES (0, 'RECUSA');
    SELECT NULLIF(b.ID_PARCELA, 0) AS ID_PARCELA, b.ID_BOLETO, b.SITUACAO, b.CODIGO, b.MENSAGEM, ISNULL(b.CLIENTE, N'') AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, b.DT_VENCIMENTO, b.VALOR,
           ISNULL(x.NOSSO_NUMERO_TEXTO, '') AS NOSSO_NUMERO, CAST(ISNULL(x.LINHA_DIGITAVEL, '') AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL
    FROM #B b LEFT JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO
    ORDER BY CASE b.SITUACAO WHEN 'RECUSA' THEN 0 WHEN 'AVISO' THEN 1 ELSE 2 END, b.CLIENTE, b.DT_VENCIMENTO, b.ID_PARCELA;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Impressao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Primeiro passo do PDF dos boletos (B2c): diz quais podem sair e devolve os dados
                do desenho. Nada é gravado. @Boletos: JSON com os números, ex.: [1,2]; a ordem da
                lista é a das páginas; repetido conta uma vez.
                @Acao: IMPRIMIR, EXPORTAR (baixar o PDF) ou ENVIAR (e-mail ao cliente).
                @Conferencia = 1: aceita também o que o banco ainda não confirmou e o de
                homologação, que saem com tarja. Regra: fn_COBR_Boleto_Saida_Regra.
                Permissão: VER e a ação em COBR_BOLETO. Limite por PDF: COBR_BOLETO_PDF_MAX.
                Devolve uma linha por boleto, com SUCESSO_GERAL e MENSAGEM_GERAL; CODIGO vazio =
                sai; AVISO = sai, mas convém olhar (vencido, híbrido sem o código PIX);
                VIA_CONFERENCIA = a página leva tarja. Pedido recusado: uma linha só.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B5c2: AVISO também no boleto que o banco já informou como pago e
                        que ainda não foi baixado.
    v1.2 (23/12/2026) - B6a: com ENVIAR, o já pago no banco não sai (fn_COBR_Boleto_Saida_Regra).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = 2, @Boletos = N'[1]', @Conferencia = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Impressao_Listar]
    @IdUsuario    INT,
    @Boletos      NVARCHAR(MAX),
    @Acao         VARCHAR(20) = 'IMPRIMIR',
    @Conferencia  BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Impressao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Max        INT;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Pode       INT           = 0;

    DROP TABLE IF EXISTS #I;
    CREATE TABLE #I (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ORDEM INT NOT NULL, CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @Acao        = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Conferencia = ISNULL(@Conferencia, 0);
        SET @Max         = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', @Acao) = 0
            SET @Msg = CASE @Acao WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir boletos.'
                                  WHEN 'EXPORTAR' THEN N'Você não tem permissão para baixar boletos em PDF.'
                                  ELSE N'Você não tem permissão para enviar boletos por e-mail.' END;

        IF @Msg = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
        BEGIN
            INSERT INTO #I (ID_BOLETO, ORDEM)
            SELECT TRY_CONVERT(BIGINT, j.[value]), MIN(TRY_CONVERT(INT, j.[key]))
            FROM OPENJSON(@Boletos) j
            WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL AND TRY_CONVERT(INT, j.[key]) IS NOT NULL
            GROUP BY TRY_CONVERT(BIGINT, j.[value]);
            SET @Qtd = @@ROWCOUNT;
        END;
        IF @Msg = N'' AND @Qtd = 0
            SET @Msg = N'Escolha pelo menos um boleto.';
        IF @Msg = N'' AND @Max > 0 AND @Qtd > @Max
            SET @Msg = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por PDF (você escolheu ' + CONVERT(NVARCHAR(10), @Qtd) + N').';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Regras';
            UPDATE i SET i.CODIGO = r.CODIGO, i.MENSAGEM = r.MENSAGEM
            FROM #I i
            LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r;
            SELECT @Pode = COUNT(*) FROM #I WHERE CODIGO = '';
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' AND @Pode > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO_GERAL,
               CAST(CASE WHEN @Msg <> N'' THEN @Msg
                         WHEN @Pode = 0 AND @Qtd = 1 THEN i.MENSAGEM
                         WHEN @Pode = 0 THEN N'Nenhum dos boletos escolhidos pode sair: veja o motivo de cada um.'
                         ELSE CONVERT(NVARCHAR(10), @Pode) + CASE WHEN @Pode = 1 THEN N' boleto pronto.' ELSE N' boletos prontos.' END
                              + CASE WHEN @Qtd > @Pode THEN N' ' + CONVERT(NVARCHAR(10), @Qtd - @Pode) + N' de fora: veja o motivo.' ELSE N'' END
                    END AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               i.ID_BOLETO, i.CODIGO, i.MENSAGEM,
               CAST(CASE WHEN i.CODIGO <> '' THEN N''
                         WHEN pg.TEXTO IS NOT NULL THEN LEFT(N'Já foi pago: não mande ao cliente. ' + pg.TEXTO, 400)
                         ELSE CASE WHEN b.DT_VENCIMENTO < @Hoje THEN N'Vencido em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N'. ' ELSE N'' END
                              + CASE WHEN b.REGISTRADO = 1 AND b.HOMOLOGACAO = 0 AND b.HIBRIDO = 1 AND b.PIX_COPIA_COLA = N'' THEN N'Sai sem o QR Code PIX: o banco não devolveu o código.' ELSE N'' END
                    END AS NVARCHAR(400)) AS AVISO,
               CAST(CASE WHEN b.HOMOLOGACAO = 1 OR b.REGISTRADO = 0 THEN 1 ELSE 0 END AS BIT) AS VIA_CONFERENCIA,
               b.ID_EMPRESA, b.ID_PESSOA, b.HOMOLOGACAO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS,
               b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE,
               b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ,
               b.BENEFICIARIO_ENDERECO, b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE,
               b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE
        FROM (SELECT 1 AS X) u
        LEFT JOIN #I i ON @Msg = N''
        LEFT JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = i.ID_BOLETO
        OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(i.ID_BOLETO) pg
        ORDER BY i.ORDEM, i.ID_BOLETO;
        DROP TABLE IF EXISTS #I;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #I;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Saida_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Saida_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último passo do PDF dos boletos (B2c): liga os boletos à saída que a
                SIS_Saida_Gravar acabou de registrar (@IdSaida, do mesmo usuário e da tela
                Boletos). Confere de novo a regra: se um boleto mudou de situação enquanto o PDF
                era montado (pago, cancelado), recusa e a API não entrega o arquivo.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B6a: no e-mail, recusa também o já pago no banco (fn_COBR_Boleto_Saida_Regra).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Saida_Gravar]
    @IdUsuario    INT,
    @IdSaida      BIGINT,
    @Boletos      NVARCHAR(MAX),
    @Conferencia  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Saida_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Acao       VARCHAR(20);
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Qtd        INT           = 0;
    DECLARE @Linhas     INT           = 0;
    DECLARE @Pedido TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SELECT @Acao = s.ACAO
        FROM SIS.Saida s INNER JOIN SIS.Item i ON i.ID_ITEM = s.ID_ITEM
        WHERE s.ID_SAIDA = @IdSaida AND s.ID_USUARIO = @IdUsuario AND i.CODIGO = 'COBR_BOLETO';

        IF ISJSON(ISNULL(@Boletos, N'')) = 1
            INSERT INTO @Pedido (ID_BOLETO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Boletos) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        SELECT @Qtd = COUNT(*) FROM @Pedido;

        IF @Acao IS NULL
            SET @Recusa = N'Saída não encontrada.';
        IF @Recusa = N'' AND @Qtd = 0
            SET @Recusa = N'Escolha pelo menos um boleto.';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;
            INSERT INTO COBR.Boleto_Saida (ID_BOLETO, ID_SAIDA, CONFERENCIA, SITUACAO, USUARIO_CRIACAO)
            SELECT b.ID_BOLETO, @IdSaida, CASE WHEN b.HOMOLOGACAO = 1 OR b.SITUACAO <> 'REGISTRADO' THEN 1 ELSE 0 END, b.SITUACAO, @Usuario
            FROM @Pedido p
            INNER JOIN COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) ON b.ID_BOLETO = p.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r
            WHERE r.CODIGO = '';
            SET @Linhas = @@ROWCOUNT;

            IF @Linhas <> @Qtd
            BEGIN
                SET @Recusa = N'A situação de um dos boletos mudou agora mesmo: confira de novo antes de ' + CASE WHEN @Acao = 'ENVIAR' THEN N'enviar.' ELSE N'imprimir.' END;
                DELETE FROM COBR.Boleto_Saida WHERE ID_SAIDA = @IdSaida AND ID_BOLETO IN (SELECT p.ID_BOLETO FROM @Pedido p);
            END;
            COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Saída registrada.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(CASE WHEN @Recusa = N'' THEN @Linhas ELSE 0 END AS INT) AS QTD;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível registrar a saída dos boletos. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Email_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Email_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Prévia do e-mail dos boletos ao cliente (B6a, desenho aprovado pelo Celso em
                23/12/2026): UM e-mail por cliente e empresa, com todos os boletos dele. Nada é
                gravado nem enviado. @Boletos: JSON com os números, ex.: [1,2].
                Só entra o que o cliente pode pagar (fn_COBR_Boleto_Saida_Regra). Para quem:
                CAD.fn_CAD_Pessoa_Emails_Cobranca. Permissão: VER e ENVIAR em COBR_BOLETO.
                Textos: parâmetros COBR_EMAIL_ASSUNTO e COBR_EMAIL_TEXTO; quando TODOS os boletos
                do e-mail estão vencidos, os COBR_EMAIL_VENCIDO_*. Misturado usa o texto normal,
                e o vencido sai marcado na linha do vencimento.
                {VENCIMENTO}: uma data; duas "X e Y"; mais "X a Y". {VALOR}: a soma.
                Devolve uma linha por cliente e empresa, com SUCESSO_GERAL e MENSAGEM_GERAL.
                CODIGO: '' = pronto; NENHUM = nenhum boleto pode ir; ACIMA_DO_LIMITE
                (COBR_BOLETO_PDF_MAX); SEM_EMAIL = cliente sem e-mail (assunto e texto vêm
                prontos, para quem quiser digitar o endereço). BOLETOS: JSON dos que vão, na
                ordem do vencimento; FORA: JSON dos que ficam, com o motivo. Pedido recusado:
                uma linha só.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = 2, @Boletos = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Email_Listar]
    @IdUsuario  INT,
    @Boletos    NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128)  = N'[COBR].[COBR_Boleto_Email_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)   = 'Validação';
    DECLARE @Msg          NVARCHAR(400)  = N'';
    DECLARE @LF           NCHAR(1)       = NCHAR(10);
    DECLARE @Separa       NCHAR(2)       = NCHAR(10) + NCHAR(10);
    DECLARE @Max          INT;
    DECLARE @Clientes     INT            = 0;
    DECLARE @Prontos      INT            = 0;
    DECLARE @Assunto      NVARCHAR(4000);
    DECLARE @Texto        NVARCHAR(4000);
    DECLARE @VencAssunto  NVARCHAR(4000);
    DECLARE @VencTexto    NVARCHAR(4000);

    DROP TABLE IF EXISTS #B;
    DROP TABLE IF EXISTS #G;
    CREATE TABLE #B (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NOT NULL DEFAULT (0), ID_PESSOA INT NOT NULL DEFAULT (0), NOSSO_NUMERO VARCHAR(11) NOT NULL DEFAULT (''),
                     DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NOT NULL DEFAULT (0), VENCIDO BIT NOT NULL DEFAULT (0), CODIGO VARCHAR(40) NOT NULL DEFAULT ('NAO_ENCONTRADO'),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N'Boleto não encontrado.'), BLOCO NVARCHAR(MAX) NOT NULL DEFAULT (N''));
    CREATE TABLE #G (ID_EMPRESA INT NOT NULL, ID_PESSOA INT NOT NULL, EMPRESA NVARCHAR(150) NOT NULL DEFAULT (N''), CLIENTE NVARCHAR(150) NOT NULL DEFAULT (N''),
                     CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), QTD INT NOT NULL, QTD_FORA INT NOT NULL, QTD_VENCIDOS INT NOT NULL,
                     TOTAL DECIMAL(18,2) NOT NULL, VENCIMENTO NVARCHAR(40) NOT NULL DEFAULT (N''), PARA NVARCHAR(2000) NOT NULL DEFAULT (N''), PRIMARY KEY (ID_EMPRESA, ID_PESSOA));

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Msg = N'Você não tem permissão para enviar boletos por e-mail.';
        IF @Msg = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
            INSERT INTO #B (ID_BOLETO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Boletos) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        IF @Msg = N'' AND NOT EXISTS (SELECT 1 FROM #B)
            SET @Msg = N'Escolha pelo menos um boleto.';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Regras';
            SET @Max = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);

            UPDATE t
               SET t.ID_EMPRESA = b.ID_EMPRESA, t.ID_PESSOA = b.ID_PESSOA, t.NOSSO_NUMERO = b.NOSSO_NUMERO_TEXTO, t.DT_VENCIMENTO = b.DT_VENCIMENTO, t.VALOR = b.VALOR,
                   t.VENCIDO = e.VENCIDO, t.CODIGO = r.CODIGO, t.MENSAGEM = r.MENSAGEM,
                   t.BLOCO = N'Referente: ' + CASE WHEN b.REFERENTE <> N'' THEN b.REFERENTE + CASE WHEN b.QTD_PARCELAS > 1 THEN N' - parcela ' ELSE N'' END ELSE N'parcela ' END
                             + CASE WHEN b.QTD_PARCELAS > 1 OR b.REFERENTE = N'' THEN CONVERT(NVARCHAR(6), b.PARCELA) + N'/' + CONVERT(NVARCHAR(6), b.QTD_PARCELAS) ELSE N'' END
                             + @LF + N'Valor: ' + SIS.fn_SIS_Formatar_Moeda(b.VALOR)
                             + @LF + N'Vencimento: ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + CASE WHEN e.VENCIDO = 1 THEN N' (vencido)' ELSE N'' END
                             + @LF + N'Linha digitável: ' + b.LINHA_DIGITAVEL_TEXTO
                             + CASE WHEN b.PIX_COPIA_COLA <> N'' THEN @LF + N'PIX copia e cola: ' + b.PIX_COPIA_COLA ELSE N'' END
            FROM #B t
            INNER JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = t.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) e
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, 0, 'ENVIAR') r;

            SET @EtapaAtual = 'Um e-mail por cliente';
            INSERT INTO #G (ID_EMPRESA, ID_PESSOA, QTD, QTD_FORA, QTD_VENCIDOS, TOTAL)
            SELECT t.ID_EMPRESA, t.ID_PESSOA, SUM(CASE WHEN t.CODIGO = '' THEN 1 ELSE 0 END), SUM(CASE WHEN t.CODIGO <> '' THEN 1 ELSE 0 END),
                   SUM(CASE WHEN t.CODIGO = '' AND t.VENCIDO = 1 THEN 1 ELSE 0 END), SUM(CASE WHEN t.CODIGO = '' THEN t.VALOR ELSE 0 END)
            FROM #B t
            GROUP BY t.ID_EMPRESA, t.ID_PESSOA;

            -- a empresa sai com a razão social: é o beneficiário que o banco mostra ao cliente
            UPDATE g SET g.EMPRESA = e.RAZAO_SOCIAL, g.CLIENTE = p.NOME, g.PARA = m.EMAILS
            FROM #G g
            INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = g.ID_EMPRESA
            INNER JOIN CAD.Pessoa p  ON p.ID_PESSOA  = g.ID_PESSOA
            CROSS APPLY CAD.fn_CAD_Pessoa_Emails_Cobranca(g.ID_PESSOA) m;

            UPDATE g SET g.VENCIMENTO = CONVERT(NVARCHAR(10), d.DE, 103) + CASE d.DATAS WHEN 1 THEN N'' WHEN 2 THEN N' e ' + CONVERT(NVARCHAR(10), d.ATE, 103) ELSE N' a ' + CONVERT(NVARCHAR(10), d.ATE, 103) END
            FROM #G g
            INNER JOIN (SELECT t.ID_EMPRESA, t.ID_PESSOA, MIN(t.DT_VENCIMENTO) AS DE, MAX(t.DT_VENCIMENTO) AS ATE, COUNT(DISTINCT t.DT_VENCIMENTO) AS DATAS
                        FROM #B t WHERE t.CODIGO = '' GROUP BY t.ID_EMPRESA, t.ID_PESSOA) d ON d.ID_EMPRESA = g.ID_EMPRESA AND d.ID_PESSOA = g.ID_PESSOA;

            UPDATE g SET g.CODIGO = k.CODIGO,
                         g.MENSAGEM = CASE k.CODIGO WHEN 'NENHUM'          THEN CASE WHEN g.QTD_FORA = 1 THEN (SELECT MAX(t.MENSAGEM) FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA)
                                                                                     ELSE N'Nenhum dos boletos deste cliente pode ir: veja o motivo de cada um.' END
                                                    WHEN 'ACIMA_DO_LIMITE' THEN N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por e-mail (este cliente tem ' + CONVERT(NVARCHAR(10), g.QTD) + N').'
                                                    WHEN 'SEM_EMAIL'       THEN N'Cliente sem e-mail válido no cadastro.'
                                                    ELSE N'' END
            FROM #G g
            CROSS APPLY (SELECT CASE WHEN g.QTD = 0 THEN 'NENHUM' WHEN @Max > 0 AND g.QTD > @Max THEN 'ACIMA_DO_LIMITE' WHEN g.PARA = N'' THEN 'SEM_EMAIL' ELSE '' END AS CODIGO) k;

            SELECT @Clientes = COUNT(*), @Prontos = SUM(CASE WHEN g.CODIGO = '' THEN 1 ELSE 0 END) FROM #G g;

            SET @EtapaAtual = 'Textos';
            SET @Assunto     = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_ASSUNTO')));
            SET @Texto       = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_TEXTO')));
            SET @VencAssunto = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_VENCIDO_ASSUNTO')));
            SET @VencTexto   = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_VENCIDO_TEXTO')));
            IF @Assunto = N''     SET @Assunto     = N'Boleto - {EMPRESA}';
            IF @VencAssunto = N'' SET @VencAssunto = @Assunto;
            IF @VencTexto = N''   SET @VencTexto   = @Texto;
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' AND @Prontos > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO_GERAL,
               CAST(CASE WHEN @Msg <> N'' THEN @Msg
                         WHEN @Prontos = 0 AND @Clientes = 1 THEN g.MENSAGEM
                         WHEN @Prontos = 0 THEN N'Nenhum e-mail pode sair: veja o motivo de cada cliente.'
                         ELSE CONVERT(NVARCHAR(10), @Prontos) + CASE WHEN @Prontos = 1 THEN N' e-mail pronto.' ELSE N' e-mails prontos.' END
                              + CASE WHEN @Clientes > @Prontos THEN N' ' + CONVERT(NVARCHAR(10), @Clientes - @Prontos) + CASE WHEN @Clientes - @Prontos = 1 THEN N' cliente de fora: veja o motivo.' ELSE N' clientes de fora: veja o motivo.' END ELSE N'' END
                    END AS NVARCHAR(400))                                          AS MENSAGEM_GERAL,
               g.ID_EMPRESA, g.EMPRESA, g.ID_PESSOA, g.CLIENTE, g.CODIGO, g.MENSAGEM, g.QTD, g.QTD_FORA, g.QTD_VENCIDOS, g.TOTAL,
               CAST(ISNULL((SELECT t.ID_BOLETO AS id, t.NOSSO_NUMERO AS nossoNumero, t.DT_VENCIMENTO AS vencimento, t.VALOR AS valor, t.VENCIDO AS vencido
                            FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO = ''
                            ORDER BY t.DT_VENCIMENTO, t.ID_BOLETO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS BOLETOS,
               CAST(ISNULL((SELECT t.ID_BOLETO AS id, t.NOSSO_NUMERO AS nossoNumero, t.CODIGO AS codigo, t.MENSAGEM AS mensagem
                            FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO <> ''
                            ORDER BY t.ID_BOLETO FOR JSON PATH), N'[]') AS NVARCHAR(MAX))     AS FORA,
               g.PARA                                                               AS EMAIL_PARA,
               CAST(CASE WHEN g.QTD = 0 THEN N'' ELSE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(m.ASSUNTO, N'{BOLETOS}', N''), N'|', N' '), N'{VALOR}', v.VALOR), N'{VENCIMENTO}', g.VENCIMENTO),
                         N'{EMPRESA}', g.EMPRESA), N'{CLIENTE}', g.CLIENTE), 200) END AS NVARCHAR(400)) AS EMAIL_ASSUNTO,
               CAST(CASE WHEN g.QTD = 0 THEN N'' ELSE REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(CONVERT(NVARCHAR(MAX), m.TEXTO), N'|', @LF), N'{VALOR}', v.VALOR), N'{VENCIMENTO}', g.VENCIMENTO),
                         N'{EMPRESA}', g.EMPRESA), N'{CLIENTE}', g.CLIENTE), N'{BOLETOS}', ISNULL(bl.BLOCOS, N'')) END AS NVARCHAR(MAX)) AS EMAIL_TEXTO
        FROM (SELECT 1 AS X) u
        LEFT JOIN #G g ON @Msg = N''
        OUTER APPLY (SELECT CASE WHEN g.QTD > 0 AND g.QTD_VENCIDOS = g.QTD THEN @VencAssunto ELSE @Assunto END AS ASSUNTO,
                            CASE WHEN g.QTD > 0 AND g.QTD_VENCIDOS = g.QTD THEN @VencTexto   ELSE @Texto   END AS TEXTO) m
        OUTER APPLY (SELECT SIS.fn_SIS_Formatar_Moeda(g.TOTAL) AS VALOR) v
        OUTER APPLY (SELECT STRING_AGG(t.BLOCO, @Separa) WITHIN GROUP (ORDER BY t.DT_VENCIMENTO, t.ID_BOLETO) AS BLOCOS
                     FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO = '') bl
        ORDER BY CASE WHEN g.CODIGO = '' THEN 1 ELSE 0 END, g.CLIENTE, g.EMPRESA, g.ID_PESSOA;

        DROP TABLE IF EXISTS #B;
        DROP TABLE IF EXISTS #G;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B;
            DROP TABLE IF EXISTS #G;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote b6a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
