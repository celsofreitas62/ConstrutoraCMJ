/*******************************************************************************
  Objeto      : [MIG].[DePara_Livro] e carga
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 12/12/2026
  Descrição   : Livro caixa contábil na migração (P02g M2b2, aprovado pelo Celso
                em 12/12/2026): qual EmpVinculada do Access é o livro de cada
                empresa (pelo CNPJ) e o saldo oficial do livro na data de corte
                (saldos de 31/10/2026 da Renata, conferidos com o contador;
                valor vazio = calculado do Access pela mesma regra do
                "Extrato Movimento Contábil"). Regra descoberta em 12/12/2026:
                o livro da empresa = linhas integradas e pagas da sua
                EmpVinculada, em todas as contas (confere ao centavo na
                Holding, Orion e Opera em 31/10/2026).
                Só insere ou acerta as linhas desta carga.
  Changelog:
    v1.0 (12/12/2026) - Criação (P02g M2b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[MIG].[DePara_Livro]', N'U') IS NULL
BEGIN
    CREATE TABLE [MIG].[DePara_Livro]
    (
        CODIGO_VINCULADA  INT            NOT NULL CONSTRAINT PK_DePara_Livro PRIMARY KEY,
        CNPJ              VARCHAR(14)    NOT NULL,
        DT_CORTE          DATE           NOT NULL,
        SALDO_CORTE       DECIMAL(18,2)  NULL,
        OBSERVACAO        NVARCHAR(200)  NOT NULL CONSTRAINT DF_DePara_Livro_OBS DEFAULT (N'')
    );
END;
GO

MERGE MIG.DePara_Livro AS d
USING (VALUES
    (6,  '25686528000197', CAST('2026-10-31' AS DATE), CAST(1259769.69 AS DECIMAL(18,2)), N'Construtora: saldo da Renata (Access calcula 1.255.011,83)'),
    (62, '27546995000147', CAST('2026-10-31' AS DATE), CAST(178210.07 AS DECIMAL(18,2)),  N'Holding: saldo da Renata'),
    (75, '52095394000102', CAST('2026-10-31' AS DATE), CAST(1993227.48 AS DECIMAL(18,2)), N'Orion: saldo da Renata'),
    (77, '56304064000130', CAST('2026-10-31' AS DATE), CAST(1709872.97 AS DECIMAL(18,2)), N'Opera: saldo da Renata'),
    (78, '68542803000101', CAST('2026-10-31' AS DATE), CAST(NULL AS DECIMAL(18,2)),       N'Music: sem saldo informado; calculado do Access')
) AS v (CODIGO_VINCULADA, CNPJ, DT_CORTE, SALDO_CORTE, OBSERVACAO)
ON d.CODIGO_VINCULADA = v.CODIGO_VINCULADA
WHEN MATCHED AND (d.CNPJ <> v.CNPJ OR d.DT_CORTE <> v.DT_CORTE OR ISNULL(d.SALDO_CORTE, -1) <> ISNULL(v.SALDO_CORTE, -1) OR d.OBSERVACAO <> v.OBSERVACAO)
    THEN UPDATE SET d.CNPJ = v.CNPJ, d.DT_CORTE = v.DT_CORTE, d.SALDO_CORTE = v.SALDO_CORTE, d.OBSERVACAO = v.OBSERVACAO
WHEN NOT MATCHED
    THEN INSERT (CODIGO_VINCULADA, CNPJ, DT_CORTE, SALDO_CORTE, OBSERVACAO) VALUES (v.CODIGO_VINCULADA, v.CNPJ, v.DT_CORTE, v.SALDO_CORTE, v.OBSERVACAO);
GO
