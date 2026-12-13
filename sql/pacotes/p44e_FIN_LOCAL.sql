/*******************************************************************************
  Pacote      : P44e - valor atualizado das parcelas a receber (P41, simulacao: correcao pelo indice, multa e juros): FIN_Valor_Atualizado_Listar, ficha FIN-0013; banco continua 3.3
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p44a a p44b ja rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P44e_Homologacao_Valor_Atualizado.sql e os testes das telas.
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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Valor_Atualizado_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Valor atualizado das parcelas de um lançamento a receber numa
                data (P44e / P41: parcela em processo judicial do Maui, quando
                o advogado pede o valor atualizado). SÓ SIMULAÇÃO: não muda a
                parcela nem o reajuste automático (sugestão aprovada no plano
                P44). Por parcela em aberto (com @SoVencidas = 1, só as
                vencidas até a data):
                  - saldo = valor da parcela - valor já baixado;
                  - correção monetária pelo índice (o da parcela; sem ele,
                    @IdIndice ou o primeiro índice ativo): fator = número-índice
                    do mês de destino ÷ número-índice do mês de partida, com
                    FIN_REAJUSTE_CASAS_FATOR casas;
                      mês de destino = mês da data do cálculo menos
                        FIN_REAJUSTE_MESES_APOS_INDICE (o índice que vale na
                        data, como no reajuste); sem esse mês cadastrado, o
                        último mês que houver antes dele;
                      mês de partida = o último índice já aplicado na parcela
                        (ULTIMO_MES_INDICE); sem reajuste aplicado, a
                        data-base (MES_BASE) se a parcela sofre reajuste; nos
                        demais casos (fora do reajuste ou sem data-base) o
                        índice que valia no vencimento (mês do vencimento
                        menos FIN_REAJUSTE_MESES_APOS_INDICE);
                      @MesPartida informado = esse mês para todas as parcelas
                        (quando o advogado ou o contrato pedem outro início);
                      partida depois do destino ou sem número-índice = sem
                      correção (fator 1, com o motivo em OBS);
                  - multa (@MultaPerc; vazio = FIN_BAIXA_MULTA_PERC) sobre o
                    saldo corrigido, uma vez, se vencida depois da carência
                    (FIN_BAIXA_CARENCIA_DIAS);
                  - juros (@JurosMesPerc; vazio = FIN_BAIXA_JUROS_MES_PERC)
                    ao mês, simples, pro rata dia (mês de 30 dias), sobre o
                    saldo corrigido, do vencimento até a data do cálculo (como
                    a sugestão da baixa, fn_FIN_Baixa_Sugerir);
                  - TOTAL = saldo corrigido + multa + juros.
                Permissão: VER em FIN_RECEBER. Só lançamento a receber.
                Devolve uma linha por parcela (com os dados do lançamento e
                dos percentuais usados em todas as linhas).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44e).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = 1, @IdLancamento = 32007, @DtCalculo = '20261213';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Valor_Atualizado_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @DtCalculo     DATE         = NULL,
    @SoVencidas    BIT          = 1,
    @MultaPerc     DECIMAL(9,4) = NULL,
    @JurosMesPerc  DECIMAL(9,4) = NULL,
    @IdIndice      INT          = NULL,
    @MesPartida    DATE         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Valor_Atualizado_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesesApos  INT;
    DECLARE @Casas      INT;
    DECLARE @Carencia   INT;
    DECLARE @MesDestino DATE;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento AND l.TIPO = 'R')
            THROW 50001, N'Lançamento a receber não encontrado.', 1;

        SET @DtCalculo    = ISNULL(@DtCalculo, CAST(SYSDATETIME() AS DATE));
        SET @MultaPerc    = ISNULL(@MultaPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0));
        SET @JurosMesPerc = ISNULL(@JurosMesPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0));
        SET @MesesApos    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
        SET @Casas        = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @Carencia     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_BAIXA_CARENCIA_DIAS'), 0);
        IF @MultaPerc < 0 OR @MultaPerc > 100 OR @JurosMesPerc < 0 OR @JurosMesPerc > 100
            THROW 50001, N'Percentual de multa ou de juros inválido (0 a 100).', 1;
        IF @IdIndice IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice WITH (NOLOCK) WHERE ID_INDICE = @IdIndice)
            THROW 50001, N'Índice não encontrado.', 1;
        IF @IdIndice IS NULL
            SELECT TOP (1) @IdIndice = i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.SISTEMA DESC, i.ID_INDICE;

        SET @MesDestino = DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(@DtCalculo), MONTH(@DtCalculo), 1));

        DROP TABLE IF EXISTS #P;
        SET @EtapaAtual = 'Parcelas';
        SELECT pa.ID_PARCELA, pa.NUMERO, pa.QTD_PARCELAS, pa.DT_VENCIMENTO, pa.VALOR, pa.VALOR_BAIXADO,
               CAST(pa.VALOR - pa.VALOR_BAIXADO AS DECIMAL(18,2)) AS SALDO,
               CAST(ISNULL(pr.SOFRE_REAJUSTE, 0) AS BIT) AS SOFRE_REAJUSTE,
               ISNULL(pr.ID_INDICE, @IdIndice) AS ID_INDICE,
               CAST(COALESCE(DATEFROMPARTS(YEAR(@MesPartida), MONTH(@MesPartida), 1),
                             pr.ULTIMO_MES_INDICE,
                             CASE WHEN pr.SOFRE_REAJUSTE = 1 THEN pr.MES_BASE END,
                             DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(pa.DT_VENCIMENTO), MONTH(pa.DT_VENCIMENTO), 1))) AS DATE) AS MES_PARTIDA,
               CAST(CASE WHEN @MesPartida IS NOT NULL THEN N'informado'
                         WHEN pr.ULTIMO_MES_INDICE IS NOT NULL THEN N'último reajuste'
                         WHEN pr.SOFRE_REAJUSTE = 1 AND pr.MES_BASE IS NOT NULL THEN N'data-base'
                         ELSE N'vencimento' END AS NVARCHAR(20)) AS PARTIDA_POR,
               ISNULL(pr.TIPO_PARCELA, N'') AS TIPO_PARCELA
        INTO #P
        FROM FIN.Parcela pa WITH (NOLOCK)
        LEFT JOIN FIN.Parcela_Reajuste pr WITH (NOLOCK) ON pr.ID_PARCELA = pa.ID_PARCELA
        WHERE pa.ID_LANCAMENTO = @IdLancamento
          AND pa.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND (@SoVencidas = 0 OR pa.DT_VENCIMENTO <= @DtCalculo);

        SET @EtapaAtual = 'Cálculo';
        ;WITH I AS (
            SELECT p.*,
                   dest.MES AS MES_DESTINO, dest.NUMERO_INDICE AS IDX_DESTINO,
                   (SELECT v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK) WHERE v.ID_INDICE = p.ID_INDICE AND v.MES = p.MES_PARTIDA) AS IDX_PARTIDA
            FROM #P p
            OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK)
                         WHERE v.ID_INDICE = p.ID_INDICE AND v.MES <= @MesDestino ORDER BY v.MES DESC) dest),
        F AS (
            SELECT i.*,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL OR i.IDX_PARTIDA IS NULL OR i.IDX_PARTIDA = 0 OR i.MES_PARTIDA >= i.MES_DESTINO THEN 1
                             ELSE ROUND(i.IDX_DESTINO / i.IDX_PARTIDA, @Casas) END AS DECIMAL(18,8)) AS FATOR,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL THEN N'Sem número-índice cadastrado: sem correção.'
                             WHEN i.IDX_PARTIDA IS NULL THEN N'Sem número-índice do mês de partida: sem correção.'
                             WHEN i.MES_PARTIDA >= i.MES_DESTINO THEN N'Já corrigida até o índice da data.'
                             ELSE N'' END AS NVARCHAR(120)) AS OBS,
                   CASE WHEN @DtCalculo > i.DT_VENCIMENTO THEN DATEDIFF(DAY, i.DT_VENCIMENTO, @DtCalculo) ELSE 0 END AS DIAS_ATRASO
            FROM I i),
        C AS (
            SELECT f.*, CAST(ROUND(f.SALDO * f.FATOR, 2) AS DECIMAL(18,2)) AS SALDO_CORRIGIDO
            FROM F f),
        E AS (
            SELECT c.*,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @MultaPerc / 100, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @JurosMesPerc / 100 / 30 * c.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS
            FROM C c)
        SELECT e.ID_PARCELA, e.NUMERO, e.QTD_PARCELAS, e.TIPO_PARCELA, e.DT_VENCIMENTO, e.VALOR, e.VALOR_BAIXADO, e.SALDO, e.SOFRE_REAJUSTE,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20))                  AS INDICE,
               e.MES_PARTIDA, e.PARTIDA_POR, e.MES_DESTINO,
               e.FATOR,
               e.SALDO_CORRIGIDO,
               CAST(e.SALDO_CORRIGIDO - e.SALDO AS DECIMAL(18,2))          AS CORRECAO,
               e.DIAS_ATRASO, e.MULTA, e.JUROS,
               CAST(e.SALDO_CORRIGIDO + e.MULTA + e.JUROS AS DECIMAL(18,2)) AS TOTAL,
               e.OBS,
               @DtCalculo                                                   AS DT_CALCULO,
               @MultaPerc                                                   AS MULTA_PERC,
               @JurosMesPerc                                                AS JUROS_MES_PERC,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150))                  AS CLIENTE,
               CAST(l.HISTORICO AS NVARCHAR(200))                           AS HISTORICO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(100))             AS CENTRO,
               CAST(emp.RAZAO_SOCIAL AS NVARCHAR(150))                      AS EMPRESA
        FROM E e
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = @IdLancamento
        INNER JOIN CAD.Empresa emp WITH (NOLOCK)       ON emp.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK)         ON ix.ID_INDICE = e.ID_INDICE
        ORDER BY e.DT_VENCIMENTO, e.NUMERO;

        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do código curto das telas (P34)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fonte ÚNICA do código curto de cada tela e ficha (prefixo do
                módulo + 4 dígitos, ex.: FIN-0036), pedido P34 do Celso, para
                os usuários se referirem a uma tela ("ponha um filtro de data
                na FIN-0008") e abrirem a tela pela busca do topo, como a
                transação do SAP.
                Regras:
                  - o código é FIXO: uma vez dado, nunca muda nem é
                    reaproveitado (tela ou ficha que sair fica desativada e
                    continua com ele); por isso a carga só preenche o que está
                    vazio e PARA com erro se o banco tiver outro código;
                  - numeração por módulo, na ordem do menu, com a ficha logo
                    depois da sua lista; tela nova recebe o próximo número
                    livre do módulo (o teste P34a mostra qual é);
                  - TODA tela nova (SIS.Item TIPO = 'TELA') e toda ficha nova
                    entram AQUI, no mesmo pacote que cria a tela: a
                    conferência do fim para a instalação se faltar código.
                Prefixos (SIS.Modulo.PREFIXO_TELA, só preenche vazio): CAD,
                IMB, VEN, FIN, COM, BCO (BANCO, decisão do Celso 07/12/2026),
                COB, OBR, GER, SIS.
                A tela MIG_CASOS só existe onde a migração roda; o código dela
                também é dado pela Carga_MIG_Tela_Casos (v1.1).
                No MASTER, vai depois de todas as cargas de telas (montar_master,
                ESPECIAL 9.8).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).
    v1.1 (13/12/2026) - P39b: FIN_CUSTO = FIN-0011.
    v1.2 (13/12/2026) - P44b: FIN_NOTAS_FISCAIS = FIN-0012.
    v1.3 (13/12/2026) - P44e: ficha Valor atualizado das parcelas = FIN-0013.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Prefixo das telas de cada módulo (só preenche o que está vazio). */
