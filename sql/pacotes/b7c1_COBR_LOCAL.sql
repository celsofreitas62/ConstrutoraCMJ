/*******************************************************************************
  Pacote      : B7c1 - boleto pela API do Sicredi: corpo do pedido de registro (COBR_Api_Registro_Obter, parametro 214); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7b3 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7c1_Homologacao_Api_Registro.sql, B7a, P50 e P50b2a.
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
    v1.4 (23/12/2026) - B7a: API do Sicredi (COBR_API_*).
    v1.5 (23/12/2026) - B7c1: COBR_API_QRCODE_DIAS.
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
         N'API do Sicredi: por quantos dias depois do vencimento o QR Code PIX do boleto ainda pode ser pago. Vale para os boletos registrados daqui em diante. 0 = o prazo do cadastro no Sicredi.', 1, N'')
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
        ('COBR_API_AVISO_GRUPO', 213),
        ('COBR_API_QRCODE_DIAS', 214)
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
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_QRCODE_DIAS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Registro_Obter.sql
-- =============================================================================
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

PRINT N'Pacote b7c1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
