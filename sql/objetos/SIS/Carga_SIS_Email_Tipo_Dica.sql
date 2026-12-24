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
        ,('CONFERENCIA_DIARIA', N'Conferência diária dos lançamentos',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_CONF_AVISO_GRUPO (fábrica: CONFERENCIA_DIARIA; vazio = não manda).|Quando sai: só quando a conferência das 07:10 acha caso novo; cada caso sai uma vez.|Onde resolver: Financeiro › Conferência diária (FIN-0017).|O que é conferido: parâmetros FIN_CONF_A_PARTIR_DE, FIN_CONF_VENC_ANOS e as regras FIN_CONF_*, na tela Parâmetros.')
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
        ('CONFERENCIA_DIARIA',    'FIN_CONF_AVISO_GRUPO FIN_CONF_A_PARTIR_DE'),
        ('BOLETO_API',            'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_TENTATIVAS_MAX')
     ) v (TIPO, PARAMETROS) ON v.TIPO = d.TIPO
WHERE d.PARAMETROS <> ISNULL(v.PARAMETROS, '');
GO
