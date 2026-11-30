/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conta_Identificar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Acha a conta bancária do sistema pelos dados que vêm dentro do
                arquivo OFX (etapa 04i1; decisão de 17/11/2026: a conta é
                identificada pelo banco/agência/conta do arquivo, nunca pelo
                nome do arquivo). Fonte única: a importação e a tela usam
                esta função.
                Compara só os dígitos, sem zeros à esquerda:
                  banco    código do banco (BANKID "0748" = 748); vazio = não
                           compara;
                  agência  com ou sem o dígito; vazio = não compara;
                  conta    número com dígito, número sem dígito, ou agência +
                           número (+ dígito) juntos (há bancos que mandam
                           assim no ACCTID), com ou sem zeros entre a
                           agência e o número (Sicredi).
                PRIORIDADE 1 = número com dígito e agência conferidos;
                2 = demais acertos. Só contas ativas, fora da lixeira e com
                banco (caixa e permuta não têm extrato).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2 (achado nos OFX reais do Sicredi): o
                        Sicredi manda o ACCTID como agência + zeros + número
                        com dígito, sem BRANCHID (ex.: 2170000000736235 =
                        agência 0217, conta 73623-5). Aceita agência no
                        começo e o resto, sem zeros à esquerda, igual ao
                        número com ou sem dígito; com o dígito é
                        PRIORIDADE 1 (agência conferida dentro da conta).

  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Conta_Identificar('0748', '0217', '73623-5');
    -- SELECT * FROM BANCO.fn_BANCO_Conta_Identificar('748', '', '2170000000736235');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conta_Identificar] (@BancoOfx VARCHAR(10), @AgenciaOfx VARCHAR(20), @ContaOfx VARCHAR(30))
RETURNS TABLE
AS
RETURN
    WITH Arq AS
    (
        SELECT B = SUBSTRING(d.B, PATINDEX('%[^0]%', d.B + 'x'), 10),
               A = SUBSTRING(d.A, PATINDEX('%[^0]%', d.A + 'x'), 20),
               C = SUBSTRING(d.C, PATINDEX('%[^0]%', d.C + 'x'), 30)
        FROM (SELECT B = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@BancoOfx, ''),   '-', ''), '.', ''), ' ', ''), '/', ''),
                     A = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@AgenciaOfx, ''), '-', ''), '.', ''), ' ', ''), '/', ''),
                     C = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@ContaOfx, ''),   '-', ''), '.', ''), ' ', ''), '/', '')) d
    ),
    Cta AS
    (
        SELECT c.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, c.TIPO, c.CONCILIA, c.DT_SALDO_INICIAL,
               BCO  = SUBSTRING(b.CODIGO, PATINDEX('%[^0]%', b.CODIGO + 'x'), 10),
               AG   = SUBSTRING(n.AG, PATINDEX('%[^0]%', n.AG + 'x'), 20),
               AGDV = SUBSTRING(n.AG + n.AGDV, PATINDEX('%[^0]%', n.AG + n.AGDV + 'x'), 22),
               NUM  = SUBSTRING(n.NUM, PATINDEX('%[^0]%', n.NUM + 'x'), 30),
               NUMDV = SUBSTRING(n.NUM + n.NUMDV, PATINDEX('%[^0]%', n.NUM + n.NUMDV + 'x'), 32),
               AGNUM = SUBSTRING(n.AG + n.NUM, PATINDEX('%[^0]%', n.AG + n.NUM + 'x'), 50),
               AGNUMDV = SUBSTRING(n.AG + n.NUM + n.NUMDV, PATINDEX('%[^0]%', n.AG + n.NUM + n.NUMDV + 'x'), 52)
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY (SELECT AG    = REPLACE(REPLACE(REPLACE(c.AGENCIA,    '-', ''), '.', ''), ' ', ''),
                            AGDV  = REPLACE(REPLACE(REPLACE(c.AGENCIA_DV, '-', ''), '.', ''), ' ', ''),
                            NUM   = REPLACE(REPLACE(REPLACE(c.NUMERO,     '-', ''), '.', ''), ' ', ''),
                            NUMDV = REPLACE(REPLACE(REPLACE(c.NUMERO_DV,  '-', ''), '.', ''), ' ', '')) n
        WHERE c.ATIVO = 1
          AND c.DT_EXCLUSAO IS NULL
    )
    SELECT x.ID_CONTA, x.ID_EMPRESA, x.DESCRICAO, x.TIPO, x.CONCILIA, x.DT_SALDO_INICIAL,
           CAST(CASE WHEN a.C = x.NUMDV AND a.A <> '' THEN 1
                     WHEN r.RESTO = x.NUMDV THEN 1
                     ELSE 2 END AS TINYINT) AS PRIORIDADE
    FROM Cta x
    CROSS JOIN Arq a
    -- agência no começo do ACCTID e o resto sem os zeros do meio (Sicredi)
    CROSS APPLY (SELECT RESTO = CASE WHEN x.AG <> '' AND LEN(a.C) > LEN(x.AG) AND LEFT(a.C, LEN(x.AG)) = x.AG
                                     THEN SUBSTRING(SUBSTRING(a.C, LEN(x.AG) + 1, 50), PATINDEX('%[^0]%', SUBSTRING(a.C, LEN(x.AG) + 1, 50) + 'x'), 50)
                                     ELSE '' END) r
    WHERE a.C <> ''
      AND x.NUM <> ''
      AND (a.B = '' OR a.B = x.BCO)
      AND (a.A = '' OR a.A IN (x.AG, x.AGDV))
      AND (a.C IN (x.NUMDV, x.NUM, x.AGNUM, x.AGNUMDV)
           OR (r.RESTO <> '' AND r.RESTO IN (x.NUMDV, x.NUM)));
GO
