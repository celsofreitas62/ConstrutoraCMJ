/*******************************************************************************
  Pacote      : P33b3 - regra 19 nas procedures da migracao (DROP das #temp no CATCH so com XACT_STATE() <> -1); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p33b3 já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : nada (sem mudanca de regra).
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
-- Arquivo: sql/objetos/MIG/MIG.MIG_Cadastros_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Cadastros_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Migração dos cadastros do Access para o sistema novo (etapa
                03c2, parte A), na ordem: empresas, contas (BANCO.Conta, mais o
                "Caixa contábil" de cada empresa), pessoas e contatos, centros
                de custo (obras do Access e imóveis próprios), históricos
                padrão e plano de contas; no fim refaz os de-paras usados na
                transformação do movimento (MIG.DePara_Centro e
                MIG.DePara_Plano).
                Regras: tabelas MIG.Classif_* / Config_* / DePara_Plano_Excecao
                (decisões conferidas pela CMJ) e regra automática para o que
                não estiver nelas. "Usado" = tem linha que vai para o sistema
                novo (MIG.Movimento, DESTINO = 'SISTEMA'): define o que nasce
                ativo.
                Repetível: cada cadastro é localizado pelo código do Access
                (CODIGO_ACCESS) ou pelo número (plano) e só é alterado quando
                algum valor mudou; nada é apagado. CNPJ e razão social vazios
                na classificação não apagam o que já foi digitado pela tela.
                Tudo-ou-nada (uma transação). Grava como usuário "sistema",
                origem MIGRACAO (auditoria).
                Pré-requisito: MIG_Carga_Processar e MIG_Movimento_Preparar
                rodados; Carga_MIG_Classificacao.sql aplicada.
                Devolve o resumo por cadastro.
                Schema MIG: só migração, NÃO entra no MASTER (regra 60).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c2).
    v1.1 (22/11/2026) - 03f: conta padrão do centro pode vir da classificação
                        (Classif_Centro.CODIGO_CONTA_PADRAO, decisão da CMJ) no
                        lugar da do Access; centro extra com ATIVO decidido na
                        classificação (ex.: imóvel vendido) prevalece sobre a
                        regra automática.
    v1.2 (25/11/2026) - 04d2: número e complemento separados do logradouro
                        (MIG.fn_MIG_Endereco_Separar, regra aprovada pelo
                        Celso); o não reconhecido fica inteiro no logradouro,
                        com o número vazio (pendência da Renata).
    v1.3 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Cadastros_Processar;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Cadastros_Processar]
    @NomeCaixaContabil  NVARCHAR(60) = N'Caixa contábil'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[MIG].[MIG_Cadastros_Processar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @IdSistema   INT;
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Agora       DATETIME2(0)  = SYSDATETIME();
    DECLARE @MasterPrinc INT;
    DECLARE @IdPrincipal INT;

    BEGIN TRY
        DROP TABLE IF EXISTS #UsoCentro, #UsoConta, #UsoPessoa, #UsoPlano, #UsoPlanoTotal, #Emp, #Cta, #Pes, #Ctt, #CC,
                             #Hist, #P3, #Grupo, #SubNum, #SubDest, #ContaDest, #Mapa;

        IF OBJECT_ID(N'MIG.Movimento', N'U') IS NULL
            THROW 50001, N'Rode antes o MIG.MIG_Movimento_Preparar.', 1;
        IF NOT EXISTS (SELECT 1 FROM MIG.Access_Parceiros) OR NOT EXISTS (SELECT 1 FROM MIG.Access_EmpVinculada) OR NOT EXISTS (SELECT 1 FROM MIG.Access_Plano3)
            THROW 50001, N'As tabelas do Access estão vazias: rode antes o MIG.MIG_Carga_Processar.', 1;
        IF (SELECT COUNT(*) FROM MIG.Classif_Empresa c WHERE c.PRINCIPAL = 1 AND c.DESTINO = 'EMPRESA') <> 1
            THROW 50001, N'A classificação precisa de exatamente uma empresa principal (Carga_MIG_Classificacao.sql).', 1;
        IF EXISTS (SELECT 1 FROM MIG.Classif_Conta c WHERE c.DESTINO = 'CONTA' AND c.BANCO_CODIGO IS NOT NULL
                   AND NOT EXISTS (SELECT 1 FROM BANCO.Banco b WHERE b.CODIGO = c.BANCO_CODIGO))
            THROW 50001, N'Falta no cadastro de bancos algum banco usado nas contas (BANCO.Banco).', 1;

        SELECT @IdSistema = u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema';
        IF @IdSistema IS NULL
            THROW 50001, N'Usuário "sistema" não encontrado.', 1;
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdSistema);
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Origem = N'MIGRACAO';

        SELECT @MasterPrinc = c.CODIGO_MASTER FROM MIG.Classif_Empresa c WHERE c.PRINCIPAL = 1 AND c.DESTINO = 'EMPRESA';

        SET @EtapaAtual = 'Uso desde o corte';
        SELECT DISTINCT m.EMP_VINCULADA AS COD INTO #UsoCentro FROM MIG.Movimento m WHERE m.DESTINO = 'SISTEMA' AND m.EMP_VINCULADA IS NOT NULL;
        SELECT DISTINCT m.CONTA         AS COD INTO #UsoConta  FROM MIG.Movimento m WHERE m.DESTINO = 'SISTEMA' AND m.CONTA IS NOT NULL;
        SELECT DISTINCT m.PARCEIRO      AS COD INTO #UsoPessoa FROM MIG.Movimento m WHERE m.DESTINO = 'SISTEMA' AND m.PARCEIRO IS NOT NULL;
        SELECT DISTINCT m.PLANO3        AS COD INTO #UsoPlano  FROM MIG.Movimento m WHERE m.DESTINO = 'SISTEMA' AND m.PLANO3 IS NOT NULL;
        SELECT DISTINCT m.PLANO3        AS COD INTO #UsoPlanoTotal FROM MIG.Movimento m WHERE m.PLANO3 IS NOT NULL;

        BEGIN TRANSACTION;

        /* ------------------------------------------------------------------
           1. Empresas do grupo
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Empresas';
        SELECT c.CODIGO_MASTER,
               CAST(LEFT(COALESCE(NULLIF(c.RAZAO_SOCIAL, N''), LTRIM(RTRIM(m.NomeMaster)), N'Empresa ' + CONVERT(NVARCHAR(10), c.CODIGO_MASTER)), 150) AS NVARCHAR(150)) AS RAZAO_SOCIAL,
               CAST(LEFT(c.NOME_FANTASIA, 100) AS NVARCHAR(100)) AS NOME_FANTASIA,
               c.CNPJ, c.CNPJ_COMPRAS, c.TIPO, c.REGIME_TRIBUTARIO
        INTO #Emp
        FROM MIG.Classif_Empresa c
        LEFT JOIN MIG.Access_EmpMaster m ON TRY_CONVERT(INT, m.CodigoMaster) = c.CODIGO_MASTER
        WHERE c.DESTINO = 'EMPRESA';

        UPDATE e
           SET e.RAZAO_SOCIAL      = s.RAZAO_SOCIAL,
               e.NOME_FANTASIA     = CASE WHEN s.NOME_FANTASIA <> N'' THEN s.NOME_FANTASIA ELSE e.NOME_FANTASIA END,
               e.CNPJ              = CASE WHEN s.CNPJ <> '' THEN s.CNPJ ELSE e.CNPJ END,
               e.CNPJ_COMPRAS      = CASE WHEN s.CNPJ_COMPRAS <> '' THEN s.CNPJ_COMPRAS ELSE e.CNPJ_COMPRAS END,
               e.TIPO              = s.TIPO,
               e.REGIME_TRIBUTARIO = CASE WHEN s.REGIME_TRIBUTARIO <> '' THEN s.REGIME_TRIBUTARIO ELSE e.REGIME_TRIBUTARIO END,
               e.ATIVO             = 1,
               e.DT_ALTERACAO      = @Agora,
               e.USUARIO_ALTERACAO = @Usuario
        FROM CAD.Empresa e
        INNER JOIN #Emp s ON s.CODIGO_MASTER = e.CODIGO_ACCESS
        WHERE e.RAZAO_SOCIAL <> s.RAZAO_SOCIAL
           OR (s.NOME_FANTASIA <> N'' AND e.NOME_FANTASIA <> s.NOME_FANTASIA)
           OR (s.CNPJ <> '' AND e.CNPJ <> s.CNPJ)
           OR (s.CNPJ_COMPRAS <> '' AND e.CNPJ_COMPRAS <> s.CNPJ_COMPRAS)
           OR e.TIPO <> s.TIPO
           OR (s.REGIME_TRIBUTARIO <> '' AND e.REGIME_TRIBUTARIO <> s.REGIME_TRIBUTARIO)
           OR e.ATIVO = 0;

        INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, CNPJ_COMPRAS, TIPO, REGIME_TRIBUTARIO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT s.RAZAO_SOCIAL, s.NOME_FANTASIA, s.CNPJ, s.CNPJ_COMPRAS, s.TIPO, s.REGIME_TRIBUTARIO, 1, s.CODIGO_MASTER, @Usuario
        FROM #Emp s
        WHERE NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.CODIGO_ACCESS = s.CODIGO_MASTER);

        SELECT @IdPrincipal = e.ID_EMPRESA FROM CAD.Empresa e WHERE e.CODIGO_ACCESS = @MasterPrinc;

        /* ------------------------------------------------------------------
           2. Contas bancárias, caixas e permuta; "Caixa contábil" por empresa
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Contas';
        SELECT c.CODIGO_CONTA,
               e.ID_EMPRESA,
               CAST(LEFT(COALESCE(NULLIF(c.DESCRICAO, N''), LTRIM(RTRIM(a.Descricao))), 60) AS NVARCHAR(60)) AS DESCRICAO,
               c.TIPO, b.ID_BANCO, c.AGENCIA, c.NUMERO, c.NUMERO_DV,
               ISNULL(ROUND(TRY_CONVERT(DECIMAL(19,6), a.[Limite Credito]), 2), 0) AS LIMITE_CREDITO,
               CAST(CASE WHEN a.Conciliacao = N'True' THEN 1 ELSE 0 END AS BIT) AS CONCILIA,
               CAST(CASE WHEN a.NaoListarResumo = N'True' THEN 0 ELSE 1 END AS BIT) AS MOSTRA_SALDO,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM #UsoConta u WHERE u.COD = c.CODIGO_CONTA) THEN 1 ELSE 0 END AS BIT) AS ATIVO
        INTO #Cta
        FROM MIG.Classif_Conta c
        INNER JOIN CAD.Empresa e ON e.CODIGO_ACCESS = c.CODIGO_MASTER_EMPRESA
        LEFT JOIN MIG.Access_Contas_Financeiras a ON TRY_CONVERT(INT, a.CodigoConta) = c.CODIGO_CONTA
        LEFT JOIN BANCO.Banco b ON b.CODIGO = c.BANCO_CODIGO
        WHERE c.DESTINO = 'CONTA';

        UPDATE d
           SET d.ID_EMPRESA = s.ID_EMPRESA, d.DESCRICAO = s.DESCRICAO, d.TIPO = s.TIPO, d.ID_BANCO = s.ID_BANCO,
               d.AGENCIA = s.AGENCIA, d.NUMERO = s.NUMERO, d.NUMERO_DV = s.NUMERO_DV, d.LIMITE_CREDITO = s.LIMITE_CREDITO,
               d.CONCILIA = s.CONCILIA, d.MOSTRA_SALDO = s.MOSTRA_SALDO, d.ATIVO = s.ATIVO,
               d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Conta d
        INNER JOIN #Cta s ON s.CODIGO_CONTA = d.CODIGO_ACCESS
        WHERE EXISTS (SELECT d.ID_EMPRESA, d.DESCRICAO, d.TIPO, d.ID_BANCO, d.AGENCIA, d.NUMERO, d.NUMERO_DV, d.LIMITE_CREDITO, d.CONCILIA, d.MOSTRA_SALDO, d.ATIVO
                      EXCEPT
                      SELECT s.ID_EMPRESA, s.DESCRICAO, s.TIPO, s.ID_BANCO, s.AGENCIA, s.NUMERO, s.NUMERO_DV, s.LIMITE_CREDITO, s.CONCILIA, s.MOSTRA_SALDO, s.ATIVO);

        INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, LIMITE_CREDITO, CONCILIA, MOSTRA_SALDO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT s.ID_EMPRESA, s.DESCRICAO, s.TIPO, s.ID_BANCO, s.AGENCIA, s.NUMERO, s.NUMERO_DV, s.LIMITE_CREDITO, s.CONCILIA, s.MOSTRA_SALDO, s.ATIVO, s.CODIGO_CONTA, @Usuario
        FROM #Cta s
        WHERE NOT EXISTS (SELECT 1 FROM BANCO.Conta d WHERE d.CODIGO_ACCESS = s.CODIGO_CONTA);

        INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, CONCILIA, MOSTRA_SALDO, ATIVO, USUARIO_CRIACAO)
        SELECT e.ID_EMPRESA, @NomeCaixaContabil, 'CAIXA', 0, 1, 1, @Usuario
        FROM CAD.Empresa e
        INNER JOIN #Emp s ON s.CODIGO_MASTER = e.CODIGO_ACCESS
        WHERE NOT EXISTS (SELECT 1 FROM BANCO.Conta d WHERE d.ID_EMPRESA = e.ID_EMPRESA AND d.DESCRICAO = @NomeCaixaContabil);

        /* ------------------------------------------------------------------
           3. Pessoas (Parceiros) e contatos
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Pessoas';
        ;WITH Fonte AS
        (
            SELECT TRY_CONVERT(INT, p.CodigoParceiro) AS COD, p.*,
                   CAD.fn_CAD_Somente_Digitos(p.CNPJ) AS CNPJ_D,
                   CAD.fn_CAD_Somente_Digitos(p.CPF)  AS CPF_D
            FROM MIG.Access_Parceiros p
            WHERE TRY_CONVERT(INT, p.CodigoParceiro) > 1
              AND ISNULL(p.Master, N'False') <> N'True'
              AND LTRIM(RTRIM(ISNULL(p.NomeParceiro, N''))) <> N''
        ),
        Doc AS
        (
            SELECT f.*,
                   CASE WHEN LEN(f.CNPJ_D) BETWEEN 12 AND 14 THEN RIGHT('00' + f.CNPJ_D, 14) ELSE '' END AS CNPJ_OK,
                   CASE WHEN LEN(f.CPF_D)  BETWEEN 9  AND 11 THEN RIGHT('00' + f.CPF_D, 11)  ELSE '' END AS CPF_OK
            FROM Fonte f
        )
        SELECT d.COD,
               CAST(LEFT(LTRIM(RTRIM(d.NomeParceiro)), 150) AS NVARCHAR(150)) AS NOME,
               CAST(CASE WHEN d.CNPJ_OK <> '' THEN d.CNPJ_OK WHEN d.CPF_OK <> '' THEN d.CPF_OK ELSE '' END AS VARCHAR(14)) AS CPF_CNPJ,
               CAST(CASE WHEN d.CNPJ_OK <> '' THEN 'J'
                         WHEN d.CPF_OK  <> '' THEN 'F'
                         WHEN d.NomeParceiro LIKE N'%ltda%' OR d.NomeParceiro LIKE N'% s/a%' OR d.NomeParceiro LIKE N'% s.a%' OR d.NomeParceiro LIKE N'% sa'
                           OR d.NomeParceiro LIKE N'% me' OR d.NomeParceiro LIKE N'% epp' OR d.NomeParceiro LIKE N'%eireli%' OR d.NomeParceiro LIKE N'%com_rcio%'
                           OR d.NomeParceiro LIKE N'%ind_stria%' OR d.NomeParceiro LIKE N'%construtora%' OR d.NomeParceiro LIKE N'%condom_nio%'
                           OR d.NomeParceiro LIKE N'%associa__o%' OR d.NomeParceiro LIKE N'%prefeitura%' OR d.NomeParceiro LIKE N'%banco %'
                           OR d.NomeParceiro LIKE N'% cia%' OR d.NomeParceiro LIKE N'%companhia%' OR d.NomeParceiro LIKE N'%servi_os%'
                           OR d.NomeParceiro LIKE N'%distribuidora%' OR d.NomeParceiro LIKE N'%materiais%' OR d.NomeParceiro LIKE N'%engenharia%'
                           OR d.NomeParceiro LIKE N'%transporte%' OR d.NomeParceiro LIKE N'%imobili_ri%' OR d.NomeParceiro LIKE N'%cart_rio%'
                           OR d.NomeParceiro LIKE N'%receita federal%' OR d.NomeParceiro LIKE N'%sindicato%' OR d.NomeParceiro LIKE N'%hotel%'
                           OR d.NomeParceiro LIKE N'%depto%' OR d.NomeParceiro LIKE N'%departamento%' OR d.NomeParceiro LIKE N'%funda__o%'
                           OR d.NomeParceiro LIKE N'%instituto%' OR d.NomeParceiro LIKE N'%escrit_rio%' OR d.NomeParceiro LIKE N'%incorporadora%'
                           OR d.NomeParceiro LIKE N'% spe%' OR d.NomeParceiro LIKE N'%loja%' OR d.NomeParceiro LIKE N'%posto %'
                           OR d.NomeParceiro LIKE N'%concreto%' OR d.NomeParceiro LIKE N'%madeireira%' OR d.NomeParceiro LIKE N'%ferragens%'
                           OR d.NomeParceiro LIKE N'%telecom%' OR d.NomeParceiro LIKE N'%cemig%' OR d.NomeParceiro LIKE N'%copasa%'
                           OR d.NomeParceiro LIKE N'%dmae%' OR d.NomeParceiro LIKE N'%sicredi%' OR d.NomeParceiro LIKE N'%ita[uú]%'
                         THEN 'J' ELSE 'F' END AS CHAR(1)) AS TIPO_PESSOA,
               CAST(LEFT(LTRIM(RTRIM(ISNULL(d.RG, N''))), 20) AS VARCHAR(20)) AS RG,
               CAST(LEFT(LTRIM(RTRIM(ISNULL(d.IE, N''))), 20) AS VARCHAR(20)) AS INSCRICAO_ESTADUAL,
               CAST(CASE WHEN LEN(CAD.fn_CAD_Somente_Digitos(d.CEP)) = 8 THEN CAD.fn_CAD_Somente_Digitos(d.CEP) ELSE '' END AS VARCHAR(8)) AS CEP,
               en.LOGRADOURO, en.NUMERO, en.COMPLEMENTO, en.RECONHECIDO AS ENDERECO_RECONHECIDO,
               CAST(LEFT(LTRIM(RTRIM(ISNULL(d.Bairro, N''))), 60) AS NVARCHAR(60)) AS BAIRRO,
               CAST(LEFT(LTRIM(RTRIM(ISNULL(d.Cidade, N''))), 60) AS NVARCHAR(60)) AS CIDADE,
               CAST(CASE WHEN LEN(LTRIM(RTRIM(ISNULL(d.Estado, N'')))) = 2 AND UPPER(LTRIM(RTRIM(d.Estado))) NOT LIKE '%[^A-Z]%' COLLATE Latin1_General_BIN2
                         THEN UPPER(LTRIM(RTRIM(d.Estado))) ELSE '' END AS CHAR(2)) AS UF,
               CAST(CASE WHEN d.Cliente = N'True' THEN 1 ELSE 0 END AS BIT) AS CLIENTE,
               CAST(CASE WHEN d.Fornecedor = N'True' THEN 1 ELSE 0 END AS BIT) AS FORNECEDOR,
               CAST(CASE WHEN d.Funcionario = N'True' THEN 1 ELSE 0 END AS BIT) AS FUNCIONARIO,
               CAST(CASE WHEN d.Inativo = N'True' THEN 0 ELSE 1 END AS BIT) AS ATIVO,
               CAST(LEFT(CONCAT_WS(N' | ',
                        NULLIF(LTRIM(RTRIM(ISNULL(d.Observacoes, N''))), N''),
                        N'Contato: ' + NULLIF(LTRIM(RTRIM(ISNULL(d.Contato, N''))), N''),
                        N'Trabalho: ' + NULLIF(LTRIM(RTRIM(ISNULL(d.Trabalho, N''))), N''),
                        N'Ramal: ' + NULLIF(LTRIM(RTRIM(ISNULL(d.Ramal, N''))), N''),
                        CASE WHEN d.CNPJ_OK <> '' AND d.CPF_OK <> '' THEN N'CPF no Access: ' + d.CPF_OK END,
                        CASE WHEN d.CNPJ_OK = '' AND d.CNPJ_D <> '' THEN N'CNPJ no Access (incompleto): ' + d.CNPJ_D END,
                        CASE WHEN d.CPF_OK = '' AND d.CPF_D <> '' THEN N'CPF no Access (incompleto): ' + d.CPF_D END,
                        CASE WHEN LEN(CAD.fn_CAD_Somente_Digitos(d.CEP)) NOT IN (0, 8) THEN N'CEP no Access: ' + d.CEP END,
                        CASE WHEN LEN(LTRIM(RTRIM(ISNULL(d.Estado, N'')))) NOT IN (0, 2) THEN N'UF no Access: ' + d.Estado END
                    ), 1800) AS NVARCHAR(2000)) AS OBSERVACAO,
               d.Email, d.Telefone, d.TelefoneComercial, d.Fax
        INTO #Pes
        FROM Doc d
        CROSS APPLY MIG.fn_MIG_Endereco_Separar(LEFT(LTRIM(RTRIM(ISNULL(d.Endereco, N''))), 150)) en;  -- v1.2: número e complemento separados

        -- contatos candidatos (e-mail separado por ; , espaço ou #mailto:; telefone só dígitos)
        SELECT x.COD, x.TIPO, x.VALOR, x.ORIGEM, x.ORDEM,
               CAST(CASE WHEN x.TIPO = 'EMAIL' THEN SIS.fn_SIS_Email_Valido(x.VALOR)
                         WHEN LEN(x.VALOR) BETWEEN 10 AND 13 THEN 1 ELSE 0 END AS BIT) AS VALIDO
        INTO #Ctt
        FROM (
            SELECT p.COD, CAST('EMAIL' AS VARCHAR(10)) AS TIPO, CAST(LOWER(LTRIM(RTRIM(s.value))) AS NVARCHAR(256)) AS VALOR,
                   CAST(N'E-mail' AS NVARCHAR(30)) AS ORIGEM, s.ordinal AS ORDEM
            FROM #Pes p
            CROSS APPLY STRING_SPLIT(REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(p.Email, N''), N'mailto:', N';'), N'#', N';'), N',', N';'), N' ', N';'), N';', 1) s
            WHERE LTRIM(RTRIM(s.value)) <> N''
            UNION ALL
            SELECT p.COD,
                   CAST(CASE WHEN LEN(t.D) = 11 AND SUBSTRING(t.D, 3, 1) = '9' THEN 'CELULAR' ELSE 'TELEFONE' END AS VARCHAR(10)),
                   CAST(t.D AS NVARCHAR(256)), t.ORIGEM, 100 + t.ORDEM
            FROM #Pes p
            CROSS APPLY (VALUES (CAD.fn_CAD_Somente_Digitos(p.Telefone), N'Telefone', 1),
                                (CAD.fn_CAD_Somente_Digitos(p.TelefoneComercial), N'Telefone comercial', 2),
                                (CAD.fn_CAD_Somente_Digitos(p.Fax), N'Fax', 3)) t (D, ORIGEM, ORDEM)
            WHERE t.D <> ''
        ) x;

        -- o que não é contato válido vai para a observação (nada se perde)
        UPDATE p
           SET p.OBSERVACAO = CAST(LEFT(CONCAT_WS(N' | ', NULLIF(p.OBSERVACAO, N''), i.TEXTO), 2000) AS NVARCHAR(2000))
        FROM #Pes p
        INNER JOIN (SELECT c.COD, STRING_AGG(CAST(c.ORIGEM + N' no Access: ' + c.VALOR AS NVARCHAR(MAX)), N' | ') AS TEXTO
                    FROM #Ctt c WHERE c.VALIDO = 0 GROUP BY c.COD) i ON i.COD = p.COD;

        UPDATE d
           SET d.TIPO_PESSOA = s.TIPO_PESSOA, d.NOME = s.NOME, d.CPF_CNPJ = s.CPF_CNPJ, d.RG = s.RG, d.INSCRICAO_ESTADUAL = s.INSCRICAO_ESTADUAL,
               d.CEP = s.CEP, d.LOGRADOURO = s.LOGRADOURO, d.NUMERO = s.NUMERO, d.COMPLEMENTO = s.COMPLEMENTO, d.BAIRRO = s.BAIRRO, d.CIDADE = s.CIDADE, d.UF = s.UF,
               d.CLIENTE = s.CLIENTE, d.FORNECEDOR = s.FORNECEDOR, d.FUNCIONARIO = s.FUNCIONARIO, d.OBSERVACAO = s.OBSERVACAO, d.ATIVO = s.ATIVO,
               d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        FROM CAD.Pessoa d
        INNER JOIN #Pes s ON s.COD = d.CODIGO_ACCESS
        WHERE EXISTS (SELECT d.TIPO_PESSOA, d.NOME, d.CPF_CNPJ, d.RG, d.INSCRICAO_ESTADUAL, d.CEP, d.LOGRADOURO, d.NUMERO, d.COMPLEMENTO, d.BAIRRO, d.CIDADE, d.UF,
                             d.CLIENTE, d.FORNECEDOR, d.FUNCIONARIO, d.OBSERVACAO, d.ATIVO
                      EXCEPT
                      SELECT s.TIPO_PESSOA, s.NOME, s.CPF_CNPJ, s.RG, s.INSCRICAO_ESTADUAL, s.CEP, s.LOGRADOURO, s.NUMERO, s.COMPLEMENTO, s.BAIRRO, s.CIDADE, s.UF,
                             s.CLIENTE, s.FORNECEDOR, s.FUNCIONARIO, s.OBSERVACAO, s.ATIVO);

        INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, RG, INSCRICAO_ESTADUAL, CEP, LOGRADOURO, NUMERO, COMPLEMENTO, BAIRRO, CIDADE, UF,
                                CLIENTE, FORNECEDOR, FUNCIONARIO, OBSERVACAO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT s.TIPO_PESSOA, s.NOME, s.CPF_CNPJ, s.RG, s.INSCRICAO_ESTADUAL, s.CEP, s.LOGRADOURO, s.NUMERO, s.COMPLEMENTO, s.BAIRRO, s.CIDADE, s.UF,
               s.CLIENTE, s.FORNECEDOR, s.FUNCIONARIO, s.OBSERVACAO, s.ATIVO, s.COD, @Usuario
        FROM #Pes s
        WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa d WHERE d.CODIGO_ACCESS = s.COD);

        ;WITH V AS
        (
            SELECT p.ID_PESSOA, c.TIPO, c.VALOR, MIN(c.ORDEM) AS ORDEM, MAX(CAST(pe.CLIENTE AS INT)) AS CLIENTE
            FROM #Ctt c
            INNER JOIN #Pes pe ON pe.COD = c.COD
            INNER JOIN CAD.Pessoa p ON p.CODIGO_ACCESS = c.COD
            WHERE c.VALIDO = 1
            GROUP BY p.ID_PESSOA, c.TIPO, c.VALOR
        ),
        N AS
        (
            SELECT v.*, ROW_NUMBER() OVER (PARTITION BY v.ID_PESSOA, CASE WHEN v.TIPO = 'EMAIL' THEN 1 ELSE 2 END ORDER BY v.ORDEM) AS RN
            FROM V v
        )
        INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, RECEBE_COBRANCA, USUARIO_CRIACAO)
        SELECT n.ID_PESSOA, n.TIPO, n.VALOR,
               CAST(CASE WHEN n.RN = 1 THEN 1 ELSE 0 END AS BIT),
               CAST(CASE WHEN n.TIPO = 'EMAIL' AND n.CLIENTE = 1 THEN 1 ELSE 0 END AS BIT),
               @Usuario
        FROM N n
        WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa_Contato x WHERE x.ID_PESSOA = n.ID_PESSOA AND x.TIPO = n.TIPO AND x.VALOR = n.VALOR);

        /* ------------------------------------------------------------------
           4. Centros de custo: obras/empresas vinculadas do Access + extras
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Centros de custo';
        SELECT TRY_CONVERT(INT, v.CodigoVinculada) AS COD,
               CAST(CASE WHEN c.CODIGO_VINCULADA IS NOT NULL THEN c.DESTINO
                         WHEN ce.DESTINO = 'NAO_MIGRA' THEN 'NAO_MIGRA'
                         ELSE 'CENTRO' END AS VARCHAR(10)) AS DESTINO,
               CAST(COALESCE(NULLIF(c.CODIGO, ''), 'A' + LTRIM(RTRIM(v.CodigoVinculada))) AS VARCHAR(20)) AS CODIGO,
               CAST(LEFT(COALESCE(NULLIF(c.DESCRICAO, N''), NULLIF(LTRIM(RTRIM(v.NomeVinculada)), N''), LTRIM(RTRIM(m.NomeMaster)),
                                  N'Centro ' + LTRIM(RTRIM(v.CodigoVinculada))), 100) AS NVARCHAR(100)) AS DESCRICAO,
               CAST(COALESCE(NULLIF(c.TIPO, ''),
                             CASE WHEN v.Administracao = N'True' OR v.Custos = N'True' OR v.ImovelEmVenda = N'True' THEN 'OBRA' ELSE 'ADMINISTRATIVO' END) AS VARCHAR(15)) AS TIPO,
               COALESCE(c.CODIGO_MASTER_EMPRESA, CASE WHEN ce.DESTINO = 'EMPRESA' THEN ce.CODIGO_MASTER END, @MasterPrinc) AS MASTER_EMPRESA,
               CAST(CASE WHEN v.Contabil = N'True' THEN 1 ELSE 0 END AS BIT) AS CONTABIL,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM #UsoCentro u WHERE u.COD = TRY_CONVERT(INT, v.CodigoVinculada)) THEN 1 ELSE 0 END AS BIT) AS ATIVO,
               COALESCE(c.CODIGO_CONTA_PADRAO, TRY_CONVERT(INT, v.FinanceiraPadrao)) AS CONTA_ACCESS,
               c.PARCEIRO_CLIENTE,
               ISNULL(TRY_CONVERT(DECIMAL(9,4), v.PercentualAdm), 0) AS PERCENTUAL_ADM,
               CAST(CASE WHEN c.CODIGO_VINCULADA IS NULL OR c.TIPO = '' THEN 1 ELSE 0 END AS BIT) AS AUTOMATICA,
               CAST(NULL AS INT) AS ID_EMPRESA,
               CAST(NULL AS INT) AS ID_CONTA_PADRAO
        INTO #CC
        FROM MIG.Access_EmpVinculada v
        LEFT JOIN MIG.Classif_Centro c   ON c.CODIGO_VINCULADA = TRY_CONVERT(INT, v.CodigoVinculada)
        LEFT JOIN MIG.Access_EmpMaster m ON m.CodigoMaster = v.CodigoMaster
        LEFT JOIN MIG.Classif_Empresa ce ON ce.CODIGO_MASTER = TRY_CONVERT(INT, v.CodigoMaster)
        WHERE TRY_CONVERT(INT, v.CodigoVinculada) IS NOT NULL;

        DELETE FROM #CC WHERE DESTINO = 'NAO_MIGRA';

        UPDATE c SET c.ID_EMPRESA = ISNULL(e.ID_EMPRESA, @IdPrincipal)
        FROM #CC c LEFT JOIN CAD.Empresa e ON e.CODIGO_ACCESS = c.MASTER_EMPRESA;

        -- conta padrão só quando a conta é da mesma empresa do centro
        UPDATE c SET c.ID_CONTA_PADRAO = k.ID_CONTA
        FROM #CC c INNER JOIN BANCO.Conta k ON k.CODIGO_ACCESS = c.CONTA_ACCESS AND k.ID_EMPRESA = c.ID_EMPRESA;

        IF EXISTS (SELECT c.CODIGO FROM #CC c GROUP BY c.CODIGO HAVING COUNT(*) > 1)
            THROW 50001, N'Há código de centro de custo repetido na classificação (MIG.Classif_Centro).', 1;

        UPDATE d
           SET d.ID_EMPRESA = s.ID_EMPRESA, d.CODIGO = s.CODIGO, d.DESCRICAO = s.DESCRICAO, d.TIPO = s.TIPO, d.CONTABIL = s.CONTABIL,
               d.ID_CONTA_BANCARIA_PADRAO = s.ID_CONTA_PADRAO, d.ATIVO = s.ATIVO, d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        FROM CAD.Centro_Custo d
        INNER JOIN #CC s ON s.COD = d.CODIGO_ACCESS
        WHERE EXISTS (SELECT d.ID_EMPRESA, d.CODIGO, d.DESCRICAO, d.TIPO, d.CONTABIL, d.ID_CONTA_BANCARIA_PADRAO, d.ATIVO
                      EXCEPT
                      SELECT s.ID_EMPRESA, s.CODIGO, s.DESCRICAO, s.TIPO, s.CONTABIL, s.ID_CONTA_PADRAO, s.ATIVO);

        INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO, CONTABIL, ID_CONTA_BANCARIA_PADRAO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT s.ID_EMPRESA, s.CODIGO, s.DESCRICAO, s.TIPO, s.CONTABIL, s.ID_CONTA_PADRAO, s.ATIVO, s.COD, @Usuario
        FROM #CC s
        WHERE NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo d WHERE d.CODIGO_ACCESS = s.COD);

        -- centros extras (imóveis próprios e particulares): ativos se alguma conta do plano que aponta para eles foi usada
        ;WITH X AS
        (
            SELECT x.CODIGO, x.DESCRICAO, x.TIPO, x.CONTABIL, ISNULL(e.ID_EMPRESA, @IdPrincipal) AS ID_EMPRESA,
                   CAST(CASE WHEN x.ATIVO IS NOT NULL THEN x.ATIVO
                             WHEN EXISTS (SELECT 1 FROM MIG.DePara_Plano_Excecao p INNER JOIN #UsoPlano u ON u.COD = p.PLANO3_ACCESS
                                          WHERE p.CENTRO_CODIGO = x.CODIGO) THEN 1 ELSE 0 END AS BIT) AS ATIVO
            FROM MIG.Classif_Centro_Extra x
            LEFT JOIN CAD.Empresa e ON e.CODIGO_ACCESS = x.CODIGO_MASTER_EMPRESA
        )
        MERGE CAD.Centro_Custo AS d
        USING X AS s ON d.CODIGO = s.CODIGO AND d.CODIGO_ACCESS IS NULL
        WHEN MATCHED AND EXISTS (SELECT d.ID_EMPRESA, d.DESCRICAO, d.TIPO, d.CONTABIL, d.ATIVO EXCEPT SELECT s.ID_EMPRESA, s.DESCRICAO, s.TIPO, s.CONTABIL, s.ATIVO)
            THEN UPDATE SET d.ID_EMPRESA = s.ID_EMPRESA, d.DESCRICAO = s.DESCRICAO, d.TIPO = s.TIPO, d.CONTABIL = s.CONTABIL, d.ATIVO = s.ATIVO,
                            d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        WHEN NOT MATCHED THEN INSERT (ID_EMPRESA, CODIGO, DESCRICAO, TIPO, CONTABIL, ATIVO, USUARIO_CRIACAO)
            VALUES (s.ID_EMPRESA, s.CODIGO, s.DESCRICAO, s.TIPO, s.CONTABIL, s.ATIVO, @Usuario);

        -- conta padrão da empresa (só se estiver vazia): a do centro administrativo, senão a da obra ativa mais usada
        UPDATE e
           SET e.ID_CONTA_BANCARIA_PADRAO = k.ID_CONTA, e.DT_ALTERACAO = @Agora, e.USUARIO_ALTERACAO = @Usuario
        FROM CAD.Empresa e
        CROSS APPLY (SELECT TOP (1) c.ID_CONTA_PADRAO AS ID_CONTA
                     FROM #CC c
                     WHERE c.ID_EMPRESA = e.ID_EMPRESA AND c.ID_CONTA_PADRAO IS NOT NULL
                     ORDER BY CASE WHEN c.TIPO = 'ADMINISTRATIVO' THEN 0 ELSE 1 END, c.ATIVO DESC, c.COD) k
        WHERE e.ID_CONTA_BANCARIA_PADRAO IS NULL
          AND e.CODIGO_ACCESS IS NOT NULL;

        DELETE FROM MIG.DePara_Centro;
        INSERT INTO MIG.DePara_Centro (CODIGO_VINCULADA, ID_CENTRO_CUSTO, ID_EMPRESA, ID_PESSOA_CLIENTE, PERCENTUAL_ADM, ID_CONTA_PADRAO, CLASSIF_AUTOMATICA)
        SELECT s.COD, d.ID_CENTRO_CUSTO, d.ID_EMPRESA, p.ID_PESSOA, s.PERCENTUAL_ADM, s.ID_CONTA_PADRAO, s.AUTOMATICA
        FROM #CC s
        INNER JOIN CAD.Centro_Custo d ON d.CODIGO_ACCESS = s.COD
        LEFT JOIN CAD.Pessoa p ON p.CODIGO_ACCESS = s.PARCEIRO_CLIENTE;

        /* ------------------------------------------------------------------
           5. Históricos padrão (mesmo texto em dois códigos vira um só)
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Históricos';
        SELECT MIN(TRY_CONVERT(INT, h.CodHistorico)) AS COD, CAST(LEFT(LTRIM(RTRIM(h.Descricao)), 80) AS NVARCHAR(80)) AS DESCRICAO
        INTO #Hist
        FROM MIG.Access_Historico h
        WHERE LTRIM(RTRIM(ISNULL(h.Descricao, N''))) NOT IN (N'', N'sistema')   -- os marcados Master no Access (Pgto Efetuado, Depósito...) são usados
          AND TRY_CONVERT(INT, h.CodHistorico) IS NOT NULL
        GROUP BY CAST(LEFT(LTRIM(RTRIM(h.Descricao)), 80) AS NVARCHAR(80));

        INSERT INTO FIN.Historico_Padrao (DESCRICAO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT s.DESCRICAO, 1, s.COD, @Usuario
        FROM #Hist s
        WHERE NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao d WHERE d.CODIGO_ACCESS = s.COD OR d.DESCRICAO = s.DESCRICAO);

        /* ------------------------------------------------------------------
           6. Plano de contas
              NOVO      = grupo do Access com número no nome (00 a 18): número
                          e texto separados pelo fn_MIG_Plano_Desmontar;
              HISTORICO = grupo antigo listado em Config_Plano_Grupo
                          (PLANO1_ACCESS): inativo, numeração sequencial;
              EXCECAO   = DePara_Plano_Excecao.
              Só migram contas com algum movimento no Access.
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Plano: leitura';
        SELECT TRY_CONVERT(INT, p3.Plano3) AS P3, TRY_CONVERT(INT, p2.Plano2) AS P2, TRY_CONVERT(INT, p1.Plano1) AS P1,
               CAST(CASE WHEN g.NUMERO IS NOT NULL THEN 'HISTORICO'
                         WHEN LTRIM(p1.DescricaoPlano1) LIKE N'[0-9][0-9]%' THEN 'NOVO' END AS VARCHAR(12)) AS REGRA,
               CAST(COALESCE(g.NUMERO, TRY_CONVERT(SMALLINT, LEFT(LTRIM(p1.DescricaoPlano1), 2))) AS SMALLINT) AS G_NUM,
               d2.NUMERO_2 AS S_NUM_ACCESS, d2.QTD_NUMEROS AS S_QTD,
               CAST(LEFT(CASE WHEN g.NUMERO IS NULL THEN COALESCE(NULLIF(d2.TEXTO, N''), LTRIM(RTRIM(p2.DescricaoPlano2))) ELSE LTRIM(RTRIM(p2.DescricaoPlano2)) END, 80) AS NVARCHAR(80)) AS S_DESC,
               d3.NUMERO_ULTIMO AS C_NUM_ACCESS, d3.QTD_NUMEROS AS C_QTD,
               CAST(LEFT(CASE WHEN g.NUMERO IS NULL THEN COALESCE(NULLIF(d3.TEXTO, N''), LTRIM(RTRIM(p3.DescricaoPlano3))) ELSE LTRIM(RTRIM(p3.DescricaoPlano3)) END, 80) AS NVARCHAR(80)) AS C_DESC,
               CAST(NULL AS SMALLINT) AS S_NUM, CAST(NULL AS SMALLINT) AS C_NUM,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM MIG.DePara_Plano_Excecao x WHERE x.PLANO3_ACCESS = TRY_CONVERT(INT, p3.Plano3)) THEN 1 ELSE 0 END AS BIT) AS TEM_EXCECAO
        INTO #P3
        FROM MIG.Access_Plano3 p3
        INNER JOIN MIG.Access_Plano2 p2 ON p2.Plano2 = p3.Plano2
        INNER JOIN MIG.Access_Plano1 p1 ON p1.Plano1 = p2.Plano1
        LEFT JOIN MIG.Config_Plano_Grupo g ON g.PLANO1_ACCESS = TRY_CONVERT(INT, p1.Plano1)
        CROSS APPLY MIG.fn_MIG_Plano_Desmontar(p2.DescricaoPlano2) d2
        CROSS APPLY MIG.fn_MIG_Plano_Desmontar(p3.DescricaoPlano3) d3
        WHERE EXISTS (SELECT 1 FROM #UsoPlanoTotal u WHERE u.COD = TRY_CONVERT(INT, p3.Plano3))
          AND LTRIM(RTRIM(ISNULL(p3.DescricaoPlano3, N''))) <> N''
          AND ISNULL(p3.Master, N'False') <> N'True';

        DELETE FROM #P3 WHERE REGRA IS NULL OR S_DESC = N'' OR C_DESC = N'';
        -- conta do plano novo que muda inteira de lugar (exceção) não fica vazia no lugar antigo
        DELETE FROM #P3 WHERE REGRA = 'NOVO' AND TEM_EXCECAO = 1;

        IF EXISTS (SELECT 1 FROM #P3 p WHERE NOT EXISTS (SELECT 1 FROM MIG.Config_Plano_Grupo g WHERE g.NUMERO = p.G_NUM))
            THROW 50001, N'Há grupo do plano de contas do Access sem configuração (MIG.Config_Plano_Grupo).', 1;

        SET @EtapaAtual = 'Plano: numeração';
        -- subgrupo: número do Access (plano novo) ou sequencial; mesmo nome no mesmo grupo vira um só
        ;WITH S AS
        (
            SELECT DISTINCT p.G_NUM, p.P2, p.REGRA, p.S_DESC,
                   CASE WHEN p.REGRA = 'NOVO' AND p.S_QTD >= 2 AND p.S_NUM_ACCESS BETWEEN 1 AND 99 THEN p.S_NUM_ACCESS END AS N_ACCESS
            FROM #P3 p
        ),
        S1 AS
        (
            SELECT s.*, ROW_NUMBER() OVER (PARTITION BY s.G_NUM, s.N_ACCESS ORDER BY s.P2) AS RN_NUM,
                        MIN(s.P2) OVER (PARTITION BY s.G_NUM, s.S_DESC) AS P2_DONO
            FROM S s
        ),
        S2 AS
        (
            SELECT s.*, CASE WHEN s.N_ACCESS IS NOT NULL AND s.RN_NUM = 1 THEN s.N_ACCESS END AS N_FIXO
            FROM S1 s WHERE s.P2 = s.P2_DONO
        ),
        S3 AS
        (
            SELECT s.*, ISNULL(MAX(s.N_FIXO) OVER (PARTITION BY s.G_NUM), 0)
                        + ROW_NUMBER() OVER (PARTITION BY s.G_NUM, CASE WHEN s.N_FIXO IS NULL THEN 1 ELSE 0 END ORDER BY s.P2) AS N_SEQ
            FROM S2 s
        )
        SELECT s.G_NUM, s.P2, CAST(ISNULL(s.N_FIXO, s.N_SEQ) AS SMALLINT) AS S_NUM, s.S_DESC
        INTO #SubNum
        FROM S3 s;

        UPDATE p SET p.S_NUM = s.S_NUM
        FROM #P3 p
        INNER JOIN #SubNum s ON s.G_NUM = p.G_NUM AND (s.P2 = p.P2 OR (s.S_DESC = p.S_DESC AND NOT EXISTS (SELECT 1 FROM #SubNum z WHERE z.P2 = p.P2)));

        -- conta: número do Access (plano novo, 3 partes) ou sequencial; mesmo nome no mesmo subgrupo vira uma só
        ;WITH C AS
        (
            SELECT p.P3, p.G_NUM, p.S_NUM, p.C_DESC,
                   CASE WHEN p.REGRA = 'NOVO' AND p.C_QTD >= 3 AND p.C_NUM_ACCESS BETWEEN 1 AND 999 THEN p.C_NUM_ACCESS END AS N_ACCESS
            FROM #P3 p
        ),
        C1 AS
        (
            SELECT c.*, MIN(c.P3) OVER (PARTITION BY c.G_NUM, c.S_NUM, c.C_DESC) AS P3_DONO,
                        ROW_NUMBER() OVER (PARTITION BY c.G_NUM, c.S_NUM, c.N_ACCESS ORDER BY c.P3) AS RN_NUM
            FROM C c
        ),
        C2 AS
        (
            SELECT c.*, CASE WHEN c.N_ACCESS IS NOT NULL AND c.RN_NUM = 1 THEN c.N_ACCESS END AS N_FIXO
            FROM C1 c WHERE c.P3 = c.P3_DONO
        ),
        C3 AS
        (
            SELECT c.*, ISNULL(MAX(c.N_FIXO) OVER (PARTITION BY c.G_NUM, c.S_NUM), 0)
                        + ROW_NUMBER() OVER (PARTITION BY c.G_NUM, c.S_NUM, CASE WHEN c.N_FIXO IS NULL THEN 1 ELSE 0 END ORDER BY c.P3) AS N_SEQ
            FROM C2 c
        )
        UPDATE p SET p.C_NUM = CAST(ISNULL(c.N_FIXO, c.N_SEQ) AS SMALLINT)
        FROM #P3 p
        INNER JOIN C3 c ON c.G_NUM = p.G_NUM AND c.S_NUM = p.S_NUM AND c.C_DESC = p.C_DESC;

        IF EXISTS (SELECT 1 FROM #P3 p WHERE p.S_NUM IS NULL OR p.C_NUM IS NULL OR p.C_NUM > 999 OR p.S_NUM > 99)
            THROW 50001, N'Não foi possível numerar alguma conta do plano (subgrupo acima de 99 ou conta acima de 999).', 1;

        -- grupos, subgrupos e contas de destino
        SELECT p.G_NUM AS NUMERO INTO #Grupo FROM #P3 p
        UNION SELECT x.GRUPO_NUMERO FROM MIG.DePara_Plano_Excecao x WHERE x.GRUPO_NUMERO IS NOT NULL;

        SELECT p.G_NUM, p.S_NUM, MIN(p.S_DESC) AS S_DESC, MAX(CASE WHEN p.REGRA = 'HISTORICO' THEN 0 ELSE 1 END) AS ATIVO
        INTO #SubDest
        FROM #P3 p
        GROUP BY p.G_NUM, p.S_NUM;
        INSERT INTO #SubDest (G_NUM, S_NUM, S_DESC, ATIVO)
        SELECT x.GRUPO_NUMERO, x.SUBGRUPO_NUMERO, MIN(x.SUBGRUPO_DESCRICAO), 1
        FROM MIG.DePara_Plano_Excecao x
        WHERE x.GRUPO_NUMERO IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM #SubDest s WHERE s.G_NUM = x.GRUPO_NUMERO AND s.S_NUM = x.SUBGRUPO_NUMERO)
        GROUP BY x.GRUPO_NUMERO, x.SUBGRUPO_NUMERO;

        SELECT p.G_NUM, p.S_NUM, p.C_NUM, MIN(p.C_DESC) AS C_DESC, MIN(p.P3) AS P3, MAX(CASE WHEN p.REGRA = 'HISTORICO' THEN 0 ELSE 1 END) AS ATIVO
        INTO #ContaDest
        FROM #P3 p
        GROUP BY p.G_NUM, p.S_NUM, p.C_NUM;
        INSERT INTO #ContaDest (G_NUM, S_NUM, C_NUM, C_DESC, P3, ATIVO)
        SELECT x.GRUPO_NUMERO, x.SUBGRUPO_NUMERO, x.CONTA_NUMERO, MIN(x.CONTA_DESCRICAO), NULL, 1
        FROM MIG.DePara_Plano_Excecao x
        WHERE x.GRUPO_NUMERO IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM #ContaDest c WHERE c.G_NUM = x.GRUPO_NUMERO AND c.S_NUM = x.SUBGRUPO_NUMERO AND c.C_NUM = x.CONTA_NUMERO)
        GROUP BY x.GRUPO_NUMERO, x.SUBGRUPO_NUMERO, x.CONTA_NUMERO;

        SET @EtapaAtual = 'Plano: gravação';
        MERGE CAD.Plano_Grupo AS d
        USING (SELECT g.NUMERO, c.DESCRICAO, c.TIPO, c.CUSTO_OBRA, c.ATIVO, c.NUMERO AS ORDEM
               FROM #Grupo g INNER JOIN MIG.Config_Plano_Grupo c ON c.NUMERO = g.NUMERO) AS s
        ON d.NUMERO = s.NUMERO
        WHEN MATCHED AND EXISTS (SELECT d.DESCRICAO, d.TIPO, d.CUSTO_OBRA, d.ATIVO EXCEPT SELECT s.DESCRICAO, s.TIPO, s.CUSTO_OBRA, s.ATIVO)
            THEN UPDATE SET d.DESCRICAO = s.DESCRICAO, d.TIPO = s.TIPO, d.CUSTO_OBRA = s.CUSTO_OBRA, d.ATIVO = s.ATIVO,
                            d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        WHEN NOT MATCHED THEN INSERT (NUMERO, DESCRICAO, TIPO, CUSTO_OBRA, ORDEM, ATIVO, USUARIO_CRIACAO)
            VALUES (s.NUMERO, s.DESCRICAO, s.TIPO, s.CUSTO_OBRA, s.ORDEM, s.ATIVO, @Usuario);

        MERGE CAD.Plano_Subgrupo AS d
        USING (SELECT g.ID_PLANO_GRUPO, s.S_NUM AS NUMERO, CAST(s.S_DESC AS NVARCHAR(80)) AS DESCRICAO, CAST(s.ATIVO AS BIT) AS ATIVO
               FROM #SubDest s INNER JOIN CAD.Plano_Grupo g ON g.NUMERO = s.G_NUM) AS s
        ON d.ID_PLANO_GRUPO = s.ID_PLANO_GRUPO AND d.NUMERO = s.NUMERO
        WHEN MATCHED AND EXISTS (SELECT d.DESCRICAO, d.ATIVO EXCEPT SELECT s.DESCRICAO, s.ATIVO)
            THEN UPDATE SET d.DESCRICAO = s.DESCRICAO, d.ATIVO = s.ATIVO, d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        WHEN NOT MATCHED THEN INSERT (ID_PLANO_GRUPO, NUMERO, DESCRICAO, ORDEM, ATIVO, USUARIO_CRIACAO)
            VALUES (s.ID_PLANO_GRUPO, s.NUMERO, s.DESCRICAO, s.NUMERO, s.ATIVO, @Usuario);

        MERGE CAD.Plano_Conta AS d
        USING (SELECT sg.ID_PLANO_SUBGRUPO, c.C_NUM AS NUMERO, CAST(c.C_DESC AS NVARCHAR(80)) AS DESCRICAO, CAST(c.ATIVO AS BIT) AS ATIVO, c.P3
               FROM #ContaDest c
               INNER JOIN CAD.Plano_Grupo g     ON g.NUMERO = c.G_NUM
               INNER JOIN CAD.Plano_Subgrupo sg ON sg.ID_PLANO_GRUPO = g.ID_PLANO_GRUPO AND sg.NUMERO = c.S_NUM) AS s
        ON d.ID_PLANO_SUBGRUPO = s.ID_PLANO_SUBGRUPO AND d.NUMERO = s.NUMERO
        WHEN MATCHED AND EXISTS (SELECT d.DESCRICAO, d.ATIVO, d.CODIGO_ACCESS EXCEPT SELECT s.DESCRICAO, s.ATIVO, s.P3)
            THEN UPDATE SET d.DESCRICAO = s.DESCRICAO, d.ATIVO = s.ATIVO, d.CODIGO_ACCESS = s.P3, d.DT_ALTERACAO = @Agora, d.USUARIO_ALTERACAO = @Usuario
        WHEN NOT MATCHED THEN INSERT (ID_PLANO_SUBGRUPO, NUMERO, DESCRICAO, ATIVO, CODIGO_ACCESS, USUARIO_CRIACAO)
            VALUES (s.ID_PLANO_SUBGRUPO, s.NUMERO, s.DESCRICAO, s.ATIVO, s.P3, @Usuario);

        SET @EtapaAtual = 'Plano: de-para';
        -- conta de destino de cada Plano3 do Access (a própria; a exceção manda para outro lugar)
        SELECT p.P3, p.G_NUM, p.S_NUM, p.C_NUM, CAST(NULL AS VARCHAR(20)) AS CENTRO_CODIGO,
               CAST(CASE WHEN p.REGRA = 'NOVO' AND EXISTS (SELECT 1 FROM #P3 z WHERE z.G_NUM = p.G_NUM AND z.S_NUM = p.S_NUM AND z.C_NUM = p.C_NUM AND z.P3 < p.P3)
                         THEN 'DUPLICADA' ELSE p.REGRA END AS VARCHAR(12)) AS REGRA
        INTO #Mapa
        FROM #P3 p
        WHERE p.TEM_EXCECAO = 0;

        INSERT INTO #Mapa (P3, G_NUM, S_NUM, C_NUM, CENTRO_CODIGO, REGRA)
        SELECT x.PLANO3_ACCESS,
               COALESCE(x.GRUPO_NUMERO, a.G_NUM), COALESCE(x.SUBGRUPO_NUMERO, a.S_NUM), COALESCE(x.CONTA_NUMERO, a.C_NUM),
               x.CENTRO_CODIGO, 'EXCECAO'
        FROM MIG.DePara_Plano_Excecao x
        LEFT JOIN #P3 a ON a.P3 = x.ALVO_PLANO3_ACCESS AND a.REGRA = 'NOVO' AND a.TEM_EXCECAO = 0
        WHERE EXISTS (SELECT 1 FROM MIG.Access_Plano3 p3 WHERE TRY_CONVERT(INT, p3.Plano3) = x.PLANO3_ACCESS)
          AND (x.GRUPO_NUMERO IS NOT NULL OR a.P3 IS NOT NULL);

        DELETE FROM MIG.DePara_Plano;
        INSERT INTO MIG.DePara_Plano (PLANO3_ACCESS, ID_PLANO_CONTA, ID_CENTRO_CUSTO, REGRA)
        SELECT m.P3, c.ID_PLANO_CONTA, cc.ID_CENTRO_CUSTO, m.REGRA
        FROM #Mapa m
        INNER JOIN CAD.Plano_Grupo g     ON g.NUMERO = m.G_NUM
        INNER JOIN CAD.Plano_Subgrupo s  ON s.ID_PLANO_GRUPO = g.ID_PLANO_GRUPO AND s.NUMERO = m.S_NUM
        INNER JOIN CAD.Plano_Conta c     ON c.ID_PLANO_SUBGRUPO = s.ID_PLANO_SUBGRUPO AND c.NUMERO = m.C_NUM
        LEFT JOIN CAD.Centro_Custo cc    ON cc.CODIGO = m.CENTRO_CODIGO AND cc.CODIGO_ACCESS IS NULL;

        COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #UsoCentro, #UsoConta, #UsoPessoa, #UsoPlano, #UsoPlanoTotal, #Emp, #Cta, #Pes, #Ctt, #CC,
                             #Hist, #P3, #Grupo, #SubNum, #SubDest, #ContaDest, #Mapa;

        /* ------------------------------------------------------------------
           Resumo
           ------------------------------------------------------------------ */
        SELECT r.ORDEM, r.CADASTRO, r.NO_SISTEMA_NOVO, r.ATIVOS
        FROM (
            SELECT 1 AS ORDEM, N'Empresas'         AS CADASTRO, COUNT(*) AS NO_SISTEMA_NOVO, SUM(CAST(e.ATIVO AS INT)) AS ATIVOS FROM CAD.Empresa e WHERE e.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 2, N'Contas (do Access)', COUNT(*), SUM(CAST(c.ATIVO AS INT)) FROM BANCO.Conta c WHERE c.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 3, N'Contas "' + @NomeCaixaContabil + N'"', COUNT(*), SUM(CAST(c.ATIVO AS INT)) FROM BANCO.Conta c WHERE c.CODIGO_ACCESS IS NULL AND c.DESCRICAO = @NomeCaixaContabil
            UNION ALL SELECT 4, N'Pessoas', COUNT(*), SUM(CAST(p.ATIVO AS INT)) FROM CAD.Pessoa p WHERE p.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 5, N'Contatos das pessoas', COUNT(*), SUM(CAST(c.ATIVO AS INT)) FROM CAD.Pessoa_Contato c INNER JOIN CAD.Pessoa p ON p.ID_PESSOA = c.ID_PESSOA WHERE p.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 6, N'Centros de custo (obras do Access)', COUNT(*), SUM(CAST(c.ATIVO AS INT)) FROM CAD.Centro_Custo c WHERE c.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 7, N'Centros de custo (imóveis próprios e particulares)', COUNT(*), SUM(CAST(c.ATIVO AS INT)) FROM CAD.Centro_Custo c INNER JOIN MIG.Classif_Centro_Extra x ON x.CODIGO = c.CODIGO WHERE c.CODIGO_ACCESS IS NULL
            UNION ALL SELECT 8, N'Históricos padrão', COUNT(*), SUM(CAST(h.ATIVO AS INT)) FROM FIN.Historico_Padrao h WHERE h.CODIGO_ACCESS IS NOT NULL
            UNION ALL SELECT 9, N'Plano: grupos', COUNT(*), SUM(CAST(g.ATIVO AS INT)) FROM CAD.Plano_Grupo g INNER JOIN MIG.Config_Plano_Grupo c ON c.NUMERO = g.NUMERO
            UNION ALL SELECT 10, N'Plano: subgrupos', COUNT(*), SUM(CAST(s.ATIVO AS INT)) FROM CAD.Plano_Subgrupo s INNER JOIN CAD.Plano_Grupo g ON g.ID_PLANO_GRUPO = s.ID_PLANO_GRUPO INNER JOIN MIG.Config_Plano_Grupo c ON c.NUMERO = g.NUMERO
            UNION ALL SELECT 11, N'Plano: contas', COUNT(*), SUM(CAST(k.ATIVO AS INT)) FROM CAD.Plano_Conta k INNER JOIN CAD.Plano_Subgrupo s ON s.ID_PLANO_SUBGRUPO = k.ID_PLANO_SUBGRUPO INNER JOIN CAD.Plano_Grupo g ON g.ID_PLANO_GRUPO = s.ID_PLANO_GRUPO INNER JOIN MIG.Config_Plano_Grupo c ON c.NUMERO = g.NUMERO
            UNION ALL SELECT 12, N'De-para: centros (EmpVinculada)', COUNT(*), SUM(CASE WHEN d.CLASSIF_AUTOMATICA = 0 THEN 1 ELSE 0 END) FROM MIG.DePara_Centro d
            UNION ALL SELECT 13, N'De-para: plano (Plano3)', COUNT(*), SUM(CASE WHEN d.REGRA = 'EXCECAO' THEN 1 ELSE 0 END) FROM MIG.DePara_Plano d
        ) r
        ORDER BY r.ORDEM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #UsoCentro, #UsoConta, #UsoPessoa, #UsoPlano, #UsoPlanoTotal, #Emp, #Cta, #Pes, #Ctt, #CC,
                                 #Hist, #P3, #Grupo, #SubNum, #SubDest, #ContaDest, #Mapa;
        END;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Movimento_Preparar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Movimento_Preparar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Junta o movimento atual e o arquivo morto do Access numa tabela
                tipada (MIG.Movimento) e classifica cada linha, com as regras de
                docs/requisitos/Migracao_Movimento.md:
                - SD_ACUM: linha de saldo acumulado da virada de ano
                  (NumDoc "Sd Acum"): não é movimento;
                - DUPLICADA: linha do arquivo morto igual, campo a campo (fora o
                  número), a uma do movimento atual: fica a do movimento atual;
                - DT_VALIDA: data do movimento entre 2000 e 2035; se não, a de
                  vencimento; se nenhuma, NULL (lista de casos; regra 43);
                - UNIDADE: documento do sistema novo: o lote de pagamento
                  (MovPagtoLote, junta as duas tabelas), a venda (LinkVenda) ou
                  a própria linha;
                - DT_UNIDADE: maior data das linhas de banco/caixa da unidade
                  (ou de qualquer linha, se não houver banco); antes de @Corte
                  = arquivo morto;
                - CONTRATO de venda (imóvel + cliente da parcela): se alguma
                  parcela é de @Corte em diante, o contrato inteiro vai para o
                  sistema novo (extrato e ficha do contrato completos);
                - PADRAO: combinação dos tipos de conta e lados da unidade
                  (ex.: L|BCO-D|CRED-C|LOTE-D).
                Contas de sistema do Access: 1 Créditos, 2 Débitos, 3 Pagto em
                Lote, 9 N/A (caixinha). Repetível: recria MIG.Movimento.
                Devolve o resumo da classificação.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c, ensaio da migração).
    v1.1 (17/11/2026) - Corte em parâmetro (@Corte, padrão 01/01/2022, decisão
                        do Celso) e contrato de venda inteiro no sistema novo.
    v1.2 (19/11/2026) - Índice por (ORIGEM, NUM), para a tela de casos.
    v1.3 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- MIG.Movimento é refeita a cada ensaio: apagar aqui evita erro de compilação
