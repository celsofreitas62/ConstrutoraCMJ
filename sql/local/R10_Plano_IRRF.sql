/*******************************************************************************
  Script      : R10 - cria no plano de contas a conta "IRRF sobre aplicações
                financeiras" no subgrupo 14.1 (próximo número livre) e ajusta o
                parâmetro FIN_APLIC_PLANO_IRRF com o código dela. Idempotente:
                se a conta já existe (pela descrição), só confere o parâmetro.
                Vale no LOCAL, no ensaio e na CMJ (rodar depois da migração do
                plano de contas, no dia da virada).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0)
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @Sub INT, @Num SMALLINT, @Id INT, @Cod VARCHAR(20);
SELECT @Sub = s.ID_PLANO_SUBGRUPO
FROM CAD.Plano_Subgrupo s INNER JOIN CAD.Plano_Grupo g ON g.ID_PLANO_GRUPO = s.ID_PLANO_GRUPO
WHERE g.NUMERO = 14 AND s.NUMERO = 1;
IF @Sub IS NULL
BEGIN
    RAISERROR(N'Subgrupo 14.1 não encontrado no plano de contas. Nada foi feito.', 16, 1);
    RETURN;
END;
SELECT @Id = c.ID_PLANO_CONTA FROM CAD.Plano_Conta c WHERE c.ID_PLANO_SUBGRUPO = @Sub AND c.DESCRICAO = N'IRRF sobre aplicações financeiras';
IF @Id IS NULL
BEGIN
    SELECT @Num = ISNULL(MAX(c.NUMERO), 0) + 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_SUBGRUPO = @Sub;
    INSERT INTO CAD.Plano_Conta (ID_PLANO_SUBGRUPO, NUMERO, DESCRICAO, CONTABIL, ATIVO, USUARIO_CRIACAO)
    VALUES (@Sub, @Num, N'IRRF sobre aplicações financeiras',
            ISNULL((SELECT TOP 1 c.CONTABIL FROM CAD.Plano_Conta c WHERE c.ID_PLANO_SUBGRUPO = @Sub ORDER BY c.NUMERO DESC), 0), 1, N'instalacao');
    SET @Id = SCOPE_IDENTITY();
END;
SELECT @Cod = v.CODIGO FROM CAD.vw_CAD_Plano_Conta v WHERE v.ID_PLANO_CONTA = @Id;
UPDATE SIS.Parametro SET VALOR = @Cod WHERE CHAVE = 'FIN_APLIC_PLANO_IRRF' AND VALOR <> @Cod;
SELECT @Id AS ID_PLANO_CONTA, @Cod AS CODIGO, (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_APLIC_PLANO_IRRF') AS PARAMETRO;
