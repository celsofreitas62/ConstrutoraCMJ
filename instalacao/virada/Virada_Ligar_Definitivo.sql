/*******************************************************************************
  Script      : Virada_Ligar_Definitivo.sql (servidor da CMJ, DIA DA VIRADA)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/12/2026 (P44 V3; roteiro docs/virada/Roteiro_Dia_da_Virada.md, seção 3)
  Changelog   : v1.1 (19/12/2026) - versão 3.5: exige 3.5; confere a conta IRRF das
                aplicações (R10), a baixa automática, as rotinas automáticas e o
                grupo SISTEMA_AVISO do resumo diário (a lista tem de ter o Celso e a Renata).
  Quando      : SÓ NO DIA DA VIRADA, no SSMS do servidor, depois de restaurar o
                banco da virada (MASTER do zero + migração do Access do último
                dia, conferido no notebook) e do P28e_Pos_Restauracao_Teste.sql
                (dono do banco, acesso do programa, pastas de backup), com o
                serviço parado. Depois: Start-Service SisCMJ.
                NÃO usar no banco de teste: ele deixa o sistema OFICIAL.
  O que faz   : 1) confere: banco SISTEMACMJ, versão 3.5 ou mais nova e migração
                   feita (lançamentos e corte do livro caixa); mostra os casos
                   da migração ainda com valor em aberto (devem ser 0: se não
                   forem, PARAR, a virada é adiada);
                2) AMBIENTE = PRODUCAO: sem a faixa de teste e os e-mails vão
                   para os destinatários de verdade;
                3) o mesmo do script de habilitação do teste: módulos CAD, FIN,
                   BANCO e SIS e todas as telas desenvolvidas ligados (menos o
                   arquivo morto), ocorrências automáticas, tema claro, backup
                   na nuvem (C:\SisCMJ\Backup, 31 completos), as 5 empresas do
                   livro caixa;
                4) rotina COMUNICADO_PREVIA (boletim semanal) ligada, como
                   decidido em 20/11/2026 ("liga na virada");
                5) mostra o resultado para conferir.
                Pode rodar de novo (só muda o que falta). Não muda lançamentos.
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR SIS.fn_SIS_Versao_Numero(SIS.fn_SIS_Versao_Banco()) < SIS.fn_SIS_Versao_Numero('3.5')
   OR NOT EXISTS (SELECT 1 FROM FIN.Lancamento)
   OR ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_MIGRADO_ATE'), N'') = N''
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ da virada (versão 3.5 ou mais nova, com a migração feita). Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
-- 1) casos da migração com valor em aberto: a lista tem de vir VAZIA (se aparecer algum, PARAR e avisar o Claude)
-- (mesma regra do teste sql/testes/MIG/P44_Homologacao_Migracao_Virada.sql)
SELECT c.UNIDADE AS CASO_COM_VALOR_EM_ABERTO, c.MOTIVO, c.VALOR_DEBITO, c.VALOR_CREDITO
FROM MIG.Caso c
WHERE c.REGRA_ATUAL = 'CASO'
  AND EXISTS (SELECT 1 FROM MIG.fn_MIG_Linhas_Documento(c.UNIDADE) d
              INNER JOIN MIG.Movimento m ON m.ORIGEM = d.ORIGEM AND m.NUM = d.NUM
              LEFT JOIN MIG.Caso_Correcao_Linha o ON o.ORIGEM = m.ORIGEM AND o.NUM = m.NUM
              WHERE ISNULL(o.IGNORAR_LINHA, 0) = 0
                AND COALESCE(o.CONFIRMADO, m.CONFIRMADO) = 0
                AND NULLIF(COALESCE(o.DT_PAGTO, m.DT_PAGTO), '1900-01-01') IS NULL
                AND COALESCE(o.VALOR_DEBITO, m.VALOR_DEBITO) + COALESCE(o.VALOR_CREDITO, m.VALOR_CREDITO) > 0);
GO
-- 2) sistema oficial
UPDATE SIS.Parametro SET VALOR = N'PRODUCAO' WHERE CHAVE = 'AMBIENTE' AND VALOR <> N'PRODUCAO';
GO
-- 3) telas e parâmetros
SET NOCOUNT ON;
DECLARE @Motivo NVARCHAR(400) = N'Virada: tudo o que foi desenvolvido entra habilitado (decisão do Celso, 08/12/2026)';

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
-- 4) boletim semanal (prévia para aprovação na tela Comunicados)
UPDATE SIS.Rotina SET ATIVA = 1, PROXIMA_EXECUCAO = SIS.fn_SIS_Rotina_Proxima(FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES, SYSDATETIME())
WHERE CODIGO = 'COMUNICADO_PREVIA' AND ATIVA = 0;
SELECT CODIGO, NOME, CASE WHEN ATIVA = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO, PROXIMA_EXECUCAO FROM SIS.Rotina ORDER BY CODIGO;
SELECT CHAVE, VALOR FROM SIS.Parametro WHERE CHAVE = 'AMBIENTE';
SELECT SIS.fn_SIS_Versao_Banco() AS VERSAO_BANCO;
GO
-- 5) versão 3.5: conferências (tudo tem de vir preenchido)
SELECT N'Conta do IRRF das aplicações (R10)' AS CONFERENCIA,
       ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_APLIC_PLANO_IRRF'), N'') AS VALOR,
       CASE WHEN EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v WHERE CONVERT(NVARCHAR(20), v.CODIGO) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_APLIC_PLANO_IRRF'))
            THEN N'OK' ELSE N'FALTA: rodar sql\local\R10_Plano_IRRF.sql no notebook antes do backup' END AS SITUACAO
UNION ALL
SELECT N'Baixa automática na conciliação', ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO'), N''), N'S = ligada (sempre com prévia)'
UNION ALL
SELECT N'Destinatários do SISTEMA_AVISO (resumo diário e alertas)', ISNULL(SIS.fn_SIS_Emails_Do_Grupo('SISTEMA_AVISO'), N''),
       CASE WHEN ISNULL(SIS.fn_SIS_Emails_Do_Grupo('SISTEMA_AVISO'), N'') = N'' THEN N'FALTA: cadastrar o Celso e a Renata no grupo' ELSE N'conferir os nomes' END;
SELECT CODIGO, NOME, CASE WHEN ATIVA = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO, PROXIMA_EXECUCAO
FROM SIS.Rotina WHERE CODIGO IN ('SAUDE_DIARIA', 'OCORRENCIA_GERAR', 'LIXEIRA_LIMPEZA', 'LIVRO_ENTREGA_CONFERIR') ORDER BY CODIGO;
GO
SET NOEXEC OFF;
GO
