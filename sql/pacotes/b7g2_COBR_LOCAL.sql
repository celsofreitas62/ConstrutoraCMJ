/*******************************************************************************
  Pacote      : B7g2 - boleto vencido sem PIX (vw_COBR_Boleto_Documento v1.1, _Impressao_Listar v1.4, _Email_Listar v1.2, COBR_Api_Registro_Obter v1.1); parametro 214 aposentado e 219 novo; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p52b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B6c_Homologacao_Segunda_Via.sql, B2b, B2c, B6a, B6b, B7c1, P50, P50b2a e as telas (com o rodar.cmd reaberto).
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
    v1.6 (24/12/2026) - B7e: COBR_API_PAGOS_*.
    v1.7 (24/12/2026) - B7g2: sai COBR_API_QRCODE_DIAS (nº 214, aposentado: o PIX só vale até o
                        vencimento); COBR_BOLETO_INSTRUCAO fala do código de barras depois do
                        vencimento (quem não mudou o texto recebe o novo).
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
         N'E-mail do boleto ao cliente: mensagem. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS} (de cada boleto: referente, valor, vencimento, linha digitável e, até o vencimento, o PIX).', 1, N''),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', N'Boleto vencido em {VENCIMENTO} - {EMPRESA}', 'TEXTO',
         N'E-mail do boleto vencido: assunto, quando todos os boletos do e-mail estão vencidos. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO} e {VALOR}. Vazio = o assunto do boleto a vencer.', 1, N''),
        ('COBR_EMAIL_VENCIDO_TEXTO', N'Olá, {CLIENTE}.||Ainda não identificamos este pagamento:||{BOLETOS}||O boleto em anexo continua valendo. O banco soma a multa e os juros na hora do pagamento.|Se já pagou, desconsidere este e-mail.', 'TEXTO',
         N'E-mail do boleto vencido: mensagem, quando todos os boletos do e-mail estão vencidos. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS}. Vazio = a mensagem do boleto a vencer.', 1, N''),
        ('COBR_BOLETO_INSTRUCAO', N'Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto, só pelo código de barras: o banco calcula a multa e os juros.', 'TEXTO',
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

-- B7g2: texto novo da instrução, só para quem ainda usa o de fábrica (antes de trocar o VALOR_PADRAO).
UPDATE p
   SET p.VALOR = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.CHAVE = 'COBR_BOLETO_INSTRUCAO' AND p.VALOR = p.VALOR_PADRAO AND p.VALOR <> c.VALOR;

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- B7g2: parâmetro aposentado (o número 214 continua reservado na Carga_SIS_Parametro_Numero).
IF EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = 'COBR_API_QRCODE_DIAS')
BEGIN
    DELETE t FROM SIS.Tela_Parametro t INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO WHERE p.CHAVE = 'COBR_API_QRCODE_DIAS';
    DELETE FROM SIS.Parametro WHERE CHAVE = 'COBR_API_QRCODE_DIAS';
END;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
    v2.7 (05/12/2026) - P01 (feriados e dias úteis): CALENDARIO_ANO_INICIAL,
                        CALENDARIO_ANOS_FRENTE e CALENDARIO_SABADO_EMPRESA;
                        P01b: CALENDARIO_AVISO_ANOS e CALENDARIO_AVISO_GRUPO.
    v2.8 (07/12/2026) - P02f6a (backup na CMJ): BACKUP_NUVEM_SUBPASTA (subpasta por
                        período na BACKUP_PASTA_EXTERNA, padrão AAAA_MM) e
                        BACKUP_NUVEM_LOGS (copia também os logs, padrão N: o
                        completo das 23h basta para voltar; decisão do Celso);
                        retenção com a empresa: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER
                        e BACKUP_NUVEM_LOGS editáveis pelo administrador;
                        BACKUP_NUVEM_MANTER com padrão 31 (o último mês), conta
                        todas as subpastas (só metadados nos bancos já
                        instalados; o valor nunca é mexido).
    v2.9 (13/12/2026) - P39a (P42, menu "Saídas"): SAIDA_PDF_MAX_LINHAS,
                        SAIDA_EMAIL_MAX_DESTINATARIOS e SAIDA_EMAIL_CONTA.
    v3.0 (19/12/2026) - Versão 3.5: SAUDE_DIARIA_GRUPO (SISTEMA_AVISO) e
                        SAUDE_DIARIA_SEM_NOVIDADE (S) do resumo diário.
    v3.1 (24/12/2026) - B7g4: ROTINA_HISTORICO_DIAS (90, decisão do Celso).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.', 'SIS', 1),
        ('BACKUP_NUVEM_MANTER', N'31', 'INTEIRO',
         N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', 'SIS', 1),
        ('BACKUP_NUVEM_SUBPASTA', N'AAAA_MM', 'TEXTO',
         N'Subpasta criada pelo sistema dentro da BACKUP_PASTA_EXTERNA para separar os backups por período: AAAA = ano, MM = mês, DD = dia (ex.: AAAA_MM = 2027_01). Vazio = tudo direto na pasta, sem subpasta.', 'SIS', 0),
        ('BACKUP_NUVEM_LOGS', N'N', 'SN',
         N'Copia também os backups do log (de hora em hora) para a BACKUP_PASTA_EXTERNA, na subpasta do período, para dar para restaurar até a última hora a partir da cópia da nuvem. N (padrão) = só o completo diário, que sozinho já volta o banco como estava naquele horário.', 'SIS', 1),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0),
        ('CALENDARIO_ANO_INICIAL', N'2000', 'INTEIRO',
         N'Calendário de dias úteis: primeiro ano guardado pronto (datas antes dele são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_ANOS_FRENTE', N'15', 'INTEIRO',
         N'Calendário de dias úteis: quantos anos depois do atual ficam guardados prontos (datas depois são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_SABADO_EMPRESA', N'N', 'SN',
         N'S = a empresa tem expediente no sábado (calendário EMPRESA). N = sábado não é dia útil. O calendário BANCO nunca considera o sábado útil.', 'SIS', 1),
        ('CALENDARIO_AVISO_ANOS', N'5', 'INTEIRO',
         N'Calendário de dias úteis: avisa por e-mail (rotina mensal) e na tela de Feriados quando o calendário pronto tiver menos que estes anos à frente. 0 = não avisa.', 'SIS', 1),
        ('CALENDARIO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do calendário de dias úteis (falha da rotina ou calendário curto).', 'SIS', 1),
        ('SAIDA_PDF_MAX_LINHAS', N'3000', 'INTEIRO',
         N'Menu Saídas: máximo de linhas num PDF ou numa impressão. Acima disso o sistema pede para usar o Excel ou filtrar mais (PDF muito grande demora e ninguém lê).', 'SIS', 1),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', N'10', 'INTEIRO',
         N'Menu Saídas: máximo de destinatários (Para + Cópia) num envio por e-mail.', 'SIS', 1),
        ('SAIDA_EMAIL_CONTA', N'INTERNA', 'TEXTO',
         N'Menu Saídas: conta de e-mail que envia os arquivos (INTERNA ou EXTERNA, as contas da configuração do e-mail).', 'SIS', 0),
        ('SAUDE_DIARIA_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Resumo diário do sistema (rotina SAUDE_DIARIA, 07:30): grupo de e-mail que recebe (erros, rotinas, e-mails com erro e conciliação pendente).', 'SIS', 1),
        ('SAUDE_DIARIA_SEM_NOVIDADE', N'S', 'SN',
         N'Resumo diário do sistema: S = manda todo dia, mesmo sem erro ("tudo certo"); N = só quando houver erro.', 'SIS', 1),
        ('ROTINA_HISTORICO_DIAS', N'90', 'INTEIRO',
         N'Dias que o histórico das execuções das rotinas automáticas é guardado (mínimo 7). A limpeza é feita pela rotina LOG_LIMPEZA.', 'SIS', 1)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
GO

-- v2.8: nos bancos já instalados, retenção do backup fica com a empresa (editável pelo administrador)
-- e o padrão da nuvem passa a 31 (o último mês). O VALOR nunca é mexido (regra 39): só metadados.
UPDATE SIS.Parametro
   SET EDITAVEL_ADMIN = 1
 WHERE CHAVE IN ('BACKUP_DIAS_MANTER', 'BACKUP_NUVEM_MANTER', 'BACKUP_NUVEM_LOGS')
   AND EDITAVEL_ADMIN = 0;
UPDATE SIS.Parametro
   SET DESCRICAO = N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', VALOR_PADRAO = N'31'
 WHERE CHAVE = 'BACKUP_NUVEM_MANTER'
   AND (VALOR_PADRAO <> N'31' OR DESCRICAO <> N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.');
UPDATE SIS.Parametro
   SET DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.'
 WHERE CHAVE = 'BACKUP_DIAS_MANTER'
   AND DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.';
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
    v2.4 (24/12/2026) - B7g: 214 aposentado; 219 (ROTINA_HISTORICO_DIAS).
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
        ('COBR_API_QRCODE_DIAS', 214),   -- aposentado em 24/12/2026 (B7g2), nunca chegou à CMJ
        ('COBR_API_PAGOS_MINUTOS', 215),
        ('COBR_API_PAGOS_INICIO', 216),
        ('COBR_API_PAGOS_FIM', 217),
        ('COBR_API_PAGOS_DIAS', 218),
        ('ROTINA_HISTORICO_DIAS', 219)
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
    v1.15 (24/12/2026) - P52a: SIS-0005 (Rotinas automáticas).
    v1.16 (24/12/2026) - B7g: COB-0001 sem COBR_API_QRCODE_DIAS; SIS-0005 com
                         ROTINA_HISTORICO_DIAS e LOG_PASSO_DIAS_RETENCAO.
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
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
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
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO LOG_PASSO_DIAS_RETENCAO ROTINA_HISTORICO_DIAS SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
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
-- Arquivo: sql/objetos/COBR/COBR.vw_COBR_Boleto_Documento.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[vw_COBR_Boleto_Documento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : O boleto como a ficha e o PDF precisam (textos prontos, encargos em reais,
                REGISTRADO e aviso contra golpe). Fonte única da COBR_Boleto_Obter (um) e da
                COBR_Boleto_Impressao_Listar (vários).
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (24/12/2026) - B7g2: depois do vencimento, PIX_COPIA_COLA sai vazio. O Sicredi (PJ Tech,
                        24/12/2026) só aceita o PIX do boleto até o vencimento; depois, só o
                        código de barras. É a regra ÚNICA: a janela, o PDF e o e-mail leem daqui.
                        O código que o banco devolveu continua em COBR.Boleto.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [COBR].[vw_COBR_Boleto_Documento]
AS
SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO, b.MOTIVO_SITUACAO,
       b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR,
       b.MULTA_PERC, b.JUROS_MES_PERC, CAST(ROUND(b.VALOR * b.MULTA_PERC / 100, 2) AS DECIMAL(18,2)) AS MULTA_VALOR,
       CAST(ROUND(b.VALOR * b.JUROS_MES_PERC / 100 / 30, 2) AS DECIMAL(18,2)) AS JUROS_DIA_VALOR,
       b.ESPECIE, b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME,
       CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0) AS VARCHAR(20)) AS BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
       b.PAGADOR_NOME, CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.PAGADOR_CPF_CNPJ, 0) AS VARCHAR(20)) AS PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO,
       b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL,
       CAST(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(b.LINHA_DIGITAVEL, 34, 0, ' '), 33, 0, ' '), 27, 0, '.'), 22, 0, ' '), 16, 0, '.'), 11, 0, ' '), 6, 0, '.') AS VARCHAR(54)) AS LINHA_DIGITAVEL_TEXTO,
       CAST(CASE WHEN b.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN N'' ELSE b.PIX_COPIA_COLA END AS NVARCHAR(500)) AS PIX_COPIA_COLA,
       CAST(CASE WHEN b.SITUACAO IN ('REGISTRADO', 'BAIXA_PEDIDA', 'LIQUIDADO', 'BAIXADO') THEN 1 ELSE 0 END AS BIT) AS REGISTRADO,
       CAST(LEFT(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_BOLETO_AVISO_GOLPE'), N''))), N'{BENEFICIARIO}', b.BENEFICIARIO_NOME),
                         N'{CNPJ}', SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0)), 2000) AS NVARCHAR(2000)) AS AVISO_GOLPE
FROM COBR.Boleto b;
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
    v1.3 (23/12/2026) - B6c: @DataPagamento (NULL = hoje) e a segunda via do vencido, no fim das
                        colunas (SEGUNDA_VIA_*; NULL = não há) e no AVISO.
    v1.4 (24/12/2026) - B7g2: o vencido sai sem o PIX (vw_COBR_Boleto_Documento), e o AVISO diz por quê.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = 2, @Boletos = N'[1]', @Conferencia = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Impressao_Listar]
    @IdUsuario      INT,
    @Boletos        NVARCHAR(MAX),
    @Acao           VARCHAR(20) = 'IMPRIMIR',
    @Conferencia    BIT         = 0,
    @DataPagamento  DATE        = NULL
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
        IF @Msg = N''
            SET @Msg = COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento);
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
                              + CASE WHEN b.REGISTRADO = 1 AND b.HOMOLOGACAO = 0 AND b.HIBRIDO = 1 AND b.PIX_COPIA_COLA = N''
                                     THEN CASE WHEN b.DT_VENCIMENTO < @Hoje THEN N'Sai sem o QR Code PIX, que só vale até o vencimento: o cliente paga pelo código de barras. '
                                               ELSE N'Sai sem o QR Code PIX: o banco não devolveu o código. ' END
                                     ELSE N'' END
                              + CASE WHEN sv.TOTAL IS NOT NULL THEN N'O PDF mostra o valor para pagar em ' + CONVERT(NVARCHAR(10), sv.DT_PAGAMENTO, 103) + N': ' + SIS.fn_SIS_Formatar_Moeda(sv.TOTAL) + N'.' ELSE N'' END
                    END AS NVARCHAR(400)) AS AVISO,
               CAST(CASE WHEN b.HOMOLOGACAO = 1 OR b.REGISTRADO = 0 THEN 1 ELSE 0 END AS BIT) AS VIA_CONFERENCIA,
               b.ID_EMPRESA, b.ID_PESSOA, b.HOMOLOGACAO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS,
               b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE,
               b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ,
               b.BENEFICIARIO_ENDERECO, b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE,
               b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE,
               sv.DT_PAGAMENTO AS SEGUNDA_VIA_DATA, sv.MULTA AS SEGUNDA_VIA_MULTA, sv.JUROS AS SEGUNDA_VIA_JUROS, sv.TOTAL AS SEGUNDA_VIA_TOTAL
        FROM (SELECT 1 AS X) u
        LEFT JOIN #I i ON @Msg = N''
        LEFT JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = i.ID_BOLETO
        OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(i.ID_BOLETO) pg
        OUTER APPLY COBR.fn_COBR_Boleto_Segunda_Via(i.ID_BOLETO, @DataPagamento) sv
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
    v1.1 (23/12/2026) - B6c: @DataPagamento (NULL = hoje); o vencido leva a linha "Valor para pagar
                        em" no texto, e pagarEm e pagar no JSON BOLETOS (fn_COBR_Boleto_Segunda_Via).
    v1.2 (24/12/2026) - B7g2: o vencido vai sem o PIX copia e cola (vw_COBR_Boleto_Documento) e o que
                        tinha PIX diz para pagar pela linha digitável.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = 2, @Boletos = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Email_Listar]
    @IdUsuario      INT,
    @Boletos        NVARCHAR(MAX),
    @DataPagamento  DATE = NULL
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
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N'Boleto não encontrado.'), BLOCO NVARCHAR(MAX) NOT NULL DEFAULT (N''),
                     DT_PAGAMENTO DATE NULL, PAGAR DECIMAL(18,2) NULL);
    CREATE TABLE #G (ID_EMPRESA INT NOT NULL, ID_PESSOA INT NOT NULL, EMPRESA NVARCHAR(150) NOT NULL DEFAULT (N''), CLIENTE NVARCHAR(150) NOT NULL DEFAULT (N''),
                     CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), QTD INT NOT NULL, QTD_FORA INT NOT NULL, QTD_VENCIDOS INT NOT NULL,
                     TOTAL DECIMAL(18,2) NOT NULL, VENCIMENTO NVARCHAR(40) NOT NULL DEFAULT (N''), PARA NVARCHAR(2000) NOT NULL DEFAULT (N''), PRIMARY KEY (ID_EMPRESA, ID_PESSOA));

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Msg = N'Você não tem permissão para enviar boletos por e-mail.';
        IF @Msg = N''
            SET @Msg = COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento);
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
                   t.VENCIDO = e.VENCIDO, t.CODIGO = r.CODIGO, t.MENSAGEM = r.MENSAGEM, t.DT_PAGAMENTO = sv.DT_PAGAMENTO, t.PAGAR = sv.TOTAL,
                   t.BLOCO = N'Referente: ' + CASE WHEN b.REFERENTE <> N'' THEN b.REFERENTE + CASE WHEN b.QTD_PARCELAS > 1 THEN N' - parcela ' ELSE N'' END ELSE N'parcela ' END
                             + CASE WHEN b.QTD_PARCELAS > 1 OR b.REFERENTE = N'' THEN CONVERT(NVARCHAR(6), b.PARCELA) + N'/' + CONVERT(NVARCHAR(6), b.QTD_PARCELAS) ELSE N'' END
                             + @LF + N'Valor: ' + SIS.fn_SIS_Formatar_Moeda(b.VALOR)
                             + @LF + N'Vencimento: ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + CASE WHEN e.VENCIDO = 1 THEN N' (vencido)' ELSE N'' END
                             + CASE WHEN sv.TOTAL IS NULL THEN N''
                                    ELSE @LF + N'Valor para pagar em ' + CONVERT(NVARCHAR(10), sv.DT_PAGAMENTO, 103) + N': ' + SIS.fn_SIS_Formatar_Moeda(sv.TOTAL)
                                         + CASE WHEN sv.MULTA > 0 AND sv.JUROS > 0 THEN N' (com multa de ' + SIS.fn_SIS_Formatar_Moeda(sv.MULTA) + N' e juros de ' + SIS.fn_SIS_Formatar_Moeda(sv.JUROS) + N')'
                                                WHEN sv.MULTA > 0 THEN N' (com multa de ' + SIS.fn_SIS_Formatar_Moeda(sv.MULTA) + N')'
                                                WHEN sv.JUROS > 0 THEN N' (com juros de ' + SIS.fn_SIS_Formatar_Moeda(sv.JUROS) + N')'
                                                ELSE N'' END END
                             + @LF + N'Linha digitável: ' + b.LINHA_DIGITAVEL_TEXTO
                             + CASE WHEN b.PIX_COPIA_COLA <> N'' THEN @LF + N'PIX copia e cola: ' + b.PIX_COPIA_COLA
                                    WHEN b.HIBRIDO = 1 AND b.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN @LF + N'O PIX deste boleto só valia até o vencimento: pague pela linha digitável.'
                                    ELSE N'' END
            FROM #B t
            INNER JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = t.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) e
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, 0, 'ENVIAR') r
            OUTER APPLY COBR.fn_COBR_Boleto_Segunda_Via(b.ID_BOLETO, @DataPagamento) sv;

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
               CAST(ISNULL((SELECT t.ID_BOLETO AS id, t.NOSSO_NUMERO AS nossoNumero, t.DT_VENCIMENTO AS vencimento, t.VALOR AS valor, t.VENCIDO AS vencido, t.DT_PAGAMENTO AS pagarEm, t.PAGAR AS pagar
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
                - validadeAposVencimento não vai: o Sicredi só aceita o PIX até o vencimento (B7g2).
                Devolve 1 linha. CODIGO: vazio = pode enviar CORPO; NAO_VALE = o pedido não está mais
                esperando este envio (não fazer nada); RECUSA = o boleto não tem como ser registrado,
                com o motivo em MENSAGEM (gravar como RECUSADO, sem falar com o banco).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7c1).
    v1.1 (24/12/2026) - B7g2: sem validadeAposVencimento (parâmetro nº 214 aposentado).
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

PRINT N'Pacote b7g2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
