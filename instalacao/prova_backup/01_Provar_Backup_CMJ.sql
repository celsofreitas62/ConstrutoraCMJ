/*******************************************************************************
  Script      : 01_Provar_Backup_CMJ.sql  (SÓ NO NOTEBOOK DO CELSO)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  O que faz   : restaura o backup oficial da CMJ num banco SEPARADO, chamado
                SISTEMACMJ_PROVA, e confere se ele voltou inteiro.
                NÃO mexe no SISTEMACMJ_LOCAL (desenvolvimento), nem no
                SISTEMACMJ (ensaio), nem no servidor da CMJ.
                Recusa rodar fora do notebook (nome do servidor sem "CELSO").
  Antes       : pôr o arquivo SISTEMACMJ_COMPLETO_*.bak na pasta
                C:\SisCMJ_Publicacao\Prova_Backup. O script pega o mais novo.
  Como rodar  : SSMS conectado no .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
                No fim, as linhas 1 a 7 têm de dizer OK.
  Pode rodar de novo: só o banco SISTEMACMJ_PROVA é refeito.
*******************************************************************************/
IF UPPER(@@SERVERNAME) NOT LIKE N'%CELSO%'
BEGIN
    RAISERROR(N'Este script só roda no notebook do Celso (servidor %s). Nada foi feito.', 16, 1, @@SERVERNAME);
    SET NOEXEC ON;
END;
GO
USE [master];
GO
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Prova;
CREATE TABLE #Prova (ARQUIVO NVARCHAR(400) NOT NULL, CHECKDB_ERRO INT NULL);

INSERT INTO #Prova (ARQUIVO)
SELECT TOP (1) f.full_filesystem_path
FROM sys.dm_os_enumerate_filesystem(N'C:\SisCMJ_Publicacao\Prova_Backup', N'SISTEMACMJ_COMPLETO_*.bak') f
ORDER BY f.file_or_directory_name DESC;

