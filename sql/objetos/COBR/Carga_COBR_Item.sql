/*******************************************************************************
  Objeto      : carga das telas da Cobrança em [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Telas do módulo COBR e as ações de cada uma. Nascem desligadas; as
                páginas são feitas no módulo B5. Idempotente.
                Em Boletos: INCLUIR = emitir; CANCELAR = cancelar ou pedir a baixa.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'COBR_BOLETO', N'Boletos', 'TELA', 'cob/boletos.html', 10, 0, 0, 'COBR.Boleto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'COBR'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'COBR_BOLETO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('CANCELAR'), ('IMPRIMIR'), ('EXPORTAR'), ('ENVIAR'), ('IMPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'COBR_BOLETO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'COBR_CONVENIO', N'Convênios de cobrança', 'TELA', 'cob/convenios.html', 20, 0, 0, 'COBR.Convenio'
FROM SIS.Modulo m
WHERE m.CODIGO = 'COBR'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'COBR_CONVENIO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'COBR_CONVENIO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO
