/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Baixa_Auto_Candidatas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Pares para a baixa automática na conciliação (BA-a, pedido
                da Renata, decisão do Celso de 19/12/2026). Fonte única: a
                prévia da importação, o botão da tela e a gravação usam esta
                função. Linha do extrato PENDENTE da conta, não anterior ao saldo inicial,
                fora de grupo (ID_LINHA_PRINCIPAL), e conta em aberto da
                BANCO.fn_BANCO_Linha_Parcelas (fonte única das contas que uma
                linha pode baixar) com:
                  - tipo em @Tipos (R, P; lista separada por vírgula);
                  - saldo IGUAL ao valor da linha;
                  - MESMA empresa da conta do banco;
                  - vencimento até @Dias dias da data da linha.
                Só o PAR ÚNICO DOS DOIS LADOS: a linha tem uma só conta assim
                e essa conta só serve para essa linha (nunca com duas
                candidatas; a conta é comparada com todas as linhas
                pendentes da conta, e só no fim fica o arquivo
                @IdExtratoArquivo, se vier). Linha que já casa com movimento do sistema
                (BANCO.fn_BANCO_Conciliacao_Candidatos, tolerância
                BANCO_CONCILIA_DIAS_TOLERANCIA) fica fora: a baixa já foi
                feita e só falta conciliar.
                Em linha (inline). Não confere parâmetro nem permissão (quem
                chama confere).
  Changelog:
    v1.0 (19/12/2026) - Criação (BA-a).
  Homologação (LOCAL): ver sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Baixa_Auto_Candidatas]
    (@IdConta INT, @IdExtratoArquivo BIGINT, @Dias INT, @Tipos VARCHAR(20), @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Par AS
    (
        SELECT x.ID_EXTRATO_LINHA, x.ID_EXTRATO_ARQUIVO, x.DT_LANCAMENTO, x.VALOR, x.HISTORICO AS HISTORICO_LINHA, x.DOCUMENTO AS DOCUMENTO_LINHA,
               p.ID_PARCELA, p.ID_LANCAMENTO, p.TIPO, p.ID_EMPRESA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO,
               p.DOCUMENTO, p.HISTORICO, p.ID_PESSOA, p.DIAS
        FROM BANCO.Extrato_Linha x WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = x.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Parcelas(x.ID_EXTRATO_LINHA, ISNULL(@Dias, 5)) p
        WHERE x.ID_CONTA = @IdConta
          AND x.SITUACAO = 'PENDENTE'
          AND x.ID_LINHA_PRINCIPAL IS NULL
          AND (c.DT_SALDO_INICIAL IS NULL OR x.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND p.VALOR_IGUAL = 1 AND p.MESMA_EMPRESA = 1
          AND p.TIPO IN (SELECT LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(UPPER(ISNULL(@Tipos, 'R')), ',') s)
          AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, ISNULL(@Tolerancia, 3)) k
                          WHERE k.ID_EXTRATO_LINHA = x.ID_EXTRATO_LINHA)
    ),
    Cont AS
    (
        SELECT pr.*, COUNT(*) OVER (PARTITION BY pr.ID_EXTRATO_LINHA) AS QTD_LINHA,
                     COUNT(*) OVER (PARTITION BY pr.ID_PARCELA) AS QTD_PARCELA
        FROM Par pr
    )
    SELECT ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, HISTORICO_LINHA, DOCUMENTO_LINHA,
           ID_PARCELA, ID_LANCAMENTO, TIPO, ID_EMPRESA, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, SALDO,
           DOCUMENTO, HISTORICO, ID_PESSOA, DIAS
    FROM Cont
    WHERE QTD_LINHA = 1 AND QTD_PARCELA = 1
      AND (@IdExtratoArquivo IS NULL OR ID_EXTRATO_ARQUIVO = @IdExtratoArquivo);
GO