IF NOT EXISTS (SELECT 1 FROM #Prova)
BEGIN
    RAISERROR(N'Não achei o arquivo SISTEMACMJ_COMPLETO_*.bak em C:\SisCMJ_Publicacao\Prova_Backup. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
-- Restaura no banco separado
DECLARE @Arq   NVARCHAR(400) = (SELECT p.ARQUIVO FROM #Prova p);
DECLARE @Dados NVARCHAR(400) = CONVERT(NVARCHAR(400), SERVERPROPERTY('InstanceDefaultDataPath'));
DECLARE @Log   NVARCHAR(400) = CONVERT(NVARCHAR(400), SERVERPROPERTY('InstanceDefaultLogPath'));
DECLARE @Sql   NVARCHAR(MAX);

RAISERROR(N'Restaurando %s ...', 0, 1, @Arq) WITH NOWAIT;

IF DB_ID(N'SISTEMACMJ_PROVA') IS NOT NULL
BEGIN
    IF DATABASEPROPERTYEX(N'SISTEMACMJ_PROVA', 'Status') = N'ONLINE'
        ALTER DATABASE [SISTEMACMJ_PROVA] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [SISTEMACMJ_PROVA];
END;

SET @Sql =
    N'RESTORE DATABASE [SISTEMACMJ_PROVA] FROM DISK = N' + QUOTENAME(@Arq, '''') + N' '
  + N'WITH CHECKSUM, RECOVERY, STATS = 10, '
  + N'MOVE N''SISTEMACMJ'' TO N''' + @Dados + N'SISTEMACMJ_PROVA.mdf'', '
  + N'MOVE N''SISTEMACMJ_log'' TO N''' + @Log + N'SISTEMACMJ_PROVA_log.ldf'';';
EXEC sys.sp_executesql @Sql;
GO
IF ISNULL(CONVERT(NVARCHAR(60), DATABASEPROPERTYEX(N'SISTEMACMJ_PROVA', 'Status')), N'') <> N'ONLINE'
BEGIN
    RAISERROR(N'O BACKUP NÃO VOLTOU. Copie as mensagens acima para o Claude.', 16, 1);
    SET NOEXEC ON;
END;
GO
RAISERROR(N'Conferindo o banco por dentro (DBCC CHECKDB) ...', 0, 1) WITH NOWAIT;
DECLARE @Erro INT;
DBCC CHECKDB (N'SISTEMACMJ_PROVA') WITH NO_INFOMSGS;
SET @Erro = @@ERROR;
UPDATE #Prova SET CHECKDB_ERRO = @Erro;
GO
-- Conferências
DECLARE @Versao   NVARCHAR(20)  = (SELECT TOP (1) v.VERSAO FROM SISTEMACMJ_PROVA.SIS.Versao_Banco v ORDER BY v.ID_VERSAO_BANCO DESC);
DECLARE @UltUso   DATETIME2(0)  = (SELECT MAX(a.DT_OPERACAO) FROM SISTEMACMJ_PROVA.SIS.Auditoria a);
DECLARE @UltLanc  DATETIME2(0)  = (SELECT MAX(l.DT_CRIACAO)  FROM SISTEMACMJ_PROVA.FIN.Lancamento l);
DECLARE @Fim DATETIME, @Origem NVARCHAR(128), @Soma BIT, @Ruim BIT, @Erro INT, @Arq NVARCHAR(400);
SELECT TOP (1) @Fim = b.backup_finish_date, @Origem = b.server_name, @Soma = b.has_backup_checksums, @Ruim = b.is_damaged
FROM msdb.dbo.restorehistory r
INNER JOIN msdb.dbo.backupset b ON b.backup_set_id = r.backup_set_id
WHERE r.destination_database_name = N'SISTEMACMJ_PROVA'
ORDER BY r.restore_history_id DESC;
SELECT @Erro = p.CHECKDB_ERRO, @Arq = p.ARQUIVO FROM #Prova p;

SELECT c.NUM AS [Nº], c.CONFERENCIA, CASE WHEN c.CERTO = 1 THEN N'OK' ELSE N'FALHA' END AS RESULTADO, c.DETALHE
FROM (VALUES
    (1, N'O backup voltou e o banco abriu',          1, @Arq),
    (2, N'Arquivo inteiro (soma de verificação)',    IIF(@Soma = 1 AND @Ruim = 0, 1, 0), N''),
    (3, N'Banco sem defeito por dentro (CHECKDB)',   IIF(@Erro = 0, 1, 0), N''),
    (4, N'O arquivo veio do servidor da CMJ',        IIF(UPPER(@Origem) NOT LIKE N'%CELSO%', 1, 0), @Origem),
    (5, N'Backup recente (até 3 dias)',              IIF(@Fim >= DATEADD(DAY, -3, GETDATE()), 1, 0), CONVERT(NVARCHAR(10), @Fim, 103) + N' ' + CONVERT(NVARCHAR(5), @Fim, 108)),
    (6, N'Versão do banco (3.5 ou 3.6)',             IIF(@Versao LIKE N'3.5%' OR @Versao LIKE N'3.6%', 1, 0), @Versao),
    (7, N'Tem movimento feito depois da virada',     IIF(@UltUso >= '20261221', 1, 0),
        N'último registro ' + CONVERT(NVARCHAR(10), @UltUso, 103) + N' ' + CONVERT(NVARCHAR(5), @UltUso, 108)
      + N'; último lançamento criado ' + CONVERT(NVARCHAR(10), @UltLanc, 103) + N' ' + CONVERT(NVARCHAR(5), @UltLanc, 108))
) c (NUM, CONFERENCIA, CERTO, DETALHE)
ORDER BY c.NUM;

-- Só para informação
SELECT N'Lançamentos' AS O_QUE, COUNT_BIG(*) AS QUANTIDADE, N'' AS DETALHE FROM SISTEMACMJ_PROVA.FIN.Lancamento
UNION ALL SELECT N'Parcelas', COUNT_BIG(*), N'' FROM SISTEMACMJ_PROVA.FIN.Parcela
UNION ALL SELECT N'Baixas', COUNT_BIG(*), N'' FROM SISTEMACMJ_PROVA.FIN.Baixa
UNION ALL SELECT N'Movimentos do banco', COUNT_BIG(*), N'' FROM SISTEMACMJ_PROVA.BANCO.Movimento
UNION ALL SELECT N'Parceiros', COUNT_BIG(*), N'' FROM SISTEMACMJ_PROVA.CAD.Pessoa
UNION ALL SELECT N'Anexos (os arquivos NÃO estão no backup do banco)', COUNT_BIG(*),
       CONVERT(NVARCHAR(30), CONVERT(DECIMAL(18,1), ISNULL(SUM(a.TAMANHO_BYTES), 0) / 1048576.0)) + N' MB em '
       + ISNULL((SELECT CONVERT(NVARCHAR(300), p.VALOR) FROM SISTEMACMJ_PROVA.SIS.Parametro p WHERE p.CHAVE = 'ANEXO_PASTA_RAIZ'), N'?')
  FROM SISTEMACMJ_PROVA.SIS.Anexo a WHERE a.SITUACAO = 'ATIVO';
GO
SET NOEXEC OFF;
GO
