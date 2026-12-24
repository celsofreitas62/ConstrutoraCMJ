/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Rotinas automáticas da base SIS. Só insere o que falta
                (regra 39): agenda já mudada pela tela não é desfeita.
                Cada etapa seguinte acrescenta aqui as rotinas do seu módulo
                (ex.: avisos de vencimento, retorno do banco), com a
                procedure sem parâmetros que a rotina chama.
                A próxima execução é calculada na inclusão.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d): limpeza do log passo a passo e
                        liberação de e-mails presos.
    v1.1 (22/11/2026) - Etapa 04b (P20): LIXEIRA_LIMPEZA (limpeza e aviso da
                        lixeira, todo dia às 06:40).
    v1.2 (05/12/2026) - P01b: CALENDARIO_ESTENDER (todo dia 1º às 05:20: estende
                        o calendário de dias úteis e avisa se ficar curto).
    v1.3 (06/12/2026) - P02e1: OCORRENCIA_GERAR (todo dia às 05:40: geração
                        automática das ocorrências mensais; só age com
                        FIN_OCORRENCIA_AUTO_ATIVA = S).
    v1.4 (06/12/2026) - P33b2: LIVRO_ENTREGA_CONFERIR (todo dia às 06:15:
                        avisa se alguma entrega do livro caixa contábil ficou
                        desatualizada).
    v1.5 (19/12/2026) - Versão 3.5: SAUDE_DIARIA (todo dia às 07:30: resumo
                        diário por e-mail de erros, rotinas, e-mails e
                        conciliação pendente).
    v1.6 (22/12/2026) - P37 e P38: DOCUMENTO_AVISO (todo dia às 07:20).
    v1.7 (23/12/2026) - B4c: BOLETO_CREDITO_BAIXAR (todo dia às 05:50).
    v1.8 (24/12/2026) - P52a: AVISO_PARAMETRO (quem recebe o e-mail de cada
                        rotina). Rotina nova que manda e-mail entra também na
                        lista do fim. A do backup fica na Carga_SIS_Backup.
    v1.9 (24/12/2026) - B7g4: LOG_LIMPEZA apaga também o histórico das
                        execuções (nome e descrição, também nos bancos já
                        instalados).
    v2.0 (24/12/2026) - P25a: CONFERENCIA_DIARIA (todo dia às 07:10).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.DESCRICAO, v.PROCEDIMENTO, m.ID_MODULO, v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES,
       v.LIMITE, 1, SIS.fn_SIS_Rotina_Proxima(v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES, SYSDATETIME()), N'instalacao'