UPDATE m
   SET m.PREFIXO_TELA      = v.PREFIXO,
       m.DT_ALTERACAO      = SYSDATETIME(),
       m.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Modulo m
INNER JOIN (VALUES (CAST('CAD' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(5))),
                   ('IMOB', 'IMB'), ('VENDA', 'VEN'), ('FIN', 'FIN'), ('COMP', 'COM'),
                   ('BANCO', 'BCO'), ('COBR', 'COB'), ('OBRA', 'OBR'), ('GER', 'GER'), ('SIS', 'SIS')
           ) v (MODULO, PREFIXO) ON v.MODULO = m.CODIGO
WHERE m.PREFIXO_TELA = '';
GO

/* 2. Telas do menu. */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Tela;
SELECT v.CODIGO, v.CODIGO_CURTO
INTO #Tela
FROM (VALUES
        -- Cadastros
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('CAD-0001' AS VARCHAR(10))),
        ('CAD_PESSOA',          'CAD-0003'),
        ('CAD_PARCEIRO_TIPO',   'CAD-0005'),
        ('CAD_CENTRO_CUSTO',    'CAD-0006'),
        ('CAD_PLANO_CONTA',     'CAD-0008'),
        ('CAD_FERIADO',         'CAD-0009'),
        ('CAD_INDICE',          'CAD-0010'),
        -- Financeiro
        ('FIN_AGENDA',          'FIN-0001'),
        ('FIN_PAGAR',           'FIN-0002'),
        ('FIN_RECEBER',         'FIN-0003'),
        ('FIN_OCORRENCIA',      'FIN-0005'),
        ('FIN_REAJUSTE',        'FIN-0007'),
        ('FIN_LIVRO_CAIXA',     'FIN-0008'),
        ('FIN_PENDENCIA_TIPO',  'FIN-0009'),
        ('FIN_ARQUIVO_MORTO',   'FIN-0010'),
        ('FIN_CUSTO',           'FIN-0011'),
        ('FIN_NOTAS_FISCAIS',   'FIN-0012'),
        -- Bancos
        ('BANCO_CONTA',         'BCO-0001'),
        ('BANCO_BANCO',         'BCO-0003'),
        ('BANCO_TRANSFERENCIA', 'BCO-0004'),
        ('BANCO_EXTRATO',       'BCO-0005'),
        ('BANCO_CAIXA',         'BCO-0006'),
        ('BANCO_CONCILIACAO',   'BCO-0007'),
        -- Sistema
        ('SIS_LICENCA',         'SIS-0001'),
        ('SIS_PARAMETRO',       'SIS-0002'),
        ('SIS_PARAMETRO_USO',   'SIS-0003'),
        ('SIS_MODULO',          'SIS-0004'),
        ('SIS_ROTINA',          'SIS-0005'),
        ('SIS_INSTALACAO',      'SIS-0006'),
        ('SIS_AJUDA_GERAL',     'SIS-0007'),
        ('SIS_USUARIO',         'SIS-0008'),
        ('SIS_PERFIL',          'SIS-0010'),
        ('SIS_GRUPO_EMAIL',     'SIS-0012'),
        ('SIS_EMAIL_FILA',      'SIS-0013'),
        ('SIS_COMUNICADO',      'SIS-0014'),
        ('SIS_LOG_ERRO',        'SIS-0015'),
        ('SIS_AUDITORIA',       'SIS-0016'),
        ('SIS_LOTE',            'SIS-0017'),
        ('SIS_LIXEIRA',         'SIS-0018'),
        ('SIS_VERSOES',         'SIS-0019'),
        ('SIS_BACKUP',          'SIS-0020'),
        ('MIG_CASOS',           'SIS-0021')
     ) v (CODIGO, CODIGO_CURTO);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), i.CODIGO + ' (' + i.CODIGO_CURTO + ' no banco, ' + t.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Tela t
