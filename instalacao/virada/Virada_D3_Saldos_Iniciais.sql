/*******************************************************************************
  Script      : Virada_D3_Saldos_Iniciais.sql  (servidor da CMJ, DIA DA VIRADA, passo D3)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/12/2026. Valores da Renata (Virada_Renata_Preencher.xlsx, 20/12 11h21).
  Por quê     : as contas que vieram do Access já têm movimento, e a tela
                Bancos › Contas bancárias não deixa mudar o saldo inicial de conta
                com movimento (regra da tela). Este script faz a abertura de
                TODAS as contas ativas de uma vez, no dia da virada.
  O que faz   : para cada conta ativa: SALDO_INICIAL = valor do extrato e
                DT_SALDO_INICIAL = 21/12/2026. Todo o movimento antes de
                21/12/2026 (o que veio do Access) vira só histórico e não mexe
                no saldo (regra da migração). Pode rodar de novo para corrigir
                um valor (só enquanto a conta não tiver conciliação a partir de 21/12).
  Parte 2 (D4): grupos de e-mail com as respostas da Renata (20/12):
                CONTABILIDADE = contabil6@camilocontabilidade.com.br (setor
                contábil: livro caixa e extratos); SISTEMA_AVISO + escritorio.cmj@gmail.com
                (resumo diário das 07h30 e alertas). Idempotente.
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
-- Holding: conta "Caixa" (nº 36, sem movimento) desativada a pedido da Renata (20/12/2026).
UPDATE BANCO.Conta SET ATIVO = 0, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'virada D3'
WHERE ID_CONTA = 36 AND ATIVO = 1 AND NOT EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_CONTA = 36);
DECLARE @Saldo TABLE (ID_CONTA INT PRIMARY KEY, SALDO DECIMAL(18,2) NULL);
INSERT INTO @Saldo (ID_CONTA, SALDO) VALUES
--   conta, saldo em 20/12/2026     empresa | conta | tipo
    ( 5,         0.00), -- Construtora Marcilio Judice | Caixa Construtora   | CAIXA
    (24,         0.00), -- Construtora Marcilio Judice | Caixa contábil      | CAIXA  <- Renata deixou em branco: 0 provisório (Celso, 20/12)
    ( 1,         0.00), -- Construtora Marcilio Judice | Itaú Construtora    | CORRENTE
    ( 7,         0.00), -- Construtora Marcilio Judice | Itaú Construtora 2  | CORRENTE
    ( 6,         0.00), -- Construtora Marcilio Judice | Permuta             | PERMUTA
    (20,         0.00), -- Construtora Marcilio Judice | Sicredi Construtora | CORRENTE
    (21,         0.00), -- Holding Judice e Filhos     | Caixa Holding       | CAIXA
    (28,         0.00), -- Holding Judice e Filhos     | Caixa contábil      | CAIXA  <- Renata deixou em branco: 0 provisório (Celso, 20/12)
    (22,       462.22), -- Holding Judice e Filhos     | Sicredi Holding     | CORRENTE
    (25,         0.00), -- Ilha das Galès              | Caixa contábil      | CAIXA
    (10,         0.00), -- Ilha das Galès              | Itaú Ilha das Galès | CORRENTE
    (34,         0.00), -- La Sante                    | Caixa               | CAIXA
    (26,         0.00), -- La Sante                    | Caixa contábil      | CAIXA
    (11,         0.00), -- La Sante                    | Itaú La Sante       | CORRENTE
    (19,         0.00), -- Maui                        | Caixa Maui          | CAIXA
    (30,         0.00), -- Maui                        | Caixa contábil      | CAIXA
    (14,         0.00), -- Maui                        | Itaú Maui           | CORRENTE
    (38,         0.00), -- Music                       | Caixa               | CAIXA
    (33,         0.00), -- Music                       | Caixa contábil      | CAIXA  <- Renata deixou em branco: 0 provisório (Celso, 20/12)
    (23,      4316.19), -- Music                       | Sicredi Music       | CORRENTE
    (18,         0.00), -- Opera                       | Caixa Opera         | CAIXA
    (32,         0.00), -- Opera                       | Caixa contábil      | CAIXA  <- Renata deixou em branco: 0 provisório (Celso, 20/12)
    (17,       234.47), -- Opera                       | Sicredi Opera       | CORRENTE
    (16,         0.00), -- Orion                       | Caixa Orion         | CAIXA
    (31,         0.00), -- Orion                       | Caixa contábil      | CAIXA  <- Renata deixou em branco: 0 provisório (Celso, 20/12)
    (15,     12278.14), -- Orion                       | Sicredi Orion       | CORRENTE
    (37,         0.00), -- Res. Square                 | Caixa               | CAIXA
    (29,         0.00), -- Res. Square                 | Caixa contábil      | CAIXA
    (13,         0.00), -- Res. Square                 | Itaú Square         | CORRENTE
    (35,         0.00), -- Villagio Allegro            | Caixa               | CAIXA
    (27,         0.00); -- Villagio Allegro            | Caixa contábil      | CAIXA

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

-- ===================== PARTE 2 (D4): grupos de e-mail =====================
SET NOCOUNT ON;
DECLARE @Dest TABLE (GRUPO VARCHAR(30), EMAIL NVARCHAR(256), NOME NVARCHAR(100));
INSERT INTO @Dest VALUES
    ('CONTABILIDADE', N'contabil6@camilocontabilidade.com.br', N'Camilo Contabilidade - setor contábil'),
    ('SISTEMA_AVISO', N'escritorio.cmj@gmail.com',             N'Renata (escritório CMJ)');
INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME)
SELECT g.ID_GRUPO_EMAIL, d.EMAIL, d.NOME
FROM @Dest d INNER JOIN SIS.Grupo_Email g ON g.CODIGO = d.GRUPO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario x WHERE x.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL AND x.EMAIL = d.EMAIL);
UPDATE x SET x.ATIVO = 1 FROM SIS.Grupo_Email_Destinatario x INNER JOIN SIS.Grupo_Email g ON g.ID_GRUPO_EMAIL = x.ID_GRUPO_EMAIL
INNER JOIN @Dest d ON d.GRUPO = g.CODIGO AND d.EMAIL = x.EMAIL WHERE x.ATIVO = 0;
SELECT g.CODIGO AS GRUPO, (SELECT STRING_AGG(x.EMAIL, N'; ') FROM SIS.Grupo_Email_Destinatario x
        WHERE x.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL AND x.ATIVO = 1) AS DESTINATARIOS
FROM SIS.Grupo_Email g WHERE g.ATIVO = 1 ORDER BY g.CODIGO;
GO
