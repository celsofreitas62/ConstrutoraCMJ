/*******************************************************************************
  Script      : V36_Restaurar_Virada_Ensaio.sql  (SÓ NO NOTEBOOK DO CELSO)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026 (preparação da versão 3.6)
  O que faz   : põe no banco de ENSAIO SISTEMACMJ do notebook a cópia da virada
                (versão 3.5, os mesmos dados com que a CMJ começou), para o
                Claude ensaiar a atualização 3.5 -> 3.6 antes de instalar.
                NÃO mexe no SISTEMACMJ_LOCAL (desenvolvimento).
                Recusa rodar fora do notebook (nome do servidor sem "CELSO").
  Como rodar  : SSMS conectado no .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
                Conferir no fim: SISTEMACMJ, ONLINE, MULTI_USER, versão 3.5.
*******************************************************************************/
IF UPPER(@@SERVERNAME) NOT LIKE N'%CELSO%'
BEGIN
    RAISERROR(N'Este script só roda no notebook do Celso (servidor %s). Nada foi feito.', 16, 1, @@SERVERNAME);
    SET NOEXEC ON;
END;
GO
USE [master];
GO
IF DB_ID(N'SISTEMACMJ') IS NULL
BEGIN
    RAISERROR(N'Falta o banco SISTEMACMJ neste notebook. Rode antes o P02g_M1c_Recriar_Banco_Ensaio.sql. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
DECLARE @Dados NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 0);
DECLARE @Log   NVARCHAR(400) = (SELECT physical_name FROM sys.master_files WHERE database_id = DB_ID(N'SISTEMACMJ') AND type = 1);
DECLARE @Sql   NVARCHAR(MAX) =
    N'ALTER DATABASE [SISTEMACMJ] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; '
  + N'RESTORE DATABASE [SISTEMACMJ] FROM DISK = N''C:\SisCMJ_Publicacao\SISTEMACMJ_VIRADA_20261220.bak'' '
  + N'WITH REPLACE, CHECKSUM, RECOVERY, STATS = 10, '
  + N'MOVE N''SISTEMACMJ'' TO N''' + @Dados + N''', MOVE N''SISTEMACMJ_log'' TO N''' + @Log + N'''; '
  + N'ALTER DATABASE [SISTEMACMJ] SET MULTI_USER;';
EXEC sys.sp_executesql @Sql;
GO
SELECT d.name AS BANCO, d.state_desc AS SITUACAO, d.user_access_desc AS ACESSO FROM sys.databases d WHERE d.name = N'SISTEMACMJ';
SELECT TOP (1) VERSAO AS VERSAO_DO_BANCO FROM SISTEMACMJ.SIS.Versao_Banco ORDER BY ID_VERSAO_BANCO DESC;
GO
SET NOEXEC OFF;
GO
