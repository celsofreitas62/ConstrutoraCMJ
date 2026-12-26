/*******************************************************************************
  Script      : convênios de cobrança do Sicredi da CMJ (boleto, B1a)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026
  Descrição   : Cadastra, DESLIGADOS, os convênios de Orion, Opera e Music
                (docs/requisitos/Regras_Venda_Cobranca.md, seção 3), pela conta
                corrente do Sicredi. Rodar também na CMJ, na instalação da 3.6.
                Idempotente: não mexe no que já existe.
                Canal API, o único da CMJ: decisão do Celso (24/12/2026, B7g). O Sicredi não
                aceita CNAB 240 e API no mesmo beneficiário.
                Espécie OS (outros): resposta da Renata (item 8i, 26/12/2026), igual aos
                boletos que a CMJ já emite no site do banco. Só preenche a que está vazia.
*******************************************************************************/
SET NOCOUNT ON;
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, USUARIO_CRIACAO)
SELECT x.ID_CONTA, '0217', '55', x.BENEFICIARIO, 'API', N'instalacao'
FROM (SELECT c.ID_CONTA, v.BENEFICIARIO, COUNT(*) OVER (PARTITION BY v.BENEFICIARIO) AS QTD
      FROM (VALUES (CAST('73623' AS CHAR(5))), ('77315'), ('94652')) v (BENEFICIARIO)
      INNER JOIN BANCO.Conta c ON c.TIPO = 'CORRENTE' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
                              AND RIGHT('00000' + REPLACE(REPLACE(c.NUMERO, '-', ''), '.', ''), CASE WHEN c.NUMERO_DV = '' AND LEN(REPLACE(c.NUMERO, '-', '')) > 5 THEN 6 ELSE 5 END) LIKE v.BENEFICIARIO + '%'
      INNER JOIN BANCO.Banco b ON b.ID_BANCO = c.ID_BANCO AND b.CODIGO = '748') x
WHERE x.QTD = 1
  AND NOT EXISTS (SELECT 1 FROM COBR.Convenio e WHERE e.ID_CONTA = x.ID_CONTA OR e.BENEFICIARIO = x.BENEFICIARIO);

UPDATE v SET v.ESPECIE = 'OS', v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = N'instalacao'
FROM COBR.Convenio v
WHERE v.COOPERATIVA = '0217' AND v.POSTO = '55' AND v.BENEFICIARIO IN ('73623', '77315', '94652') AND v.ESPECIE = '';

SELECT v.ID_CONVENIO, e.RAZAO_SOCIAL, c.DESCRICAO, c.NUMERO, c.NUMERO_DV, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, v.CANAL, v.ESPECIE, v.SITUACAO
FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
ORDER BY v.BENEFICIARIO;
IF (SELECT COUNT(*) FROM COBR.Convenio WHERE BENEFICIARIO IN ('73623', '77315', '94652')) <> 3
    PRINT N'ATENÇÃO: faltou convênio. Conferir a conta corrente do Sicredi da empresa.';
GO
