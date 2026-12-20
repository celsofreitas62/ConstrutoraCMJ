/*******************************************************************************
  Script      : Virada_Restaurar_20261220.sql  (servidor da CMJ, DIA DA VIRADA, passo C5)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/12/2026 (modelo: teste_cmj/P44_Restaurar_Ensaio_3_4.sql, sem
                exigir que o banco restaurado seja de TESTE)
  O que faz   : troca o banco de TESTE SISTEMACMJ da CMJ pelo banco da VIRADA
                (SISTEMACMJ_VIRADA_20261220.bak: MASTER 3.5 do zero + MIGRACAO 1.9
                + migração completa com o Access de 20/12/2026, conferida no
                notebook: títulos por ano diferença 0, nenhum caso com valor em
                aberto, saldo por contrato, custo e notas fiscais iguais ao Access).
                1) recusa se o banco atual não for o de TESTE na 3.5
                   (rodar antes o atualizar.cmd da 3.5, passo C2);
                2) cópia de segurança do banco de teste em
                   D:\SisCMJ_Backup\Atualizacao\SISTEMACMJ_TESTE_ANTES_VIRADA_<data>.bak
                   (ponto de volta do plano "se der errado");
                3) restaura o banco da virada por cima, nos MESMOS arquivos.
  Antes       : C3 (o .bak em C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup)
                e C4 (PowerShell como administrador: Stop-Service SisCMJ).
  Depois      : C6 teste_cmj\P28e_Pos_Restauracao_Teste.sql e
                C7 virada\Virada_Ligar_Definitivo.sql.
  Como rodar  : SSMS conectado em .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
*******************************************************************************/
USE [master];
GO
IF DB_ID(N'SISTEMACMJ') IS NULL
   OR NOT EXISTS (SELECT 1 FROM SISTEMACMJ.SIS.Parametro WHERE CHAVE = 'AMBIENTE' AND VALOR = N'TESTE')
   OR NOT EXISTS (SELECT 1 FROM SISTEMACMJ.SIS.Versao_Banco WHERE VERSAO = '3.5')
BEGIN
    RAISERROR(N'O banco SISTEMACMJ deste servidor não é o de TESTE na versão 3.5 (rode antes o atualizar.cmd da 3.5, passo C2). Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
DECLARE @Arq NVARCHAR(400) = N'D:\SisCMJ_Backup\Atualizacao\SISTEMACMJ_TESTE_ANTES_VIRADA_' + FORMAT(SYSDATETIME(), 'yyyyMMdd_HHmm') + N'.bak';
BACKUP DATABASE [SISTEMACMJ] TO DISK = @Arq WITH COPY_ONLY, CHECKSUM, INIT, NAME = N'Teste da CMJ antes da virada 3.5';
PRINT N'Cópia de segurança: ' + @Arq;
GO
DECLARE @Dados NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 0);
DECLARE @Log   NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 1);
DECLARE @Sql   NVARCHAR(MAX) =
    N'ALTER DATABASE [SISTEMACMJ] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; '
  + N'RESTORE DATABASE [SISTEMACMJ] FROM DISK = N''C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup\SISTEMACMJ_VIRADA_20261220.bak'' '
  + N'WITH REPLACE, CHECKSUM, RECOVERY, STATS = 10, '
  + N'MOVE N''SISTEMACMJ'' TO N''' + @Dados + N''', MOVE N''SISTEMACMJ_log'' TO N''' + @Log + N'''; '
  + N'ALTER DATABASE [SISTEMACMJ] SET MULTI_USER;';
EXEC sys.sp_executesql @Sql;
GO
SELECT d.name AS BANCO, d.state_desc AS SITUACAO, d.user_access_desc AS ACESSO, d.collation_name AS COLLATION
FROM sys.databases d WHERE d.name = N'SISTEMACMJ';
SELECT TOP 1 VERSAO AS VERSAO_DO_BANCO FROM SISTEMACMJ.SIS.Versao_Banco ORDER BY ID_VERSAO_BANCO DESC;
GO
SET NOEXEC OFF;
GO
