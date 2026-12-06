/*******************************************************************************
  Teste       : P33b1 - livro caixa contábil (linhas pela fonte única, resumo,
                saldo anterior/final encadeados, modo REAL = saldo das contas,
                modo INTEGRADOS sem lançamentos sem integração, parâmetros
                "só contábil" e "Caixa contábil", saldo de abertura, ocultar
                estornos, recusas de permissão e de período)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL com o movimento
                migrado; usa a empresa com mais baixas integradas.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @L TABLE (MODO VARCHAR(10), ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(200), DATA DATE, ORIGEM VARCHAR(15),
                  ID_LANCAMENTO BIGINT, ID_BAIXA BIGINT, ID_TRANSFERENCIA BIGINT, TIPO_LANCAMENTO CHAR(1), DOCUMENTO NVARCHAR(40), PARCELA NVARCHAR(30),
                  PARCEIRO NVARCHAR(200), PLANO NVARCHAR(200), CONTA_CONTABIL_REF VARCHAR(30), CENTRO NVARCHAR(200), HISTORICO NVARCHAR(400),
                  OUTRA_CONTA NVARCHAR(60), ENTRADA DECIMAL(18,2), SAIDA DECIMAL(18,2), VALOR DECIMAL(18,2), SALDO_CONTA DECIMAL(18,2),
                  SALDO_EMPRESA DECIMAL(18,2), ESTORNADO BIT, CONTA_SALDO BIT, INTEGRACAO VARCHAR(12), SEQ INT IDENTITY(1,1));
DECLARE @R2 TABLE (MODO VARCHAR(10), NIVEL VARCHAR(10), ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(200), TIPO_CONTA VARCHAR(10),
                   SALDO_ANTERIOR DECIMAL(18,2), ENTRADAS DECIMAL(18,2), SAIDAS DECIMAL(18,2), ABERTURA DECIMAL(18,2), SALDO_FINAL DECIMAL(18,2),
                   QTD_LINHAS INT, SALDO_SISTEMA DECIMAL(18,2), SALDO_EXTRATO DECIMAL(18,2), DT_SALDO_EXTRATO DATE, DIFERENCA_SISTEMA DECIMAL(18,2),
                   DT_DE DATE, DT_ATE DATE, ETAPA CHAR(1) NULL);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Emp INT, @De DATE = '2026-10-01', @Ate DATE = '2026-10-31', @Msg NVARCHAR(400), @Ent DECIMAL(18,2), @Sai DECIMAL(18,2);

SELECT TOP 1 @Emp = l.ID_EMPRESA
FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
WHERE b.DT_PAGAMENTO BETWEEN @De AND @Ate AND l.INTEGRACAO = 'COMPLETA'
GROUP BY l.ID_EMPRESA ORDER BY COUNT(*) DESC;

INSERT @r SELECT N'estrutura: tabela de abertura, 2 funções, 2 procedures, tela FIN_LIVRO_CAIXA com 2 ações, 5 parâmetros', N'1|2|2|2|5',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'FIN.Livro_Abertura')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id IN (OBJECT_ID(N'FIN.fn_FIN_Livro_Linhas'), OBJECT_ID(N'FIN.fn_FIN_Livro_Aberturas'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Livro_Caixa_Listar'), OBJECT_ID(N'FIN.FIN_Livro_Caixa_Resumo'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_LIVRO_CAIXA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]LIVRO[_]%') AS NVARCHAR(5));

IF @Emp IS NOT NULL
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
    UPDATE SIS.Parametro SET VALOR = N'INTEGRADOS' WHERE CHAVE = 'FIN_LIVRO_MODO';
    UPDATE SIS.Parametro SET VALOR = N'Caixa contábil' WHERE CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL';
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE IN ('FIN_LIVRO_SO_CENTRO_CONTABIL', 'FIN_LIVRO_INCLUI_SO_CONTABIL');
    UPDATE SIS.Parametro SET VALOR = N'400' WHERE CHAVE = 'FIN_LIVRO_MAX_DIAS';
    DELETE FROM FIN.Livro_Abertura;

    -- 1) Modo REAL: o saldo final de cada conta = saldo da conta no sistema (fonte única com o BANCO)
    INSERT INTO @R2 (MODO, NIVEL, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, TIPO_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, SALDO_FINAL, QTD_LINHAS,
                     SALDO_SISTEMA, SALDO_EXTRATO, DT_SALDO_EXTRATO, DIFERENCA_SISTEMA, DT_DE, DT_ATE)
    EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @DtDe = '2026-11-01', @DtAte = '2026-11-30', @Modo = 'REAL';
    INSERT @r SELECT N'REAL, todas as empresas, nov/26: contas com saldo diferente do sistema; linha GERAL', N'0|1',
           CAST((SELECT COUNT(*) FROM @R2 WHERE NIVEL = 'CONTA' AND SALDO_SISTEMA IS NOT NULL AND DIFERENCA_SISTEMA <> 0) AS NVARCHAR(10)) + N'|'
         + CAST((SELECT COUNT(*) FROM @R2 WHERE NIVEL = 'GERAL') AS NVARCHAR(5));
    INSERT @r SELECT N'REAL: total da empresa = soma das contas; GERAL = soma das empresas', N'0|S',
           CAST((SELECT COUNT(*) FROM @R2 e WHERE e.NIVEL = 'EMPRESA'
                 AND e.SALDO_FINAL <> (SELECT SUM(c.SALDO_FINAL) FROM @R2 c WHERE c.NIVEL = 'CONTA' AND c.ID_EMPRESA = e.ID_EMPRESA)) AS NVARCHAR(5)) + N'|'
         + CASE WHEN (SELECT SALDO_FINAL FROM @R2 WHERE NIVEL = 'GERAL') = (SELECT SUM(SALDO_FINAL) FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END;
    DELETE @R2;

    -- 2) INTEGRADOS: listar e resumo batem; saldos encadeiam de um mês para o outro
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT INTO @R2 (MODO, NIVEL, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, TIPO_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, SALDO_FINAL, QTD_LINHAS,
                     SALDO_SISTEMA, SALDO_EXTRATO, DT_SALDO_EXTRATO, DIFERENCA_SISTEMA, DT_DE, DT_ATE)
    EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    UPDATE @R2 SET ETAPA = 'O';
    INSERT @r SELECT N'INTEGRADOS out/26: linhas, entradas e saídas do listar = resumo da empresa; último saldo = saldo final', N'S|S|S|S',
           CASE WHEN (SELECT COUNT(*) FROM @L) = (SELECT QTD_LINHAS FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN (SELECT SUM(ENTRADA) FROM @L) = (SELECT ENTRADAS FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN (SELECT SUM(SAIDA) FROM @L) = (SELECT SAIDAS FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN (SELECT TOP 1 SALDO_EMPRESA FROM @L ORDER BY SEQ DESC) = (SELECT SALDO_FINAL FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END;
    INSERT @r SELECT N'INTEGRADOS: nenhuma linha de lançamento sem integração; nenhuma linha GERAL com uma empresa só', N'0|0',
           CAST((SELECT COUNT(*) FROM @L WHERE INTEGRACAO = 'NENHUMA') AS NVARCHAR(10)) + N'|' + CAST((SELECT COUNT(*) FROM @R2 WHERE NIVEL = 'GERAL') AS NVARCHAR(5));
    INSERT INTO @R2 (MODO, NIVEL, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, TIPO_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, SALDO_FINAL, QTD_LINHAS,
                     SALDO_SISTEMA, SALDO_EXTRATO, DT_SALDO_EXTRATO, DIFERENCA_SISTEMA, DT_DE, DT_ATE)
    EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = '2026-09-01', @DtAte = '2026-09-30';
    INSERT @r SELECT N'saldo final de set/26 = saldo anterior de out/26 (empresa)', N'S',
           CASE WHEN (SELECT SALDO_FINAL FROM @R2 WHERE NIVEL = 'EMPRESA' AND ETAPA IS NULL) = (SELECT SALDO_ANTERIOR FROM @R2 WHERE NIVEL = 'EMPRESA' AND ETAPA = 'O') THEN N'S' ELSE N'N' END;
    SELECT @Ent = ENTRADAS, @Sai = SAIDAS FROM @R2 WHERE NIVEL = 'EMPRESA' AND ETAPA = 'O';
    DELETE @R2; DELETE @L;

    -- 3) Parâmetros: sem "só contábil"; Caixa contábil com outro nome
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL';
    UPDATE SIS.Parametro SET VALOR = N'(nenhuma)' WHERE CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL';
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'FIN_LIVRO_INCLUI_SO_CONTABIL = N e caixa contábil sem conta: sem "só contábil" e sem transferências', N'0|0',
           CAST((SELECT COUNT(*) FROM @L WHERE INTEGRACAO = 'SO_CONTABIL') AS NVARCHAR(10)) + N'|' + CAST((SELECT COUNT(*) FROM @L WHERE ORIGEM = 'TRANSFERENCIA') AS NVARCHAR(10));
    DELETE @L;
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL';
    UPDATE SIS.Parametro SET VALOR = N'Caixa contábil' WHERE CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL';

    -- 4) Modo pelo parâmetro: REAL traz lançamentos sem integração (se houver) e o MODO certo
    UPDATE SIS.Parametro SET VALOR = N'REAL' WHERE CHAVE = 'FIN_LIVRO_MODO';
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'FIN_LIVRO_MODO = REAL: todas as linhas dizem REAL e nenhuma baixa sem movimento no banco', N'S|0',
           CASE WHEN NOT EXISTS (SELECT 1 FROM @L WHERE MODO <> 'REAL') AND EXISTS (SELECT 1 FROM @L) THEN N'S' ELSE N'N' END + N'|'
         + CAST((SELECT COUNT(*) FROM @L x JOIN FIN.Baixa b ON b.ID_BAIXA = x.ID_BAIXA WHERE b.ID_MOVIMENTO IS NULL) AS NVARCHAR(10));
    DELETE @L;
    UPDATE SIS.Parametro SET VALOR = N'INTEGRADOS' WHERE CHAVE = 'FIN_LIVRO_MODO';

    -- 5) Saldo de abertura da empresa no 1º dia: o que vem antes vira histórico
    INSERT INTO FIN.Livro_Abertura (ID_EMPRESA, ID_CONTA, DT_ABERTURA, VALOR, OBSERVACAO) VALUES (@Emp, NULL, @De, 1000, N'teste');
    INSERT INTO @R2 (MODO, NIVEL, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, TIPO_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, SALDO_FINAL, QTD_LINHAS,
                     SALDO_SISTEMA, SALDO_EXTRATO, DT_SALDO_EXTRATO, DIFERENCA_SISTEMA, DT_DE, DT_ATE)
    EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'abertura de 1.000 em 01/10: saldo anterior 0, abertura 1.000, final = 1.000 + entradas - saídas', N'0.00|1000.00|S',
           (SELECT CAST(SALDO_ANTERIOR AS NVARCHAR(20)) + N'|' + CAST(ABERTURA AS NVARCHAR(20)) + N'|'
                 + CASE WHEN SALDO_FINAL = 1000 + @Ent - @Sai THEN N'S' ELSE CAST(SALDO_FINAL AS NVARCHAR(20)) END
            FROM @R2 WHERE NIVEL = 'EMPRESA');
    DELETE @R2;
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'a abertura aparece como linha ABERTURA (sem entrada nem saída)', N'1|0.00',
           CAST((SELECT COUNT(*) FROM @L WHERE ORIGEM = 'ABERTURA') AS NVARCHAR(5)) + N'|' + CAST((SELECT ENTRADA + SAIDA FROM @L WHERE ORIGEM = 'ABERTURA') AS NVARCHAR(20));
    DELETE @L;
    DELETE FROM FIN.Livro_Abertura;

    -- 6) Ocultar estornos e busca por texto
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @DtDe = '2026-01-01', @DtAte = '2026-11-30', @OcultarEstornados = 1, @Texto = N'a';
    INSERT @r SELECT N'ocultar estornados (todas as empresas, 2026): nenhuma linha de estorno', N'0', CAST((SELECT COUNT(*) FROM @L WHERE ESTORNADO = 1) AS NVARCHAR(10));
    DELETE @L;

    ROLLBACK;
END
ELSE
    INSERT @r VALUES (N'sem baixas integradas em out/26: o resto passa direto', N'S', N'S');

-- 7) Recusas (cada uma na sua transação: a recusa invalida a transação)
DECLARE @Caso INT = 1, @Nome NVARCHAR(150), @Esp NVARCHAR(100);
WHILE @Emp IS NOT NULL AND @Caso <= 4
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
    UPDATE SIS.Parametro SET VALOR = N'400' WHERE CHAVE = 'FIN_LIVRO_MAX_DIAS';
    SET @Msg = N'passou';
    BEGIN TRY
        IF @Caso = 1 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = -1, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
        IF @Caso = 2 EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @DtDe = '2024-01-01', @DtAte = '2026-10-31';
        IF @Caso = 3 EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @DtDe = '2026-10-31', @DtAte = '2026-10-01';
        IF @Caso = 4 EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @DtDe = @De, @DtAte = @Ate, @Modo = 'XPTO';
    END TRY
    BEGIN CATCH
        SET @Msg = ERROR_MESSAGE();
    END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK;
    SELECT @Nome = CASE @Caso WHEN 1 THEN N'sem permissão: recusa' WHEN 2 THEN N'período maior que FIN_LIVRO_MAX_DIAS: recusa'
                              WHEN 3 THEN N'data inicial depois da final: recusa' ELSE N'modo inválido: recusa' END,
           @Esp  = CASE @Caso WHEN 1 THEN N'Você não tem permissão%' WHEN 2 THEN N'Período grande demais%'
                              WHEN 3 THEN N'A data inicial é depois%' ELSE N'Modo do livro caixa inválido%' END;
    INSERT @r SELECT @Nome, N'S', CASE WHEN @Msg LIKE @Esp THEN N'S' ELSE @Msg END;
    SET @Caso += 1;
END;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM FIN.Livro_Abertura WHERE OBSERVACAO = N'teste') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
