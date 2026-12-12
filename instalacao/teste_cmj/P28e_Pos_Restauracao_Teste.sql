/*******************************************************************************
  Script      : P28e - acertos do banco de TESTE da CMJ depois da restauração
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026 (etapa P28e; decisão do Celso: instalação de teste
                simplificada, banco do notebook com a migração do Access do dia)
  Descrição   : Roda no SERVIDOR DA CMJ, no banco SISTEMACMJ restaurado do
                SISTEMACMJ_LOCAL do notebook. Faz:
                1) banco como o 00_Criar_Banco (recuperação simples até o
                   primeiro backup, AUTO_CLOSE desligado);
                2) AMBIENTE = TESTE e a lista de e-mails de teste montada com o
                   que já está cadastrado (grupo VERSAO_AVISO + EMAIL_TESTE);
                3) pastas de backup (D:\SisCMJ_Backup e C:\SisCMJ\Backup) e
                   EMAIL_ADMIN_ALERTA = EMAIL_TESTE;
                4) desativa os usuários de teste do notebook (claude,
                   claude.teste, teste.automatico, teste.tela04a).
                5) (v1.1) dono do banco = sa quando o dono veio do notebook.
                Pode rodar de novo (só acerta).
  Versão      : 1.1 (12/12/2026) - dono do banco (erro 15517 nos anexos).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5 (o próprio script
                entra no banco SISTEMACMJ). Conferir o resultado no fim.
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF NOT EXISTS (SELECT 1 FROM msdb.dbo.backupset b WHERE b.database_name = N'SISTEMACMJ')
    ALTER DATABASE [SISTEMACMJ] SET RECOVERY SIMPLE;
ALTER DATABASE [SISTEMACMJ] SET AUTO_CLOSE OFF;
GO
-- v1.1 (12/12/2026): o banco restaurado do notebook fica com o dono do notebook, que não existe
-- no servidor; as rotinas com EXECUTE AS OWNER (anexos, histórico, desfazer, lixeira) falham com o
-- erro 15517. O dono passa a ser o sa (vale mesmo com o login sa desabilitado).
IF NOT EXISTS (SELECT 1 FROM sys.databases d INNER JOIN sys.server_principals p ON p.sid = d.owner_sid WHERE d.name = N'SISTEMACMJ')
    ALTER AUTHORIZATION ON DATABASE::[SISTEMACMJ] TO [sa];
GO

DECLARE @Teste NVARCHAR(4000) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('EMAIL_TESTE'), N'')));
DECLARE @Lista NVARCHAR(4000);
SELECT @Lista = STRING_AGG(x.EMAIL, N'; ')
FROM (SELECT DISTINCT LTRIM(RTRIM(d.EMAIL)) AS EMAIL
      FROM SIS.Grupo_Email g
      INNER JOIN SIS.Grupo_Email_Destinatario d ON d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL
      WHERE g.CODIGO = 'VERSAO_AVISO' AND d.ATIVO = 1 AND SIS.fn_SIS_Email_Valido(LTRIM(RTRIM(d.EMAIL))) = 1
      UNION
      SELECT @Teste WHERE SIS.fn_SIS_Email_Valido(@Teste) = 1) x;

UPDATE SIS.Parametro SET VALOR = N'TESTE'                      WHERE CHAVE = 'AMBIENTE';
UPDATE SIS.Parametro SET VALOR = ISNULL(@Lista, N'')           WHERE CHAVE = 'AMBIENTE_TESTE_EMAILS';
UPDATE SIS.Parametro SET VALOR = N'D:\SisCMJ_Backup'           WHERE CHAVE = 'BACKUP_PASTA';
UPDATE SIS.Parametro SET VALOR = N'C:\SisCMJ\Backup'           WHERE CHAVE = 'BACKUP_PASTA_EXTERNA';  -- v1.1: pasta que sincroniza com o Google Drive da CMJ
UPDATE SIS.Parametro SET VALOR = @Teste                        WHERE CHAVE = 'EMAIL_ADMIN_ALERTA' AND @Teste <> N'';

UPDATE SIS.Usuario SET ATIVO = 0
WHERE LOGIN IN ('claude', 'claude.teste', 'teste.automatico', 'teste.tela04a') AND ATIVO = 1;
GO

SELECT CHAVE, VALOR FROM SIS.Parametro
WHERE CHAVE IN ('AMBIENTE', 'AMBIENTE_TESTE_EMAILS', 'AMBIENTE_TESTE_DICAS', 'BACKUP_PASTA', 'BACKUP_PASTA_EXTERNA', 'EMAIL_ADMIN_ALERTA')
ORDER BY CHAVE;
SELECT LOGIN, NOME, ATIVO FROM SIS.Usuario ORDER BY ATIVO DESC, LOGIN;
SELECT SIS.fn_SIS_Versao_Banco() AS VERSAO_BANCO, d.recovery_model_desc AS RECUPERACAO, d.is_auto_close_on AS AUTO_CLOSE
FROM sys.databases d WHERE d.name = N'SISTEMACMJ';
GO
SET NOEXEC OFF;
GO
