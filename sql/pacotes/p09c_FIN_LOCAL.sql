/*******************************************************************************
  Pacote      : P09c - pagamento a maior pela linha do extrato e pelo boleto, regra CREDITO_CLIENTE na conferencia diaria; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p09a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P09c_Homologacao_Extrato_Boleto.sql, P25, R06, B5e, B7e, B4c e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Conferencia_Regras.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Conferencia_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Regras da conferência diária (P25): código, nome,
                gravidade (ERRO ou ATENCAO), o que fazer e se está ligada. Fonte
                única da tela, do e-mail e dos achados. As de totais usam o mesmo
                parâmetro (FIN_CONF_TOTAIS).
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
    v1.1 (24/12/2026) - P09c: CREDITO_CLIENTE.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Conferencia_Regras] ()
RETURNS TABLE
AS
RETURN
    SELECT v.CODIGO, v.NOME, v.GRAVIDADE, v.ORIENTACAO, v.PARAMETRO, v.ORDEM,
           CAST(CASE WHEN v.PARAMETRO = 'FIN_CONF_VENC_ANOS' THEN CASE WHEN TRY_CONVERT(INT, p.VALOR) > 0 THEN 1 ELSE 0 END
                     WHEN UPPER(LTRIM(RTRIM(p.VALOR))) = N'S' THEN 1 ELSE 0 END AS BIT) AS LIGADA
    FROM (VALUES
            (CAST('DATA_FUTURA' AS VARCHAR(20)), CAST(N'Pagamento ou recebimento com data futura' AS NVARCHAR(100)), CAST('ERRO' AS VARCHAR(10)),
             CAST(N'Se a data está errada, estorne a baixa e lance de novo com a data certa. Cheque pré-datado ainda não compensado não entra aqui.' AS NVARCHAR(300)), CAST('FIN_CONF_DATA_FUTURA' AS VARCHAR(60)), CAST(10 AS INT)),
            ('PAGTO_REPETIDO', N'Pagamento ou recebimento repetido', 'ATENCAO', N'Mesmo parceiro, documento, conta, dia e valor. Se foi lançado duas vezes, estorne um deles.', 'FIN_CONF_PAGTO_REPETIDO', 20),
            ('TRANSF_DOBRO', N'Transferência que repete outro lançamento do dia', 'ATENCAO', N'A transferência tem o mesmo valor do que já foi recebido ou pago na mesma conta e no mesmo dia. Se é o mesmo dinheiro, estorne a transferência.', 'FIN_CONF_TRANSF_DOBRO', 30),
            ('CONTA_REPETIDA', N'Conta em aberto repetida', 'ATENCAO', N'Mesmo parceiro, documento, histórico, obra, conta do plano, valor e vencimento. Se foi lançada duas vezes, cancele uma.', 'FIN_CONF_CONTA_REPETIDA', 40),
            ('SEM_MOVIMENTO', N'Baixa que não entrou no saldo da conta', 'ERRO', N'A conta está paga, mas o banco ou o caixa não tem o movimento. Estorne a baixa e lance de novo.', 'FIN_CONF_SEM_MOVIMENTO', 50),
            ('VENC_EMISSAO', N'Vencimento antes da emissão', 'ATENCAO', N'Confira as duas datas no lançamento e corrija a que estiver errada.', 'FIN_CONF_VENC_EMISSAO', 60),
            ('VENC_LONGE', N'Vencimento longe demais', 'ATENCAO', N'Confira o ano do vencimento.', 'FIN_CONF_VENC_ANOS', 70),
            ('SOMA_PARCELAS', N'Soma das parcelas diferente do total', 'ERRO', N'Abra o lançamento, confira as parcelas e grave de novo.', 'FIN_CONF_TOTAIS', 80),
            ('SALDO_PARCELA', N'Saldo da parcela não bate com a situação', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 90),
            ('MOV_DIFERENTE', N'Movimento da conta diferente das baixas', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 100),
            ('TRANSF_INCOMPLETA', N'Transferência sem a saída ou sem a entrada', 'ERRO', N'Estorne a transferência e lance de novo.', 'FIN_CONF_TOTAIS', 110),
            ('EMPRESA_CENTRO', N'Empresa diferente da empresa da obra', 'ERRO', N'Abra o lançamento, escolha de novo a obra ou centro de custo e grave.', 'FIN_CONF_TOTAIS', 120),
            ('CREDITO_CLIENTE', N'Crédito de cliente que não bate', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 130)
         ) v (CODIGO, NOME, GRAVIDADE, ORIENTACAO, PARAMETRO, ORDEM)
    LEFT JOIN SIS.Parametro p WITH (NOLOCK) ON p.CHAVE = v.PARAMETRO;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Conferencia_Achados.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Conferencia_Achados]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que a conferência diária (P25) acha agora, uma linha
                por regra ligada e registro. Só leitura.
                Entra o que tem data a partir de FIN_CONF_A_PARTIR_DE ou ainda
                está em aberto; mês contábil fechado fica fora.
                De propósito NÃO é erro: baixa "só contábil" sem movimento (não
                passa no banco); cheque ainda não compensado (pré-datado); mesmo
                valor em obras, contas do plano ou históricos diferentes (rateio,
                salas iguais); aviso que a pessoa já confirmou ao gravar; valor
                igual com cada movimento conciliado numa linha do extrato.
                Usar com OPTION (RECOMPILE).
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
    v1.1 (24/12/2026) - P09c: CREDITO_CLIENTE (usado maior que o crédito, ou
                        crédito e uso que não batem com as baixas deles).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Conferencia_Achados] (@Hoje DATE)
RETURNS TABLE
AS
RETURN
    WITH Cfg AS
    (
        SELECT ISNULL((SELECT TRY_CONVERT(DATE, p.VALOR) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CONF_A_PARTIR_DE'), '19000101') AS CORTE,
               ISNULL((SELECT TRY_CONVERT(INT, p.VALOR) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CONF_VENC_ANOS'), 0) AS ANOS
    ),
    Lanc AS
    (
        SELECT l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA, l.DOCUMENTO, l.HISTORICO, l.DT_EMISSAO, l.VALOR_TOTAL, l.INTEGRACAO, l.DT_CRIACAO
        FROM FIN.Lancamento l WITH (NOLOCK)
        WHERE l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL
    ),
    Aberta AS
    (
        SELECT p.ID_PARCELA, p.NUMERO, p.DT_VENCIMENTO, p.VALOR, p.SALDO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA, l.DOCUMENTO, l.HISTORICO, l.DT_EMISSAO
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE p.SITUACAO IN ('ABERTA', 'PARCIAL')
    ),
    Pago AS   -- baixas vivas (sem estorno) da data de corte em diante
    (
        SELECT b.ID_BAIXA, b.DT_PAGAMENTO, b.ID_CONTA, b.VALOR_PRINCIPAL, b.VALOR_LIQUIDO, b.ID_MOVIMENTO, b.COMPENSADO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA,
               l.DOCUMENTO, l.HISTORICO, l.INTEGRACAO, ISNULL(m.CONCILIADO, 0) AS CONCILIADO
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        WHERE b.DT_PAGAMENTO >= Cfg.CORTE AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
    ),
    PagoRep AS
    (
        SELECT g.*, ROW_NUMBER() OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL ORDER BY g.ID_BAIXA) AS SEQ,
               MIN(g.ID_LANCAMENTO) OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL) AS PRIMEIRO,
               MIN(CAST(g.CONCILIADO AS INT)) OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL) AS TODOS_CONCILIADOS
        FROM Pago g WHERE g.ID_PESSOA IS NOT NULL
    ),
    AbertaRep AS
    (
        SELECT a.*, ROW_NUMBER() OVER (PARTITION BY a.TIPO, a.ID_PESSOA, a.DOCUMENTO, a.HISTORICO, a.ID_CENTRO_CUSTO, a.ID_PLANO_CONTA, a.VALOR, a.DT_VENCIMENTO ORDER BY a.ID_PARCELA) AS SEQ,
               MIN(a.ID_LANCAMENTO) OVER (PARTITION BY a.TIPO, a.ID_PESSOA, a.DOCUMENTO, a.HISTORICO, a.ID_CENTRO_CUSTO, a.ID_PLANO_CONTA, a.VALOR, a.DT_VENCIMENTO) AS PRIMEIRO
        FROM Aberta a WHERE a.ID_PESSOA IS NOT NULL
    ),
    Transf AS
    (
        SELECT t.ID_TRANSFERENCIA, t.DT_TRANSFERENCIA, t.VALOR, t.HISTORICO, co.DESCRICAO AS ORIGEM, cd.DESCRICAO AS DESTINO, co.ID_EMPRESA
        FROM FIN.Transferencia t WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN BANCO.Conta co WITH (NOLOCK) ON co.ID_CONTA = t.ID_CONTA_ORIGEM
        INNER JOIN BANCO.Conta cd WITH (NOLOCK) ON cd.ID_CONTA = t.ID_CONTA_DESTINO
        WHERE t.SITUACAO = 'ATIVA' AND t.DT_TRANSFERENCIA >= Cfg.CORTE
    ),
    Soma AS   -- o que entrou ou saiu por baixa, na conta e no dia: por parceiro e por movimento
    (
        SELECT g.ID_CONTA, g.DT_PAGAMENTO, SUM(CASE g.TIPO WHEN 'R' THEN g.VALOR_LIQUIDO ELSE -g.VALOR_LIQUIDO END) AS VALOR, MIN(CAST(g.CONCILIADO AS INT)) AS CONCILIADO
        FROM Pago g WHERE g.ID_MOVIMENTO IS NOT NULL AND g.ID_PESSOA IS NOT NULL
        GROUP BY g.ID_CONTA, g.DT_PAGAMENTO, g.TIPO, g.ID_PESSOA
        UNION
        SELECT g.ID_CONTA, g.DT_PAGAMENTO, SUM(CASE g.TIPO WHEN 'R' THEN g.VALOR_LIQUIDO ELSE -g.VALOR_LIQUIDO END), MIN(CAST(g.CONCILIADO AS INT))
        FROM Pago g WHERE g.ID_MOVIMENTO IS NOT NULL
        GROUP BY g.ID_CONTA, g.DT_PAGAMENTO, g.ID_MOVIMENTO
    ),
    Achado AS
    (
        SELECT CAST('DATA_FUTURA' AS VARCHAR(20)) AS REGRA, g.ID_BAIXA AS ID_REGISTRO, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO AS DATA, g.VALOR_LIQUIDO AS VALOR,
               CAST(g.HISTORICO AS NVARCHAR(400)) AS DETALHE, CAST(1 AS BIT) AS PELO_MES
        FROM Pago g WHERE g.DT_PAGAMENTO > @Hoje AND g.COMPENSADO = 1

        UNION ALL
        SELECT 'PAGTO_REPETIDO', g.ID_BAIXA, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO, g.VALOR_LIQUIDO,
               CASE WHEN g.PRIMEIRO = g.ID_LANCAMENTO THEN N'duas vezes no mesmo lançamento' ELSE N'igual ao do lançamento nº ' + CONVERT(NVARCHAR(20), g.PRIMEIRO) END, 1
        FROM PagoRep g
        WHERE g.SEQ > 1 AND g.TODOS_CONCILIADOS = 0
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado a WITH (NOLOCK) WHERE a.TABELA = N'FIN.Baixa' AND a.ID_REGISTRO = g.ID_BAIXA AND a.CODIGO_REGRA = 'BAIXA_REPETIDA')

        UNION ALL
        SELECT 'SEM_MOVIMENTO', g.ID_BAIXA, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO, g.VALOR_LIQUIDO, g.HISTORICO, 1
        FROM Pago g WHERE g.ID_MOVIMENTO IS NULL AND g.VALOR_LIQUIDO <> 0 AND g.COMPENSADO = 1 AND g.INTEGRACAO <> 'SO_CONTABIL'

        UNION ALL
        SELECT 'TRANSF_DOBRO', t.ID_TRANSFERENCIA, NULL, NULL, t.ID_EMPRESA, NULL, t.DT_TRANSFERENCIA, t.VALOR, t.ORIGEM + N' para ' + t.DESTINO + N': ' + t.HISTORICO, 1
        FROM Transf t
        WHERE EXISTS (SELECT 1 FROM BANCO.Movimento m WITH (NOLOCK)
                      INNER JOIN Soma s ON s.ID_CONTA = m.ID_CONTA AND s.DT_PAGAMENTO = m.DT_MOVIMENTO AND s.VALOR = m.VALOR
                      WHERE m.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND m.SITUACAO = 'ATIVO' AND NOT (m.CONCILIADO = 1 AND s.CONCILIADO = 1))

        UNION ALL
        SELECT 'TRANSF_INCOMPLETA', t.ID_TRANSFERENCIA, NULL, NULL, t.ID_EMPRESA, NULL, t.DT_TRANSFERENCIA, t.VALOR, t.ORIGEM + N' para ' + t.DESTINO + N': ' + t.HISTORICO, 1
        FROM Transf t
        WHERE (SELECT COUNT(*) FROM BANCO.Movimento m WITH (NOLOCK) WHERE m.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND m.SITUACAO = 'ATIVO') <> 2

        UNION ALL
        SELECT 'CONTA_REPETIDA', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO,
               CASE WHEN a.PRIMEIRO = a.ID_LANCAMENTO THEN N'duas parcelas iguais no mesmo lançamento' ELSE N'igual à do lançamento nº ' + CONVERT(NVARCHAR(20), a.PRIMEIRO) END, 0
        FROM AbertaRep a
        WHERE a.SEQ > 1
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado c WITH (NOLOCK) WHERE c.TABELA = N'FIN.Lancamento' AND c.ID_REGISTRO = a.ID_LANCAMENTO AND c.CODIGO_REGRA IN ('DUPLIC_VALOR', 'DUPLIC_DOCUMENTO'))

        UNION ALL
        SELECT 'VENC_EMISSAO', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO, N'emissão em ' + CONVERT(NVARCHAR(10), a.DT_EMISSAO, 103) + N'. ' + a.HISTORICO, 0
        FROM Aberta a
        WHERE a.DT_VENCIMENTO < a.DT_EMISSAO
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado c WITH (NOLOCK) WHERE c.TABELA = N'FIN.Lancamento' AND c.ID_REGISTRO = a.ID_LANCAMENTO AND c.CODIGO_REGRA = 'VENC_ANTES_EMISSAO')

        UNION ALL
        SELECT 'VENC_LONGE', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO, a.HISTORICO, 0
        FROM Aberta a CROSS JOIN Cfg
        WHERE Cfg.ANOS > 0 AND a.DT_VENCIMENTO > DATEADD(YEAR, CASE WHEN Cfg.ANOS > 100 THEN 100 ELSE Cfg.ANOS END, @Hoje)

        UNION ALL
        SELECT 'SOMA_PARCELAS', l.ID_LANCAMENTO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.DT_EMISSAO, l.VALOR_TOTAL, N'as parcelas somam ' + SIS.fn_SIS_Formatar_Moeda(ISNULL(s.SOMA, 0)), 0
        FROM Lanc l
        CROSS JOIN Cfg
        OUTER APPLY (SELECT SUM(p.VALOR) AS SOMA, MAX(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN 1 ELSE 0 END) AS ABERTA
                     FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') s
        WHERE ISNULL(s.SOMA, 0) <> l.VALOR_TOTAL AND (s.ABERTA = 1 OR l.DT_CRIACAO >= Cfg.CORTE)

        UNION ALL
        SELECT 'SALDO_PARCELA', p.ID_PARCELA, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, p.DT_VENCIMENTO, p.SALDO, N'situação ' + p.SITUACAO + N', saldo ' + SIS.fn_SIS_Formatar_Moeda(p.SALDO), 0
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE p.SALDO < 0 OR (p.SITUACAO = 'PAGA' AND p.SALDO > 0) OR (p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO = 0 AND p.VALOR > 0)

        UNION ALL
        SELECT 'MOV_DIFERENTE', m.ID_MOVIMENTO, s.ID_LANCAMENTO, s.TIPO, c.ID_EMPRESA, s.ID_PESSOA, m.DT_MOVIMENTO, m.VALOR, c.DESCRICAO + N': as baixas somam ' + SIS.fn_SIS_Formatar_Moeda(ISNULL(s.SOMA, 0)), 1
        FROM BANCO.Movimento m WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        OUTER APPLY (SELECT SUM(CASE l.TIPO WHEN 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END) AS SOMA, MIN(l.ID_LANCAMENTO) AS ID_LANCAMENTO, MIN(l.TIPO) AS TIPO, MIN(l.ID_PESSOA) AS ID_PESSOA
                     FROM FIN.Baixa b WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     WHERE b.ID_MOVIMENTO = m.ID_MOVIMENTO) s
        WHERE m.TIPO = 'BAIXA' AND m.DT_MOVIMENTO >= Cfg.CORTE AND ISNULL(s.SOMA, 0) <> m.VALOR

        UNION ALL
        SELECT 'EMPRESA_CENTRO', l.ID_LANCAMENTO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.DT_EMISSAO, l.VALOR_TOTAL, N'a obra é ' + cc.DESCRICAO, 0
        FROM Lanc l
        CROSS JOIN Cfg
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO AND cc.ID_EMPRESA <> l.ID_EMPRESA
        WHERE l.DT_CRIACAO >= Cfg.CORTE OR EXISTS (SELECT 1 FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))

        UNION ALL
        SELECT 'CREDITO_CLIENTE', c.ID_CREDITO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, c.DT_CREDITO, c.VALOR, N'crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N', usado ' + SIS.fn_SIS_Formatar_Moeda(u.USADO), 0
        FROM FIN.Credito c WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = c.ID_LANCAMENTO
        INNER JOIN FIN.Baixa b WITH (NOLOCK)      ON b.ID_BAIXA = c.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = c.ID_BAIXA) THEN 1 ELSE 0 END AS ESTORNADO) e
        CROSS APPLY (SELECT ISNULL(SUM(cu.VALOR), 0) AS USADO,
                            ISNULL(MAX(f.ERRADO), 0) AS ERRADO
                     FROM FIN.Credito_Uso cu WITH (NOLOCK)
                     INNER JOIN FIN.Baixa bu WITH (NOLOCK)      ON bu.ID_BAIXA = cu.ID_BAIXA
                     INNER JOIN FIN.Parcela pu WITH (NOLOCK)    ON pu.ID_PARCELA = cu.ID_PARCELA
                     INNER JOIN FIN.Lancamento lu WITH (NOLOCK) ON lu.ID_LANCAMENTO = pu.ID_LANCAMENTO
                     LEFT  JOIN FIN.Baixa xu WITH (NOLOCK)      ON xu.ID_BAIXA_ESTORNADA = cu.ID_BAIXA
                     CROSS APPLY (SELECT CASE WHEN bu.VALOR_PRINCIPAL <> cu.VALOR OR lu.ID_EMPRESA <> l.ID_EMPRESA OR ISNULL(lu.ID_PESSOA, 0) <> ISNULL(l.ID_PESSOA, 0) OR xu.ID_BAIXA IS NOT NULL THEN 1 ELSE 0 END AS ERRADO) f
                     WHERE cu.ID_CREDITO = c.ID_CREDITO AND cu.SITUACAO = 'ATIVO') u
        WHERE u.USADO > c.VALOR OR u.ERRADO = 1 OR b.VALOR_PRINCIPAL <> c.VALOR
           OR (c.SITUACAO = 'ATIVO' AND (e.ESTORNADO = 1 OR l.SITUACAO <> 'ATIVO')) OR (c.SITUACAO = 'ESTORNADO' AND (e.ESTORNADO = 0 OR u.USADO > 0))
    )
    SELECT a.REGRA, a.ID_REGISTRO, a.ID_EMPRESA, a.DATA, CAST(a.VALOR AS DECIMAL(18,2)) AS VALOR,
           CAST(LEFT(CASE WHEN a.ID_LANCAMENTO IS NULL THEN N'' ELSE ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'(sem parceiro)') + N', lançamento nº ' + CONVERT(NVARCHAR(20), a.ID_LANCAMENTO) + CASE WHEN a.DETALHE = N'' THEN N'' ELSE N': ' END END + a.DETALHE, 400) AS NVARCHAR(400)) AS DESCRICAO,
           CAST(CASE WHEN a.ID_LANCAMENTO IS NOT NULL THEN 'fin/lancamento.html?tipo=' + a.TIPO + '&id=' + CONVERT(VARCHAR(20), a.ID_LANCAMENTO)
                     WHEN a.REGRA IN ('TRANSF_DOBRO', 'TRANSF_INCOMPLETA') THEN 'banco/transferencias.html?de=' + CONVERT(CHAR(10), a.DATA, 23) + '&ate=' + CONVERT(CHAR(10), a.DATA, 23) + '&destacar=' + CONVERT(VARCHAR(20), a.ID_REGISTRO)
                     ELSE 'banco/extrato.html' END AS VARCHAR(200)) AS LINK
    FROM Achado a
    INNER JOIN FIN.fn_FIN_Conferencia_Regras() r ON r.CODIGO = a.REGRA AND r.LIGADA = 1
    LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = a.ID_PESSOA
    WHERE a.PELO_MES = 0
       OR NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado f WITH (NOLOCK) WHERE f.ID_EMPRESA = a.ID_EMPRESA AND f.FECHADO = 1 AND f.MES = DATEFROMPARTS(YEAR(a.DATA), MONTH(a.DATA), 1));
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Item_Regras.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Item_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O que falta em cada título do retorno e o que a pessoa pode fazer. Regra única (B5e) da
                lista de pendentes, do histórico e do "dar por resolvido".
                TIPO (vazio = nada pendente):
                  DE_FORA   pagamento de boleto emitido fora do SisCMJ: escolher a parcela
                  ESPERA    pago; o crédito ainda não caiu, e a rotina baixa sozinha
                  BAIXAR    pago e ainda não baixado: pode tentar de novo (EXPLICACAO diz por quê)
                  CONFERIR  não fecha: a pessoa resolve e depois dá por resolvido
                PAGO = 1: o banco informou dinheiro recebido. PODE_ESCOLHER: só DE_FORA.
                MOTIVO_RESOLVER vazio = pode dar por resolvido.
                FIM_DO_BOLETO = 1: dar por resolvido encerra o boleto como pago (o banco recebeu por ele). Não
                vale quando os dados do arquivo não são os do boleto.
                PODE_A_MAIOR = 1: pago a mais, com o crédito já na conta e sem outro valor no meio: pode
                receber com crédito para o cliente (COBR_Retorno_A_Maior_Baixar).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - P09c: PODE_A_MAIOR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Item_Regras] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, CAST(t.TIPO AS VARCHAR(10)) AS TIPO, CAST(g.PAGO AS BIT) AS PAGO,
           CAST(CASE WHEN t.TIPO = 'DE_FORA' AND f.CODIGO = '' THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
           CAST(LEFT(CASE t.TIPO WHEN 'DE_FORA' THEN CASE WHEN f.TEXTO <> N'' THEN f.TEXTO ELSE N'Escolha a parcela que este boleto pagou.' END
                                 WHEN 'ESPERA'  THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': a baixa é feita sozinha a partir desse dia.'
                                 WHEN 'BAIXAR'  THEN CASE WHEN i.CODIGO = '' THEN N'Pago no banco, falta baixar no contas a receber.' ELSE i.MENSAGEM END
                                 ELSE i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END END, 400) AS NVARCHAR(400)) AS EXPLICACAO,
           CAST(CASE WHEN t.TIPO = '' THEN N'Este título não está pendente.'
                     WHEN t.TIPO = 'ESPERA' OR (t.TIPO = 'BAIXAR' AND i.CODIGO = '') THEN N'Este pagamento ainda vai ser baixado no contas a receber: não precisa dar por resolvido.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_RESOLVER,
           CAST(CASE WHEN g.PAGO = 1 AND i.ID_BOLETO IS NOT NULL AND r.HOMOLOGACAO = 0 AND i.CODIGO <> 'DADOS_NAO_BATEM' THEN 1 ELSE 0 END AS BIT) AS FIM_DO_BOLETO,
           CAST(CASE WHEN t.TIPO = 'CONFERIR' AND i.CODIGO = 'VALOR_NAO_FECHA' AND i.ID_BOLETO IS NOT NULL AND r.HOMOLOGACAO = 0 AND i.DT_OCORRENCIA IS NOT NULL AND i.DT_CREDITO <= @Hoje
                          AND i.DESCONTO + i.ABATIMENTO + i.IOF + i.OUTRAS_DESPESAS + i.OUTROS_CREDITOS = 0 AND i.VALOR_LIQUIDO = i.VALOR_PAGO AND i.VALOR_PAGO > i.VALOR + i.ACRESCIMO THEN 1 ELSE 0 END AS BIT) AS PODE_A_MAIOR
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
    CROSS APPLY (SELECT CASE WHEN i.VALOR_PAGO > 0 AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS PAGO) g
    CROSS APPLY (SELECT CASE WHEN i.SITUACAO <> 'PENDENTE' THEN ''
                             WHEN i.ACAO = 'DE_FORA' THEN 'DE_FORA'
                             WHEN i.ACAO = 'PAGAR' AND i.DT_CREDITO > @Hoje THEN 'ESPERA'
                             WHEN i.ACAO = 'PAGAR' THEN 'BAIXAR' ELSE 'CONFERIR' END AS TIPO) t
    OUTER APPLY (SELECT x.CODIGO, x.TEXTO FROM COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) x WHERE t.TIPO = 'DE_FORA') f
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Títulos do retorno do banco (B5e). @IdRetorno vazio = os pendentes de todos os retornos;
                preenchido = tudo o que aquele retorno trouxe, com o que foi feito.
                O que falta e o que a pessoa pode fazer: fn_COBR_Retorno_Item_Regras. Quem espera a data do
                crédito vem por último. SALDO_PARCELA = quanto a parcela do boleto ainda tem em aberto.
                Permissão: VER em COBR_BOLETO. PODE_* só com IMPORTAR (baixar e escolher a parcela pedem também
                BAIXAR em FIN_RECEBER).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - B7e: RETORNO_NOME.
    v1.2 (24/12/2026) - P09c: PODE_A_MAIOR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL,
    @Hoje       DATE   = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Listar]';
    DECLARE @Importa  BIT = 0, @Baixa BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
        SET @Importa = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');
        SET @Baixa = CASE WHEN @Importa = 1 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 1 THEN 1 ELSE 0 END;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO AS RETORNO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, i.ACAO, i.CODIGO, i.SITUACAO, g.TIPO, g.PAGO,
               CAST(CASE WHEN g.TIPO <> '' THEN g.EXPLICACAO ELSE LEFT(i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               i.ID_BOLETO, CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END) AS VARCHAR(20)) AS NOSSO_NUMERO,
               CAST(COALESCE(b.PAGADOR_NOME, i.PAGADOR_NOME) AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, i.DT_VENCIMENTO, i.VALOR, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
               p.ID_LANCAMENTO, p.SALDO AS SALDO_PARCELA, i.MOTIVO_RESOLVIDO, i.DT_RESOLVIDO, i.USUARIO_RESOLVIDO,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_ESCOLHER = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
               CAST(CASE WHEN @Baixa = 1 AND g.TIPO = 'BAIXAR' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR,
               CAST(CASE WHEN @Importa = 1 AND g.MOTIVO_RESOLVER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_RESOLVER,
               CAST(CASE WHEN @Importa = 1 AND i.DT_RESOLVIDO IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS PODE_REABRIR, r.NOME AS RETORNO_NOME,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_A_MAIOR = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_A_MAIOR
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        LEFT JOIN COBR.Boleto b    ON b.ID_BOLETO = i.ID_BOLETO
        LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = COALESCE(i.ID_PARCELA, b.ID_PARCELA)
        WHERE (@IdRetorno IS NOT NULL AND i.ID_RETORNO = @IdRetorno) OR (@IdRetorno IS NULL AND i.SITUACAO = 'PENDENTE')
        ORDER BY CASE g.TIPO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'BAIXAR' THEN 3 WHEN 'ESPERA' THEN 4 ELSE 5 END, i.ID_RETORNO, i.LINHA
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os títulos do retorno. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_A_Maior_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_A_Maior_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Baixa o boleto do SisCMJ que o cliente pagou A MAIS (P09; regras aprovadas pelo Celso em
                24/12/2026). O retorno deixa esse título para conferir (VALOR_NAO_FECHA); aqui a pessoa confirma:
                a parcela fica paga, a multa e os juros são cobrados primeiro (os do banco ou, se ele não
                separou, os do dia do pagamento) e o que sobra vira crédito do cliente (FIN.Credito).
                Mesma baixa dos outros boletos: FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio,
                forma BOLETO, documento = nosso número. Boleto LIQUIDADO e item APLICADO com a baixa.
                Quais títulos: PODE_A_MAIOR da fn_COBR_Retorno_Item_Regras; a parcela é conferida de novo
                (fn_COBR_Retorno_Parcela).
                @SomenteConferir = 1: prévia, com os valores na mensagem. O que o financeiro só aceita com
                justificativa sai com @Motivo. Usa INSERT ... EXEC por dentro: outra procedure ou teste chama
                com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_A_Maior_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_A_Maior_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO,CREDITO_GERAR';
    DECLARE @Trava        BIGINT, @Pode BIT = 0;
    DECLARE @IdBoleto     BIGINT, @IdParcela BIGINT, @IdLancamento BIGINT, @IdConta INT, @IdBaixa BIGINT;
    DECLARE @Valor        DECIMAL(18,2), @Pago DECIMAL(18,2), @Multa DECIMAL(18,2), @Juros DECIMAL(18,2), @Sobra DECIMAL(18,2), @SugMulta DECIMAL(18,2), @SugJuros DECIMAL(18,2);
    DECLARE @Ocorrencia   DATE, @Credito DATE, @Documento NVARCHAR(40), @Nome NVARCHAR(40), @Cliente NVARCHAR(150), @Itens NVARCHAR(MAX), @Obs NVARCHAR(400), @Resumo NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #AmBaixa;
    CREATE TABLE #AmBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION AmBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @IdBoleto = i.ID_BOLETO, @IdParcela = b.ID_PARCELA FROM COBR.Retorno_Item i INNER JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Pode = g.PODE_A_MAIOR, @IdLancamento = b.ID_LANCAMENTO, @IdConta = v.ID_CONTA, @Valor = i.VALOR, @Pago = i.VALOR_PAGO, @Ocorrencia = i.DT_OCORRENCIA, @Credito = i.DT_CREDITO,
               @Multa = CASE WHEN i.MULTA + i.JUROS = i.ACRESCIMO THEN i.MULTA ELSE 0 END, @Juros = CASE WHEN i.MULTA + i.JUROS = i.ACRESCIMO THEN i.JUROS ELSE i.ACRESCIMO END,
               @Documento = b.NOSSO_NUMERO_TEXTO, @Cliente = b.PAGADOR_NOME, @Nome = r.NOME,
               @Mensagem = CASE WHEN b.VALOR <> i.VALOR THEN N'O valor do boleto informado pelo banco é diferente do valor no SisCMJ.' ELSE LTRIM(f.TEXTO) END
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        CROSS APPLY COBR.fn_COBR_Retorno_Parcela(b.ID_PARCELA, v.ID_CONTA, i.VALOR, i.VALOR_PAGO, i.DT_CREDITO, @Dias) f
        WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        IF @Pode = 0 SET @Mensagem = N'Este título não é um pagamento a maior esperando a baixa.';

        IF @Mensagem = N''
        BEGIN
            -- o banco não separou os encargos: o que veio a mais paga primeiro a multa e os juros do dia do pagamento
            SET @Sobra = @Pago - @Valor - @Multa - @Juros;
            IF @Multa + @Juros = 0
            BEGIN
                SELECT @SugMulta = s.MULTA, @SugJuros = s.JUROS FROM FIN.fn_FIN_Baixa_Sugerir(@IdParcela, @Ocorrencia, @Valor) s;
                SET @Multa = CASE WHEN @SugMulta > @Sobra THEN @Sobra ELSE @SugMulta END;
                SET @Juros = CASE WHEN @SugJuros > @Sobra - @Multa THEN @Sobra - @Multa ELSE @SugJuros END;
                SET @Sobra = @Sobra - @Multa - @Juros;
            END;
            SET @Resumo = N'Pago R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N': R$ ' + FORMAT(@Valor, 'N2', 'pt-BR') + N' da parcela'
                        + CASE WHEN @Multa + @Juros > 0 THEN N', R$ ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' de multa e juros' ELSE N'' END
                        + CASE WHEN @Sobra > 0 THEN N' e R$ ' + FORMAT(@Sobra, 'N2', 'pt-BR') + N' de crédito para ' + @Cliente ELSE N', sem sobra para crédito' END + N'.';
            SET @Itens = (SELECT @IdParcela AS idParcela, @Valor AS principal, @Multa AS multa, @Juros AS juros, @Sobra AS credito FOR JSON PATH);
            SET @Obs   = N'Boleto ' + @Documento + N', ' + @Nome + N', pago em ' + CONVERT(NVARCHAR(10), @Ocorrencia, 103) + N', a maior.';

            SET @EtapaAtual = 'Baixar';
            -- item PAGAR, PENDENTE e sem CODIGO, com o boleto LIQUIDADO: é assim que a tg_FIN_Baixa_Boleto e a regra dos encargos sabem que quem pagou foi este boleto
            UPDATE COBR.Retorno_Item SET ACAO = 'PAGAR', CODIGO = '' WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = LEFT(UPPER(LEFT(@Nome, 1)) + SUBSTRING(@Nome, 2, 40) + N': ' + @Resumo, 400), DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
            WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

            INSERT INTO #AmBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #AmBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #AmBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' OR @SomenteConferir = 1
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION AmBaixar;   -- recusa ou prévia: nada fica gravado
            IF @Mensagem = N'' SELECT @Sucesso = 1, @Mensagem = @Resumo;
            GOTO Fim;
        END;

        DELETE FROM #AmBaixa;
        INSERT INTO #AmBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
             @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP (1) @IdBaixa = x.ID FROM #AmBaixa x WHERE x.SUCESSO = 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
                       WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND m.VALOR = @Pago AND b.DT_PAGAMENTO = @Credito)
            THROW 50001, N'A baixa do boleto pago a maior não ficou gravada como o banco informou.', 1;
        UPDATE COBR.Retorno_Item
           SET SITUACAO = 'APLICADO', MENSAGEM = LEFT(N'Pago a maior no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito. ' + @Resumo, 400), ID_BAIXA = @IdBaixa,
               DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
         WHERE ID_RETORNO_ITEM = @IdRetornoItem;
        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N'. ' + @Resumo, 400);
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #AmBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION AmBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #AmBaixa;
        SELECT @SucessoSaida = 0, @IdBaixaSaida = NULL, @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Baixa pela linha do extrato uma ou mais contas em aberto (R06
                da Renata, M7): o banco mostra o pagamento ou o recebimento e
                a conta já existe no sistema. Numa só transação:
                  1) baixa as parcelas pelo saldo, na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar, um movimento só pelo total:
                     @MovimentoPorParcela = 0), forma pela linha do extrato
                     (BANCO.fn_BANCO_Linha_Sugestao) se não vier;
                  2) concilia a linha com esse movimento.
                As regras da baixa são as da própria FIN_Baixa_Gravar (avisos e
                motivo pelos mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL); parcela fora
                            das que podem ser baixadas pela linha
                            (PARCELA_INVALIDA: inexistente, tipo diferente,
                            sem saldo, cancelada, previsão); soma dos saldos
                            diferente do valor da linha (SOMA_DIFERENTE: com
                            juros ou desconto, baixe pela ficha e concilie).
                            Exceção (P09): UMA conta a receber e linha maior que
                            o saldo mais a multa e os juros do dia: a sobra vira
                            crédito do cliente (aviso CREDITO_GERAR da baixa).
                @SomenteConferir = 1: prévia (regras daqui + prévia da baixa).
                Chama a baixa por INSERT ... EXEC (tabelas #Cb* com nome
                próprio); dentro de transação aberta por quem chama, desfaz
                só o que fez (SAVE TRANSACTION, regra 17). Testes chamam com
                @SemResultado = 1 e as saídas.
                Permissão: ALTERAR em BANCO_CONCILIACAO (e BAIXAR em Contas a
                pagar ou a receber, conferida pela baixa).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_MOVIMENTO,
                QTD_PARCELAS, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
    v1.1 (24/12/2026) - P09c: linha paga a maior gera crédito do cliente.
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdMovimentoSaida    BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Soma         DECIMAL(18,2) = 0;
    DECLARE @Qtd          INT = 0;
    DECLARE @Itens        NVARCHAR(MAX);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @Multa        DECIMAL(18,2) = 0, @Juros DECIMAL(18,2) = 0, @Credito DECIMAL(18,2) = 0;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    CREATE TABLE #CbRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #CbP (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, SALDO DECIMAL(18,2) NULL, OK BIT NOT NULL DEFAULT (0));
    CREATE TABLE #CbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @DtSaldoIni = c.DT_SALDO_INICIAL, @DocLinha = LEFT(l.DOCUMENTO, 40)
        FROM BANCO.Extrato_Linha l INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Tipo = s.TIPO, @Forma = ISNULL(NULLIF(UPPER(LTRIM(RTRIM(@Forma))), ''), s.FORMA)
        FROM BANCO.fn_BANCO_Linha_Sugestao(@IdExtratoLinha) s;

        INSERT INTO #CbP (ID_PARCELA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Parcelas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0;
        IF NOT EXISTS (SELECT 1 FROM #CbP)
        BEGIN
            SET @Mensagem = N'Escolha pelo menos uma conta em aberto.';
            GOTO Fim;
        END;

        UPDATE x SET x.SALDO = p.SALDO, x.OK = 1
        FROM #CbP x
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = x.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE l.TIPO = @Tipo AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
          AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0;
        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(SALDO), 0) FROM #CbP;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Linha anterior ao saldo inicial da conta (só histórico).');
        INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'PARCELA_INVALIDA', 'BLOQUEIO',
               N'Há conta escolhida que não pode ser baixada por esta linha (já paga, cancelada, de previsão ou do tipo '
               + CASE @Tipo WHEN 'P' THEN N'a receber' ELSE N'a pagar' END + N').', x.ID_PARCELA
        FROM #CbP x WHERE x.OK = 0;
        -- P09: o cliente pagou a mais: parcela, multa e juros do dia, e o que sobrar é crédito dele
        IF NOT EXISTS (SELECT 1 FROM #CbRegra) AND @Tipo = 'R' AND @Qtd = 1 AND @ValorLinha > @Soma AND SIS.fn_SIS_Parametro_SN('FIN_CREDITO_CLIENTE') = 1
        BEGIN
            SELECT @Multa = s.MULTA, @Juros = s.JUROS FROM #CbP x CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(x.ID_PARCELA, @DtLinha, NULL) s;
            SET @Credito = @ValorLinha - @Soma - @Multa - @Juros;
            IF @Credito <= 0 SELECT @Multa = 0, @Juros = 0, @Credito = 0;
        END;
        IF NOT EXISTS (SELECT 1 FROM #CbRegra) AND @Soma + @Multa + @Juros + @Credito <> ABS(@ValorLinha)
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'O saldo das contas escolhidas (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor da linha do extrato ('
                    + FORMAT(ABS(@ValorLinha), 'N2', 'pt-BR') + N'). Com juros, multa ou desconto, baixe pela ficha do lançamento e depois concilie.');

        IF EXISTS (SELECT 1 FROM #CbRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #CbRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #CbRegra r ORDER BY r.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            GOTO Fim;
        END;

        SET @Itens = (SELECT x.ID_PARCELA AS idParcela, x.SALDO AS principal, @Multa AS multa, @Juros AS juros, @Credito AS credito FROM #CbP x ORDER BY x.ID_PARCELA FOR JSON PATH);

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia da baixa';
            INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
                 @Itens = @Itens, @Documento = @DocLinha, @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo,
                 @SomenteConferir = 1, @MovimentoPorParcela = 0;
            SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]'),
                         @Mensagem = CASE WHEN ISNULL(x.SUCESSO, 0) = 0 THEN ISNULL(x.MENSAGEM, N'A baixa foi recusada.')
                                          WHEN ISNULL(x.PENDENTE, 0) = 1 THEN x.MENSAGEM
                                          ELSE N'Pronto para baixar e conciliar.' END
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CbBaixar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @DocLinha, @Observacao = N'Baixada pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0, @MovimentoPorParcela = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #CbBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]')
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Baixada pela conciliação (' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' conta).' ELSE N' contas).' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'O movimento da baixa não bate com a linha do extrato. Nada foi gravado.';
            SET @IdMovimento = NULL;
            GOTO Fim;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 1 THEN N'Conta baixada e linha conciliada.' + CASE WHEN @Credito > 0 THEN N' Crédito do cliente: ' + FORMAT(@Credito, 'N2', 'pt-BR') + N'.' ELSE N'' END ELSE CONVERT(NVARCHAR(10), @Qtd) + N' contas baixadas e linha conciliada.' END;

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdMovimentoSaida = @IdMovimento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO, CAST(@Qtd AS INT) AS QTD_PARCELAS,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível baixar pela linha. O erro foi registrado para análise.', @IdMovimentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível baixar pela linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(0 AS INT) AS QTD_PARCELAS,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

PRINT N'Pacote p09c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
