/*******************************************************************************
  Script      : Liga no SISTEMACMJ_LOCAL todas as telas prontas antes do módulo de
                Vendas (decisão do Celso, 24/12/2026: tudo ligado até Vendas).
                v1.1 (25/12/2026, I3a): Imóveis entra; IMOB_UNIDADE espera a página (I3b).
                v1.2 (26/12/2026, I3b): Unidades também entra.
                v1.3 (26/12/2026, I4a): IMOB_TABELA_PRECO espera a página (I4b).
                v1.4 (26/12/2026, I4b): Tabela de preços também entra.
                v1.5 (26/12/2026, I5): Espelho de vendas também entra.
                Liga também a tela nova que nascer desligada: rodar de novo.
                Não mexe em rotinas automáticas, parâmetros nem convênios.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). SÓ NO LOCAL.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET NOCOUNT ON;
DECLARE @Fora TABLE (CODIGO VARCHAR(30) PRIMARY KEY);
INSERT INTO @Fora VALUES ('VENDA');
DECLARE @SemPagina TABLE (CODIGO VARCHAR(40) PRIMARY KEY);
-- Tela registrada que ainda não tem página: INSERT INTO @SemPagina VALUES ('CODIGO');
UPDATE i SET HABILITADO = 1, SO_TESTE = 0, MOTIVO_HABILITACAO = N'Tudo ligado antes de Vendas (desenvolvimento)', DT_HABILITACAO = SYSDATETIME(),
       USUARIO_HABILITACAO = N'instalacao', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
WHERE i.ATIVO = 1 AND m.CODIGO NOT IN (SELECT CODIGO FROM @Fora) AND i.CODIGO NOT IN (SELECT CODIGO FROM @SemPagina)
  AND (i.HABILITADO = 0 OR i.SO_TESTE = 1);
UPDATE m SET HABILITADO = 1
FROM SIS.Modulo m
WHERE m.HABILITADO = 0 AND m.CODIGO NOT IN (SELECT CODIGO FROM @Fora)
  AND EXISTS (SELECT 1 FROM SIS.Item i WHERE i.ID_MODULO = m.ID_MODULO AND i.ATIVO = 1);
SELECT m.CODIGO, m.HABILITADO AS MODULO_LIGADO, COUNT(i.ID_ITEM) AS TELAS, SUM(CASE WHEN i.HABILITADO = 1 AND i.SO_TESTE = 0 THEN 1 ELSE 0 END) AS LIGADAS
FROM SIS.Modulo m LEFT JOIN SIS.Item i ON i.ID_MODULO = m.ID_MODULO AND i.ATIVO = 1 GROUP BY m.CODIGO, m.HABILITADO ORDER BY m.CODIGO;