FROM (VALUES
        (CAST('LOG_LIMPEZA' AS VARCHAR(40)), CAST(N'Limpeza do log e do histórico das rotinas' AS NVARCHAR(80)),
         CAST(N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO e o histórico das execuções mais antigo que o ROTINA_HISTORICO_DIAS. O log de erros não é apagado.' AS NVARCHAR(400)),
         CAST(N'SIS.SIS_Log_Limpar_Processar' AS NVARCHAR(256)), CAST('SIS' AS VARCHAR(10)), CAST('DIARIA' AS VARCHAR(10)),
         CAST(0 AS INT), CAST('03:10' AS TIME(0)), CAST('' AS VARCHAR(20)), CAST(0 AS TINYINT), CAST(60 AS INT)),
        ('EMAIL_PRESOS', N'Liberar e-mails presos',
         N'Devolve para a fila os e-mails que ficaram "processando" (o serviço parou no meio do envio), conforme o parâmetro EMAIL_MINUTOS_PRESO.',
         N'SIS.SIS_Email_Presos_Liberar', 'SIS', 'MINUTOS', 10, '00:00', '', 0, 10),
        ('LIXEIRA_LIMPEZA', N'Lixeira: limpeza e aviso',
         N'Apaga de vez o que passou do prazo da lixeira (LIXEIRA_DIAS_GUARDA ou o prazo da tela) e avisa por e-mail o que será apagado nos próximos LIXEIRA_AVISO_DIAS dia(s).',
         N'SIS.SIS_Lixeira_Processar', 'SIS', 'DIARIA', 0, '06:40', '', 0, 30),
        ('CALENDARIO_ESTENDER', N'Calendário: estender',
         N'Refaz o calendário de dias úteis (anda sozinho um ano a cada virada de ano) e avisa por e-mail (CALENDARIO_AVISO_GRUPO) se falhar ou se ficar com menos de CALENDARIO_AVISO_ANOS anos à frente.',
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10),
        ('OCORRENCIA_GERAR', N'Ocorrências mensais: gerar',
         N'Lança sozinha as ocorrências mensais marcadas "geração automática" (FIN_OCORRENCIA_AUTO_DIAS_ANTES dias antes da virada, FIN_OCORRENCIA_AUTO_MESES_FRENTE mês à frente) e avisa por e-mail (FIN_OCORRENCIA_AUTO_GRUPO). Só age com FIN_OCORRENCIA_AUTO_ATIVA = S.',
         N'FIN.FIN_Ocorrencia_Automatica_Processar', 'FIN', 'DIARIA', 0, '05:40', '', 0, 30),
        ('LIVRO_ENTREGA_CONFERIR', N'Livro caixa: conferir entregas',
         N'Confere se alguma entrega do livro caixa contábil dos últimos FIN_LIVRO_CONFERIR_MESES meses ficou desatualizada (lançamento alterado depois de entregue) e avisa por e-mail (FIN_LIVRO_AVISO_GRUPO), uma vez por entrega.',
         N'FIN.FIN_Livro_Entrega_Conferir_Processar', 'FIN', 'DIARIA', 0, '06:15', '', 0, 30),
        ('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Manda por e-mail (SAUDE_DIARIA_GRUPO) o resumo das últimas 24 horas: erros registrados, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.',
         N'SIS.SIS_Saude_Diaria_Processar', 'SIS', 'DIARIA', 0, '07:30', '', 0, 10),
        ('DOCUMENTO_AVISO', N'Documentos: notas que faltam e anexos a vencer',
         N'Avisa por e-mail (FIN_DOCS_AVISO_GRUPO) as contas a pagar perto de vencer sem nota fiscal (FIN_PEND_SEM_NF_DIAS) e os documentos anexados com a validade vencida ou perto de vencer (FIN_DOCS_VALIDADE_DIAS). Só manda quando há algo.',
         N'FIN.FIN_Documento_Aviso_Processar', 'FIN', 'DIARIA', 0, '07:20', '', 0, 10),
        ('BOLETO_CREDITO_BAIXAR', N'Boletos: baixar os pagos na data do crédito',
         N'Baixa no contas a receber os boletos pagos que já vieram no retorno do banco e esperavam a data do crédito. O que não puder ser baixado continua pendente no retorno, com o motivo.',
         N'COBR.COBR_Retorno_Credito_Processar', 'COBR', 'DIARIA', 0, '05:50', '', 0, 10),
        ('CONFERENCIA_DIARIA', N'Conferência diária dos lançamentos',
         N'Procura erros nos lançamentos (data futura, repetidos, sem movimento, totais que não batem), guarda os casos na tela Conferência diária (FIN-0017) e manda por e-mail (FIN_CONF_AVISO_GRUPO) só os novos. Não corrige nada.',
         N'FIN.FIN_Conferencia_Processar', 'FIN', 'DIARIA', 0, '07:10', '', 0, 10)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
GO

/* B7g4: a limpeza passou a apagar também o histórico das execuções. */
UPDATE SIS.Rotina
   SET NOME              = N'Limpeza do log e do histórico das rotinas',
       DESCRICAO         = N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO e o histórico das execuções mais antigo que o ROTINA_HISTORICO_DIAS. O log de erros não é apagado.',
       DT_ALTERACAO      = SYSDATETIME(),
       USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'LOG_LIMPEZA'
  AND NOME = N'Limpeza do log passo a passo';
GO

/* Quem recebe o e-mail de cada rotina (P52a). Aqui a carga é a dona: acerta também as linhas que já existem. */
UPDATE r
   SET r.AVISO_PARAMETRO   = v.PARAMETRO,
       r.DT_ALTERACAO      = SYSDATETIME(),
       r.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Rotina r
INNER JOIN (VALUES
        (CAST('LIXEIRA_LIMPEZA' AS VARCHAR(40)), CAST('LIXEIRA_AVISO_GRUPO' AS VARCHAR(60))),
        ('CALENDARIO_ESTENDER',    'CALENDARIO_AVISO_GRUPO'),
        ('OCORRENCIA_GERAR',       'FIN_OCORRENCIA_AUTO_GRUPO'),
        ('LIVRO_ENTREGA_CONFERIR', 'FIN_LIVRO_AVISO_GRUPO'),
        ('SAUDE_DIARIA',           'SAUDE_DIARIA_GRUPO'),
        ('DOCUMENTO_AVISO',        'FIN_DOCS_AVISO_GRUPO'),
        ('CONFERENCIA_DIARIA',     'FIN_CONF_AVISO_GRUPO')
     ) v (CODIGO, PARAMETRO) ON v.CODIGO = r.CODIGO
WHERE r.AVISO_PARAMETRO <> v.PARAMETRO;
GO
