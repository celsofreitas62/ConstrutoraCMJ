/*******************************************************************************
  Objeto      : carga das telas do módulo Imóveis em [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Telas do módulo IMOB e as ações de cada uma. Nascem desligadas; as páginas são
                feitas na I3a (empreendimentos) e na I3b (unidades e vagas). Idempotente.
                SITUACAO (só em Unidades): mudar a situação da unidade, com motivo; nasce só dos
                administradores (regra 9 do desenho).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4a: IMOB_TABELA_PRECO (página na I4b). Pôr em vigor = APROVAR;
                        descartar o rascunho = CANCELAR. Sem EXCLUIR: preço não se apaga.
    v1.2 (26/12/2026) - I5: IMOB_ESPELHO, só consulta. Preço, ficha e mudança de situação seguem
                        as permissões da Tabela de preços e de Unidades.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_EMPREENDIMENTO', N'Empreendimentos', 'TELA', 'imob/empreendimentos.html', 10, 0, 0, 'IMOB.Empreendimento,IMOB.Bloco'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_EMPREENDIMENTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_EMPREENDIMENTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_UNIDADE', N'Unidades', 'TELA', 'imob/unidades.html', 20, 0, 0, 'IMOB.Unidade,IMOB.Vaga,IMOB.Unidade_Situacao'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_UNIDADE');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR'), ('SITUACAO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_UNIDADE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_TABELA_PRECO', N'Tabela de preços', 'TELA', 'imob/tabelas-preco.html', 30, 0, 0, 'IMOB.Tabela_Preco,IMOB.Tabela_Preco_Item,IMOB.Condicao,IMOB.Condicao_Item'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_TABELA_PRECO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('APROVAR'), ('CANCELAR'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_TABELA_PRECO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_ESPELHO', N'Espelho de vendas', 'TELA', 'imob/espelho.html', 40, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_ESPELHO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_ESPELHO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO
