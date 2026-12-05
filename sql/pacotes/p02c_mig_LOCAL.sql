/*******************************************************************************
  Pacote      : P02c - migracao das ocorrencias mensais do Access (schema MIG: Access_Ocorrencias, Access_Ocorrencias_AnoMes, carga com @Somente, MIG_Ocorrencias_Processar). NAO vai para o MASTER
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p02a e p02b já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P02c_Migracao_Ocorrencias_LOCAL.sql (prévia; depois com @Executar = 1).
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.Tabelas_Access.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG] (schema) e tabelas cruas do Access
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Uma tabela por arquivo exportado do Access, com as colunas
                exatamente como no CSV (tudo texto: a conversão de tipo é feita
                depois, por regra). Recarregadas a cada ensaio por
                MIG.MIG_Carga_Processar. Movimento e arquivo morto têm a mesma
                estrutura: Access_Movimento (movimento atual) e
                Access_ArquivoMorto.
                Schema MIG: só migração, NÃO entra no MASTER (regra 60).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c, ensaio da migração).
    v1.1 (05/12/2026) - P02c: Access_Ocorrencias (tabela "Ocorrencias Mensais")
                        e Access_Ocorrencias_AnoMes (último ano/mês gerado).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF SCHEMA_ID(N'MIG') IS NULL EXEC (N'CREATE SCHEMA [MIG] AUTHORIZATION [dbo];');
GO

IF OBJECT_ID(N'[MIG].[Access_Movimento]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Movimento]
    (
        [NumMovimento] NVARCHAR(1000) NULL,
        [EmpVinculada] NVARCHAR(1000) NULL,
        [CodigoParceiro] NVARCHAR(1000) NULL,
        [CodHistorico] NVARCHAR(1000) NULL,
        [DataMovto] NVARCHAR(1000) NULL,
        [ValorDebito] NVARCHAR(1000) NULL,
        [ValorCredito] NVARCHAR(1000) NULL,
        [Complemento] NVARCHAR(1000) NULL,
        [Plano1] NVARCHAR(1000) NULL,
        [Plano2] NVARCHAR(1000) NULL,
        [Plano3] NVARCHAR(1000) NULL,
        [ContaFinanceira] NVARCHAR(1000) NULL,
        [Confirmado] NVARCHAR(1000) NULL,
        [Integracao] NVARCHAR(1000) NULL,
        [DataPagto] NVARCHAR(1000) NULL,
        [DataVencto] NVARCHAR(1000) NULL,
        [MovPagtoLote] NVARCHAR(1000) NULL,
        [SelPagtoLote] NVARCHAR(1000) NULL,
        [Observacao] NVARCHAR(MAX) NULL,
        [NumDoc] NVARCHAR(1000) NULL,
        [CodImovel] NVARCHAR(1000) NULL,
        [AgrupadorVenda] NVARCHAR(1000) NULL,
        [ClassificacaoVenda] NVARCHAR(1000) NULL,
        [SofreReajuste] NVARCHAR(1000) NULL,
        [IndiceReajuste] NVARCHAR(1000) NULL,
        [CodAtribuiParceiro] NVARCHAR(1000) NULL,
        [CodAtribuiEmpresa] NVARCHAR(1000) NULL,
        [CodAnteriorParceiro] NVARCHAR(1000) NULL,
        [CodAnteriorEmpresa] NVARCHAR(1000) NULL,
        [Efetuado] NVARCHAR(1000) NULL,
        [LinkVenda] NVARCHAR(1000) NULL,
        [PagoAntecipado] NVARCHAR(1000) NULL,
        [ValorReajustado] NVARCHAR(1000) NULL,
        [ReferenteNotaFiscal] NVARCHAR(1000) NULL,
        [PagamentoLote] NVARCHAR(1000) NULL,
        [PadraoRelatorio] NVARCHAR(1000) NULL,
        [SomenteIntegracao] NVARCHAR(1000) NULL,
        [AnoOcorrenciaMensal] NVARCHAR(1000) NULL,
        [MesOcorrenciaMensal] NVARCHAR(1000) NULL,
        [EmitirCheque] NVARCHAR(1000) NULL,
        [ChequeEmitido] NVARCHAR(1000) NULL,
        [ValorOriginalImovel] NVARCHAR(1000) NULL,
        [CodigoCondPagto] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_ArquivoMorto]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_ArquivoMorto]
    (
        [NumMovimento] NVARCHAR(1000) NULL,
        [EmpVinculada] NVARCHAR(1000) NULL,
        [CodigoParceiro] NVARCHAR(1000) NULL,
        [CodHistorico] NVARCHAR(1000) NULL,
        [DataMovto] NVARCHAR(1000) NULL,
        [ValorDebito] NVARCHAR(1000) NULL,
        [ValorCredito] NVARCHAR(1000) NULL,
        [Complemento] NVARCHAR(1000) NULL,
        [Plano1] NVARCHAR(1000) NULL,
        [Plano2] NVARCHAR(1000) NULL,
        [Plano3] NVARCHAR(1000) NULL,
        [ContaFinanceira] NVARCHAR(1000) NULL,
        [Confirmado] NVARCHAR(1000) NULL,
        [Integracao] NVARCHAR(1000) NULL,
        [DataPagto] NVARCHAR(1000) NULL,
        [DataVencto] NVARCHAR(1000) NULL,
        [MovPagtoLote] NVARCHAR(1000) NULL,
        [SelPagtoLote] NVARCHAR(1000) NULL,
        [Observacao] NVARCHAR(MAX) NULL,
        [NumDoc] NVARCHAR(1000) NULL,
        [CodImovel] NVARCHAR(1000) NULL,
        [AgrupadorVenda] NVARCHAR(1000) NULL,
        [ClassificacaoVenda] NVARCHAR(1000) NULL,
        [SofreReajuste] NVARCHAR(1000) NULL,
        [IndiceReajuste] NVARCHAR(1000) NULL,
        [CodAtribuiParceiro] NVARCHAR(1000) NULL,
        [CodAtribuiEmpresa] NVARCHAR(1000) NULL,
        [CodAnteriorParceiro] NVARCHAR(1000) NULL,
        [CodAnteriorEmpresa] NVARCHAR(1000) NULL,
        [Efetuado] NVARCHAR(1000) NULL,
        [LinkVenda] NVARCHAR(1000) NULL,
        [PagoAntecipado] NVARCHAR(1000) NULL,
        [ValorReajustado] NVARCHAR(1000) NULL,
        [ReferenteNotaFiscal] NVARCHAR(1000) NULL,
        [PagamentoLote] NVARCHAR(1000) NULL,
        [PadraoRelatorio] NVARCHAR(1000) NULL,
        [SomenteIntegracao] NVARCHAR(1000) NULL,
        [AnoOcorrenciaMensal] NVARCHAR(1000) NULL,
        [MesOcorrenciaMensal] NVARCHAR(1000) NULL,
        [EmitirCheque] NVARCHAR(1000) NULL,
        [ChequeEmitido] NVARCHAR(1000) NULL,
        [ValorOriginalImovel] NVARCHAR(1000) NULL,
        [CodigoCondPagto] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Parceiros]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Parceiros]
    (
        [CodigoParceiro] NVARCHAR(1000) NULL,
        [NomeParceiro] NVARCHAR(1000) NULL,
        [Cliente] NVARCHAR(1000) NULL,
        [Fornecedor] NVARCHAR(1000) NULL,
        [Funcionario] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL,
        [Endereco] NVARCHAR(1000) NULL,
        [Bairro] NVARCHAR(1000) NULL,
        [Cidade] NVARCHAR(1000) NULL,
        [Estado] NVARCHAR(1000) NULL,
        [CEP] NVARCHAR(1000) NULL,
        [Telefone] NVARCHAR(1000) NULL,
        [Fax] NVARCHAR(1000) NULL,
        [Ramal] NVARCHAR(1000) NULL,
        [Contato] NVARCHAR(1000) NULL,
        [IE] NVARCHAR(1000) NULL,
        [CNPJ] NVARCHAR(1000) NULL,
        [Email] NVARCHAR(1000) NULL,
        [TelefoneComercial] NVARCHAR(1000) NULL,
        [Trabalho] NVARCHAR(1000) NULL,
        [CPF] NVARCHAR(1000) NULL,
        [RG] NVARCHAR(1000) NULL,
        [Observacoes] NVARCHAR(MAX) NULL,
        [AplicarReajuste] NVARCHAR(1000) NULL,
        [PagtoLote] NVARCHAR(1000) NULL,
        [Inativo] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_EmpVinculada]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_EmpVinculada]
    (
        [CodigoVinculada] NVARCHAR(1000) NULL,
        [CodigoMaster] NVARCHAR(1000) NULL,
        [NomeVinculada] NVARCHAR(1000) NULL,
        [CNPJ] NVARCHAR(1000) NULL,
        [PercentualAdm] NVARCHAR(1000) NULL,
        [FinanceiraPadrao] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL,
        [Administracao] NVARCHAR(1000) NULL,
        [ImovelEmVenda] NVARCHAR(1000) NULL,
        [Contabil] NVARCHAR(1000) NULL,
        [SdoInicialDespesas] NVARCHAR(1000) NULL,
        [SdoInicialReceitas] NVARCHAR(1000) NULL,
        [CEI] NVARCHAR(1000) NULL,
        [Custos] NVARCHAR(1000) NULL,
        [DataInicialCustos] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_EmpMaster]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_EmpMaster]
    (
        [CodigoMaster] NVARCHAR(1000) NULL,
        [NomeMaster] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL,
        [CNPJ] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Contas_Financeiras]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Contas_Financeiras]
    (
        [CodigoConta] NVARCHAR(1000) NULL,
        [Descricao] NVARCHAR(1000) NULL,
        [Numero Conta] NVARCHAR(1000) NULL,
        [Limite Credito] NVARCHAR(1000) NULL,
        [Tipo Conta] NVARCHAR(1000) NULL,
        [Conciliacao] NVARCHAR(1000) NULL,
        [NaoListarResumo] NVARCHAR(1000) NULL,
        [Observacao] NVARCHAR(MAX) NULL,
        [Master] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Plano1]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Plano1]
    (
        [Plano1] NVARCHAR(1000) NULL,
        [DescricaoPlano1] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL,
        [OrdemCusto] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Plano2]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Plano2]
    (
        [Plano1] NVARCHAR(1000) NULL,
        [Plano2] NVARCHAR(1000) NULL,
        [DescricaoPlano2] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL,
        [RelatorioCustos] NVARCHAR(1000) NULL,
        [Ativo] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Plano3]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Plano3]
    (
        [Plano2] NVARCHAR(1000) NULL,
        [Plano3] NVARCHAR(1000) NULL,
        [DescricaoPlano3] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Historico]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Historico]
    (
        [CodHistorico] NVARCHAR(1000) NULL,
        [Descricao] NVARCHAR(1000) NULL,
        [Master] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Imoveis]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Imoveis]
    (
        [EmpVinculada] NVARCHAR(1000) NULL,
        [CodImovel] NVARCHAR(1000) NULL,
        [NomeImovel] NVARCHAR(1000) NULL,
        [Divisao] NVARCHAR(1000) NULL,
        [Estilo] NVARCHAR(1000) NULL,
        [Proprietario] NVARCHAR(1000) NULL,
        [IndiceReajuste] NVARCHAR(1000) NULL,
        [PercentualComissao] NVARCHAR(1000) NULL,
        [Vendido] NVARCHAR(1000) NULL,
        [Vendedor] NVARCHAR(1000) NULL,
        [Modelo] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Carga_Log]', N'U') IS NULL
    CREATE TABLE [MIG].[Carga_Log]
    (
        ID_CARGA_LOG  INT            IDENTITY(1,1) NOT NULL CONSTRAINT PK_Carga_Log PRIMARY KEY,
        RUN_ID        UNIQUEIDENTIFIER NOT NULL,
        TABELA        NVARCHAR(128)  NOT NULL,
        ARQUIVO       NVARCHAR(400)  NOT NULL,
        LINHAS        INT            NULL,
        RESULTADO     VARCHAR(10)    NOT NULL,
        MENSAGEM      NVARCHAR(2000) NOT NULL CONSTRAINT DF_Carga_Log_MENSAGEM DEFAULT (N''),
        DT_CARGA      DATETIME2(0)   NOT NULL CONSTRAINT DF_Carga_Log_DT DEFAULT (SYSDATETIME())
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Ocorrencias]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Ocorrencias]
    (
        [NumMovimento] NVARCHAR(1000) NULL,
        [EmpVinculada] NVARCHAR(1000) NULL,
        [CodigoParceiro] NVARCHAR(1000) NULL,
        [CodHistorico] NVARCHAR(1000) NULL,
        [DataMovto] NVARCHAR(1000) NULL,
        [ValorDebito] NVARCHAR(1000) NULL,
        [ValorCredito] NVARCHAR(1000) NULL,
        [Complemento] NVARCHAR(1000) NULL,
        [Plano3] NVARCHAR(1000) NULL,
        [ContaFinanceira] NVARCHAR(1000) NULL,
        [Confirmado] NVARCHAR(1000) NULL,
        [Integracao] NVARCHAR(1000) NULL,
        [DataPagto] NVARCHAR(1000) NULL,
        [DataVencto] NVARCHAR(1000) NULL,
        [MovPagtoLote] NVARCHAR(1000) NULL,
        [SelPagtoLote] NVARCHAR(1000) NULL,
        [Observacao] NVARCHAR(1000) NULL,
        [NumDoc] NVARCHAR(1000) NULL,
        [CodImovel] NVARCHAR(1000) NULL,
        [AgrupadorVenda] NVARCHAR(1000) NULL,
        [ClassificacaoVenda] NVARCHAR(1000) NULL,
        [SofreReajuste] NVARCHAR(1000) NULL,
        [IndiceReajuste] NVARCHAR(1000) NULL,
        [CodAtribuiParceiro] NVARCHAR(1000) NULL,
        [CodAtribuiEmpresa] NVARCHAR(1000) NULL,
        [CodAnteriorParceiro] NVARCHAR(1000) NULL,
        [CodAnteriorEmpresa] NVARCHAR(1000) NULL,
        [Efetuado] NVARCHAR(1000) NULL,
        [LinkVenda] NVARCHAR(1000) NULL,
        [PagoAntecipado] NVARCHAR(1000) NULL,
        [ValorReajustado] NVARCHAR(1000) NULL,
        [ReferenteNotaFiscal] NVARCHAR(1000) NULL,
        [PagamentoLote] NVARCHAR(1000) NULL,
        [PadraoRelatorio] NVARCHAR(1000) NULL,
        [SomenteIntegracao] NVARCHAR(1000) NULL,
        [DiaVencimento] NVARCHAR(1000) NULL,
        [EmitirCheque] NVARCHAR(1000) NULL
    );
GO

IF OBJECT_ID(N'[MIG].[Access_Ocorrencias_AnoMes]', N'U') IS NULL
    CREATE TABLE [MIG].[Access_Ocorrencias_AnoMes]
    (
        [UltimoAnoGerado] NVARCHAR(1000) NULL,
        [UltimoMesGerado] NVARCHAR(1000) NULL
    );
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Carga_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Carga_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Carga crua: apaga e recarrega as tabelas MIG.Access_* a partir
                dos CSV exportados do Access (Extrair_Access.ps1 -ExportarDados),
                na pasta @Pasta. CSV UTF-8 com ';' e aspas (BULK INSERT
                FORMAT = 'CSV', CODEPAGE 65001). Cada arquivo é isolado: um com
                problema não impede os outros (regra 13); o resultado de cada um
                vai para MIG.Carga_Log e é devolvido no fim. A conta de serviço do
                SQL Server precisa ler a pasta.
                Schema MIG: só migração, NÃO entra no MASTER (regra 60).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c, ensaio da migração).
    v1.1 (05/12/2026) - P02c: ocorrências mensais (Access_Ocorrencias e
                        Access_Ocorrencias_AnoMes) e @Somente (só as tabelas
                        da lista, separadas por vírgula; vazio = todas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Carga_Processar]
    @Pasta    NVARCHAR(260) = N'C:\SistemaCMJ\legado\dados_brutos',
    @Somente  NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128)    = N'[MIG].[MIG_Carga_Processar]';
    DECLARE @RunId    UNIQUEIDENTIFIER = NEWID();
    DECLARE @Tabela   NVARCHAR(128);
    DECLARE @Arquivo  NVARCHAR(400);
    DECLARE @Sql      NVARCHAR(MAX);
    DECLARE @Linhas   INT;
    DECLARE @Lista    TABLE (ORDEM INT IDENTITY(1,1), TABELA NVARCHAR(128), ARQUIVO NVARCHAR(400));

    SET @Pasta = RTRIM(ISNULL(@Pasta, N''));
    IF RIGHT(@Pasta, 1) <> N'\' SET @Pasta = @Pasta + N'\';

    INSERT INTO @Lista (TABELA, ARQUIVO)
    VALUES
        (N'Access_Movimento', N'F Movimento Contas.csv'),
        (N'Access_ArquivoMorto', N'ArquivoMorto.csv'),
        (N'Access_Parceiros', N'Parceiros.csv'),
        (N'Access_EmpVinculada', N'EmpVinculada.csv'),
        (N'Access_EmpMaster', N'EmpMaster.csv'),
        (N'Access_Contas_Financeiras', N'F Contas Financeiras.csv'),
        (N'Access_Plano1', N'Plano1.csv'),
        (N'Access_Plano2', N'Plano2.csv'),
        (N'Access_Plano3', N'Plano3.csv'),
        (N'Access_Historico', N'Historico.csv'),
        (N'Access_Imoveis', N'Imoveis.csv'),
        (N'Access_Ocorrencias', N'Ocorrencias Mensais.csv'),
        (N'Access_Ocorrencias_AnoMes', N'AnoMes Ocorrencias Mensais.csv');

    IF NULLIF(LTRIM(RTRIM(ISNULL(@Somente, N''))), N'') IS NOT NULL
        DELETE l FROM @Lista l
        WHERE l.TABELA NOT IN (SELECT LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(@Somente, N',') s);

    DECLARE @Ordem INT = 0;
    WHILE 1 = 1
    BEGIN
        SELECT TOP (1) @Ordem = l.ORDEM, @Tabela = l.TABELA, @Arquivo = @Pasta + l.ARQUIVO
        FROM @Lista l WHERE l.ORDEM > @Ordem ORDER BY l.ORDEM;
        IF @@ROWCOUNT = 0 BREAK;

        BEGIN TRY
            SET @Sql = N'TRUNCATE TABLE [MIG].' + QUOTENAME(@Tabela) + N';'
                     + N' BULK INSERT [MIG].' + QUOTENAME(@Tabela) + N' FROM ' + QUOTENAME(@Arquivo, N'''')
                     + N' WITH (FORMAT = ''CSV'', FIELDQUOTE = ''"'', FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0d0a'','
                     + N' FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);'
                     + N' SELECT @n = COUNT(*) FROM [MIG].' + QUOTENAME(@Tabela) + N';';
            EXEC sys.sp_executesql @Sql, N'@n INT OUTPUT', @n = @Linhas OUTPUT;
            INSERT INTO MIG.Carga_Log (RUN_ID, TABELA, ARQUIVO, LINHAS, RESULTADO) VALUES (@RunId, @Tabela, @Arquivo, @Linhas, 'OK');
        END TRY
        BEGIN CATCH
            INSERT INTO MIG.Carga_Log (RUN_ID, TABELA, ARQUIVO, LINHAS, RESULTADO, MENSAGEM)
            VALUES (@RunId, @Tabela, @Arquivo, NULL, 'ERRO', LEFT(ERROR_MESSAGE(), 2000));
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, LEFT(N'Carga ' + @Tabela, 100), ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END CATCH;
    END;

    SELECT c.TABELA, c.ARQUIVO, c.LINHAS, c.RESULTADO, c.MENSAGEM FROM MIG.Carga_Log c WHERE c.RUN_ID = @RunId ORDER BY c.ID_CARGA_LOG;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Ocorrencias_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Ocorrencias_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Migração das ocorrências mensais do Access (P02c; aprovado pelo
                Celso em 05/12/2026) de MIG.Access_Ocorrencias para
                FIN.Ocorrencia, com os mesmos de-paras da migração do movimento:
                  centro  = DePara_Plano (imóvel da conta) ou DePara_Centro
                            (EmpVinculada); empresa vem do centro;
                  parceiro, conta bancária, histórico padrão = CODIGO_ACCESS
                            (conta 1/2/3/9 do Access não é banco: sem conta
                            prevista);
                  conta do plano = DePara_Plano (Plano3);
                  tipo   = débito → a pagar, crédito → a receber;
                  integração = SomenteIntegracao → SO_CONTABIL,
                            Integracao → COMPLETA, senão NENHUMA;
                  dia do vencimento = DiaVencimento (fora de 1..31: dia do
                            DataVencto, senão 10, com aviso);
                  início = mês do DataMovto; COMPETENCIA_ACCESS_ATE =
                            último ano/mês gerado pelo Access
                            (Access_Ocorrencias_AnoMes): nada até ele é gerado
                            de novo.
                Situação: com parceiro, centro ou conta do plano desativados =
                ENCERRADA (motivo da migração); sem de-para = NÃO MIGRA (fica na
                lista para a Renata). CODIGO_ACCESS = NumMovimento.
                @Executar = 0 (padrão): só a prévia. @Executar = 1: grava tudo ou
                nada; pode rodar de novo (na virada, com o Access novo): inclui
                as novas e atualiza só as que ninguém alterou no sistema.
                Devolve a lista (uma linha por ocorrência do Access).
                Schema MIG: só migração, não entra no MASTER.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02c).

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Carga_Processar @Somente = N'Access_Ocorrencias,Access_Ocorrencias_AnoMes';
    -- EXEC MIG.MIG_Ocorrencias_Processar @Executar = 0;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Ocorrencias_Processar]
    @Executar  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Ocorrencias_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Leitura';
    DECLARE @IdSistema  INT, @Usuario NVARCHAR(100), @AccessAte DATE, @QtdIncluidas INT = 0, @QtdAtualizadas INT = 0;

    DROP TABLE IF EXISTS #O;

    BEGIN TRY
        SELECT @IdSistema = u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdSistema), N'migracao');

        SELECT TOP (1) @AccessAte = DATEFROMPARTS(a.ANO, a.MES, 1)
        FROM (SELECT TRY_CONVERT(INT, x.UltimoAnoGerado) AS ANO, TRY_CONVERT(INT, x.UltimoMesGerado) AS MES FROM MIG.Access_Ocorrencias_AnoMes x) a
        WHERE a.ANO BETWEEN 2000 AND 2100 AND a.MES BETWEEN 1 AND 12
        ORDER BY a.ANO DESC, a.MES DESC;

        SELECT TRY_CONVERT(INT, a.NumMovimento)                                                     AS NUM,
               TRY_CONVERT(INT, a.EmpVinculada)                                                     AS EV,
               TRY_CONVERT(INT, a.CodigoParceiro)                                                   AS PAR,
               TRY_CONVERT(INT, a.CodHistorico)                                                     AS HIST,
               TRY_CONVERT(INT, a.Plano3)                                                           AS P3,
               TRY_CONVERT(INT, a.ContaFinanceira)                                                  AS CONTA,
               TRY_CONVERT(DATE, LEFT(a.DataMovto, 10))                                             AS DM,
               TRY_CONVERT(DATE, LEFT(a.DataVencto, 10))                                            AS DV,
               ISNULL(TRY_CONVERT(DECIMAL(18,2), a.ValorDebito), 0)                                 AS DEB,
               ISNULL(TRY_CONVERT(DECIMAL(18,2), a.ValorCredito), 0)                                AS CRE,
               LEFT(LTRIM(RTRIM(ISNULL(a.Complemento, N''))), 200)                                  AS COMPL,
               LEFT(LTRIM(RTRIM(ISNULL(a.Observacao, N''))), 2000)                                  AS OBS,
               LEFT(LTRIM(RTRIM(ISNULL(a.NumDoc, N''))), 40)                                        AS DOC,
               CASE WHEN a.SomenteIntegracao = N'True' THEN 'SO_CONTABIL' WHEN a.Integracao = N'True' THEN 'COMPLETA' ELSE 'NENHUMA' END AS INTEGRACAO,
               TRY_CONVERT(INT, a.DiaVencimento)                                                    AS DIA_ACCESS,
               CAST(NULL AS CHAR(1)) AS TIPO, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(NULL AS TINYINT) AS DIA,
               CAST(NULL AS INT) AS ID_CENTRO, CAST(NULL AS INT) AS ID_EMPRESA, CAST(NULL AS INT) AS ID_PESSOA, CAST(NULL AS INT) AS ID_PLANO,
               CAST(NULL AS INT) AS ID_CONTA, CAST(NULL AS INT) AS ID_HIST, CAST(N'' AS NVARCHAR(80)) AS DESCRICAO, CAST(NULL AS DATE) AS INICIO,
               CAST('' AS VARCHAR(10)) AS STATUS, CAST(N'' AS NVARCHAR(400)) AS MOTIVO, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(0 AS BIT) AS ALTERADA_NO_SISTEMA
        INTO #O
        FROM MIG.Access_Ocorrencias a;

        SET @EtapaAtual = 'De-paras';
        UPDATE o
           SET o.TIPO       = CASE WHEN o.DEB > 0 AND o.CRE = 0 THEN 'P' WHEN o.CRE > 0 AND o.DEB = 0 THEN 'R' END,
               o.VALOR      = CASE WHEN o.DEB > 0 THEN o.DEB ELSE o.CRE END,
               o.DIA        = CASE WHEN o.DIA_ACCESS BETWEEN 1 AND 31 THEN o.DIA_ACCESS WHEN o.DV IS NOT NULL THEN DAY(o.DV) ELSE 10 END,
               o.AVISO      = CASE WHEN o.DIA_ACCESS BETWEEN 1 AND 31 THEN N''
                                   ELSE N'Sem dia do vencimento no Access: usado o dia ' + CAST(CASE WHEN o.DV IS NOT NULL THEN DAY(o.DV) ELSE 10 END AS NVARCHAR(2)) + N'.' END,
               o.ID_CENTRO  = COALESCE(dp.ID_CENTRO_CUSTO, dc.ID_CENTRO_CUSTO),
               o.ID_PESSOA  = p.ID_PESSOA,
               o.ID_PLANO   = dp.ID_PLANO_CONTA,
               o.ID_CONTA   = CASE WHEN o.CONTA IN (1, 2, 3, 9) THEN NULL ELSE k.ID_CONTA END,
               o.ID_HIST    = h.ID_HISTORICO_PADRAO,
               o.INICIO     = CASE WHEN o.DM IS NULL THEN CAST('20000101' AS DATE) ELSE DATEFROMPARTS(YEAR(o.DM), MONTH(o.DM), 1) END
        FROM #O o
        LEFT JOIN MIG.DePara_Centro dc ON dc.CODIGO_VINCULADA = o.EV
        LEFT JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = o.P3
        LEFT JOIN CAD.Pessoa p         ON p.CODIGO_ACCESS = o.PAR AND o.PAR > 1
        LEFT JOIN BANCO.Conta k        ON k.CODIGO_ACCESS = o.CONTA
        OUTER APPLY (SELECT TOP (1) x.ID_HISTORICO_PADRAO
                     FROM MIG.Access_Historico ah
                     INNER JOIN FIN.Historico_Padrao x ON x.CODIGO_ACCESS = TRY_CONVERT(INT, ah.CodHistorico)
                                                       OR x.DESCRICAO = LEFT(LTRIM(RTRIM(ISNULL(ah.Descricao, N''))), 80)
                     WHERE TRY_CONVERT(INT, ah.CodHistorico) = o.HIST
                     ORDER BY CASE WHEN x.CODIGO_ACCESS = o.HIST THEN 0 ELSE 1 END) h;

        UPDATE o SET o.ID_EMPRESA = c.ID_EMPRESA FROM #O o INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO;

        UPDATE o
           SET o.DESCRICAO = LEFT(COALESCE(NULLIF(o.COMPL, N''), NULLIF(hp.DESCRICAO, N''), v.DESCRICAO, N'Ocorrência ' + CAST(o.NUM AS NVARCHAR(10)))
                                  + ISNULL(N' - ' + NULLIF(p.NOME, N''), N''), 80)
        FROM #O o
        LEFT JOIN FIN.Historico_Padrao hp ON hp.ID_HISTORICO_PADRAO = o.ID_HIST
        LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA;

        SET @EtapaAtual = 'Situação';
        UPDATE o
           SET o.STATUS = 'NAO_MIGRA',
               o.MOTIVO = CASE WHEN o.NUM IS NULL THEN N'Número da ocorrência inválido.'
                               WHEN o.TIPO IS NULL THEN N'Sem valor (ou com débito e crédito ao mesmo tempo).'
                               WHEN o.ID_CENTRO IS NULL THEN N'Empresa vinculada do Access sem centro de custo no sistema.'
                               WHEN o.ID_PLANO IS NULL THEN N'Conta do plano do Access (Plano3) sem correspondente no sistema.'
                               ELSE N'Parceiro do Access não encontrado no sistema.' END
        FROM #O o
        WHERE o.NUM IS NULL OR o.TIPO IS NULL OR o.ID_CENTRO IS NULL OR o.ID_PLANO IS NULL OR o.ID_PESSOA IS NULL;

        UPDATE o
           SET o.STATUS = 'ENCERRADA',
               o.MOTIVO = LEFT(N'Migração: ' + STUFF(CASE WHEN p.ATIVO = 0 THEN N', parceiro desativado' ELSE N'' END
                                                    + CASE WHEN c.ATIVO = 0 THEN N', centro de custo desativado' ELSE N'' END
                                                    + CASE WHEN pc.ATIVO = 0 THEN N', conta do plano desativada' ELSE N'' END, 1, 2, N'') + N'.', 400)
        FROM #O o
        INNER JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA
        INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = o.ID_PLANO
        WHERE o.STATUS = '' AND (p.ATIVO = 0 OR c.ATIVO = 0 OR pc.ATIVO = 0);

        UPDATE #O SET STATUS = 'ATIVA' WHERE STATUS = '';
        UPDATE #O SET ID_CONTA = NULL, AVISO = LTRIM(AVISO + N' Conta bancária do Access desativada: ficou sem conta prevista.')
        WHERE ID_CONTA IS NOT NULL AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = #O.ID_CONTA AND k.ATIVO = 1);

        UPDATE o SET o.ID_OCORRENCIA = x.ID_OCORRENCIA,
                     o.ALTERADA_NO_SISTEMA = CASE WHEN x.DT_ALTERACAO IS NOT NULL OR x.QTD_GERADAS > 0 THEN 1 ELSE 0 END
        FROM #O o INNER JOIN FIN.Ocorrencia x ON x.CODIGO_ACCESS = o.NUM;

        -- Gravação (tudo-ou-nada)
        IF ISNULL(@Executar, 0) = 1
        BEGIN
            SET @EtapaAtual = 'Gravação';
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Origem = N'MIGRACAO';
            BEGIN TRANSACTION;

            INSERT INTO FIN.Ocorrencia (DESCRICAO, TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, ID_CONTA_PREVISTA,
                                        DOCUMENTO, HISTORICO, OBSERVACAO, INTEGRACAO, VALOR, VALOR_ESTIMADO, FREQUENCIA, DIA_VENCIMENTO, MESES_VENCIMENTO,
                                        AJUSTE_DIA_UTIL, COMPETENCIA_INICIO, ATUALIZA_VALOR, GERACAO_AUTOMATICA, SITUACAO, MOTIVO_SITUACAO,
                                        COMPETENCIA_ACCESS_ATE, ULTIMA_COMPETENCIA, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT o.DESCRICAO, o.TIPO, o.ID_EMPRESA, o.ID_CENTRO, o.ID_PESSOA, o.ID_PLANO, o.ID_HIST, o.ID_CONTA,
                   o.DOC, o.COMPL, o.OBS, o.INTEGRACAO, o.VALOR, 0, 'MENSAL', o.DIA, 0,
                   'PARAMETRO', o.INICIO, 1, 1, o.STATUS, CASE WHEN o.STATUS = 'ENCERRADA' THEN o.MOTIVO ELSE N'' END,
                   CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END, CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END, o.NUM, @Usuario
            FROM #O o
            WHERE o.STATUS IN ('ATIVA', 'ENCERRADA') AND o.ID_OCORRENCIA IS NULL;
            SET @QtdIncluidas = @@ROWCOUNT;

            UPDATE x
               SET x.DESCRICAO = o.DESCRICAO, x.TIPO = o.TIPO, x.ID_EMPRESA = o.ID_EMPRESA, x.ID_CENTRO_CUSTO = o.ID_CENTRO, x.ID_PESSOA = o.ID_PESSOA,
                   x.ID_PLANO_CONTA = o.ID_PLANO, x.ID_HISTORICO_PADRAO = o.ID_HIST, x.ID_CONTA_PREVISTA = o.ID_CONTA, x.DOCUMENTO = o.DOC,
                   x.HISTORICO = o.COMPL, x.OBSERVACAO = o.OBS, x.INTEGRACAO = o.INTEGRACAO, x.VALOR = o.VALOR, x.DIA_VENCIMENTO = o.DIA,
                   x.COMPETENCIA_INICIO = o.INICIO, x.SITUACAO = o.STATUS, x.MOTIVO_SITUACAO = CASE WHEN o.STATUS = 'ENCERRADA' THEN o.MOTIVO ELSE N'' END,
                   x.COMPETENCIA_ACCESS_ATE = CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END,
                   x.ULTIMA_COMPETENCIA = CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END
            FROM FIN.Ocorrencia x
            INNER JOIN #O o ON o.ID_OCORRENCIA = x.ID_OCORRENCIA
            WHERE o.STATUS IN ('ATIVA', 'ENCERRADA') AND o.ALTERADA_NO_SISTEMA = 0;
            SET @QtdAtualizadas = @@ROWCOUNT;

            COMMIT TRANSACTION;

            UPDATE o SET o.ID_OCORRENCIA = x.ID_OCORRENCIA FROM #O o INNER JOIN FIN.Ocorrencia x ON x.CODIGO_ACCESS = o.NUM WHERE o.ID_OCORRENCIA IS NULL;
        END;

        SELECT o.NUM AS NUM_ACCESS, o.ID_OCORRENCIA, o.STATUS, o.MOTIVO, o.AVISO, o.TIPO, o.DESCRICAO, ISNULL(p.NOME, N'') AS PARCEIRO,
               o.VALOR, o.DIA, ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
               ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA, ISNULL(k.DESCRICAO, N'') AS CONTA_PREVISTA,
               o.DOC AS DOCUMENTO, o.COMPL AS COMPLEMENTO, o.INICIO, @AccessAte AS ACCESS_ATE, o.ALTERADA_NO_SISTEMA,
               @QtdIncluidas AS QTD_INCLUIDAS, @QtdAtualizadas AS QTD_ATUALIZADAS
        FROM #O o
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA
        LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO
        LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO
        LEFT JOIN BANCO.Conta k ON k.ID_CONTA = o.ID_CONTA
        ORDER BY CASE o.STATUS WHEN 'NAO_MIGRA' THEN 0 WHEN 'ENCERRADA' THEN 1 ELSE 2 END, o.TIPO, o.DESCRICAO;

        DROP TABLE IF EXISTS #O;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #O;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p02c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
