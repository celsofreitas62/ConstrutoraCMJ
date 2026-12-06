/*******************************************************************************
  Objeto      : carga de [MIG].[Ocorrencia_Resposta]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Respostas da Renata (06/12/2026) à conferência das 135
                ocorrências mensais (P02c2): 32 linhas diferentes de "Sim" sem
                observação: 3 encerram, 4 mudam para o centro 68 (Opera) e
                25 ficam com o valor estimado. Idempotente: apaga e carrega de
                novo (é da migração, não do usuário).
  Changelog:
    v1.0 (06/12/2026) - Criação (P02c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DELETE FROM MIG.Ocorrencia_Resposta;

INSERT INTO MIG.Ocorrencia_Resposta (CODIGO_ACCESS, CONTINUA, CENTRO_DESTINO, VALOR_ESTIMADO, OBSERVACAO, FONTE)
SELECT v.N, v.C, v.D, v.E, v.O, N'Conferencia_Ocorrencias_Mensais_CMJ_P02cRESPONDIDO.docx (Renata, 06/12/2026)'
FROM (VALUES
        (1041, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (971, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (941, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (1062, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (927, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (949, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (943, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (993, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (944, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (950, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (947, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (948, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (1022, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1040, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (970, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (1077, 0, NULL, 0, N''),
        (1021, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1014, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (988, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1019, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (992, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1004, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (999, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (987, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1028, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (989, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1024, 0, NULL, 0, N''),
        (1082, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1076, 0, NULL, 0, N''),
        (840, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (13, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (495, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.')
     ) v (N, C, D, E, O);
GO
