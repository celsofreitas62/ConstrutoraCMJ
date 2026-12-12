/*******************************************************************************
  Script      : P02f_Habilitar_3_1_Teste.sql (servidor da CMJ, banco de TESTE)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 08/12/2026
  Versão      : 1.1 (12/12/2026) - BACKUP_PASTA_EXTERNA troca também o valor antigo D:\SisCMJ_Backup\Nuvem (achado da implantação de 09/12/2026).
  Quando      : depois do atualizar.cmd da versão 3.1, no SSMS do servidor.
  O que faz   : decisões do Celso de 08/12/2026:
                  - todos os módulos e telas desenvolvidos até aqui HABILITADOS
                    (CAD, FIN, BANCO, SIS; o arquivo morto segue como no LOCAL);
                  - geração automática das ocorrências mensais LIGADA
                    (FIN_OCORRENCIA_AUTO_ATIVA = S) já no teste;
                  - livro caixa: contrapartida e suprimento automáticos a partir
                    de hoje (FIN_LIVRO_AUTO_DESDE, se vazio);
                  - empresas do livro caixa: as 5 pelo CNPJ (Construtora, Holding,
                    Orion, Opera, Music);
                  - backup: cópia para o Google Drive em C:\SisCMJ\Backup (por
                    ano_mês), guardando 31 completos (só se ainda não configurado).
                Pode rodar de novo (só muda o que falta).
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'') <> N'TESTE'
   OR NOT EXISTS (SELECT 1 FROM SIS.Versao_Banco WHERE VERSAO = '3.1')
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ em ambiente de TESTE já atualizado para a versão 3.1. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
DECLARE @Motivo NVARCHAR(400) = N'Versão 3.1: tudo o que foi desenvolvido entra habilitado (decisão do Celso, 08/12/2026)';

UPDATE SIS.Modulo
   SET HABILITADO = 1, MOTIVO_HABILITACAO = @Motivo, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO IN ('CAD', 'FIN', 'BANCO', 'SIS') AND HABILITADO = 0;

UPDATE i
   SET i.HABILITADO = 1, i.SO_TESTE = 0, i.MOTIVO_HABILITACAO = @Motivo, i.DT_HABILITACAO = SYSDATETIME(), i.USUARIO_HABILITACAO = N'instalacao',
       i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE m.CODIGO IN ('CAD', 'FIN', 'BANCO', 'SIS') AND i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CAMINHO <> ''
  AND i.CODIGO NOT IN ('FIN_ARQUIVO_MORTO')
  AND (i.HABILITADO = 0 OR i.SO_TESTE = 1);

UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_ATIVA' AND VALOR <> N'S';
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), CAST(SYSDATETIME() AS DATE), 23) WHERE CHAVE = 'FIN_LIVRO_AUTO_DESDE' AND VALOR = N'';
UPDATE SIS.Parametro SET VALOR = N'C:\SisCMJ\Backup' WHERE CHAVE = 'BACKUP_PASTA_EXTERNA' AND VALOR IN (N'', N'D:\SisCMJ_Backup\Nuvem');  -- v1.1: troca também o valor antigo da instalação (achado de 09/12/2026)
UPDATE SIS.Parametro SET VALOR = N'31' WHERE CHAVE = 'BACKUP_NUVEM_MANTER' AND VALOR = N'1';

UPDATE e
   SET e.LIVRO_CONTABIL = CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END
FROM CAD.Empresa e
WHERE e.LIVRO_CONTABIL <> CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END;

SELECT m.CODIGO AS MODULO, i.CODIGO AS TELA, i.NOME, CASE WHEN i.HABILITADO = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO
FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 ORDER BY m.CODIGO, i.CODIGO;
SELECT CHAVE, VALOR FROM SIS.Parametro
WHERE CHAVE IN ('FIN_OCORRENCIA_AUTO_ATIVA', 'FIN_LIVRO_AUTO_DESDE', 'BACKUP_PASTA', 'BACKUP_PASTA_EXTERNA', 'BACKUP_NUVEM_MANTER', 'BACKUP_NUVEM_SUBPASTA', 'BACKUP_NUVEM_LOGS')
ORDER BY CHAVE;
SELECT NOME_FANTASIA, CASE WHEN LIVRO_CONTABIL = 1 THEN N'sim' ELSE N'não' END AS LIVRO_CAIXA FROM CAD.Empresa ORDER BY LIVRO_CONTABIL DESC, NOME_FANTASIA;
GO
SET NOEXEC OFF;
GO
