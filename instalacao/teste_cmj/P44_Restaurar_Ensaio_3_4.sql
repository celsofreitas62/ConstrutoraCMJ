/*******************************************************************************
  Script      : P44_Restaurar_Ensaio_3_4.sql  (servidor da CMJ, banco de TESTE)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/12/2026 (P44 V3; modelo: P02g_Restaurar_Ensaio_3_2.sql)
  O que faz   : troca o banco de TESTE SISTEMACMJ da CMJ pelo banco do ensaio
                limpo da virada (SISTEMACMJ_ENSAIO_3.4_20261215.bak: MASTER 3.4
                do zero + MIGRACAO 1.9 + migração completa com o Access de
                12/12/2026, inclusive custo, receitas e notas fiscais).
                1) recusa se o banco atual não for de TESTE ou não estiver na 3.4
                   (rodar antes o atualizar.cmd da 3.4);
                2) cópia de segurança do banco atual em
                   D:\SisCMJ_Backup\Atualizacao\SISTEMACMJ_TESTE_ANTES_ENSAIO_<data>.bak;
                3) restaura o ensaio por cima, nos MESMOS arquivos do banco atual.
                O que a Renata lançou no teste atual se perde (combinado).
  Antes       : parar o sistema (PowerShell como administrador:
                Stop-Service SisCMJ) e copiar o .bak para
                C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup
  Depois      : P28e_Pos_Restauracao_Teste.sql e P44_Habilitar_3_4_Teste.sql.
  Como rodar  : SSMS conectado em .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
*******************************************************************************/
USE [master];
GO
IF DB_ID(N'SISTEMACMJ') IS NULL
   OR NOT EXISTS (SELECT 1 FROM SISTEMACMJ.SIS.Parametro WHERE CHAVE = 'AMBIENTE' AND VALOR = N'TESTE')
   OR NOT EXISTS (SELECT 1 FROM SISTEMACMJ.SIS.Versao_Banco WHERE VERSAO = '3.4')
BEGIN
    RAISERROR(N'O banco SISTEMACMJ deste servidor não é de TESTE na versão 3.4 (rode antes o atualizar.cmd da 3.4). Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
DECLARE @Arq NVARCHAR(400) = N'D:\SisCMJ_Backup\Atualizacao\SISTEMACMJ_TESTE_ANTES_ENSAIO_' + FORMAT(SYSDATETIME(), 'yyyyMMdd_HHmm') + N'.bak';
BACKUP DATABASE [SISTEMACMJ] TO DISK = @Arq WITH COPY_ONLY, CHECKSUM, INIT, NAME = N'Teste da CMJ antes do ensaio 3.4';
PRINT N'Cópia de segurança: ' + @Arq;
GO
DECLARE @Dados NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 0);
DECLARE @Log   NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 1);
DECLARE @Sql   NVARCHAR(MAX) =
    N'ALTER DATABASE [SISTEMACMJ] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; '
  + N'RESTORE DATABASE [SISTEMACMJ] FROM DISK = N''C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup\SISTEMACMJ_ENSAIO_3.4_20261215.bak'' '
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