-- quando a estrutura dela muda entre versões desta procedure.
DROP TABLE IF EXISTS MIG.Movimento;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Movimento_Preparar]
    @Corte  DATE = '2022-01-01'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Movimento_Preparar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Tipagem';

    BEGIN TRY
        DROP TABLE IF EXISTS MIG.Movimento;

        ;WITH Fonte AS
        (
            SELECT CAST('ACCESS_MOVTO' AS VARCHAR(20)) AS ORIGEM, m.* FROM MIG.Access_Movimento m
            UNION ALL
            SELECT CAST('ACCESS_ARQMORTO' AS VARCHAR(20)), a.* FROM MIG.Access_ArquivoMorto a
        )
        SELECT IDENTITY(BIGINT, 1, 1) AS ID_MIG,
               f.ORIGEM,
               TRY_CONVERT(INT, f.NumMovimento)                              AS NUM,
               TRY_CONVERT(INT, f.EmpVinculada)                              AS EMP_VINCULADA,
               TRY_CONVERT(INT, f.CodigoParceiro)                            AS PARCEIRO,
               TRY_CONVERT(INT, f.CodHistorico)                              AS HISTORICO,
               TRY_CONVERT(DATE, LEFT(f.DataMovto, 10), 23)                  AS DT_MOVTO,
               TRY_CONVERT(DATE, LEFT(f.DataVencto, 10), 23)                 AS DT_VENCTO,
               TRY_CONVERT(DATE, LEFT(f.DataPagto, 10), 23)                  AS DT_PAGTO,
               ROUND(ISNULL(TRY_CONVERT(DECIMAL(19,6), f.ValorDebito), 0), 2)  AS VALOR_DEBITO,
               ROUND(ISNULL(TRY_CONVERT(DECIMAL(19,6), f.ValorCredito), 0), 2) AS VALOR_CREDITO,
               ISNULL(f.Complemento, N'')                                    AS COMPLEMENTO,
               TRY_CONVERT(INT, f.Plano1) AS PLANO1, TRY_CONVERT(INT, f.Plano2) AS PLANO2, TRY_CONVERT(INT, f.Plano3) AS PLANO3,
               TRY_CONVERT(INT, f.ContaFinanceira)                           AS CONTA,
               CAST(CASE WHEN f.Confirmado = N'True' THEN 1 ELSE 0 END AS BIT)        AS CONFIRMADO,
               CAST(CASE WHEN f.Efetuado = N'True' THEN 1 ELSE 0 END AS BIT)          AS EFETUADO,
               CAST(CASE WHEN f.Integracao = N'True' THEN 1 ELSE 0 END AS BIT)        AS INTEGRACAO,
               CAST(CASE WHEN f.SomenteIntegracao = N'True' THEN 1 ELSE 0 END AS BIT) AS SOMENTE_INTEGRACAO,
               CAST(CASE WHEN f.PagamentoLote = N'True' THEN 1 ELSE 0 END AS BIT)     AS PAGAMENTO_LOTE,
               ISNULL(TRY_CONVERT(INT, f.MovPagtoLote), 0)                   AS LOTE,
               ISNULL(TRY_CONVERT(INT, f.LinkVenda), 0)                      AS LINK_VENDA,
               TRY_CONVERT(INT, f.CodImovel)                                 AS IMOVEL,
               ISNULL(f.ClassificacaoVenda, N'')                             AS CLASSIF_VENDA,
               ISNULL(f.NumDoc, N'')                                         AS NUM_DOC,
               ISNULL(f.ReferenteNotaFiscal, N'')                            AS NOTA_FISCAL,
               ISNULL(f.Observacao, N'')                                     AS OBSERVACAO,
               HASHBYTES('SHA2_256', CONCAT_WS(N'|', f.EmpVinculada, f.CodigoParceiro, f.CodHistorico, f.DataMovto, f.ValorDebito, f.ValorCredito,
                         f.Complemento, f.Plano1, f.Plano2, f.Plano3, f.ContaFinanceira, f.Confirmado, f.Integracao, f.DataPagto, f.DataVencto,
                         f.MovPagtoLote, f.SelPagtoLote, f.Observacao, f.NumDoc, f.CodImovel, f.AgrupadorVenda, f.ClassificacaoVenda, f.SofreReajuste,
                         f.IndiceReajuste, f.CodAtribuiParceiro, f.CodAtribuiEmpresa, f.CodAnteriorParceiro, f.CodAnteriorEmpresa, f.Efetuado,
                         f.LinkVenda, f.PagoAntecipado, f.ValorReajustado, f.ReferenteNotaFiscal, f.PagamentoLote, f.PadraoRelatorio,
                         f.SomenteIntegracao, f.AnoOcorrenciaMensal, f.MesOcorrenciaMensal, f.EmitirCheque, f.ChequeEmitido,
                         f.ValorOriginalImovel, f.CodigoCondPagto)) AS HASH_CONTEUDO,
               CAST(0 AS BIT)                 AS SD_ACUM,
               CAST(0 AS BIT)                 AS DUPLICADA,
               CAST(NULL AS DATE)             AS DT_VALIDA,
               CAST('' AS VARCHAR(6))         AS TIPO_CONTA,
               CAST('' AS CHAR(1))            AS LADO,
               CAST('' AS VARCHAR(40))        AS UNIDADE,
               CAST(NULL AS DATE)             AS DT_UNIDADE,
               CAST('' AS VARCHAR(200))       AS PADRAO,
               CAST('' AS VARCHAR(40))        AS CONTRATO,
               CAST('' AS VARCHAR(12))        AS DESTINO
        INTO MIG.Movimento
        FROM Fonte f;

        CREATE UNIQUE CLUSTERED INDEX IX_MIG_Movimento_ID ON MIG.Movimento (ID_MIG);

        SET @EtapaAtual = 'Classificação da linha';
        UPDATE m
           SET m.SD_ACUM    = CASE WHEN LTRIM(RTRIM(m.NUM_DOC)) = N'Sd Acum' THEN 1 ELSE 0 END,
               m.DT_VALIDA  = CASE WHEN m.DT_MOVTO  BETWEEN '2000-01-01' AND '2035-12-31' THEN m.DT_MOVTO
                                   WHEN m.DT_VENCTO BETWEEN '2000-01-01' AND '2035-12-31' THEN m.DT_VENCTO END,
               m.TIPO_CONTA = CASE m.CONTA WHEN 1 THEN 'CRED' WHEN 2 THEN 'DEB' WHEN 3 THEN 'LOTE' WHEN 9 THEN 'NA' ELSE 'BCO' END,
               m.LADO       = CASE WHEN m.VALOR_DEBITO > 0 THEN 'D' WHEN m.VALOR_CREDITO > 0 THEN 'C' ELSE '0' END
        FROM MIG.Movimento m;

        UPDATE a
           SET a.DUPLICADA = 1
        FROM MIG.Movimento a
        WHERE a.ORIGEM = 'ACCESS_ARQMORTO'
          AND EXISTS (SELECT 1 FROM MIG.Movimento m WHERE m.ORIGEM = 'ACCESS_MOVTO' AND m.HASH_CONTEUDO = a.HASH_CONTEUDO);

        SET @EtapaAtual = 'Unidades';
        UPDATE m
           SET m.UNIDADE = CASE WHEN m.LOTE > 0       THEN 'L:' + CONVERT(VARCHAR(20), m.LOTE)
                                WHEN m.LINK_VENDA > 0 THEN 'V:' + CONVERT(VARCHAR(20), m.LINK_VENDA)
                                ELSE 'A:' + CASE m.ORIGEM WHEN 'ACCESS_MOVTO' THEN 'M' ELSE 'Q' END + ':' + CONVERT(VARCHAR(20), m.NUM) END
        FROM MIG.Movimento m
        WHERE m.SD_ACUM = 0 AND m.DUPLICADA = 0;

        CREATE INDEX IX_MIG_Movimento_UNIDADE ON MIG.Movimento (UNIDADE) INCLUDE (TIPO_CONTA, LADO, DT_VALIDA);
        CREATE INDEX IX_MIG_Movimento_ORIGEM_NUM ON MIG.Movimento (ORIGEM, NUM) INCLUDE (UNIDADE, DESTINO, LINK_VENDA, LOTE);

        SELECT x.UNIDADE,
               COALESCE(MAX(CASE WHEN x.TIPO_CONTA IN ('BCO', 'NA') THEN x.DT_VALIDA END), MAX(x.DT_VALIDA)) AS DT_UNIDADE,
               CAST('' AS VARCHAR(200)) AS PADRAO
        INTO #U
        FROM MIG.Movimento x
        WHERE x.UNIDADE <> ''
        GROUP BY x.UNIDADE;

        ;WITH P AS
        (
            SELECT d.UNIDADE, LEFT(d.UNIDADE, 1) + '|' + STRING_AGG(CAST(d.PAR AS VARCHAR(MAX)), '|') WITHIN GROUP (ORDER BY d.PAR) AS PADRAO
            FROM (SELECT DISTINCT x.UNIDADE, x.TIPO_CONTA + '-' + x.LADO AS PAR FROM MIG.Movimento x WHERE x.UNIDADE <> '') d
            GROUP BY d.UNIDADE
        )
        UPDATE u SET u.PADRAO = LEFT(p.PADRAO, 200) FROM #U u INNER JOIN P p ON p.UNIDADE = u.UNIDADE;

        UPDATE m
           SET m.DT_UNIDADE = u.DT_UNIDADE,
               m.PADRAO     = u.PADRAO
        FROM MIG.Movimento m
        INNER JOIN #U u ON u.UNIDADE = m.UNIDADE;

        SET @EtapaAtual = 'Destino';
        UPDATE m
           SET m.DESTINO = CASE WHEN m.DUPLICADA = 1                        THEN 'FORA_DUPLIC'
                                WHEN m.SD_ACUM = 1 AND m.DT_VALIDA <= @Corte THEN 'ARQ_MORTO'
                                WHEN m.SD_ACUM = 1                          THEN 'FORA_SDACUM'
                                WHEN m.DT_UNIDADE IS NULL                   THEN 'CASO_DATA'
                                WHEN m.DT_UNIDADE < @Corte                  THEN 'ARQ_MORTO'
                                ELSE 'SISTEMA' END
        FROM MIG.Movimento m;

        -- contrato de venda: imóvel + cliente da parcela (linha na conta 2 "Débitos")
        ;WITH C AS
        (
            SELECT d.UNIDADE, MIN(CONVERT(VARCHAR(12), d.IMOVEL) + ':' + CONVERT(VARCHAR(12), d.PARCEIRO)) AS CONTRATO
            FROM MIG.Movimento d
            WHERE d.UNIDADE LIKE 'V:%' AND d.CONTA = 2
            GROUP BY d.UNIDADE
        )
        UPDATE m SET m.CONTRATO = c.CONTRATO
        FROM MIG.Movimento m INNER JOIN C c ON c.UNIDADE = m.UNIDADE;

        UPDATE m
           SET m.DESTINO = 'SISTEMA'
        FROM MIG.Movimento m
        WHERE m.DESTINO = 'ARQ_MORTO' AND m.CONTRATO <> ''
          AND EXISTS (SELECT 1 FROM MIG.Movimento x WHERE x.CONTRATO = m.CONTRATO AND x.DESTINO = 'SISTEMA');

        DROP TABLE IF EXISTS #U;

        SELECT m.DESTINO, COUNT(*) AS LINHAS, COUNT(DISTINCT NULLIF(m.UNIDADE, '')) AS DOCUMENTOS,
               SUM(m.VALOR_DEBITO) AS DEBITOS, SUM(m.VALOR_CREDITO) AS CREDITOS
        FROM MIG.Movimento m
        GROUP BY m.DESTINO
        ORDER BY m.DESTINO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #U;
        END;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Movimento_Transformar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Movimento_Transformar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 18/11/2026
  Descrição   : Etapa 03c2, parte B: transforma os documentos do Access que vão
                para o sistema novo (MIG.Movimento, DESTINO = 'SISTEMA') em
                lançamento, parcela, baixa, movimento bancário e transferência,
                pelas regras aprovadas pelo Celso em 18/11/2026
                (docs/requisitos/Migracao_Movimento.md, seção 9):
                  LOTE      títulos da conta "Pagto em Lote" + uma saída (banco
                            ou caixinha) com o mesmo total: cada título vira conta
                            a pagar; a saída vira UM movimento ligado a todas as
                            baixas; o lote do Access vira um SIS.Lote;
                  VENDA     linha da conta "Débitos" (cliente) + entrada no banco
                            ou caixa: conta a receber; ligação com o contrato em
                            MIG.DePara_Venda;
                  AVULSO    pagamentos e recebimentos direto no banco ou no caixa
                            (caixinha = conta Caixa da empresa);
                  TRANSF    créditos e débitos soltos: transferência entre o banco
                            e o Caixa contábil da empresa (banco da linha, se
                            houver; senão a conta padrão da obra ou da empresa);
                  CASO      o resto: MIG.Caso, para a tela de correção.
                  ABATER    documento marcado na tela como "crédito" manual que
                            abate a parcela de uma venda (MIG.Caso_Correcao,
                            LINK_VENDA_DESTINO): vira uma baixa só de
                            abatimento na parcela (VALOR_PRINCIPAL = ABATIMENTO,
                            líquido zero, sem movimento no banco); a parcela
                            fica com o saldo real devido.
                Correções da tela (MIG.Caso_Correcao e Caso_Correcao_Linha) são
                aplicadas antes da classificação.
                Situação: linha confirmada = baixa; "efetuado" sem "confirmado"
                com data de pagamento = baixa não compensada (cheque); sem data
                = parcela em aberto. "Somente integração" = lançamento só
                contábil e baixa sem movimento no banco.
                @Unidade (tela de casos, botão "Conferir"): classifica só aquele
                documento, atualiza a linha dele em MIG.Caso e devolve uma
                linha (UNIDADE, REGRA, MOTIVO, DETALHE); nada é gravado no
                financeiro.
                MIG.Caso guarda os casos e também os documentos que já têm
                correção da tela (REGRA_ATUAL = como ficaram), para a tela
                mostrar o que foi resolvido.
                @Executar = 0 (padrão): só a prévia (classificação e números),
                nada é gravado no financeiro. @Executar = 1: apaga a carga
                anterior da migração (lotes de origem MIGRACAO) e grava de novo,
                tudo-ou-nada. Usuário "sistema", origem MIGRACAO.
                Pré-requisito: MIG_Movimento_Preparar e MIG_Cadastros_Processar.
                Schema MIG: só migração, NÃO entra no MASTER (regra 60).

  Changelog:
    v1.0 (18/11/2026) - Criação (etapa 03c2, parte B).
    v1.1 (18/11/2026) - Tela de casos: parâmetro @Unidade (conferir um
                        documento só); MIG.Caso atualizada por MERGE, mantendo
                        os documentos corrigidos (REGRA_ATUAL, MOTIVO_ORIGINAL).
    v1.2 (18/11/2026) - Aviso "Revisar" (MIG.Caso.REVISAR): linha corrigida que
                        mudou ou foi apagada no Access, documento com decisão
                        que mudou ou sumiu do Access.
    v1.3 (18/11/2026) - @Unidades (lista JSON): confere vários documentos de uma
                        vez (ações em lote da tela de casos); uma linha por
                        documento no retorno.
    v1.4 (18/11/2026) - Troca de lote pela tela (Caso_Correcao_Linha.LOTE): a
                        linha passa para o documento do lote novo (0 = sai do
                        lote: avulso ou venda); padrão de contas recalculado nos
                        documentos afetados; a conferência inclui o documento
                        de destino (depois dos pedidos).
    v1.5 (19/11/2026) - Lote novo da migração (900001 em diante); decisões da
                        tela (ignorar / arquivo morto) valem para o documento
                        como ele está depois da troca de lote.
    v1.6 (23/11/2026) - Etapa 03f2: decisão ABATER (resposta da Renata de
                        23/11/2026, nº 308074 e 308076): baixa só de abatimento
                        na parcela da venda de destino, na conta prevista da
                        parcela (ou no Caixa contábil da empresa), com o nº do
                        Access e o motivo. Destino inválido (venda que não
                        migra como conta a receber, já paga, abatimento maior
                        que a parcela) devolve o documento para a lista de
                        casos com o motivo. Conferir um documento ABATER
                        confere também a venda de destino.
    v1.7 (28/11/2026) - Etapa P28c: referência da venda do Access em cada
                        lançamento a receber de venda, em
                        FIN.Lancamento_Venda_Access (fica depois da virada, para
                        a fase 5): vínculo da parcela (LinkVenda), contrato
                        (imóvel + cliente), documento e o imóvel,
                        a obra e o cliente com os nomes do Access.
    v1.8 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Movimento_Transformar;                 -- prévia
    -- EXEC MIG.MIG_Movimento_Transformar @Executar = 1;   -- grava
    -- EXEC MIG.MIG_Movimento_Transformar @Unidade = 'L:123'; -- confere um documento
    -- EXEC MIG.MIG_Movimento_Transformar @Unidades = N'["L:123","V:45"]'; -- confere vários
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Movimento_Transformar]
    @Executar           BIT          = 0,
    @NomeCaixa          NVARCHAR(60) = N'Caixa',
    @NomeCaixaContabil  NVARCHAR(60) = N'Caixa contábil',
    @Unidade            VARCHAR(40)  = NULL,
    @Unidades           NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[MIG].[MIG_Movimento_Transformar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @IdSistema    INT;
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @IdPrincipal  INT;
    DECLARE @IdLoteGeral  BIGINT;
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();

    BEGIN TRY
        DROP TABLE IF EXISTS #L, #U, #CentroAdm, #Caixa, #CxContabil, #T, #TR, #MapLote, #MapLanc, #MapParc, #Mov, #MapMov, #MapTr, #Hist, #Dec, #CasoNovo, #Rev, #Sel, #Ab;

        IF OBJECT_ID(N'MIG.Movimento', N'U') IS NULL
            THROW 50001, N'Rode antes o MIG.MIG_Movimento_Preparar.', 1;
        IF NOT EXISTS (SELECT 1 FROM MIG.DePara_Centro) OR NOT EXISTS (SELECT 1 FROM MIG.DePara_Plano)
            THROW 50001, N'Rode antes o MIG.MIG_Cadastros_Processar.', 1;
        -- documentos escolhidos (tela de casos): um (@Unidade) ou vários (@Unidades)
        CREATE TABLE #Sel (UNIDADE VARCHAR(40) NOT NULL PRIMARY KEY, PEDIDO BIT NOT NULL DEFAULT (1));
        IF @Unidade IS NOT NULL
            INSERT INTO #Sel (UNIDADE) VALUES (@Unidade);
        IF ISJSON(ISNULL(@Unidades, N'')) = 1
            INSERT INTO #Sel (UNIDADE)
            SELECT DISTINCT LEFT(j.value, 40) FROM OPENJSON(@Unidades) j
            WHERE j.value IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #Sel s WHERE s.UNIDADE = LEFT(j.value, 40));
        DECLARE @Filtrar BIT = CASE WHEN EXISTS (SELECT 1 FROM #Sel) THEN 1 ELSE 0 END;
        -- linha trocada de lote: confere também o documento para onde ela foi
        INSERT INTO #Sel (UNIDADE, PEDIDO)
        SELECT DISTINCT d.UNIDADE, 0
        FROM MIG.Caso_Correcao_Linha o
        INNER JOIN MIG.Movimento m ON m.ORIGEM = o.ORIGEM AND m.NUM = o.NUM
        CROSS APPLY (SELECT CAST(CASE WHEN o.LOTE IS NULL THEN m.UNIDADE
                                         WHEN o.LOTE > 0 THEN 'L:' + CONVERT(VARCHAR(20), o.LOTE)
                                         WHEN m.LINK_VENDA > 0 THEN 'V:' + CONVERT(VARCHAR(20), m.LINK_VENDA)
                                         ELSE 'A:' + CASE m.ORIGEM WHEN 'ACCESS_MOVTO' THEN 'M' ELSE 'Q' END + ':' + CONVERT(VARCHAR(20), m.NUM) END AS VARCHAR(40)) AS UNIDADE) d
        WHERE @Filtrar = 1 AND o.LOTE IS NOT NULL
          AND o.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s)
          AND NOT EXISTS (SELECT 1 FROM #Sel s WHERE s.UNIDADE = d.UNIDADE);
        -- documento que abate uma parcela: confere também a venda de destino
        INSERT INTO #Sel (UNIDADE, PEDIDO)
        SELECT DISTINCT 'V:' + CONVERT(VARCHAR(20), cc.LINK_VENDA_DESTINO), 0
        FROM MIG.Caso_Correcao cc
        WHERE @Filtrar = 1 AND cc.ACAO = 'ABATER'
          AND cc.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s)
          AND NOT EXISTS (SELECT 1 FROM #Sel s WHERE s.UNIDADE = 'V:' + CONVERT(VARCHAR(20), cc.LINK_VENDA_DESTINO));
        IF (@Unidade IS NOT NULL OR @Unidades IS NOT NULL) AND @Filtrar = 0
            THROW 50001, N'Nenhum documento informado para conferir.', 1;
        IF @Filtrar = 1 AND ISNULL(@Executar, 0) = 1
            THROW 50001, N'A conferência de documentos escolhidos (@Unidade/@Unidades) não grava: rode sem @Executar.', 1;

        SELECT @IdSistema = u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdSistema);
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Origem = N'MIGRACAO';
        SELECT @IdPrincipal = e.ID_EMPRESA
        FROM CAD.Empresa e INNER JOIN MIG.Classif_Empresa c ON c.CODIGO_MASTER = e.CODIGO_ACCESS AND c.PRINCIPAL = 1;

        /* ------------------------------------------------------------------
           1. Linhas do Access (com as correções da tela) e os de-paras
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Linhas';
        SELECT h.CodHistorico AS COD, f.ID_HISTORICO_PADRAO
        INTO #Hist
        FROM (SELECT TRY_CONVERT(INT, a.CodHistorico) AS CodHistorico, LEFT(LTRIM(RTRIM(ISNULL(a.Descricao, N''))), 80) AS DESCRICAO FROM MIG.Access_Historico a) h
        CROSS APPLY (SELECT TOP (1) x.ID_HISTORICO_PADRAO FROM FIN.Historico_Padrao x
                     WHERE x.CODIGO_ACCESS = h.CodHistorico OR x.DESCRICAO = h.DESCRICAO
                     ORDER BY CASE WHEN x.CODIGO_ACCESS = h.CodHistorico THEN 0 ELSE 1 END) f
        WHERE h.CodHistorico IS NOT NULL;

        SELECT m.ORIGEM, m.NUM, eu.UNIDADE, m.PADRAO, m.CONTRATO, m.LINK_VENDA, m.IMOVEL,
               m.UNIDADE AS UNIDADE_ACCESS, CAST(CASE WHEN o.LOTE IS NULL THEN 0 ELSE 1 END AS BIT) AS MOVIDA,
               COALESCE(o.EMP_VINCULADA, m.EMP_VINCULADA) AS EV,
               COALESCE(o.PARCEIRO, m.PARCEIRO)           AS PAR,
               COALESCE(o.CONTA, m.CONTA)                 AS CONTA,
               COALESCE(o.PLANO3, m.PLANO3)               AS P3,
               m.HISTORICO,
               CASE WHEN COALESCE(o.DT_MOVTO,  m.DT_MOVTO)  BETWEEN '2000-01-01' AND '2060-12-31' THEN COALESCE(o.DT_MOVTO,  m.DT_MOVTO)  END AS DM,
               CASE WHEN COALESCE(o.DT_VENCTO, m.DT_VENCTO) BETWEEN '2000-01-01' AND '2060-12-31' THEN COALESCE(o.DT_VENCTO, m.DT_VENCTO) END AS DV,
               CASE WHEN COALESCE(o.DT_PAGTO,  m.DT_PAGTO)  BETWEEN '2000-01-01' AND '2060-12-31' THEN COALESCE(o.DT_PAGTO,  m.DT_PAGTO)  END AS DP,
               m.DT_UNIDADE,
               COALESCE(o.VALOR_DEBITO, m.VALOR_DEBITO)   AS DEB,
               COALESCE(o.VALOR_CREDITO, m.VALOR_CREDITO) AS CRE,
               COALESCE(o.CONFIRMADO, m.CONFIRMADO)       AS CONF,
               m.EFETUADO AS EFET, m.INTEGRACAO AS INTEG, m.SOMENTE_INTEGRACAO AS SOI,
               m.NUM_DOC, m.COMPLEMENTO, m.OBSERVACAO, m.NOTA_FISCAL,
               CAST('' AS VARCHAR(4)) AS TC, CAST('' AS CHAR(1)) AS LADO, CAST(0 AS DECIMAL(18,2)) AS VALOR,
               CAST(NULL AS INT) AS ID_CENTRO, CAST(NULL AS INT) AS ID_EMPRESA, CAST(NULL AS INT) AS ID_CONTA_PADRAO,
               CAST(NULL AS INT) AS ID_PESSOA, CAST(NULL AS INT) AS ID_PLANO, CAST(NULL AS INT) AS ID_CONTA_BCO,
               CAST(NULL AS INT) AS ID_EMPRESA_BCO, CAST(NULL AS INT) AS ID_HIST
        INTO #L
        FROM MIG.Movimento m
        LEFT JOIN MIG.Caso_Correcao_Linha o ON o.ORIGEM = m.ORIGEM AND o.NUM = m.NUM
        CROSS APPLY (SELECT CAST(CASE WHEN o.LOTE IS NULL THEN m.UNIDADE
                                         WHEN o.LOTE > 0 THEN 'L:' + CONVERT(VARCHAR(20), o.LOTE)
                                         WHEN m.LINK_VENDA > 0 THEN 'V:' + CONVERT(VARCHAR(20), m.LINK_VENDA)
                                         ELSE 'A:' + CASE m.ORIGEM WHEN 'ACCESS_MOVTO' THEN 'M' ELSE 'Q' END + ':' + CONVERT(VARCHAR(20), m.NUM) END AS VARCHAR(40)) AS UNIDADE) eu
        WHERE m.DESTINO = 'SISTEMA'
          AND (@Filtrar = 0 OR m.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s) OR eu.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s))
          AND ISNULL(o.IGNORAR_LINHA, 0) = 0
          AND NOT EXISTS (SELECT 1 FROM MIG.Caso_Correcao c WHERE c.UNIDADE = eu.UNIDADE);

        CREATE UNIQUE CLUSTERED INDEX IX_L ON #L (ORIGEM, NUM);
        CREATE INDEX IX_L_U ON #L (UNIDADE);

        UPDATE l
           SET l.TC    = CASE l.CONTA WHEN 1 THEN 'CRED' WHEN 2 THEN 'DEB' WHEN 3 THEN 'LOTE' WHEN 9 THEN 'NA' ELSE 'BCO' END,
               l.LADO  = CASE WHEN l.DEB > 0 AND l.CRE > 0 THEN 'X' WHEN l.DEB > 0 THEN 'D' WHEN l.CRE > 0 THEN 'C' ELSE '0' END,
               l.VALOR = l.DEB + l.CRE
        FROM #L l;

        UPDATE l
           SET l.ID_CENTRO       = COALESCE(dp.ID_CENTRO_CUSTO, dc.ID_CENTRO_CUSTO),
               l.ID_EMPRESA      = COALESCE(cc.ID_EMPRESA, dc.ID_EMPRESA),
               l.ID_CONTA_PADRAO = dc.ID_CONTA_PADRAO,
               l.ID_PESSOA       = p.ID_PESSOA,
               l.ID_PLANO        = dp.ID_PLANO_CONTA,
               l.ID_CONTA_BCO    = CASE WHEN l.TC = 'BCO' THEN k.ID_CONTA END,
               l.ID_EMPRESA_BCO  = CASE WHEN l.TC = 'BCO' THEN k.ID_EMPRESA END,
               l.ID_HIST         = h.ID_HISTORICO_PADRAO
        FROM #L l
        LEFT JOIN MIG.DePara_Centro dc ON dc.CODIGO_VINCULADA = l.EV
        LEFT JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = l.P3
        LEFT JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = dp.ID_CENTRO_CUSTO
        LEFT JOIN CAD.Pessoa p         ON p.CODIGO_ACCESS = l.PAR AND l.PAR > 1
        LEFT JOIN BANCO.Conta k        ON k.CODIGO_ACCESS = l.CONTA
        LEFT JOIN #Hist h              ON h.COD = l.HISTORICO;

        /* ------------------------------------------------------------------
           2. Classificação de cada documento (unidade)
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Classificação';
        SELECT l.UNIDADE, MIN(l.PADRAO) AS PADRAO, LEFT(l.UNIDADE, 1) AS TIPO_U,
               COUNT(*) AS N, MIN(l.DT_UNIDADE) AS DT_UNIDADE,
               SUM(l.DEB) AS S_DEB_TOTAL, SUM(l.CRE) AS S_CRE_TOTAL,
               SUM(CASE WHEN l.LADO = 'X' THEN 1 ELSE 0 END) AS N_DUPLO,
               SUM(CASE WHEN l.LADO IN ('D', 'C') THEN 1 ELSE 0 END) AS N_NZ,
               SUM(CASE WHEN l.TC = 'LOTE' AND l.LADO = 'D' THEN 1 ELSE 0 END) AS N_LOTE,
               SUM(CASE WHEN l.TC IN ('BCO', 'NA') AND l.LADO = 'D' THEN 1 ELSE 0 END) AS N_PAG,
               SUM(CASE WHEN l.TC IN ('BCO', 'NA') AND l.LADO = 'C' THEN 1 ELSE 0 END) AS N_REC,
               SUM(CASE WHEN l.TC = 'BCO' AND l.LADO = 'D' THEN 1 ELSE 0 END) AS N_PAG_BCO,
               SUM(CASE WHEN l.TC = 'BCO' AND l.LADO = 'C' THEN 1 ELSE 0 END) AS N_REC_BCO,
               SUM(CASE WHEN l.TC = 'CRED' AND l.LADO = 'C' THEN 1 ELSE 0 END) AS N_CRED,
               SUM(CASE WHEN l.TC = 'DEB' AND l.LADO = 'D' THEN 1 ELSE 0 END) AS N_DEBD,
               SUM(CASE WHEN l.LADO IN ('D', 'C') AND NOT ((l.TC = 'LOTE' AND l.LADO = 'D') OR l.TC IN ('BCO', 'NA')
                                                         OR (l.TC = 'CRED' AND l.LADO = 'C') OR (l.TC = 'DEB' AND l.LADO = 'D')) THEN 1 ELSE 0 END) AS N_OUTRO,
               SUM(CASE WHEN l.TC = 'LOTE' AND l.LADO = 'D' THEN l.VALOR ELSE 0 END) AS S_LOTE,
               SUM(CASE WHEN l.TC IN ('BCO', 'NA') AND l.LADO = 'D' THEN l.VALOR ELSE 0 END) AS S_PAG,
               SUM(CASE WHEN l.TC IN ('BCO', 'NA') AND l.LADO = 'C' THEN l.VALOR ELSE 0 END) AS S_REC,
               SUM(CASE WHEN l.TC = 'CRED' AND l.LADO = 'C' THEN l.VALOR ELSE 0 END) AS S_CRED,
               SUM(CASE WHEN l.TC = 'DEB' AND l.LADO = 'D' THEN l.VALOR ELSE 0 END) AS S_DEBD,
               SUM(CASE WHEN l.TC IN ('CRED', 'DEB') AND l.LADO IN ('D', 'C') AND l.CONF = 0 THEN 1 ELSE 0 END) AS N_TR_NAO_CONF,
               CAST('' AS VARCHAR(12)) AS REGRA, CAST(N'' AS NVARCHAR(400)) AS MOTIVO, CAST(N'' AS NVARCHAR(400)) AS DETALHE
        INTO #U
        FROM #L l
        GROUP BY l.UNIDADE;

        -- documentos que ganharam ou perderam linha por troca de lote: padrão de contas refeito
        WITH Afetadas AS (
            SELECT l.UNIDADE FROM #L l WHERE l.MOVIDA = 1
            UNION SELECT l.UNIDADE_ACCESS FROM #L l WHERE l.MOVIDA = 1),
        Pares AS (
            SELECT DISTINCT l.UNIDADE, CONVERT(VARCHAR(20), l.TC + '-' + l.LADO) AS PAR
            FROM #L l INNER JOIN Afetadas a ON a.UNIDADE = l.UNIDADE)
        UPDATE u
           SET u.PADRAO = LEFT(LEFT(u.UNIDADE, 1) + '|' + p.PADRAO, 200)
        FROM #U u
        INNER JOIN (SELECT x.UNIDADE, STRING_AGG(x.PAR, '|') WITHIN GROUP (ORDER BY x.PAR) AS PADRAO FROM Pares x GROUP BY x.UNIDADE) p
                ON p.UNIDADE = u.UNIDADE;

        UPDATE u
           SET u.REGRA = CASE
                   WHEN u.N_DUPLO > 0 THEN 'CASO'
                   WHEN u.N_NZ = 0 THEN 'CASO'
                   WHEN u.N_OUTRO > 0 THEN 'CASO'
                   WHEN u.N_LOTE > 0 AND u.TIPO_U = 'L' AND u.N_PAG = 1 AND u.N_REC = 0 AND u.N_DEBD = 0 AND ABS(u.S_LOTE - u.S_PAG) <= 0.01 THEN 'LOTE'
                   WHEN u.N_LOTE > 0 THEN 'CASO'
                   WHEN u.TIPO_U = 'V' AND u.N_NZ = 2 AND u.N_DEBD = 1 AND u.N_REC = 1 AND ABS(u.S_DEBD - u.S_REC) <= 0.01 THEN 'VENDA'
                   WHEN u.TIPO_U = 'V' THEN 'CASO'
                   WHEN u.N_NZ = 2 AND u.N_PAG_BCO = 1 AND u.N_CRED = 1 AND u.S_PAG = u.S_CRED THEN 'TRANSF_PAR'
                   WHEN u.N_NZ = 2 AND u.N_REC_BCO = 1 AND u.N_DEBD = 1 AND u.S_REC = u.S_DEBD THEN 'TRANSF_PAR'
                   WHEN u.N_CRED + u.N_DEBD = u.N_NZ AND u.N_TR_NAO_CONF = 0 THEN 'TRANSF'
                   WHEN u.N_CRED + u.N_DEBD = u.N_NZ THEN 'CASO'
                   WHEN u.N_CRED + u.N_DEBD = 0 THEN 'AVULSO'
                   ELSE 'CASO' END,
               u.MOTIVO = CASE
                   WHEN u.N_DUPLO > 0 THEN N'Linha com débito e crédito ao mesmo tempo'
                   WHEN u.N_NZ = 0 THEN N'Documento com valor zero'
                   WHEN u.N_OUTRO > 0 THEN N'Combinação de contas não prevista (' + CONVERT(NVARCHAR(200), u.PADRAO) + N')'
                   WHEN u.N_LOTE > 0 AND u.TIPO_U <> 'L' THEN N'Título de pagamento em lote fora de um lote'
                   WHEN u.N_LOTE > 0 AND u.N_PAG = 0 THEN N'Pagamento em lote sem a saída do banco ou do caixa'
                   WHEN u.N_LOTE > 0 AND u.N_PAG > 1 THEN N'Pagamento em lote com mais de uma saída'
                   WHEN u.N_LOTE > 0 AND (u.N_REC > 0 OR u.N_DEBD > 0) THEN N'Pagamento em lote com entrada no mesmo lote'
                   WHEN u.N_LOTE > 0 THEN N'Total dos títulos do lote diferente da saída do banco ou do caixa'
                   WHEN u.TIPO_U = 'V' THEN N'Parcela de venda fora do padrão (' + CONVERT(NVARCHAR(200), u.PADRAO) + N')'
                   WHEN u.N_CRED + u.N_DEBD = u.N_NZ THEN N'Transferência não confirmada'
                   ELSE N'Combinação de contas não prevista (' + CONVERT(NVARCHAR(200), u.PADRAO) + N')' END
        FROM #U u;
        UPDATE #U SET DETALHE = N'Títulos ' + FORMAT(S_LOTE, 'N2', 'pt-BR') + N'; saída ' + FORMAT(S_PAG, 'N2', 'pt-BR')
        WHERE REGRA = 'CASO' AND N_LOTE > 0;
        UPDATE #U SET MOTIVO = N'', DETALHE = N'' WHERE REGRA <> 'CASO';

        /* ------------------------------------------------------------------
           3. Contas auxiliares: centro administrativo, caixa e Caixa contábil
              de cada empresa
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Contas auxiliares';
        SELECT c.ID_EMPRESA, MIN(c.ID_CENTRO_CUSTO) AS ID_CENTRO
        INTO #CentroAdm
        FROM CAD.Centro_Custo c
        WHERE c.TIPO = 'ADMINISTRATIVO' AND c.ATIVO = 1 AND c.CODIGO_ACCESS IS NOT NULL
        GROUP BY c.ID_EMPRESA;

        SELECT e.ID_EMPRESA,
               (SELECT TOP (1) k.ID_CONTA FROM BANCO.Conta k
                WHERE k.ID_EMPRESA = e.ID_EMPRESA AND k.TIPO = 'CAIXA' AND k.DESCRICAO <> @NomeCaixaContabil
                ORDER BY k.ATIVO DESC, CASE WHEN k.CODIGO_ACCESS IS NULL THEN 1 ELSE 0 END, k.ID_CONTA) AS ID_CONTA
        INTO #Caixa
        FROM CAD.Empresa e
        WHERE e.CODIGO_ACCESS IS NOT NULL;

        SELECT k.ID_EMPRESA, MIN(k.ID_CONTA) AS ID_CONTA
        INTO #CxContabil
        FROM BANCO.Conta k
        WHERE k.TIPO = 'CAIXA' AND k.DESCRICAO = @NomeCaixaContabil
        GROUP BY k.ID_EMPRESA;

        /* ------------------------------------------------------------------
           4. Títulos (lançamentos) e transferências a gerar
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Títulos';
        -- linha que paga/recebe em cada LOTE e VENDA
        ;WITH Pag AS
        (
            SELECT l.UNIDADE, l.ORIGEM, l.NUM, l.TC, l.CONF, l.EFET, l.SOI, l.DP, l.DM, l.DV, l.ID_CONTA_BCO, l.ID_EMPRESA, l.ID_CENTRO, l.ID_PLANO,
                   l.ID_PESSOA, l.EV, l.VALOR, l.COMPLEMENTO, l.NUM_DOC, l.INTEG,
                   ROW_NUMBER() OVER (PARTITION BY l.UNIDADE ORDER BY l.NUM) AS RN
            FROM #L l
            INNER JOIN #U u ON u.UNIDADE = l.UNIDADE
            WHERE (u.REGRA = 'LOTE'  AND l.TC IN ('BCO', 'NA') AND l.LADO = 'D')
               OR (u.REGRA = 'VENDA' AND l.TC IN ('BCO', 'NA') AND l.LADO = 'C')
        )
        SELECT t.ORIGEM, t.NUM, t.UNIDADE, u.REGRA,
               CAST(CASE WHEN u.REGRA = 'VENDA' THEN 'R' WHEN u.REGRA = 'LOTE' THEN 'P' WHEN t.LADO = 'D' THEN 'P' ELSE 'R' END AS CHAR(1)) AS TIPO,
               -- obra/plano: na venda vêm da linha da entrada; nos demais, do próprio título
               CASE WHEN u.REGRA = 'VENDA' THEN COALESCE(p.ID_CENTRO, t.ID_CENTRO) ELSE t.ID_CENTRO END AS ID_CENTRO,
               CASE WHEN u.REGRA = 'VENDA' THEN COALESCE(p.ID_EMPRESA, t.ID_EMPRESA) ELSE t.ID_EMPRESA END AS ID_EMPRESA,
               CASE WHEN u.REGRA = 'VENDA' THEN COALESCE(p.ID_PLANO, t.ID_PLANO) ELSE t.ID_PLANO END AS ID_PLANO,
               COALESCE(t.ID_PESSOA, p.ID_PESSOA) AS ID_PESSOA,
               t.ID_HIST,
               CAST(LEFT(ISNULL(t.NUM_DOC, N''), 40) AS NVARCHAR(40)) AS DOCUMENTO,
               COALESCE(t.DM, t.DV, t.DT_UNIDADE) AS DT_EMISSAO,
               COALESCE(t.DV, t.DM, t.DT_UNIDADE) AS DT_VENC,
               CAST(LEFT(ISNULL(NULLIF(t.COMPLEMENTO, N''), ISNULL(p.COMPLEMENTO, N'')), 200) AS NVARCHAR(200)) AS HISTORICO,
               CAST(LEFT(CONCAT_WS(N' | ', NULLIF(t.OBSERVACAO, N''), N'NF: ' + NULLIF(t.NOTA_FISCAL, N''),
                                   N'Access: ' + t.ORIGEM + N' ' + CONVERT(NVARCHAR(12), t.NUM) + N', documento ' + t.UNIDADE), 2000) AS NVARCHAR(2000)) AS OBSERVACAO,
               t.VALOR,
               CAST(CASE WHEN t.SOI = 1 THEN 'SO_CONTABIL' WHEN t.INTEG = 1 THEN 'COMPLETA' ELSE 'NENHUMA' END AS VARCHAR(12)) AS INTEGRACAO,
               -- quem paga: a linha da saída/entrada (LOTE/VENDA) ou o próprio título (AVULSO)
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.TC ELSE t.TC END AS TC_PAG,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.ID_CONTA_BCO ELSE t.ID_CONTA_BCO END AS ID_CONTA_BCO,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.CONF ELSE t.CONF END AS CONF,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.EFET ELSE t.EFET END AS EFET,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.SOI ELSE t.SOI END AS SOI_PAG,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN COALESCE(p.DP, p.DM, t.DP, t.DM) ELSE COALESCE(t.DP, t.DM, t.DV) END AS DT_PAG,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.DP ELSE t.DP END AS DP_ORIGINAL,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.ORIGEM ELSE t.ORIGEM END AS PAG_ORIGEM,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.NUM ELSE t.NUM END AS PAG_NUM,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN p.ID_EMPRESA ELSE NULL END AS ID_EMPRESA_PAG,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN ISNULL(p.COMPLEMENTO, N'') ELSE ISNULL(t.COMPLEMENTO, N'') END AS HIST_PAG,
               CASE WHEN u.REGRA IN ('LOTE', 'VENDA') THEN ISNULL(p.NUM_DOC, N'') ELSE ISNULL(t.NUM_DOC, N'') END AS DOC_PAG,
               t.LINK_VENDA, t.IMOVEL, t.PAR, t.CONTRATO, t.NUM_DOC,
               CAST(NULL AS INT) AS ID_CONTA_PAG,
               CAST(0 AS BIT) AS PAGO, CAST(1 AS BIT) AS COMPENSADO, CAST(0 AS BIT) AS GERA_MOV
        INTO #T
        FROM #L t
        INNER JOIN #U u ON u.UNIDADE = t.UNIDADE
        LEFT JOIN Pag p ON p.UNIDADE = t.UNIDADE AND p.RN = 1 AND u.REGRA IN ('LOTE', 'VENDA')
        WHERE (u.REGRA = 'LOTE'   AND t.TC = 'LOTE' AND t.LADO = 'D')
           OR (u.REGRA = 'VENDA'  AND t.TC = 'DEB'  AND t.LADO = 'D')
           OR (u.REGRA = 'AVULSO' AND t.TC IN ('BCO', 'NA') AND t.LADO IN ('D', 'C'));

        -- empresa e obra: sem obra no Access ("N/A"), usa a empresa da conta que pagou e a área administrativa dela
        UPDATE t SET t.ID_EMPRESA = COALESCE(t.ID_EMPRESA, t.ID_EMPRESA_PAG, k.ID_EMPRESA, @IdPrincipal)
        FROM #T t LEFT JOIN BANCO.Conta k ON k.ID_CONTA = t.ID_CONTA_BCO;
        UPDATE t SET t.ID_CENTRO = a.ID_CENTRO
        FROM #T t INNER JOIN #CentroAdm a ON a.ID_EMPRESA = t.ID_EMPRESA
        WHERE t.ID_CENTRO IS NULL;

        -- conta que pagou: o banco da linha ou o caixa da empresa (no lote, a empresa do 1º título)
        ;WITH EmpLote AS (SELECT t.UNIDADE, MIN(t.ID_EMPRESA) AS ID_EMPRESA FROM #T t WHERE t.REGRA = 'LOTE' GROUP BY t.UNIDADE)
        UPDATE t
           SET t.ID_CONTA_PAG = CASE WHEN t.TC_PAG = 'BCO' THEN t.ID_CONTA_BCO
                                     ELSE (SELECT c.ID_CONTA FROM #Caixa c WHERE c.ID_EMPRESA = COALESCE(t.ID_EMPRESA_PAG, el.ID_EMPRESA, t.ID_EMPRESA)) END,
               t.PAGO       = CASE WHEN t.CONF = 1 OR (t.EFET = 1 AND t.DP_ORIGINAL IS NOT NULL) THEN 1 ELSE 0 END,
               t.COMPENSADO = CASE WHEN t.CONF = 1 THEN 1 ELSE 0 END
        FROM #T t LEFT JOIN EmpLote el ON el.UNIDADE = t.UNIDADE;
        UPDATE #T SET GERA_MOV = CASE WHEN PAGO = 1 AND COMPENSADO = 1 AND SOI_PAG = 0 THEN 1 ELSE 0 END;

        -- transferências (créditos e débitos soltos; pares banco + contrapartida)
        SET @EtapaAtual = 'Transferências';
        SELECT l.ORIGEM, l.NUM, l.UNIDADE, u.REGRA,
               COALESCE(l.DP, l.DM, l.DV) AS DT,
               l.VALOR,
               CAST(LEFT(CONCAT_WS(N' - ', NULLIF(l.COMPLEMENTO, N''), NULLIF(l.NUM_DOC, N''), N'Access ' + CONVERT(NVARCHAR(12), l.NUM)), 200) AS NVARCHAR(200)) AS HISTORICO,
               -- banco: o da linha do par; senão a conta padrão da obra; senão a da empresa
               COALESCE(b.ID_CONTA_BCO, l.ID_CONTA_PADRAO, e.ID_CONTA_BANCARIA_PADRAO) AS ID_BANCO,
               l.LADO, l.TC, l.ID_EMPRESA,
               b.ORIGEM AS BCO_ORIGEM, b.NUM AS BCO_NUM,
               CAST(NULL AS INT) AS ID_CX, CAST(NULL AS INT) AS ID_ORIGEM, CAST(NULL AS INT) AS ID_DESTINO
        INTO #TR
        FROM #L l
        INNER JOIN #U u ON u.UNIDADE = l.UNIDADE
        LEFT JOIN #L b ON b.UNIDADE = l.UNIDADE AND u.REGRA = 'TRANSF_PAR' AND b.TC = 'BCO'
        LEFT JOIN CAD.Empresa e ON e.ID_EMPRESA = l.ID_EMPRESA
        WHERE u.REGRA IN ('TRANSF', 'TRANSF_PAR') AND ((l.TC = 'CRED' AND l.LADO = 'C') OR (l.TC = 'DEB' AND l.LADO = 'D'));

        UPDATE r
           SET r.ID_CX      = x.ID_CONTA,
               r.ID_ORIGEM  = CASE WHEN r.TC = 'CRED' THEN r.ID_BANCO ELSE x.ID_CONTA END,   -- crédito solto: saque do banco para o caixa contábil
               r.ID_DESTINO = CASE WHEN r.TC = 'CRED' THEN x.ID_CONTA ELSE r.ID_BANCO END    -- débito solto: do caixa contábil para o banco
        FROM #TR r
        LEFT JOIN BANCO.Conta k ON k.ID_CONTA = r.ID_BANCO
        LEFT JOIN #CxContabil x ON x.ID_EMPRESA = k.ID_EMPRESA;

        -- transferência sem banco identificável vira caso
        UPDATE u SET u.REGRA = 'CASO', u.MOTIVO = N'Transferência sem conta bancária identificável (obra sem conta padrão)'
        FROM #U u WHERE EXISTS (SELECT 1 FROM #TR r WHERE r.UNIDADE = u.UNIDADE AND (r.ID_ORIGEM IS NULL OR r.ID_DESTINO IS NULL OR r.ID_ORIGEM = r.ID_DESTINO));
        DELETE r FROM #TR r INNER JOIN #U u ON u.UNIDADE = r.UNIDADE WHERE u.REGRA = 'CASO';

        -- título pago sem conta (empresa sem caixa) vira caso
        UPDATE u SET u.REGRA = 'CASO', u.MOTIVO = N'Pagamento sem conta identificável'
        FROM #U u WHERE EXISTS (SELECT 1 FROM #T t WHERE t.UNIDADE = u.UNIDADE AND t.PAGO = 1 AND t.ID_CONTA_PAG IS NULL AND t.TC_PAG = 'BCO');
        DELETE t FROM #T t INNER JOIN #U u ON u.UNIDADE = t.UNIDADE WHERE u.REGRA = 'CASO';

        -- abatimentos: "crédito" manual do Access que abate a parcela de uma venda
        SET @EtapaAtual = 'Abatimentos';
        SELECT cc.UNIDADE, cc.LINK_VENDA_DESTINO AS LINK, cc.MOTIVO AS MOTIVO_TELA, x.NUM, x.DT, x.VALOR,
               t.ORIGEM AS T_ORIGEM, t.NUM AS T_NUM, t.VALOR AS T_VALOR, t.PAGO AS T_PAGO,
               COALESCE(t.ID_CONTA_PAG, cx.ID_CONTA) AS ID_CONTA,
               CAST(N'' AS NVARCHAR(400)) AS ERRO
        INTO #Ab
        FROM MIG.Caso_Correcao cc
        CROSS APPLY (SELECT MIN(m.NUM) AS NUM,
                            COALESCE(MIN(CASE WHEN m.DT_MOVTO BETWEEN '2000-01-01' AND '2060-12-31' THEN m.DT_MOVTO END), MIN(m.DT_UNIDADE)) AS DT,
                            SUM(ISNULL(m.VALOR_CREDITO, 0) - ISNULL(m.VALOR_DEBITO, 0)) AS VALOR
                     FROM MIG.vw_MIG_Linha_Unidade v
                     INNER JOIN MIG.Movimento m ON m.ORIGEM = v.ORIGEM AND m.NUM = v.NUM
                     WHERE v.UNIDADE = cc.UNIDADE) x
        OUTER APPLY (SELECT TOP (1) t.ORIGEM, t.NUM, t.VALOR, t.PAGO, t.ID_CONTA_PAG, t.ID_EMPRESA
                     FROM #T t
                     WHERE t.REGRA = 'VENDA' AND t.UNIDADE = 'V:' + CONVERT(VARCHAR(20), cc.LINK_VENDA_DESTINO)
                     ORDER BY t.NUM) t
        LEFT JOIN #CxContabil cx ON cx.ID_EMPRESA = t.ID_EMPRESA
        WHERE cc.ACAO = 'ABATER'
          AND (@Filtrar = 0 OR cc.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s));

        UPDATE a
           SET a.ERRO = CASE
                   WHEN ISNULL(a.VALOR, 0) <= 0 THEN N'Abatimento: o documento não tem valor de crédito'
                   WHEN a.DT IS NULL THEN N'Abatimento: o documento não tem data'
                   WHEN a.T_NUM IS NULL THEN N'Abatimento: a venda ' + CONVERT(NVARCHAR(20), a.LINK) + N' não migra como conta a receber'
                   WHEN a.T_PAGO = 1 THEN N'Abatimento: a parcela da venda ' + CONVERT(NVARCHAR(20), a.LINK) + N' já está paga'
                   WHEN a.ID_CONTA IS NULL THEN N'Abatimento: a parcela da venda ' + CONVERT(NVARCHAR(20), a.LINK) + N' não tem conta prevista'
                   WHEN s.TOTAL > a.T_VALOR THEN N'Abatimento maior que a parcela da venda ' + CONVERT(NVARCHAR(20), a.LINK)
                                                 + N' (' + FORMAT(s.TOTAL, 'N2', 'pt-BR') + N' × ' + FORMAT(a.T_VALOR, 'N2', 'pt-BR') + N')'
                   ELSE N'' END
        FROM #Ab a
        OUTER APPLY (SELECT SUM(ISNULL(b.VALOR, 0)) AS TOTAL FROM #Ab b WHERE b.LINK = a.LINK) s;

        -- casos para a tela, mais os documentos que já têm correção da tela
        SET @EtapaAtual = 'Casos';
        SELECT v.UNIDADE, MIN(m.PADRAO) AS PADRAO, COUNT(*) AS N, SUM(m.VALOR_DEBITO) AS D, SUM(m.VALOR_CREDITO) AS C,
               MIN(m.DT_UNIDADE) AS DT, MIN(cc.ACAO) AS ACAO
        INTO #Dec
        FROM MIG.vw_MIG_Linha_Unidade v
        INNER JOIN MIG.Movimento m ON m.ORIGEM = v.ORIGEM AND m.NUM = v.NUM
        INNER JOIN MIG.Caso_Correcao cc ON cc.UNIDADE = v.UNIDADE
        WHERE @Filtrar = 0 OR v.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s)
        GROUP BY v.UNIDADE;

        SELECT u.UNIDADE, CAST(ISNULL(u.PADRAO, '') AS VARCHAR(200)) AS PADRAO, CAST(u.REGRA AS VARCHAR(15)) AS REGRA,
               u.MOTIVO, u.DETALHE, u.N, u.S_DEB_TOTAL AS D, u.S_CRE_TOTAL AS C, u.DT_UNIDADE AS DT
        INTO #CasoNovo
        FROM #U u
        WHERE u.REGRA = 'CASO' OR EXISTS (SELECT 1 FROM MIG.Caso_Correcao_Linha o WHERE o.UNIDADE = u.UNIDADE)
        UNION ALL
        SELECT d.UNIDADE, ISNULL(d.PADRAO, ''),
               CAST(CASE WHEN ISNULL(a.ERRO, N'') <> N'' THEN 'CASO' ELSE d.ACAO END AS VARCHAR(15)),
               ISNULL(a.ERRO, N''),
               CAST(CASE WHEN a.UNIDADE IS NOT NULL AND a.ERRO = N''
                         THEN N'Abate ' + FORMAT(a.VALOR, 'N2', 'pt-BR') + N' da parcela da venda ' + CONVERT(NVARCHAR(20), a.LINK)
                              + N' (saldo ' + FORMAT(a.T_VALOR - a.VALOR, 'N2', 'pt-BR') + N')'
                         ELSE N'' END AS NVARCHAR(400)),
               d.N, d.D, d.C, d.DT
        FROM #Dec d
        LEFT JOIN #Ab a ON a.UNIDADE = d.UNIDADE
        UNION ALL   -- todas as linhas do documento marcadas "ignorar": o documento fica de fora
        SELECT m.UNIDADE, MIN(m.PADRAO), 'IGNORAR', N'', N'', COUNT(*), SUM(m.VALOR_DEBITO), SUM(m.VALOR_CREDITO), MIN(m.DT_UNIDADE)
        FROM MIG.Movimento m
        WHERE m.DESTINO = 'SISTEMA' AND (@Filtrar = 0 OR m.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s))
          AND EXISTS (SELECT 1 FROM MIG.Caso_Correcao_Linha o WHERE o.UNIDADE = m.UNIDADE)
          AND NOT EXISTS (SELECT 1 FROM #U u WHERE u.UNIDADE = m.UNIDADE)
          AND NOT EXISTS (SELECT 1 FROM #Dec d WHERE d.UNIDADE = m.UNIDADE)
        GROUP BY m.UNIDADE;

        -- Access mudou depois da correção: avisa para revisar
        SELECT x.UNIDADE, MIN(x.MSG) AS MSG
        INTO #Rev
        FROM (
            SELECT o.UNIDADE, N'A linha ' + CONVERT(NVARCHAR(12), o.NUM) + N' mudou no Access depois da correção' AS MSG
            FROM MIG.Caso_Correcao_Linha o
            INNER JOIN MIG.Movimento m ON m.ORIGEM = o.ORIGEM AND m.NUM = o.NUM
            WHERE o.HASH_ACCESS IS NOT NULL AND o.HASH_ACCESS <> m.HASH_CONTEUDO
            UNION ALL
            SELECT o.UNIDADE, N'A linha ' + CONVERT(NVARCHAR(12), o.NUM) + N' foi apagada no Access depois da correção'
            FROM MIG.Caso_Correcao_Linha o
            WHERE NOT EXISTS (SELECT 1 FROM MIG.Movimento m WHERE m.ORIGEM = o.ORIGEM AND m.NUM = o.NUM AND m.DESTINO = 'SISTEMA')
            UNION ALL
            SELECT cc.UNIDADE, CASE WHEN h.H IS NULL THEN N'O documento não existe mais no Access'
                                    ELSE N'O documento mudou no Access depois da decisão' END
            FROM MIG.Caso_Correcao cc
            CROSS APPLY (SELECT MIG.fn_MIG_Hash_Unidade(cc.UNIDADE) AS H) h
            WHERE cc.HASH_ACCESS IS NOT NULL AND (h.H IS NULL OR h.H <> cc.HASH_ACCESS)
        ) x
        WHERE @Filtrar = 0 OR x.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s)
        GROUP BY x.UNIDADE;

        -- documento corrigido que sumiu do Access: continua na tela, para revisar
        INSERT INTO #CasoNovo (UNIDADE, PADRAO, REGRA, MOTIVO, DETALHE, N, D, C, DT)
        SELECT r.UNIDADE, '', 'APAGADO', N'Documento não existe mais no Access', N'', 0, 0, 0, NULL
        FROM #Rev r
        WHERE NOT EXISTS (SELECT 1 FROM #CasoNovo n WHERE n.UNIDADE = r.UNIDADE)
          AND NOT EXISTS (SELECT 1 FROM MIG.Movimento m WHERE m.UNIDADE = r.UNIDADE AND m.DESTINO = 'SISTEMA');

        BEGIN TRANSACTION;
        WITH Alvo AS (SELECT * FROM MIG.Caso c WHERE @Filtrar = 0 OR c.UNIDADE IN (SELECT s.UNIDADE FROM #Sel s))
        MERGE Alvo AS c
        USING (SELECT n.*, ISNULL(r.MSG, N'') AS REV FROM #CasoNovo n LEFT JOIN #Rev r ON r.UNIDADE = n.UNIDADE) AS n ON n.UNIDADE = c.UNIDADE
        WHEN MATCHED THEN UPDATE SET
             c.PADRAO = n.PADRAO, c.REGRA_ATUAL = n.REGRA, c.MOTIVO = n.MOTIVO, c.DETALHE = n.DETALHE,
             c.LINHAS = n.N, c.VALOR_DEBITO = n.D, c.VALOR_CREDITO = n.C, c.DT_DOCUMENTO = n.DT, c.DT_CALCULO = SYSDATETIME(), c.REVISAR = n.REV,
             c.MOTIVO_ORIGINAL = CASE WHEN c.MOTIVO_ORIGINAL = N'' THEN c.MOTIVO ELSE c.MOTIVO_ORIGINAL END
        WHEN NOT MATCHED BY TARGET THEN
             INSERT (UNIDADE, PADRAO, REGRA_ATUAL, MOTIVO, MOTIVO_ORIGINAL, DETALHE, LINHAS, VALOR_DEBITO, VALOR_CREDITO, DT_DOCUMENTO, REVISAR)
             VALUES (n.UNIDADE, n.PADRAO, n.REGRA, n.MOTIVO, n.MOTIVO, n.DETALHE, n.N, n.D, n.C, n.DT, n.REV)
        WHEN NOT MATCHED BY SOURCE THEN DELETE;
        COMMIT TRANSACTION;

        -- conferência de um documento só (tela de casos)
        IF @Filtrar = 1
        BEGIN
            SELECT s.UNIDADE,
                   CAST(COALESCE(n.REGRA, u.REGRA, 'SEM_LINHAS') AS VARCHAR(15)) AS REGRA,
                   COALESCE(n.MOTIVO, u.MOTIVO, N'') AS MOTIVO,
                   COALESCE(n.DETALHE, u.DETALHE, N'') AS DETALHE,
                   ISNULL(r.MSG, N'') AS REVISAR
            FROM #Sel s
            LEFT JOIN #CasoNovo n ON n.UNIDADE = s.UNIDADE
            LEFT JOIN #U u ON u.UNIDADE = s.UNIDADE
            LEFT JOIN #Rev r ON r.UNIDADE = s.UNIDADE
            ORDER BY s.PEDIDO DESC, s.UNIDADE;
            DROP TABLE IF EXISTS #L, #U, #CentroAdm, #Caixa, #CxContabil, #T, #TR, #MapLote, #MapLanc, #MapParc, #Mov, #MapMov, #MapTr, #Hist, #Dec, #CasoNovo, #Rev, #Sel, #Ab;
            RETURN;
        END;

        /* ------------------------------------------------------------------
           Prévia
           ------------------------------------------------------------------ */
        IF ISNULL(@Executar, 0) = 0
        BEGIN
            SELECT 'PREVIA' AS GRADE, u.REGRA, COUNT(*) AS DOCUMENTOS, SUM(u.N) AS LINHAS, SUM(u.S_DEB_TOTAL) AS DEBITOS, SUM(u.S_CRE_TOTAL) AS CREDITOS
            FROM #U u GROUP BY u.REGRA ORDER BY u.REGRA;
            SELECT 'TITULOS' AS GRADE, t.REGRA, t.TIPO, COUNT(*) AS LANCAMENTOS, SUM(t.VALOR) AS VALOR,
                   SUM(CASE WHEN t.PAGO = 1 THEN 1 ELSE 0 END) AS PAGOS, SUM(CASE WHEN t.PAGO = 0 THEN 1 ELSE 0 END) AS EM_ABERTO,
                   SUM(CASE WHEN t.PAGO = 1 AND t.COMPENSADO = 0 THEN 1 ELSE 0 END) AS NAO_COMPENSADOS,
                   SUM(CASE WHEN t.ID_PESSOA IS NULL THEN 1 ELSE 0 END) AS SEM_PESSOA, SUM(CASE WHEN t.ID_PLANO IS NULL THEN 1 ELSE 0 END) AS SEM_PLANO,
                   SUM(CASE WHEN t.ID_CENTRO IS NULL THEN 1 ELSE 0 END) AS SEM_CENTRO,
                   SUM(CASE WHEN t.PAGO = 1 AND t.ID_CONTA_PAG IS NULL THEN 1 ELSE 0 END) AS PAGO_SEM_CONTA
            FROM #T t GROUP BY t.REGRA, t.TIPO ORDER BY t.REGRA, t.TIPO;
            SELECT 'TRANSFERENCIAS' AS GRADE, r.REGRA, r.TC, COUNT(*) AS QTD, SUM(r.VALOR) AS VALOR FROM #TR r GROUP BY r.REGRA, r.TC;
            SELECT 'ABATIMENTOS' AS GRADE, a.UNIDADE, a.LINK, a.VALOR, a.T_VALOR AS VALOR_PARCELA, a.T_VALOR - a.VALOR AS SALDO, a.ERRO FROM #Ab a ORDER BY a.UNIDADE;
            SELECT 'CASOS' AS GRADE, c.MOTIVO, COUNT(*) AS DOCUMENTOS, SUM(c.LINHAS) AS LINHAS FROM MIG.Caso c WHERE c.REGRA_ATUAL = 'CASO' GROUP BY c.MOTIVO ORDER BY COUNT(*) DESC;
            DROP TABLE IF EXISTS #L, #U, #CentroAdm, #Caixa, #CxContabil, #T, #TR, #MapLote, #MapLanc, #MapParc, #Mov, #MapMov, #MapTr, #Hist, #Dec, #CasoNovo, #Rev, #Sel, #Ab;
            RETURN;
        END;

        /* ------------------------------------------------------------------
           5. Gravação (tudo-ou-nada)
           ------------------------------------------------------------------ */
        SET @EtapaAtual = 'Gravação: limpeza da carga anterior';
        BEGIN TRANSACTION;

        DELETE b FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE l.ORIGEM = 'MIGRACAO';
        DELETE m FROM BANCO.Movimento m INNER JOIN SIS.Lote x ON x.ID_LOTE = m.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO';
        DELETE t FROM FIN.Transferencia t INNER JOIN SIS.Lote x ON x.ID_LOTE = t.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO';
        DELETE p FROM FIN.Parcela p INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO WHERE l.ORIGEM = 'MIGRACAO';
        DELETE FROM MIG.DePara_Venda;
        DELETE r FROM FIN.Lancamento_Venda_Access r INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = r.ID_LANCAMENTO WHERE l.ORIGEM = 'MIGRACAO';
        DELETE FROM FIN.Lancamento WHERE ORIGEM = 'MIGRACAO';
        DELETE FROM SIS.Lote WHERE ORIGEM = 'MIGRACAO';
        DELETE FROM MIG.Linha_Destino;

        SET @EtapaAtual = 'Gravação: caixas';
        INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, CONCILIA, MOSTRA_SALDO, ATIVO, USUARIO_CRIACAO)
        SELECT DISTINCT e.ID_EMPRESA, @NomeCaixa, 'CAIXA', 0, 1, 1, @Usuario
        FROM #T t
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = t.ID_EMPRESA
        WHERE t.TC_PAG = 'NA' AND t.ID_CONTA_PAG IS NULL
          AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_EMPRESA = e.ID_EMPRESA AND k.DESCRICAO = @NomeCaixa);
        UPDATE t SET t.ID_CONTA_PAG = k.ID_CONTA
        FROM #T t INNER JOIN BANCO.Conta k ON k.ID_EMPRESA = t.ID_EMPRESA AND k.DESCRICAO = @NomeCaixa
        WHERE t.TC_PAG = 'NA' AND t.ID_CONTA_PAG IS NULL;

        SET @EtapaAtual = 'Gravação: lotes';
        INSERT INTO SIS.Lote (ORIGEM, DESCRICAO, TABELA_REFERENCIA, QTD_REGISTROS, USUARIO_CRIACAO)
        VALUES ('MIGRACAO', N'Migração do movimento do Access (lançamentos avulsos, vendas e transferências)', N'FIN.Lancamento', 0, @Usuario);
        SET @IdLoteGeral = SCOPE_IDENTITY();

        CREATE TABLE #MapLote (UNIDADE VARCHAR(40) PRIMARY KEY, ID_LOTE BIGINT);
        MERGE SIS.Lote AS d
        USING (SELECT t.UNIDADE, COUNT(*) AS QTD FROM #T t WHERE t.REGRA = 'LOTE' GROUP BY t.UNIDADE) AS s ON 1 = 0
        WHEN NOT MATCHED THEN INSERT (ORIGEM, DESCRICAO, TABELA_REFERENCIA, QTD_REGISTROS, USUARIO_CRIACAO)
             VALUES ('MIGRACAO', N'Pagamento em lote do Access nº ' + SUBSTRING(s.UNIDADE, 3, 20), N'FIN.Lancamento', s.QTD, @Usuario)
        OUTPUT s.UNIDADE, inserted.ID_LOTE INTO #MapLote (UNIDADE, ID_LOTE);

        SET @EtapaAtual = 'Gravação: lançamentos';
        CREATE TABLE #MapLanc (ORIGEM VARCHAR(20), NUM INT, ID_LANCAMENTO BIGINT, PRIMARY KEY (ORIGEM, NUM));
        MERGE FIN.Lancamento AS d
        USING (SELECT t.*, ISNULL(ml.ID_LOTE, @IdLoteGeral) AS ID_LOTE FROM #T t LEFT JOIN #MapLote ml ON ml.UNIDADE = t.UNIDADE) AS s ON 1 = 0
        WHEN NOT MATCHED THEN INSERT (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA,
                                      HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, ID_LOTE, INTEGRACAO, CODIGO_ACCESS, ORIGEM_ACCESS, USUARIO_CRIACAO)
             VALUES (s.TIPO, s.ID_EMPRESA, s.ID_CENTRO, s.ID_PESSOA, s.ID_PLANO, s.ID_HIST, s.DOCUMENTO, s.DT_EMISSAO, DATEFROMPARTS(YEAR(s.DT_EMISSAO), MONTH(s.DT_EMISSAO), 1),
                     s.HISTORICO, s.OBSERVACAO, s.VALOR, 'MIGRACAO', s.ID_LOTE, s.INTEGRACAO, s.NUM, s.ORIGEM, @Usuario)
        OUTPUT s.ORIGEM, s.NUM, inserted.ID_LANCAMENTO INTO #MapLanc (ORIGEM, NUM, ID_LANCAMENTO);

        SET @EtapaAtual = 'Gravação: parcelas';
        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT m.ID_LANCAMENTO, 1, 1, t.DT_VENC, t.VALOR, t.ID_CONTA_PAG, ISNULL(ml.ID_LOTE, @IdLoteGeral), t.NUM, @Usuario
        FROM #T t
        INNER JOIN #MapLanc m ON m.ORIGEM = t.ORIGEM AND m.NUM = t.NUM
        LEFT JOIN #MapLote ml ON ml.UNIDADE = t.UNIDADE;

        SET @EtapaAtual = 'Gravação: movimentos das baixas';
        -- um movimento por saída/entrada (no lote, um só pelo total)
        SELECT t.PAG_ORIGEM, t.PAG_NUM, MIN(t.UNIDADE) AS UNIDADE, MIN(t.ID_CONTA_PAG) AS ID_CONTA, MIN(t.DT_PAG) AS DT,
               SUM(CASE WHEN t.TIPO = 'P' THEN -t.VALOR ELSE t.VALOR END) AS VALOR,
               CAST(LEFT(MIN(t.HIST_PAG), 200) AS NVARCHAR(200)) AS HISTORICO, CAST(LEFT(MIN(t.DOC_PAG), 40) AS NVARCHAR(40)) AS DOCUMENTO
        INTO #Mov
        FROM #T t
        WHERE t.GERA_MOV = 1
        GROUP BY t.PAG_ORIGEM, t.PAG_NUM;

        CREATE TABLE #MapMov (PAG_ORIGEM VARCHAR(20), PAG_NUM INT, ID_MOVIMENTO BIGINT, PRIMARY KEY (PAG_ORIGEM, PAG_NUM));
        MERGE BANCO.Movimento AS d
        USING (SELECT v.*, ISNULL(ml.ID_LOTE, @IdLoteGeral) AS ID_LOTE FROM #Mov v LEFT JOIN #MapLote ml ON ml.UNIDADE = v.UNIDADE) AS s ON 1 = 0
        WHEN NOT MATCHED THEN INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
             VALUES (s.ID_CONTA, s.DT, s.VALOR, 'BAIXA', s.HISTORICO, s.DOCUMENTO, s.ID_LOTE, s.PAG_NUM, @Usuario)
        OUTPUT s.PAG_ORIGEM, s.PAG_NUM, inserted.ID_MOVIMENTO INTO #MapMov (PAG_ORIGEM, PAG_NUM, ID_MOVIMENTO);

        SET @EtapaAtual = 'Gravação: baixas';
        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, OBSERVACAO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT p.ID_PARCELA, t.DT_PAG, t.ID_CONTA_PAG, CASE WHEN t.COMPENSADO = 0 THEN 'CHEQUE' ELSE 'OUTRA' END, t.VALOR, mm.ID_MOVIMENTO,
               t.COMPENSADO, CASE WHEN t.COMPENSADO = 1 THEN t.DT_PAG END,
               CAST(CASE WHEN t.SOI_PAG = 1 THEN N'Somente integração no Access: sem movimento no banco.' ELSE N'' END AS NVARCHAR(400)),
               ISNULL(ml.ID_LOTE, @IdLoteGeral), t.PAG_NUM, @Usuario
        FROM #T t
        INNER JOIN #MapLanc m ON m.ORIGEM = t.ORIGEM AND m.NUM = t.NUM
        INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = m.ID_LANCAMENTO
        LEFT JOIN #MapMov mm ON mm.PAG_ORIGEM = t.PAG_ORIGEM AND mm.PAG_NUM = t.PAG_NUM
        LEFT JOIN #MapLote ml ON ml.UNIDADE = t.UNIDADE
        WHERE t.PAGO = 1 AND t.ID_CONTA_PAG IS NOT NULL;

        SET @EtapaAtual = 'Gravação: abatimentos';
        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ABATIMENTO, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO,
                               OBSERVACAO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT p.ID_PARCELA, a.DT, a.ID_CONTA, 'OUTRA', a.VALOR, a.VALOR, NULL, 1, a.DT,
               CAST(LEFT(N'Abatimento sem dinheiro: "crédito" do Access nº ' + CONVERT(NVARCHAR(12), a.NUM) + N' (documento ' + a.UNIDADE + N'). '
                         + ISNULL(a.MOTIVO_TELA, N''), 400) AS NVARCHAR(400)),
               @IdLoteGeral, a.NUM, @Usuario
        FROM #Ab a
        INNER JOIN #MapLanc m ON m.ORIGEM = a.T_ORIGEM AND m.NUM = a.T_NUM
        INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = m.ID_LANCAMENTO
        WHERE a.ERRO = N'';

        SET @EtapaAtual = 'Gravação: transferências';
        CREATE TABLE #MapTr (ORIGEM VARCHAR(20), NUM INT, ID_TRANSFERENCIA BIGINT, PRIMARY KEY (ORIGEM, NUM));
        MERGE FIN.Transferencia AS d
        USING #TR AS s ON 1 = 0
        WHEN NOT MATCHED THEN INSERT (DT_TRANSFERENCIA, ID_CONTA_ORIGEM, ID_CONTA_DESTINO, VALOR, HISTORICO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
             VALUES (s.DT, s.ID_ORIGEM, s.ID_DESTINO, s.VALOR, s.HISTORICO, @IdLoteGeral, s.NUM, @Usuario)
        OUTPUT s.ORIGEM, s.NUM, inserted.ID_TRANSFERENCIA INTO #MapTr (ORIGEM, NUM, ID_TRANSFERENCIA);

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, ID_TRANSFERENCIA, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
        SELECT x.ID_CONTA, r.DT, x.VALOR, 'TRANSFERENCIA', r.HISTORICO, mt.ID_TRANSFERENCIA, @IdLoteGeral, r.NUM, @Usuario
        FROM #TR r
        INNER JOIN #MapTr mt ON mt.ORIGEM = r.ORIGEM AND mt.NUM = r.NUM
        CROSS APPLY (VALUES (r.ID_ORIGEM, -r.VALOR), (r.ID_DESTINO, r.VALOR)) x (ID_CONTA, VALOR);

        SET @EtapaAtual = 'Gravação: destino das linhas';
        INSERT INTO MIG.Linha_Destino (ORIGEM, NUM, UNIDADE, REGRA, PAPEL, ID_LANCAMENTO, ID_MOVIMENTO, ID_TRANSFERENCIA, ID_CONTA, VALOR)
        SELECT l.ORIGEM, l.NUM, l.UNIDADE, u.REGRA,
               CASE WHEN tt.NUM IS NOT NULL THEN 'TITULO'
                    WHEN pg.PAG_NUM IS NOT NULL THEN 'PAGAMENTO'
                    WHEN tr.NUM IS NOT NULL OR tb.NUM IS NOT NULL THEN 'TRANSFERENCIA'
                    WHEN u.REGRA = 'CASO' THEN 'CASO'
                    ELSE 'CONTRAPARTIDA' END,
               ml.ID_LANCAMENTO,
               COALESCE(mm.ID_MOVIMENTO, mm2.ID_MOVIMENTO),
               COALESCE(mt.ID_TRANSFERENCIA, mt2.ID_TRANSFERENCIA),
               COALESCE(tt.ID_CONTA_PAG, pg.ID_CONTA, tr.ID_BANCO, tb.ID_BANCO),
               l.VALOR
        FROM #L l
        INNER JOIN #U u ON u.UNIDADE = l.UNIDADE
        LEFT JOIN #T tt ON tt.ORIGEM = l.ORIGEM AND tt.NUM = l.NUM
        LEFT JOIN #MapLanc ml ON ml.ORIGEM = l.ORIGEM AND ml.NUM = l.NUM
        LEFT JOIN (SELECT PAG_ORIGEM, PAG_NUM, MIN(ID_CONTA_PAG) AS ID_CONTA FROM #T GROUP BY PAG_ORIGEM, PAG_NUM) pg ON pg.PAG_ORIGEM = l.ORIGEM AND pg.PAG_NUM = l.NUM AND tt.NUM IS NULL
        LEFT JOIN #MapMov mm ON mm.PAG_ORIGEM = l.ORIGEM AND mm.PAG_NUM = l.NUM
        LEFT JOIN #MapMov mm2 ON mm2.PAG_ORIGEM = tt.PAG_ORIGEM AND mm2.PAG_NUM = tt.PAG_NUM AND mm.ID_MOVIMENTO IS NULL
        LEFT JOIN #TR tr ON tr.ORIGEM = l.ORIGEM AND tr.NUM = l.NUM
        LEFT JOIN #TR tb ON tb.BCO_ORIGEM = l.ORIGEM AND tb.BCO_NUM = l.NUM
        LEFT JOIN #MapTr mt ON mt.ORIGEM = l.ORIGEM AND mt.NUM = l.NUM
        LEFT JOIN #MapTr mt2 ON mt2.ORIGEM = tb.ORIGEM AND mt2.NUM = tb.NUM;

        INSERT INTO MIG.Linha_Destino (ORIGEM, NUM, UNIDADE, REGRA, PAPEL, ID_LANCAMENTO, ID_MOVIMENTO, ID_TRANSFERENCIA, ID_CONTA, VALOR)
        SELECT v.ORIGEM, v.NUM, a.UNIDADE, 'ABATER', 'ABATIMENTO', m.ID_LANCAMENTO, NULL, NULL, a.ID_CONTA,
               ISNULL(mv.VALOR_DEBITO, 0) + ISNULL(mv.VALOR_CREDITO, 0)
        FROM #Ab a
        INNER JOIN #MapLanc m ON m.ORIGEM = a.T_ORIGEM AND m.NUM = a.T_NUM
        INNER JOIN MIG.vw_MIG_Linha_Unidade v ON v.UNIDADE = a.UNIDADE
        INNER JOIN MIG.Movimento mv ON mv.ORIGEM = v.ORIGEM AND mv.NUM = v.NUM
        WHERE a.ERRO = N''
          AND NOT EXISTS (SELECT 1 FROM MIG.Linha_Destino d WHERE d.ORIGEM = v.ORIGEM AND d.NUM = v.NUM);

        INSERT INTO MIG.DePara_Venda (ID_LANCAMENTO, ORIGEM, NUM, LINK_VENDA, IMOVEL, PARCEIRO, CONTRATO, NUM_DOC)
        SELECT m.ID_LANCAMENTO, t.ORIGEM, t.NUM, ISNULL(t.LINK_VENDA, 0), t.IMOVEL, t.PAR, ISNULL(t.CONTRATO, ''), CAST(LEFT(ISNULL(t.NUM_DOC, N''), 100) AS NVARCHAR(100))
        FROM #T t INNER JOIN #MapLanc m ON m.ORIGEM = t.ORIGEM AND m.NUM = t.NUM
        WHERE t.REGRA = 'VENDA';

        SET @EtapaAtual = 'Gravação: referência da venda do Access';
        INSERT INTO FIN.Lancamento_Venda_Access (ID_LANCAMENTO, ORIGEM_ACCESS, CODIGO_ACCESS, LINK_VENDA, CONTRATO, DOCUMENTO,
                                                 COD_IMOVEL, IMOVEL, COD_OBRA, OBRA, COD_CLIENTE, CLIENTE, USUARIO_CRIACAO)
        SELECT d.ID_LANCAMENTO, d.ORIGEM, d.NUM, d.LINK_VENDA, d.CONTRATO, d.NUM_DOC,
               d.IMOVEL, ISNULL(LEFT(LTRIM(RTRIM(im.NomeImovel)), 200), N''),
               ISNULL(LEFT(LTRIM(RTRIM(im.EmpVinculada)), 40), N''), ISNULL(LEFT(LTRIM(RTRIM(ev.NomeVinculada)), 200), N''),
               d.PARCEIRO, ISNULL(LEFT(LTRIM(RTRIM(pa.NomeParceiro)), 200), N''), @Usuario
        FROM MIG.DePara_Venda d
        OUTER APPLY (SELECT TOP (1) i.NomeImovel, i.EmpVinculada FROM MIG.Access_Imoveis i
                     WHERE TRY_CONVERT(INT, i.CodImovel) = d.IMOVEL ORDER BY i.EmpVinculada) im
        OUTER APPLY (SELECT TOP (1) e.NomeVinculada FROM MIG.Access_EmpVinculada e
                     WHERE LTRIM(RTRIM(e.CodigoVinculada)) = LTRIM(RTRIM(im.EmpVinculada))) ev
        OUTER APPLY (SELECT TOP (1) x.NomeParceiro FROM MIG.Access_Parceiros x
                     WHERE TRY_CONVERT(INT, x.CodigoParceiro) = d.PARCEIRO) pa;

        UPDATE SIS.Lote SET QTD_REGISTROS = (SELECT COUNT(*) FROM FIN.Lancamento l WHERE l.ID_LOTE = @IdLoteGeral) WHERE ID_LOTE = @IdLoteGeral;

        COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #L, #U, #CentroAdm, #Caixa, #CxContabil, #T, #TR, #MapLote, #MapLanc, #MapParc, #Mov, #MapMov, #MapTr, #Hist, #Dec, #CasoNovo, #Rev, #Sel, #Ab;

        SELECT 'GRAVADO' AS GRADE, r.ORDEM, r.ITEM, r.QTD, r.VALOR
        FROM (
            SELECT 1 AS ORDEM, N'Lançamentos a pagar' AS ITEM, COUNT(*) AS QTD, SUM(l.VALOR_TOTAL) AS VALOR FROM FIN.Lancamento l WHERE l.ORIGEM = 'MIGRACAO' AND l.TIPO = 'P'
            UNION ALL SELECT 2, N'Lançamentos a receber', COUNT(*), SUM(l.VALOR_TOTAL) FROM FIN.Lancamento l WHERE l.ORIGEM = 'MIGRACAO' AND l.TIPO = 'R'
            UNION ALL SELECT 3, N'Parcelas em aberto', COUNT(*), SUM(p.SALDO) FROM FIN.Parcela p INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO WHERE l.ORIGEM = 'MIGRACAO' AND p.SALDO > 0
            UNION ALL SELECT 4, N'Baixas', COUNT(*), SUM(b.VALOR_LIQUIDO) FROM FIN.Baixa b INNER JOIN SIS.Lote x ON x.ID_LOTE = b.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO'
            UNION ALL SELECT 5, N'Movimentos de baixa (banco/caixa)', COUNT(*), SUM(m.VALOR) FROM BANCO.Movimento m INNER JOIN SIS.Lote x ON x.ID_LOTE = m.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO' AND m.TIPO = 'BAIXA'
            UNION ALL SELECT 6, N'Transferências', COUNT(*), SUM(t.VALOR) FROM FIN.Transferencia t INNER JOIN SIS.Lote x ON x.ID_LOTE = t.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO'
            UNION ALL SELECT 7, N'Lotes do Access', COUNT(*) - 1, NULL FROM SIS.Lote x WHERE x.ORIGEM = 'MIGRACAO'
            UNION ALL SELECT 10, N'Lançamentos com a referência da venda do Access', COUNT(*), NULL FROM FIN.Lancamento_Venda_Access r INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = r.ID_LANCAMENTO WHERE l.ORIGEM = 'MIGRACAO'
            UNION ALL SELECT 8, N'Abatimentos de parcela (sem dinheiro)', COUNT(*), SUM(b.ABATIMENTO) FROM FIN.Baixa b INNER JOIN SIS.Lote x ON x.ID_LOTE = b.ID_LOTE WHERE x.ORIGEM = 'MIGRACAO' AND b.ABATIMENTO > 0
            UNION ALL SELECT 9, N'Casos para a tela', COUNT(*), SUM(c.VALOR_DEBITO + c.VALOR_CREDITO) FROM MIG.Caso c WHERE c.REGRA_ATUAL = 'CASO'
        ) r ORDER BY r.ORDEM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L, #U, #CentroAdm, #Caixa, #CxContabil, #T, #TR, #MapLote, #MapLanc, #MapParc, #Mov, #MapMov, #MapTr, #Hist, #Dec, #CasoNovo, #Rev, #Sel, #Ab;
        END;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p33b3_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
