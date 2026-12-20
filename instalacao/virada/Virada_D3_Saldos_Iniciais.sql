/*******************************************************************************
  Script      : Virada_D3_Saldos_Iniciais.sql  (servidor da CMJ, DIA DA VIRADA, passo D3)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/12/2026
  Por quê     : as contas que vieram do Access já têm movimento, e a tela
                Bancos › Contas bancárias não deixa mudar o saldo inicial de conta
                com movimento (regra da tela). Este script faz a abertura de
                TODAS as contas ativas de uma vez, no dia da virada.
  O que faz   : para cada conta ativa: SALDO_INICIAL = valor do extrato e
                DT_SALDO_INICIAL = 21/12/2026. Todo o movimento antes de
                21/12/2026 (o que veio do Access) vira só histórico e não mexe
                no saldo (regra da migração). Pode rodar de novo para corrigir
                um valor (só enquanto a conta não tiver conciliação a partir de 21/12).
  Como usar   : 1) preencher na lista abaixo, no lugar de NULL, o saldo de cada
                   conta no fim do dia 20/12/2026 (= extrato do banco; caixa =
                   dinheiro contado). Ponto nos centavos, sem separador de milhar:
                   152340.17   negativo: -1520.00   conta zerada: 0
                2) SSMS > F5. Se alguma conta ficar NULL, o script recusa e
                   nada é gravado.
                3) Conferir em Bancos › Extrato e saldos.
*******************************************************************************/
USE [SISTEMACMJ];
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @DataAbertura DATE = '2026-12-21';
DECLARE @Saldo TABLE (ID_CONTA INT PRIMARY KEY, SALDO DECIMAL(18,2) NULL);
INSERT INTO @Saldo (ID_CONTA, SALDO) VALUES
--   conta, saldo em 20/12/2026     empresa | conta | tipo
    ( 5, NULL         ), -- Construtora Marcilio Judice | Caixa Construtora   | CAIXA
    (24, NULL         ), -- Construtora Marcilio Judice | Caixa contábil      | CAIXA
    ( 1, NULL         ), -- Construtora Marcilio Judice | Itaú Construtora    | CORRENTE
    ( 7, NULL         ), -- Construtora Marcilio Judice | Itaú Construtora 2  | CORRENTE
    ( 6, NULL         ), -- Construtora Marcilio Judice | Permuta             | PERMUTA
    (20, NULL         ), -- Construtora Marcilio Judice | Sicredi Construtora | CORRENTE
    (36, NULL         ), -- Holding Judice e Filhos     | Caixa               | CAIXA
    (21, NULL         ), -- Holding Judice e Filhos     | Caixa Holding       | CAIXA
    (28, NULL         ), -- Holding Judice e Filhos     | Caixa contábil      | CAIXA
    (22, NULL         ), -- Holding Judice e Filhos     | Sicredi Holding     | CORRENTE
    (25, NULL         ), -- Ilha das Galès              | Caixa contábil      | CAIXA
    (10, NULL         ), -- Ilha das Galès              | Itaú Ilha das Galès | CORRENTE
    (34, NULL         ), -- La Sante                    | Caixa               | CAIXA
    (26, NULL         ), -- La Sante                    | Caixa contábil      | CAIXA
    (11, NULL         ), -- La Sante                    | Itaú La Sante       | CORRENTE
    (19, NULL         ), -- Maui                        | Caixa Maui          | CAIXA
    (30, NULL         ), -- Maui                        | Caixa contábil      | CAIXA
    (14, NULL         ), -- Maui                        | Itaú Maui           | CORRENTE
    (38, NULL         ), -- Music                       | Caixa               | CAIXA
    (33, NULL         ), -- Music                       | Caixa contábil      | CAIXA
    (23, NULL         ), -- Music                       | Sicredi Music       | CORRENTE
    (18, NULL         ), -- Opera                       | Caixa Opera         | CAIXA
    (32, NULL         ), -- Opera                       | Caixa contábil      | CAIXA
    (17, NULL         ), -- Opera                       | Sicredi Opera       | CORRENTE
    (16, NULL         ), -- Orion                       | Caixa Orion         | CAIXA
    (31, NULL         ), -- Orion                       | Caixa contábil      | CAIXA
    (15, NULL         ), -- Orion                       | Sicredi Orion       | CORRENTE
    (37, NULL         ), -- Res. Square                 | Caixa               | CAIXA
    (29, NULL         ), -- Res. Square                 | Caixa contábil      | CAIXA
    (13, NULL         ), -- Res. Square                 | Itaú Square         | CORRENTE
    (35, NULL         ), -- Villagio Allegro            | Caixa               | CAIXA
    (27, NULL         )  -- Villagio Allegro            | Caixa contábil      | CAIXA;

IF EXISTS (SELECT 1 FROM @Saldo WHERE SALDO IS NULL)
BEGIN
    SELECT s.ID_CONTA, c.DESCRICAO, e.NOME_FANTASIA AS EMPRESA, N'FALTA PREENCHER' AS SITUACAO
    FROM @Saldo s JOIN BANCO.Conta c ON c.ID_CONTA = s.ID_CONTA JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
    WHERE s.SALDO IS NULL;
    RAISERROR(N'Há contas sem saldo preenchido (lista acima). Nada foi gravado.', 16, 1);
    RETURN;
END;
IF EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
           AND NOT EXISTS (SELECT 1 FROM @Saldo s WHERE s.ID_CONTA = c.ID_CONTA))
BEGIN
    SELECT c.ID_CONTA, c.DESCRICAO, N'CONTA ATIVA FORA DA LISTA' AS SITUACAO FROM BANCO.Conta c
    WHERE c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND NOT EXISTS (SELECT 1 FROM @Saldo s WHERE s.ID_CONTA = c.ID_CONTA);
    RAISERROR(N'Há conta ativa fora da lista (acima): avise o Claude. Nada foi gravado.', 16, 1);
    RETURN;
END;

BEGIN TRAN;
UPDATE c
   SET c.SALDO_INICIAL     = s.SALDO,
       c.DT_SALDO_INICIAL  = @DataAbertura,
       c.DT_ALTERACAO      = SYSDATETIME(),
       c.USUARIO_ALTERACAO = N'virada D3'
FROM BANCO.Conta c
INNER JOIN @Saldo s ON s.ID_CONTA = c.ID_CONTA;
COMMIT;

SELECT e.NOME_FANTASIA AS EMPRESA, c.DESCRICAO AS CONTA, c.TIPO, c.SALDO_INICIAL, c.DT_SALDO_INICIAL,
       x.SALDO AS SALDO_EM_21_12
FROM BANCO.Conta c
INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
CROSS APPLY BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, '2026-12-21') x
WHERE c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
ORDER BY e.NOME_FANTASIA, c.DESCRICAO;
GO
