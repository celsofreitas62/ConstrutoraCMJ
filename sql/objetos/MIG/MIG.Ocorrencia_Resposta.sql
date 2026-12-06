/*******************************************************************************
  Objeto      : [MIG].[Ocorrencia_Resposta]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Respostas da CMJ (Renata) à conferência das ocorrências mensais
                do Access (P02c2; documento
                CashBookCMJ/Ocorrencias_Mensais/Conferencia_Ocorrencias_Mensais_CMJ_P02cRESPONDIDO.docx,
                06/12/2026). Uma linha por ocorrência com resposta diferente de
                "continua como está": CONTINUA = 0 e sem centro de destino
                encerra; CENTRO_DESTINO = código do centro de custo para onde a
                ocorrência muda ("Mudar para empresa 68-Opera": continua no
                centro novo, com a conta bancária que as outras ocorrências
                daquele centro usam); VALOR_ESTIMADO = 1 marca o valor como
                estimado ("Preciso lembrar que tenho que pagar essa despesa.
                Não atualizo o valor em ocorrências"). Lida pela
                MIG.MIG_Ocorrencias_Processar (v1.2). Schema MIG: só migração,
                não entra no MASTER.
  Changelog:
    v1.0 (06/12/2026) - Criação (P02c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MIG.Ocorrencia_Resposta', N'U') IS NULL
BEGIN
    CREATE TABLE [MIG].[Ocorrencia_Resposta]
    (
        CODIGO_ACCESS    INT            NOT NULL,
        CONTINUA         BIT            NOT NULL,
        CENTRO_DESTINO   VARCHAR(20)    NULL,
        VALOR_ESTIMADO   BIT            NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_ESTIMADO DEFAULT (0),
        OBSERVACAO       NVARCHAR(400)  NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_OBS DEFAULT (N''),
        FONTE            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_FONTE DEFAULT (N''),
        DT_CRIACAO       DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_DT DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Ocorrencia_Resposta PRIMARY KEY (CODIGO_ACCESS)
    );
END;
GO
