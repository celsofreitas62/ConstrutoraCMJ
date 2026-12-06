/*******************************************************************************
  Objeto      : carga de [MIG].[DePara_Reajuste_Grupo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Grupos de data-base do Access com parcelas de venda em aberto
                (P33a1, LOCAL com o Access de 28/11/2026): mês pelo nome do grupo
                (quando dá) e número-índice deduzido do valor atual das parcelas.
                CONFERIDO = 0 até a Renata responder o questionário P33a (os
                números conferidos com a tabela dela de 2026 já vêm 1).
                Idempotente: apaga e carrega de novo (é da migração).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DELETE FROM MIG.DePara_Reajuste_Grupo;

INSERT INTO MIG.DePara_Reajuste_Grupo (GRUPO_ACCESS, NOME_ACCESS, CODIGO_INDICE, MES_BASE, NUMERO_INDICE_BASE, CONFERIDO, OBSERVACAO)
VALUES
    (16, N'INCC-M',         'INCC-M', NULL,         3757.03, 0, N'Mês da data-base não identificado pelo nome (pergunta 1).'),
    (61, N'Orion Revenda1', 'INCC-M', NULL,         3757.03, 0, N'Mesmo número do grupo 16 (pergunta 1).'),
    (44, N'Orion Maio24',   'INCC-M', '2024-05-01', 3833.94, 0, N''),
    (51, N'Opera Jul.24',   'INCC-M', '2024-07-01', 3896.2883, 1, N'Conferido no exemplo da Renata de nov/2026 (3.896,2883).'),
    (52, N'Opera Out.24',   'INCC-M', '2024-10-01', 3971.58, 0, N''),
    (53, N'Opera Jan.25',   'INCC-M', '2025-01-01', 4037.87, 0, N''),
    (54, N'Opera Fev.25',   'INCC-M', '2025-02-01', 4058.44, 0, N'Deduzido das parcelas reajustadas; 5 parcelas nunca reajustadas (pergunta 6).'),
    (55, N'Opera Abr.25',   'INCC-M', '2025-04-01', 4097.92, 0, N''),
    (56, N'Opera Mai.25',   'INCC-M', '2025-05-01', 4108.57, 0, N''),
    (59, N'Orion Maio25',   'INCC-M', '2025-05-01', 4108.57, 0, N'Mesmo número do grupo 56.'),
    (58, N'Opera Jun.25',   'INCC-M', '2025-06-01', 4148.01, 0, N''),
    (60, N'Orion Dez2025',  'INCC-M', '2025-12-01', 4253.55, 0, N''),
    (62, N'INCC M jan26',   'INCC-M', '2026-01-01', 4280.34, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (63, N'INCC M Fev26',   'INCC-M', '2026-02-01', 4294.90, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (64, N'INCC-M jun26',   'INCC-M', '2026-06-01', 4426.02, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (66, N'INCC-M out26',   'INCC-M', '2026-10-01', 4518.31, 1, N'Igual à tabela INCC-M 2026 da Renata; ainda sem reajuste.'),
    (41, N'INCC26',         'INCC-M', NULL,         NULL,    0, N'Uma parcela vencida em 2025 (Maui, pergunta 7): fica fora do reajuste até a resposta.');
GO