INNER JOIN SIS.Item i ON i.CODIGO = t.CODIGO
WHERE i.CODIGO_CURTO <> '' AND i.CODIGO_CURTO <> t.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Tela;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

UPDATE i
   SET i.CODIGO_CURTO      = t.CODIGO_CURTO,
       i.DT_ALTERACAO      = SYSDATETIME(),
       i.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item i
INNER JOIN #Tela t ON t.CODIGO = i.CODIGO
WHERE i.CODIGO_CURTO = ''
  AND i.TIPO = 'TELA';

DROP TABLE IF EXISTS #Tela;
GO

/* 3. Fichas (abertas pela lista; não estão no menu). */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Ficha;
SELECT v.MODULO, v.CODIGO_CURTO, v.NOME, v.CAMINHO, v.ITENS_LISTA
INTO #Ficha
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD-0002' AS VARCHAR(10)), CAST(N'Ficha da empresa' AS NVARCHAR(80)), CAST('cad/empresa.html' AS VARCHAR(200)), CAST('CAD_EMPRESA' AS VARCHAR(400))),
        ('CAD',   'CAD-0004', N'Ficha do parceiro',          'cad/pessoa.html',       'CAD_PESSOA'),
        ('CAD',   'CAD-0007', N'Ficha do centro de custo',   'cad/centro-custo.html', 'CAD_CENTRO_CUSTO'),
        ('FIN',   'FIN-0004', N'Ficha do lançamento',        'fin/lancamento.html',   'FIN_PAGAR,FIN_RECEBER'),
        ('FIN',   'FIN-0013', N'Valor atualizado das parcelas', 'fin/valor-atualizado.html', 'FIN_RECEBER'),
        ('FIN',   'FIN-0006', N'Ficha da ocorrência mensal', 'fin/ocorrencia.html',   'FIN_OCORRENCIA'),
        ('BANCO', 'BCO-0002', N'Ficha da conta bancária',    'banco/conta.html',      'BANCO_CONTA'),
        ('SIS',   'SIS-0009', N'Ficha do usuário',           'sis/usuario.html',      'SIS_USUARIO'),
        ('SIS',   'SIS-0011', N'Ficha do perfil',            'sis/perfil.html',       'SIS_PERFIL'),
        ('SIS',   'SIS-0022', N'Minhas preferências',        'sis/preferencias.html', '')
     ) v (MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), f.CAMINHO + ' (' + f.CODIGO_CURTO + ' no banco, ' + x.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Ficha x
