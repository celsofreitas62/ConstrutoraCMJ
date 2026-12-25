/*******************************************************************************
  Script      : V36_Ligar_3_6_CMJ.sql (servidor da CMJ, sistema OFICIAL)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026 (versão 3.6)
  Quando      : depois do atualizar.cmd da 3.6 terminar com ATUALIZAÇÃO CONCLUÍDA.
  O que faz   : 1) confere: banco SISTEMACMJ, sistema oficial, versão 3.6;
                2) liga as telas novas e o módulo Cobrança. Tudo o que vem antes
                   de Vendas fica ligado (decisão do Celso, 24/12/2026);
                3) cadastra, DESLIGADOS, os convênios do Sicredi de Orion, Opera
                   e Music, se ainda não existirem;
                4) mostra o resultado para conferir.
                Não muda lançamento, saldo, parâmetro nem rotina automática.
                Não liga convênio nem a API do Sicredi: isso é feito na tela,
                quando a chave de produção chegar.
                Pode rodar de novo (só muda o que falta).
  Como rodar  : SSMS do servidor > Arquivo > Abrir > este arquivo > F5.
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'') <> N'PRODUCAO'
   OR SIS.fn_SIS_Versao_Numero(SIS.fn_SIS_Versao_Banco()) < SIS.fn_SIS_Versao_Numero('3.6')
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ oficial, já na versão 3.6. Rode antes o atualizar.cmd. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Motivo NVARCHAR(400) = N'Versão 3.6: tudo ligado antes de Vendas (decisão do Celso, 24/12/2026)';
DECLARE @Fora TABLE (CODIGO VARCHAR(30) PRIMARY KEY);
INSERT INTO @Fora VALUES ('VENDA'), ('IMOB');

BEGIN TRANSACTION;

UPDATE i
   SET i.HABILITADO = 1, i.SO_TESTE = 0, i.MOTIVO_HABILITACAO = @Motivo, i.DT_HABILITACAO = SYSDATETIME(), i.USUARIO_HABILITACAO = N'instalacao',
       i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CAMINHO <> '' AND m.CODIGO NOT IN (SELECT CODIGO FROM @Fora)
  AND (i.HABILITADO = 0 OR i.SO_TESTE = 1);

UPDATE m
   SET m.HABILITADO = 1, m.MOTIVO_HABILITACAO = @Motivo, m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Modulo m
WHERE m.HABILITADO = 0 AND m.CODIGO NOT IN (SELECT CODIGO FROM @Fora)
  AND EXISTS (SELECT 1 FROM SIS.Item i WHERE i.ID_MODULO = m.ID_MODULO AND i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CAMINHO <> '');

-- convênios do Sicredi, desligados (mesmo conteúdo de sql/local/B1_Convenios_CMJ.sql)
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, USUARIO_CRIACAO)
SELECT x.ID_CONTA, '0217', '55', x.BENEFICIARIO, 'API', N'instalacao'
FROM (SELECT c.ID_CONTA, v.BENEFICIARIO, COUNT(*) OVER (PARTITION BY v.BENEFICIARIO) AS QTD
      FROM (VALUES (CAST('73623' AS CHAR(5))), ('77315'), ('94652')) v (BENEFICIARIO)
      INNER JOIN BANCO.Conta c ON c.TIPO = 'CORRENTE' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
                              AND RIGHT('00000' + REPLACE(REPLACE(c.NUMERO, '-', ''), '.', ''), CASE WHEN c.NUMERO_DV = '' AND LEN(REPLACE(c.NUMERO, '-', '')) > 5 THEN 6 ELSE 5 END) LIKE v.BENEFICIARIO + '%'
      INNER JOIN BANCO.Banco b ON b.ID_BANCO = c.ID_BANCO AND b.CODIGO = '748') x
WHERE x.QTD = 1
  AND NOT EXISTS (SELECT 1 FROM COBR.Convenio e WHERE e.ID_CONTA = x.ID_CONTA OR e.BENEFICIARIO = x.BENEFICIARIO);

COMMIT TRANSACTION;
GO
-- CONFERÊNCIAS -----------------------------------------------------------------
SELECT m.CODIGO AS MODULO, i.CODIGO_CURTO AS CODIGO, i.NOME AS TELA, CASE WHEN i.HABILITADO = 1 AND i.SO_TESTE = 0 THEN N'ligada' ELSE N'DESLIGADA' END AS SITUACAO
FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CAMINHO <> ''
ORDER BY CASE WHEN i.HABILITADO = 1 AND i.SO_TESTE = 0 THEN 1 ELSE 0 END, m.CODIGO, i.CODIGO_CURTO;

SELECT e.RAZAO_SOCIAL AS EMPRESA, c.NUMERO AS CONTA, v.BENEFICIARIO, v.CANAL, v.SITUACAO
FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
ORDER BY v.BENEFICIARIO;

SELECT CODIGO, NOME, CASE WHEN ATIVA = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO, PROXIMA_EXECUCAO FROM SIS.Rotina ORDER BY CODIGO;

SELECT N'1. Versão do banco' AS CONFERENCIA, SIS.fn_SIS_Versao_Banco() AS VALOR,
       CASE WHEN SIS.fn_SIS_Versao_Banco() = '3.6' THEN N'OK' ELSE N'CONFERIR' END AS SITUACAO
UNION ALL
SELECT N'2. Telas desligadas (sem Vendas e Imóveis)', CONVERT(NVARCHAR(10), COUNT(*)), CASE WHEN COUNT(*) = 0 THEN N'OK' ELSE N'CONFERIR' END
FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CAMINHO <> '' AND m.CODIGO NOT IN ('VENDA', 'IMOB') AND (i.HABILITADO = 0 OR i.SO_TESTE = 1 OR m.HABILITADO = 0)
UNION ALL
SELECT N'3. Módulo Cobrança na licença', CASE WHEN LIBERADO_LICENCA = 1 THEN N'sim' ELSE N'não' END,
       CASE WHEN LIBERADO_LICENCA = 1 THEN N'OK' ELSE N'FALTA: gerar a licença da CMJ com o módulo COBR (as telas de boleto ficam com cadeado; o resto funciona)' END
FROM SIS.Modulo WHERE CODIGO = 'COBR'
UNION ALL
SELECT N'4. Convênios do Sicredi cadastrados', CONVERT(NVARCHAR(10), COUNT(*)), CASE WHEN COUNT(*) = 3 THEN N'OK' ELSE N'CONFERIR a conta corrente do Sicredi da empresa que faltou' END
FROM COBR.Convenio WHERE BENEFICIARIO IN ('73623', '77315', '94652')
UNION ALL
SELECT N'5. API do Sicredi (nº 209)', SIS.fn_SIS_Parametro('COBR_API_LIGADA'), CASE WHEN SIS.fn_SIS_Parametro('COBR_API_LIGADA') = N'N' THEN N'OK (desligada até a chave de produção)' ELSE N'ligada' END
UNION ALL
SELECT N'6. Quem recebe a Conferência diária', ISNULL(SIS.fn_SIS_Emails_Do_Grupo('CONFERENCIA_DIARIA'), N''),
       CASE WHEN ISNULL(SIS.fn_SIS_Emails_Do_Grupo('CONFERENCIA_DIARIA'), N'') = N'' THEN N'FALTA o endereço da Renata' ELSE N'OK' END;
GO
SET NOEXEC OFF;
GO
