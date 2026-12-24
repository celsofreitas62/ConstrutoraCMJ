/*******************************************************************************
  Pacote      : B7g4 - historico das execucoes das rotinas guardado por ROTINA_HISTORICO_DIAS (no 219): SIS_Log_Limpar_Processar v1.1; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7g2 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/B7g4_Homologacao_Limpeza_Historico.sql, 02a, 02d, P52a e P52b.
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Log_Limpar_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Log_Limpar_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Rotina diária (agenda das rotinas, etapa 02d): apaga do
                SIS.Log_Passo o que for mais antigo que LOG_PASSO_DIAS_RETENCAO
                (mínimo de segurança: 7 dias), em blocos de 5.000 linhas para
                não segurar a tabela. Apaga também o histórico das execuções das
                rotinas (SIS.Rotina_Execucao) com mais de ROTINA_HISTORICO_DIAS
                (mínimo 7), menos a que ainda está rodando.
                SIS.Log_Erro NÃO é apagado por esta rotina.
                Automação: em erro, registra em SIS.Log_Erro e relança.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_EXCLUIDA (os dois juntos).

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (24/12/2026) - B7g4: histórico das execuções das rotinas.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Log_Limpar_Processar;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Log_Limpar_Processar]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Log_Limpar_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Parâmetros';
    DECLARE @Dias       INT;
    DECLARE @Corte      DATETIME2(0);
    DECLARE @Bloco      INT           = 1;
    DECLARE @Total      INT           = 0;
    DECLARE @DiasExec   INT;
    DECLARE @TotalExec  INT           = 0;

    BEGIN TRY
        SET @Dias = SIS.fn_SIS_Parametro_Inteiro('LOG_PASSO_DIAS_RETENCAO');
        IF @Dias < 7 SET @Dias = 7;
        SET @Corte = DATEADD(DAY, -@Dias, SYSDATETIME());

        SET @EtapaAtual = 'Limpeza do Log_Passo';
        WHILE @Bloco > 0
        BEGIN
            DELETE TOP (5000) lp
            FROM SIS.Log_Passo lp
            WHERE lp.DT_PASSO < @Corte;

            SET @Bloco = @@ROWCOUNT;
            SET @Total = @Total + @Bloco;
        END;

        SET @EtapaAtual = 'Histórico das rotinas';
        SET @DiasExec = ISNULL(SIS.fn_SIS_Parametro_Inteiro('ROTINA_HISTORICO_DIAS'), 90);
        IF @DiasExec < 7 SET @DiasExec = 7;
        SET @Corte = DATEADD(DAY, -@DiasExec, SYSDATETIME());
        SET @Bloco = 1;
        WHILE @Bloco > 0
        BEGIN
            DELETE TOP (5000) e
            FROM SIS.Rotina_Execucao e
            WHERE e.DT_INICIO < @Corte
              AND e.RESULTADO <> 'EXECUTANDO';

            SET @Bloco = @@ROWCOUNT;
            SET @TotalExec = @TotalExec + @Bloco;
        END;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Log de passos: ' + CONVERT(NVARCHAR(20), @Total) + N' linha(s) com mais de ' + CONVERT(NVARCHAR(10), @Dias) + N' dias excluída(s). Histórico das rotinas: '
                    + CONVERT(NVARCHAR(20), @TotalExec) + N' execução(ões) com mais de ' + CONVERT(NVARCHAR(10), @DiasExec) + N' dias excluída(s).' AS NVARCHAR(400)) AS MENSAGEM,
               @Total + @TotalExec AS QTD_EXCLUIDA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Rotina.sql
-- =============================================================================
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
         N'COBR.COBR_Retorno_Credito_Processar', 'COBR', 'DIARIA', 0, '05:50', '', 0, 10)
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
        ('DOCUMENTO_AVISO',        'FIN_DOCS_AVISO_GRUPO')
     ) v (CODIGO, PARAMETRO) ON v.CODIGO = r.CODIGO
WHERE r.AVISO_PARAMETRO <> v.PARAMETRO;
GO

PRINT N'Pacote b7g4 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
