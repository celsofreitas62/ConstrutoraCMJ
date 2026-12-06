/*******************************************************************************
  Objeto      : [MIG].[DePara_Reajuste_Grupo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : De-para dos "índices" do Access (que na prática são grupos de
                data-base dos contratos: "Opera Jul.24", "INCC-M out26"...) para
                o índice do sistema, o mês e o número-índice da data-base
                (P33a1). Os números foram deduzidos do valor atual das parcelas
                em aberto (valor ÷ valor original = fator do último reajuste do
                Access, feito com out/26 = 4.518,31) e vão para a Renata
                conferir (questionário P33a, pergunta 1); CONFERIDO = 1 quando
                ela confirmar. Lida pela MIG.MIG_Reajuste_Processar.
                Schema MIG: só migração, não entra no MASTER.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MIG.DePara_Reajuste_Grupo', N'U') IS NULL
BEGIN
    CREATE TABLE [MIG].[DePara_Reajuste_Grupo]
    (
        GRUPO_ACCESS        INT            NOT NULL,
        NOME_ACCESS         NVARCHAR(60)   NOT NULL,
        CODIGO_INDICE       VARCHAR(20)    NOT NULL CONSTRAINT DF_DePara_Reajuste_INDICE DEFAULT ('INCC-M'),
        MES_BASE            DATE           NULL,
        NUMERO_INDICE_BASE  DECIMAL(18,6)  NULL,
        CONFERIDO           BIT            NOT NULL CONSTRAINT DF_DePara_Reajuste_CONFERIDO DEFAULT (0),
        OBSERVACAO          NVARCHAR(400)  NOT NULL CONSTRAINT DF_DePara_Reajuste_OBS DEFAULT (N''),
        CONSTRAINT PK_DePara_Reajuste_Grupo PRIMARY KEY (GRUPO_ACCESS)
    );
END;
GO