INNER JOIN SIS.Item_Ficha f ON f.CAMINHO = x.CAMINHO
WHERE f.CODIGO_CURTO <> x.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Ficha;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA, USUARIO_CRIACAO)
SELECT m.ID_MODULO, x.CODIGO_CURTO, x.NOME, x.CAMINHO, x.ITENS_LISTA, N'carga P34'
FROM #Ficha x
INNER JOIN SIS.Modulo m ON m.CODIGO = x.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CAMINHO = x.CAMINHO);

UPDATE f
   SET f.NOME              = x.NOME,
       f.ITENS_LISTA       = x.ITENS_LISTA,
       f.ATIVO             = 1,
       f.DT_ALTERACAO      = SYSDATETIME(),
       f.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item_Ficha f
INNER JOIN #Ficha x ON x.CAMINHO = f.CAMINHO
WHERE f.NOME <> x.NOME OR f.ITENS_LISTA <> x.ITENS_LISTA OR f.ATIVO = 0;

DROP TABLE IF EXISTS #Ficha;
GO

/* 4. Conferência: toda tela com código, prefixo certo, nenhum código repetido. */
DECLARE @Falta NVARCHAR(2000) = N'';

SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), i.CODIGO), N', '), N'')
FROM SIS.Item i
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CODIGO_CURTO = '';
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: tela sem código curto (incluir na carga): ' + @Falta;
    THROW 50001, @Falta, 1;
END;

WITH Codigos AS
(
    SELECT i.ID_MODULO, i.CODIGO_CURTO, CAST(i.CODIGO AS VARCHAR(200)) AS ORIGEM FROM SIS.Item i WHERE i.CODIGO_CURTO <> ''
    UNION ALL
    SELECT f.ID_MODULO, f.CODIGO_CURTO, f.CAMINHO FROM SIS.Item_Ficha f
)
SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), c.ORIGEM + ' = ' + c.CODIGO_CURTO), N', '), N'')
FROM Codigos c
INNER JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO
WHERE m.PREFIXO_TELA = ''
   OR c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]'
   OR (SELECT COUNT(*) FROM Codigos d WHERE d.CODIGO_CURTO = c.CODIGO_CURTO) > 1;
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: código curto repetido ou fora do prefixo do módulo: ' + @Falta;
    THROW 50001, @Falta, 1;
END;
GO

PRINT N'Pacote p44e concluído sem erro.';
GO

SET NOEXEC OFF;
GO
