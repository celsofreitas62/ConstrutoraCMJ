/*******************************************************************************
  Script      : 02_Apagar_Banco_da_Prova.sql  (SÓ NO NOTEBOOK DO CELSO)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  O que faz   : apaga do notebook o banco SISTEMACMJ_PROVA, criado pelo
                01_Provar_Backup_CMJ.sql (tem dados reais da CMJ). Só ele.
  Como rodar  : depois que o Claude confirmar o resultado. SSMS no .\SQL2025 > F5.
*******************************************************************************/
USE [master];
GO
IF UPPER(@@SERVERNAME) NOT LIKE N'%CELSO%'
    RAISERROR(N'Este script só roda no notebook do Celso (servidor %s). Nada foi feito.', 16, 1, @@SERVERNAME);
ELSE IF DB_ID(N'SISTEMACMJ_PROVA') IS NULL
    PRINT N'O banco SISTEMACMJ_PROVA já não existe. Nada a fazer.';
ELSE
BEGIN
    ALTER DATABASE [SISTEMACMJ_PROVA] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [SISTEMACMJ_PROVA];
    PRINT N'Banco SISTEMACMJ_PROVA apagado. Agora apague também a pasta C:\SisCMJ_Publicacao\Prova_Backup.';
END;
GO
