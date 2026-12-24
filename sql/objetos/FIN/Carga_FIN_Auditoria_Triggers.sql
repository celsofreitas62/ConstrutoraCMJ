/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do FIN e do BANCO (03c)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de negócio da 03c. Não
                entram: Arquivo_Morto (só consulta, carga da migração) e as linhas
                do extrato (vêm do arquivo do banco). CAD.Empresa é regerada por
                causa da coluna nova PASTA_OFX.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): FIN.Pendencia_Tipo e
                        FIN.Lancamento_Pendencia.
    v1.2 (26/11/2026) - Etapa 04g: BANCO.Caixa_Fechamento.
    v1.3 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao.
    v1.4 (05/12/2026) - P02a: FIN.Ocorrencia (o controle da geração,
                        ULTIMA_COMPETENCIA e QTD_GERADAS, fica no registro da
                        própria geração).
    v1.5 (06/12/2026) - P33a1: FIN.Parcela_Reajuste.
    v1.6 (06/12/2026) - P33a2: FIN.Reajuste (os itens não mudam depois de gravados).
    v1.7 (06/12/2026) - P33b1: FIN.Livro_Abertura. P33b2: FIN.Livro_Entrega.
    v1.8 (22/12/2026) - P29a: FIN.Recibo (os itens não mudam depois de gravados).
    v1.9 (23/12/2026) - R27a: FIN.Reajuste_Dados (os itens não mudam depois de gravados).
    v2.0 (24/12/2026) - P09a: FIN.Credito e FIN.Credito_Uso.
    v2.1 (24/12/2026) - P40a: FIN.Renegociacao.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Historico_Padrao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Mes_Fechado',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Transferencia',    @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Movimento',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Baixa',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Pendencia_Tipo',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento_Pendencia', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Caixa_Fechamento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Regra_Classificacao', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Ocorrencia', @Criar = 1, @CamposIgnorados = N'ULTIMA_COMPETENCIA,QTD_GERADAS';
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela_Reajuste', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Abertura', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Entrega', @Criar = 1, @CamposIgnorados = N'DT_AVISO_DESATUALIZADA';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Recibo', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste_Dados', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Credito', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Credito_Uso', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Renegociacao', @Criar = 1;
GO
