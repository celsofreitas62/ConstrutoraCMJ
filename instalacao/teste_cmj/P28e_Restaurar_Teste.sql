/*******************************************************************************
  Script      : P28e - restaurar no servidor da CMJ o banco de TESTE
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026 (etapa P28e)
  Descrição   : Cria o banco SISTEMACMJ no servidor da CMJ a partir da cópia do
                banco do notebook (SISTEMACMJ_TESTE_CMJ_20261128.bak: versão 2.8,
                migração com o Access de 28/11/2026). Não substitui um banco que
                já exista (para, sem mexer).
                Antes: copiar o .bak para a pasta Backup do SQL Server:
                C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup
                Depois: rodar P28e_Pos_Restauracao_Teste.sql.
  Como rodar  : SSMS conectado em .\SQL2025 > Arquivo > Abrir > este arquivo > F5.
*******************************************************************************/
USE [master];
GO
IF DB_ID(N'SISTEMACMJ') IS NOT NULL
BEGIN
    RAISERROR(N'O banco SISTEMACMJ já existe neste servidor: nada foi feito. Fale com o Claude antes de substituir.', 16, 1);
    SET NOEXEC ON;
END;
GO
RESTORE DATABASE [SISTEMACMJ]
FROM DISK = N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\Backup\SISTEMACMJ_TESTE_CMJ_20261128.bak'
WITH MOVE N'SISTEMACMJ_LOCAL'     TO N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\DATA\SISTEMACMJ.mdf',
     MOVE N'SISTEMACMJ_LOCAL_log' TO N'C:\Program Files\Microsoft SQL Server\MSSQL17.SQL2025\MSSQL\DATA\SISTEMACMJ_log.ldf',
     CHECKSUM, RECOVERY, STATS = 10;
GO
SELECT d.name AS BANCO, d.state_desc AS SITUACAO, d.collation_name AS COLLATION FROM sys.databases d WHERE d.name = N'SISTEMACMJ';
GO
SET NOEXEC OFF;
GO
