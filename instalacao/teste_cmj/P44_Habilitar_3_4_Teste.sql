/*******************************************************************************
  Script      : P44_Habilitar_3_4_Teste.sql (servidor da CMJ, banco de TESTE)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/12/2026 (P44 V3; modelo: o script de habilitação da 3.2)
  Quando      : depois de restaurar o banco do ensaio 3.4 (P44_Restaurar_Ensaio_3_4.sql)
                e do P28e_Pos_Restauracao_Teste.sql, no SSMS do servidor.
  O que faz   : o mesmo da 3.2 para o banco novo do ensaio 3.4 (versão da virada):
                  - todos os módulos e telas desenvolvidos HABILITADOS (CAD, FIN,
                    BANCO, SIS), inclusive as novas Custo por empresa/obra
                    (FIN-0011) e Notas fiscais recebidas (FIN-0012); o arquivo
                    morto segue desligado;
                  - geração automática das ocorrências mensais LIGADA;
                  - tema claro (escolha da CMJ);
                  - backup: cópia para o Google Drive em C:\SisCMJ\Backup, 31 completos;
                  - empresas do livro caixa: as 5 pelo CNPJ.
                O livro caixa, o custo/receitas e as notas fiscais já vêm da
                migração do ensaio (corte em FIN_LIVRO_MIGRADO_ATE).
                No fim, conferências da Orion em novembro/2026 (Access de 12/12).
                Pode rodar de novo (só muda o que falta).
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'') <> N'TESTE'
   OR NOT EXISTS (SELECT 1 FROM SIS.Versao_Banco WHERE VERSAO = '3.4')
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ em ambiente de TESTE já na versão 3.4. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
DECLARE @Motivo NVARCHAR(400) = N'Versão 3.4 (virada): tudo o que foi desenvolvido entra habilitado (decisão do Celso, 08/12/2026)';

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
UPDATE SIS.Parametro SET VALOR = N'CLARO' WHERE CHAVE = 'TEMA_PADRAO' AND VALOR <> N'CLARO';   -- escolha da CMJ (LOCAL)
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), CAST(SYSDATETIME() AS DATE), 23) WHERE CHAVE = 'FIN_LIVRO_AUTO_DESDE' AND VALOR = N'';
UPDATE SIS.Parametro SET VALOR = N'C:\SisCMJ\Backup' WHERE CHAVE = 'BACKUP_PASTA_EXTERNA' AND VALOR <> N'C:\SisCMJ\Backup';
UPDATE SIS.Parametro SET VALOR = N'31' WHERE CHAVE = 'BACKUP_NUVEM_MANTER' AND VALOR = N'1';

UPDATE e
   SET e.LIVRO_CONTABIL = CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END
FROM CAD.Empresa e
WHERE e.LIVRO_CONTABIL <> CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END;

SELECT m.CODIGO AS MODULO, i.CODIGO AS TELA, i.NOME, CASE WHEN i.HABILITADO = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO
FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 ORDER BY m.CODIGO, i.CODIGO;
SELECT CHAVE, VALOR FROM SIS.Parametro
WHERE CHAVE IN ('FIN_OCORRENCIA_AUTO_ATIVA', 'FIN_LIVRO_AUTO_DESDE', 'FIN_LIVRO_MIGRADO_ATE', 'FIN_LIVRO_INCLUI_SO_CONTABIL', 'FIN_REAJUSTE_MESES_APOS_INDICE', 'TEMA_PADRAO', 'AMBIENTE', 'BACKUP_PASTA', 'BACKUP_PASTA_EXTERNA', 'BACKUP_NUVEM_MANTER', 'BACKUP_NUVEM_SUBPASTA', 'BACKUP_NUVEM_LOGS')
ORDER BY CHAVE;
SELECT NOME_FANTASIA, CASE WHEN LIVRO_CONTABIL = 1 THEN N'sim' ELSE N'não' END AS LIVRO_CAIXA FROM CAD.Empresa ORDER BY LIVRO_CONTABIL DESC, NOME_FANTASIA;
-- conferências da Orion, novembro/2026 (iguais ao Access de 12/12)
DECLARE @c INT = (SELECT TOP (1) ID_CENTRO_CUSTO FROM FIN.Custo_Linha_Migrada WHERE VINCULADA_ACCESS = 75);
SELECT N'Orion nov/2026 - despesas' AS CONFERENCIA,
       SUM(CASE WHEN TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO < '20261101' THEN VALOR ELSE 0 END) AS ANTERIOR,
       SUM(CASE WHEN TIPO_LINHA = 'MOVIMENTO' AND DT_PAGAMENTO >= '20261101' THEN VALOR ELSE 0 END) AS NO_PERIODO,
       SUM(VALOR) AS TOTAL
FROM FIN.fn_FIN_Custo_Linhas(NULL, @c, '20261130') WHERE NATUREZA = 'D';
SELECT N'Orion nov/2026 - notas fiscais' AS CONFERENCIA, COUNT(*) AS LINHAS, SUM(VALOR) AS TOTAL
FROM FIN.fn_FIN_Nota_Fiscal_Linhas(NULL, @c, '20261101', '20261130');
GO
SET NOEXEC OFF;
GO
