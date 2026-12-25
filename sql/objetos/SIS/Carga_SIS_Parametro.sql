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
    v3.2 (25/12/2026) - BACKUP_ANEXOS (S): cópia diária dos anexos com o backup.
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
        ('BACKUP_ANEXOS', N'S', 'SN',
         N'Copia todo dia, junto com o backup completo, os arquivos anexados no sistema para a subpasta Anexos da BACKUP_PASTA e da BACKUP_PASTA_EXTERNA. Só acrescenta os novos: nunca apaga nem troca o que já foi copiado.', 'SIS', 1),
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
