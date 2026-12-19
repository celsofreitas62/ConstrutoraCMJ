/*******************************************************************************
  Teste       : P33b1/P33b2 - livro caixa contábil (linhas pela fonte única, resumo,
                saldo anterior/final encadeados, modo REAL = saldo das contas,
                modo INTEGRADOS sem lançamentos sem integração, parâmetros
                "só contábil" e "Caixa contábil", saldo de abertura, ocultar
                estornos, recusas de permissão e de período; P33b2: entregas
                (gravar, recusas, assinatura, desatualizada, rotina de aviso,
                cancelar))
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0 P33b1; v1.1 P33b2; v1.2 P33b3: 8 procedures, 5 ações e 9 parâmetros; e-mail sem destinatário = grupo vazio e nada informado; v1.3 em 19/12/2026: coluna HISTORICO_PADRAO da lista, 6 ações e 19 parâmetros FIN_LIVRO_*, só empresas do livro no REAL, FIN_LIVRO_MIGRADO_ATE vazio no teste e linha da baixa no teste da entrega desatualizada). Roda no SISTEMACMJ_LOCAL com o movimento
                migrado; usa a empresa com mais baixas integradas.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @L TABLE (MODO VARCHAR(10), ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(200), DATA DATE, ORIGEM VARCHAR(15),
                  ID_LANCAMENTO BIGINT, ID_BAIXA BIGINT, ID_TRANSFERENCIA BIGINT, TIPO_LANCAMENTO CHAR(1), DOCUMENTO NVARCHAR(40), PARCELA NVARCHAR(30),
                  PARCEIRO NVARCHAR(200), PLANO NVARCHAR(200), CONTA_CONTABIL_REF VARCHAR(30), CENTRO NVARCHAR(200), HISTORICO NVARCHAR(400), HISTORICO_PADRAO NVARCHAR(80),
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

INSERT @r SELECT N'estrutura: 2 tabelas, 4 funções, 8 procedures, tela FIN_LIVRO_CAIXA com 6 ações, 19 parâmetros, rotina, grupo CONTABILIDADE', N'2|4|8|6|19|1|1',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id IN (OBJECT_ID(N'FIN.Livro_Abertura'), OBJECT_ID(N'FIN.Livro_Entrega'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id IN (OBJECT_ID(N'FIN.fn_FIN_Livro_Linhas'), OBJECT_ID(N'FIN.fn_FIN_Livro_Aberturas'),
                                                                 OBJECT_ID(N'FIN.fn_FIN_Livro_Regras'), OBJECT_ID(N'FIN.fn_FIN_Livro_Assinatura'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE name LIKE N'FIN[_]Livro[_]%' AND SCHEMA_NAME(schema_id) = N'FIN') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_LIVRO_CAIXA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]LIVRO[_]%') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Rotina WHERE CODIGO = 'LIVRO_ENTREGA_CONFERIR') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Grupo_Email WHERE CODIGO = 'CONTABILIDADE') AS NVARCHAR(5));

IF @Emp IS NOT NULL
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
    UPDATE SIS.Parametro SET VALOR = N'INTEGRADOS' WHERE CHAVE = 'FIN_LIVRO_MODO';
    UPDATE SIS.Parametro SET VALOR = N'Caixa contábil' WHERE CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL';
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE IN ('FIN_LIVRO_SO_CENTRO_CONTABIL', 'FIN_LIVRO_INCLUI_SO_CONTABIL');
    UPDATE SIS.Parametro SET VALOR = N'400' WHERE CHAVE = 'FIN_LIVRO_MAX_DIAS';
    UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_LIVRO_MIGRADO_ATE';  -- v1.3: só as regras do SisCMJ (sem as linhas trazidas do Access)
    DELETE FROM FIN.Livro_Abertura;

    -- 1) Modo REAL: o saldo final de cada conta = saldo da conta no sistema (fonte única com o BANCO)
    INSERT INTO @R2 (MODO, NIVEL, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, TIPO_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, SALDO_FINAL, QTD_LINHAS,
                     SALDO_SISTEMA, SALDO_EXTRATO, DT_SALDO_EXTRATO, DIFERENCA_SISTEMA, DT_DE, DT_ATE)
    EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @DtDe = '2026-11-01', @DtAte = '2026-11-30', @Modo = 'REAL';
    INSERT @r SELECT N'REAL, todas as empresas, nov/26: contas (das empresas do livro) com saldo diferente do sistema; linha GERAL', N'0|1',
           CAST((SELECT COUNT(*) FROM @R2 x WHERE x.NIVEL = 'CONTA' AND x.SALDO_SISTEMA IS NOT NULL AND x.DIFERENCA_SISTEMA <> 0
                  AND EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = x.ID_EMPRESA AND e.LIVRO_CONTABIL = 1)) AS NVARCHAR(10)) + N'|'
         + CAST((SELECT COUNT(*) FROM @R2 WHERE NIVEL = 'GERAL') AS NVARCHAR(5));
    INSERT @r SELECT N'REAL: total da empresa = soma das contas; GERAL = soma das empresas', N'0|S',
           CAST((SELECT COUNT(*) FROM @R2 e WHERE e.NIVEL = 'EMPRESA'
                 AND e.SALDO_FINAL <> (SELECT SUM(c.SALDO_FINAL) FROM @R2 c WHERE c.NIVEL = 'CONTA' AND c.ID_EMPRESA = e.ID_EMPRESA)) AS NVARCHAR(5)) + N'|'
         + CASE WHEN (SELECT SALDO_FINAL FROM @R2 WHERE NIVEL = 'GERAL') = (SELECT SUM(SALDO_FINAL) FROM @R2 WHERE NIVEL = 'EMPRESA') THEN N'S' ELSE N'N' END;
    DELETE @R2;

    -- 2) INTEGRADOS: listar e resumo batem; saldos encadeiam de um mês para o outro
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, HISTORICO_PADRAO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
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
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, HISTORICO_PADRAO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'FIN_LIVRO_INCLUI_SO_CONTABIL = N e caixa contábil sem conta: sem "só contábil" e sem transferências', N'0|0',
           CAST((SELECT COUNT(*) FROM @L WHERE INTEGRACAO = 'SO_CONTABIL') AS NVARCHAR(10)) + N'|' + CAST((SELECT COUNT(*) FROM @L WHERE ORIGEM = 'TRANSFERENCIA') AS NVARCHAR(10));
    DELETE @L;
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL';
    UPDATE SIS.Parametro SET VALOR = N'Caixa contábil' WHERE CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL';

    -- 4) Modo pelo parâmetro: REAL traz lançamentos sem integração (se houver) e o MODO certo
    UPDATE SIS.Parametro SET VALOR = N'REAL' WHERE CHAVE = 'FIN_LIVRO_MODO';
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, HISTORICO_PADRAO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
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
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, HISTORICO_PADRAO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
    INSERT @r SELECT N'a abertura aparece como linha ABERTURA (sem entrada nem saída)', N'1|0.00',
           CAST((SELECT COUNT(*) FROM @L WHERE ORIGEM = 'ABERTURA') AS NVARCHAR(5)) + N'|' + CAST((SELECT ENTRADA + SAIDA FROM @L WHERE ORIGEM = 'ABERTURA') AS NVARCHAR(20));
    DELETE @L;
    DELETE FROM FIN.Livro_Abertura;

    -- 6) Ocultar estornos e busca por texto
    INSERT INTO @L (MODO, ID_EMPRESA, EMPRESA, ID_CONTA, CONTA, DATA, ORIGEM, ID_LANCAMENTO, ID_BAIXA, ID_TRANSFERENCIA, TIPO_LANCAMENTO, DOCUMENTO, PARCELA,
                    PARCEIRO, PLANO, CONTA_CONTABIL_REF, CENTRO, HISTORICO, HISTORICO_PADRAO, OUTRA_CONTA, ENTRADA, SAIDA, VALOR, SALDO_CONTA, SALDO_EMPRESA, ESTORNADO, CONTA_SALDO, INTEGRACAO)
    EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = @Geral, @DtDe = '2026-01-01', @DtAte = '2026-11-30', @OcultarEstornados = 1, @Texto = N'a';
    INSERT @r SELECT N'ocultar estornados (todas as empresas, 2026): nenhuma linha de estorno', N'0', CAST((SELECT COUNT(*) FROM @L WHERE ESTORNADO = 1) AS NVARCHAR(10));
    DELETE @L;

    ROLLBACK;
END
ELSE
    INSERT @r VALUES (N'sem baixas integradas em out/26: o resto passa direto', N'S', N'S');

-- 8) P33b2: entregas (transação própria)
DECLARE @G TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, QTD_LINHAS INT, SALDO_FINAL DECIMAL(18,2));
DECLARE @C TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400));
DECLARE @E TABLE (ID_LIVRO_ENTREGA INT, ID_EMPRESA INT, EMPRESA NVARCHAR(120), DT_DE DATE, DT_ATE DATE, MODO VARCHAR(10), QTD_LINHAS INT,
                  ENTRADAS DECIMAL(18,2), SAIDAS DECIMAL(18,2), SALDO_FINAL DECIMAL(18,2), FORMA VARCHAR(10), DESTINATARIO NVARCHAR(200),
                  EMAIL_DESTINO NVARCHAR(400), DT_HORA_ENTREGA DATETIME2(0), ENVIADO_POR NVARCHAR(100), ID_ANEXO BIGINT, NOME_ARQUIVO NVARCHAR(260),
                  ID_EMAIL BIGINT, SITUACAO_EMAIL VARCHAR(12), OBSERVACAO NVARCHAR(400), SITUACAO VARCHAR(10), MOTIVO_CANCELAMENTO NVARCHAR(400),
                  DT_CANCELAMENTO DATETIME2(0), USUARIO_CANCELAMENTO NVARCHAR(100), DESATUALIZADA BIT, QTD_LINHAS_ATUAL INT, SALDO_FINAL_ATUAL DECIMAL(18,2),
                  DT_AVISO_DESATUALIZADA DATETIME2(0));
DECLARE @IdEnt INT, @IdLanc BIGINT, @Emails INT, @A1 VARBINARY(32), @A2 VARBINARY(32);
IF @Emp IS NOT NULL
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
    UPDATE SIS.Parametro SET VALOR = N'INTEGRADOS' WHERE CHAVE = 'FIN_LIVRO_MODO';
    UPDATE SIS.Parametro SET VALOR = N'SISTEMA_AVISO' WHERE CHAVE = 'FIN_LIVRO_AVISO_GRUPO';
    UPDATE SIS.Parametro SET VALOR = N'400' WHERE CHAVE = 'FIN_LIVRO_MAX_DIAS';
    UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_LIVRO_MIGRADO_ATE';  -- v1.3

    SELECT @A1 = ASSINATURA FROM FIN.fn_FIN_Livro_Assinatura(@Emp, @De, @Ate, 'INTEGRADOS', N'Caixa contábil', 1, 1);
    SELECT @A2 = ASSINATURA FROM FIN.fn_FIN_Livro_Assinatura(@Emp, @De, @Ate, 'INTEGRADOS', N'Caixa contábil', 1, 1);
    INSERT @r SELECT N'assinatura: 32 bytes e sempre a mesma para os mesmos dados', N'32|S',
           CAST(DATALENGTH(@A1) AS NVARCHAR(5)) + N'|' + CASE WHEN @A1 = @A2 THEN N'S' ELSE N'N' END;

    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'EMAIL', @EmailDestino = N'';
    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'EMAIL', @EmailDestino = N'contador@exemplo.com.br; errado@';
    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'MANUAL';
    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'MANUAL', @Destinatario = N'x', @DtHoraEntrega = '2099-01-01';
    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = -1, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'MANUAL', @Destinatario = N'x';
    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'PAPEL', @Destinatario = N'x';
    INSERT @r SELECT N'entrega recusada: e-mail vazio, e-mail inválido, sem quem recebeu, futuro, sem permissão, forma errada', N'0|S|S|S|S|S|S',
           CAST(SUM(CAST(SUCESSO AS INT)) AS NVARCHAR(5))
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM LIKE N'Sem destinatário%') THEN N'S' ELSE N'N' END
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM = N'E-mail inválido: errado@.') THEN N'S' ELSE N'N' END
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM LIKE N'Informe quem recebeu%') THEN N'S' ELSE N'N' END
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM LIKE N'%não pode ser no futuro%') THEN N'S' ELSE N'N' END
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM LIKE N'Você não tem permissão%') THEN N'S' ELSE N'N' END
         + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @G WHERE MENSAGEM LIKE N'Forma de entrega inválida%') THEN N'S' ELSE N'N' END
    FROM @G;
    DELETE @G;

    INSERT @G EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Forma = 'MANUAL',
         @Destinatario = N'Escritório do contador (teste)', @EmailDestino = N'contador@exemplo.com.br', @Observacao = N'teste';
    SELECT @IdEnt = ID FROM @G;
    INSERT @r SELECT N'entrega manual gravada com a assinatura e os totais de agora', N'1|S|S',
           CAST((SELECT CAST(SUCESSO AS INT) FROM @G) AS NVARCHAR(1)) + N'|'
         + CASE WHEN (SELECT ASSINATURA FROM FIN.Livro_Entrega WHERE ID_LIVRO_ENTREGA = @IdEnt) = @A1 THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN EXISTS (SELECT 1 FROM FIN.Livro_Entrega e CROSS APPLY FIN.fn_FIN_Livro_Assinatura(@Emp, @De, @Ate, 'INTEGRADOS', N'Caixa contábil', 1, 1) a
                             WHERE e.ID_LIVRO_ENTREGA = @IdEnt AND e.QTD_LINHAS = a.QTD_LINHAS AND e.SALDO_FINAL = a.SALDO_FINAL AND e.MODO = 'INTEGRADOS'
                               AND e.ENVIADO_POR <> N'' AND e.SITUACAO = 'ENTREGUE') THEN N'S' ELSE N'N' END;
    DELETE @G;

    INSERT @E EXEC FIN.FIN_Livro_Entrega_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp;
    INSERT @r SELECT N'lista: a entrega aparece em dia (não desatualizada)', N'1|0', CAST((SELECT COUNT(*) FROM @E WHERE ID_LIVRO_ENTREGA = @IdEnt) AS NVARCHAR(5)) + N'|'
         + CAST((SELECT CAST(DESATUALIZADA AS INT) FROM @E WHERE ID_LIVRO_ENTREGA = @IdEnt) AS NVARCHAR(1));
    DELETE @E;

    -- muda o histórico de um lançamento do período: a entrega fica desatualizada
    SELECT TOP 1 @IdLanc = f.ID_LANCAMENTO FROM FIN.fn_FIN_Livro_Linhas(@Emp, @Ate, 'INTEGRADOS', N'Caixa contábil', 1, 1) f
    WHERE f.DATA BETWEEN @De AND @Ate AND f.ID_LANCAMENTO IS NOT NULL AND f.ORIGEM = 'BAIXA' ORDER BY f.ID_BAIXA;  -- v1.3: só linha da baixa (a contrapartida tem texto próprio)
    UPDATE FIN.Lancamento SET HISTORICO = LEFT(ISNULL(HISTORICO, N'') + N' (alterado no teste)', 200) WHERE ID_LANCAMENTO = @IdLanc;
    INSERT @E EXEC FIN.FIN_Livro_Entrega_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp;
    INSERT @r SELECT N'lançamento alterado depois da entrega: lista mostra DESATUALIZADA', N'1', CAST((SELECT CAST(DESATUALIZADA AS INT) FROM @E WHERE ID_LIVRO_ENTREGA = @IdEnt) AS NVARCHAR(1));
    DELETE @E;

    SET @Emails = (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'LIVRO_ENTREGA_AVISO');
    EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 1;
    INSERT @r SELECT N'rotina em teste: manda o aviso e não marca a entrega', N'1|0',
           CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'LIVRO_ENTREGA_AVISO') - @Emails AS NVARCHAR(5)) + N'|'
         + CAST((SELECT COUNT(*) FROM FIN.Livro_Entrega WHERE ID_LIVRO_ENTREGA = @IdEnt AND DT_AVISO_DESATUALIZADA IS NOT NULL) AS NVARCHAR(5));
    EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 0;
    EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 0;
    INSERT @r SELECT N'rotina de verdade: marca a entrega e avisa uma vez só (2 rodadas)', N'2|1',
           CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'LIVRO_ENTREGA_AVISO') - @Emails AS NVARCHAR(5)) + N'|'
         + CAST((SELECT COUNT(*) FROM FIN.Livro_Entrega WHERE ID_LIVRO_ENTREGA = @IdEnt AND DT_AVISO_DESATUALIZADA IS NOT NULL) AS NVARCHAR(5));

    -- cancelar
    INSERT @C EXEC FIN.FIN_Livro_Entrega_Cancelar @IdUsuario = @Geral, @IdEntrega = @IdEnt, @Motivo = N'';
    INSERT @C EXEC FIN.FIN_Livro_Entrega_Cancelar @IdUsuario = @Geral, @IdEntrega = @IdEnt, @Motivo = N'registro de teste';
    INSERT @C EXEC FIN.FIN_Livro_Entrega_Cancelar @IdUsuario = @Geral, @IdEntrega = @IdEnt, @Motivo = N'de novo';
    INSERT @r SELECT N'cancelar: sem motivo recusa; com motivo cancela; de novo recusa', N'0|1|0',
           STRING_AGG(CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)), N'|') FROM @C;
    INSERT @E EXEC FIN.FIN_Livro_Entrega_Listar @IdUsuario = @Geral;
    INSERT @r SELECT N'lista: cancelada com motivo e nunca desatualizada', N'CANCELADA|registro de teste|0',
           (SELECT SITUACAO + N'|' + MOTIVO_CANCELAMENTO + N'|' + CAST(CAST(DESATUALIZADA AS INT) AS NVARCHAR(1)) FROM @E WHERE ID_LIVRO_ENTREGA = @IdEnt);
    ROLLBACK;
END;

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

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|0', CAST((SELECT COUNT(*) FROM FIN.Livro_Abertura WHERE OBSERVACAO = N'teste') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Livro_Entrega WHERE OBSERVACAO = N'teste') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
