/*******************************************************************************
  Script      : P02g_M1c_Recriar_Banco_Ensaio.sql  (SÓ NO NOTEBOOK DO CELSO)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 12/12/2026 (P02g M1c, ensaio limpo da virada aprovado pelo Celso)
  O que faz   : apaga o banco de ENSAIO SISTEMACMJ do notebook e cria de novo,
                vazio (como o SISTEMACMJ_00_Criar_Banco.sql), para o Claude rodar
                pelo executor o MASTER 3.2, a MIGRACAO 1.7 e a rodada completa
                da migração com o Access de 12/12/2026.
                NÃO mexe no SISTEMACMJ_LOCAL (desenvolvimento).
                Recusa rodar fora do notebook (nome do servidor sem "CELSO").
  Como rodar  : SSMS conectado no .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
                Conferir no fim: banco SISTEMACMJ, Latin1_General_CI_AS, SIMPLE.
*******************************************************************************/
IF UPPER(@@SERVERNAME) NOT LIKE N'%CELSO%'
BEGIN
    RAISERROR(N'Este script só roda no notebook do Celso (servidor %s). Nada foi feito.', 16, 1, @@SERVERNAME);
    SET NOEXEC ON;
END;
GO
USE [master];
GO
IF DB_ID(N'SISTEMACMJ') IS NOT NULL
BEGIN
    ALTER DATABASE [SISTEMACMJ] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [SISTEMACMJ];
    PRINT N'Banco de ensaio SISTEMACMJ apagado.';
END;
GO
CREATE DATABASE [SISTEMACMJ] COLLATE Latin1_General_CI_AS;
GO
ALTER DATABASE [SISTEMACMJ] SET RECOVERY SIMPLE;
ALTER DATABASE [SISTEMACMJ] SET AUTO_CLOSE OFF;
GO
SELECT d.name AS BANCO, d.collation_name AS COLLATION, d.recovery_model_desc AS RECUPERACAO, d.create_date AS CRIADO_EM
FROM sys.databases d WHERE d.name = N'SISTEMACMJ';
GO
SET NOEXEC OFF;
GO
