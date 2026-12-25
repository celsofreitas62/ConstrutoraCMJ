/*******************************************************************************
  Pacote      : V36v - nota da versao 3.6 e registro da versao do banco; banco 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 25/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p40a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : reabrir o rodar.cmd (programa 3.6) e rodar os testes das telas.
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Versao_Nota.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Versao_Nota] (notas de cada versão)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/11/2026
  Descrição   : GERADO por sql/ferramentas/montar_notas.py a partir de
                docs/NOTAS_DA_VERSAO.md (fonte única). NÃO EDITAR À MÃO:
                corrigir o .md e gerar de novo.
                Sincroniza a tabela com o .md (as notas são do sistema, não da
                CMJ): inclui o que falta, acerta o texto do que mudou e tira o
                item que saiu do .md. Idempotente.
                Versões no arquivo: 3.6, 3.5, 3.4, 3.3, 3.2, 3.1, 3.0, 2.9, 2.8, 2.7, 2.6, 2.5, 2.4, 2.3, 2.2, 2.1, 2.0, 1.9, 1.8.
  Changelog:
    v1.0 (23/11/2026) - Criação (etapa 04c, P22).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaNota;
SELECT v.VERSAO, SIS.fn_SIS_Versao_Numero(v.VERSAO) AS VERSAO_NUMERO, v.DT_VERSAO, v.ORDEM, v.TIPO, v.PUBLICO, v.TEXTO, v.TEXTO_HTML
INTO #CargaNota
FROM (VALUES
       (CAST('3.6' AS VARCHAR(20)), CAST('2026-12-25' AS DATE), CAST(1 AS SMALLINT), CAST('NOVO' AS VARCHAR(10)), CAST('TODOS' AS VARCHAR(10)),
         CAST(N'boleto do Sicredi pelo SisCMJ (Cobrança › Boletos, COB-0001): emitir com prévia, imprimir ou baixar em PDF com código de barras e QR Code PIX, cancelar, enviar por e-mail a um ou a vários clientes e acompanhar cada boleto pela linha do tempo. O registro no banco começa quando o convênio da empresa for ligado; até lá, os boletos continuam sendo feitos no site do Sicredi.' AS NVARCHAR(2000)), CAST(N'<b>boleto do Sicredi pelo SisCMJ</b> (Cobrança › Boletos, COB-0001): emitir com prévia, imprimir ou baixar em PDF com código de barras e QR Code PIX, cancelar, enviar por e-mail a um ou a vários clientes e acompanhar cada boleto pela linha do tempo. O registro no banco começa quando o convênio da empresa for ligado; até lá, os boletos continuam sendo feitos no site do Sicredi.' AS NVARCHAR(4000)))
      ,('3.6', '2026-12-25', 2, 'NOVO', 'TODOS',
         N'boletos pagos com baixa automática no contas a receber, na data do crédito. O que não fecha com a parcela fica pendente para conferir.',
         N'<b>boletos pagos</b> com baixa automática no contas a receber, na data do crédito. O que não fecha com a parcela fica pendente para conferir.')
      ,('3.6', '2026-12-25', 3, 'NOVO', 'TODOS',
         N'segunda via do boleto vencido, com a multa e os juros até o dia escolhido, no PDF e no e-mail.',
         N'<b>segunda via do boleto vencido</b>, com a multa e os juros até o dia escolhido, no PDF e no e-mail.')
      ,('3.6', '2026-12-25', 4, 'NOVO', 'TODOS',
         N'tela Cobrança › Convênios (COB-0002) e, na ficha do lançamento, a marca Boleto do site: a parcela que já tem boleto feito no site do Sicredi não recebe outro.',
         N'tela <b>Cobrança › Convênios</b> (COB-0002) e, na ficha do lançamento, a marca <b>Boleto do site</b>: a parcela que já tem boleto feito no site do Sicredi não recebe outro.')
      ,('3.6', '2026-12-25', 5, 'NOVO', 'TODOS',
         N'recibo de recebimento em PDF, na baixa e na aba Baixas do lançamento, para imprimir, baixar ou enviar por e-mail. Preencha a cidade e o endereço na ficha da empresa, para saírem no recibo.',
         N'<b>recibo de recebimento</b> em PDF, na baixa e na aba Baixas do lançamento, para imprimir, baixar ou enviar por e-mail. Preencha a cidade e o endereço na ficha da empresa, para saírem no recibo.')
      ,('3.6', '2026-12-25', 6, 'NOVO', 'TODOS',
         N'tela Financeiro › Fechamento contábil (FIN-0016): o que falta no mês em cada empresa, fechar e reabrir o mês e baixar o pacote de arquivos para a contabilidade.',
         N'tela <b>Financeiro › Fechamento contábil</b> (FIN-0016): o que falta no mês em cada empresa, fechar e reabrir o mês e baixar o pacote de arquivos para a contabilidade.')
      ,('3.6', '2026-12-25', 7, 'NOVO', 'TODOS',
         N'tela Financeiro › Conferência diária (FIN-0017): toda manhã o sistema procura possíveis erros nos lançamentos e avisa por e-mail só os casos novos. Ele não corrige nada sozinho. O primeiro e-mail traz também casos antigos, vindos do Access.',
         N'tela <b>Financeiro › Conferência diária</b> (FIN-0017): toda manhã o sistema procura possíveis erros nos lançamentos e avisa por e-mail só os casos novos. Ele não corrige nada sozinho. O primeiro e-mail traz também casos antigos, vindos do Access.')
      ,('3.6', '2026-12-25', 8, 'NOVO', 'TODOS',
         N'cliente que paga mais que a parcela: a sobra vira crédito dele, para usar em outra parcela na mesma empresa. Os créditos ficam na tela Financeiro › Créditos de clientes (FIN-0018).',
         N'<b>cliente que paga mais que a parcela</b>: a sobra vira crédito dele, para usar em outra parcela na mesma empresa. Os créditos ficam na tela <b>Financeiro › Créditos de clientes</b> (FIN-0018).')
      ,('3.6', '2026-12-25', 9, 'NOVO', 'TODOS',
         N'renegociar parcelas em atraso (botão Renegociar, só para administradores): junta parcelas da mesma compra em novas parcelas, com a multa e os juros, com prévia, desfazer e demonstrativo em PDF para assinar.',
         N'<b>renegociar parcelas em atraso</b> (botão <b>Renegociar</b>, só para administradores): junta parcelas da mesma compra em novas parcelas, com a multa e os juros, com prévia, desfazer e demonstrativo em PDF para assinar.')
      ,('3.6', '2026-12-25', 10, 'NOVO', 'TODOS',
         N'dados de reajuste na venda nova: o botão Dados de reajuste, na aba Parcelas, informa o índice e a data-base. A tela do reajuste mostra as vendas que ainda estão sem esses dados.',
         N'<b>dados de reajuste na venda nova</b>: o botão <b>Dados de reajuste</b>, na aba Parcelas, informa o índice e a data-base. A tela do reajuste mostra as vendas que ainda estão sem esses dados.')
      ,('3.6', '2026-12-25', 11, 'NOVO', 'TODOS',
         N'tela Financeiro › Arquivo morto (FIN-0010): consulta dos lançamentos antigos do Access, com filtros, PDF, Excel e e-mail, e Retornar ao movimento para os administradores.',
         N'tela <b>Financeiro › Arquivo morto</b> (FIN-0010): consulta dos lançamentos antigos do Access, com filtros, PDF, Excel e e-mail, e <b>Retornar ao movimento</b> para os administradores.')
      ,('3.6', '2026-12-25', 12, 'NOVO', 'TODOS',
         N'Corrigir saldo inicial na ficha da conta bancária, mesmo com movimento, com prévia e motivo.',
         N'<b>Corrigir saldo inicial</b> na ficha da conta bancária, mesmo com movimento, com prévia e motivo.')
      ,('3.6', '2026-12-25', 13, 'NOVO', 'TODOS',
         N'cheque em trânsito (Bancos › Extrato e saldos): o cheque emitido antes do saldo inicial e ainda não descontado passa a contar no saldo e entra na conciliação, sem mudar a data dele.',
         N'<b>cheque em trânsito</b> (Bancos › Extrato e saldos): o cheque emitido antes do saldo inicial e ainda não descontado passa a contar no saldo e entra na conciliação, sem mudar a data dele.')
      ,('3.6', '2026-12-25', 14, 'NOVO', 'TODOS',
         N'Corrigir parceiro em lançamento já baixado, sem precisar estornar (só para administradores, com motivo).',
         N'<b>Corrigir parceiro</b> em lançamento já baixado, sem precisar estornar (só para administradores, com motivo).')
      ,('3.6', '2026-12-25', 15, 'NOVO', 'TODOS',
         N'documentos: aviso de conta sem nota fiscal e de anexo que vai vencer, no quadro Documentos da tela inicial e por e-mail. No plano de contas, a marca Dispensa nota fiscal tira o aviso das contas que não têm nota.',
         N'<b>documentos</b>: aviso de conta sem nota fiscal e de anexo que vai vencer, no quadro Documentos da tela inicial e por e-mail. No plano de contas, a marca <b>Dispensa nota fiscal</b> tira o aviso das contas que não têm nota.')
      ,('3.6', '2026-12-25', 16, 'NOVO', 'TODOS',
         N'na conciliação, o sistema sugere os recebimentos que somam a linha do extrato. Nada é conciliado sem o seu clique.',
         N'na conciliação, o sistema sugere os <b>recebimentos que somam a linha do extrato</b>. Nada é conciliado sem o seu clique.')
      ,('3.6', '2026-12-25', 17, 'NOVO', 'TODOS',
         N'número em cada parâmetro. O número aparece nas telas, na ajuda e nos e-mails internos, e a tela Parâmetros de uso procura por ele.',
         N'<b>número em cada parâmetro</b>. O número aparece nas telas, na ajuda e nos e-mails internos, e a tela Parâmetros de uso procura por ele.')
      ,('3.6', '2026-12-25', 18, 'NOVO', 'TODOS',
         N'tela Sistema › E-mails › Grupos de e-mail (SIS-0012), para os administradores: quem recebe cada aviso do sistema.',
         N'tela <b>Sistema › E-mails › Grupos de e-mail</b> (SIS-0012), para os administradores: quem recebe cada aviso do sistema.')
      ,('3.6', '2026-12-25', 19, 'NOVO', 'GERAL',
         N'tela Sistema › Configuração › Rotinas automáticas (SIS-0005): ligar, desligar, mudar o horário, executar agora e ver o histórico das execuções.',
         N'tela <b>Sistema › Configuração › Rotinas automáticas</b> (SIS-0005): ligar, desligar, mudar o horário, executar agora e ver o histórico das execuções.')
      ,('3.6', '2026-12-25', 20, 'MELHORIA', 'TODOS',
         N'no resgate de aplicação (FIN-0015), digite o valor creditado no extrato: o sistema calcula o principal, e o crédito bate com a linha do banco.',
         N'no <b>resgate de aplicação</b> (FIN-0015), digite o valor creditado no extrato: o sistema calcula o principal, e o crédito bate com a linha do banco.')
      ,('3.6', '2026-12-25', 21, 'MELHORIA', 'TODOS',
         N'os e-mails a clientes e a terceiros levam no fim os contatos da empresa (ficha da empresa, aba Rodapé dos e-mails).',
         N'os e-mails a clientes e a terceiros levam no fim os <b>contatos da empresa</b> (ficha da empresa, aba Rodapé dos e-mails).')
      ,('3.6', '2026-12-25', 22, 'MELHORIA', 'TODOS',
         N'se outra pessoa alterou a mesma ficha enquanto você editava, o sistema avisa antes de gravar por cima.',
         N'se outra pessoa alterou a mesma ficha enquanto você editava, o sistema avisa antes de gravar por cima.')
      ,('3.6', '2026-12-25', 23, 'MELHORIA', 'TODOS',
         N'avisos de baixa ou transferência repetida e de data anterior ao saldo inicial da conta.',
         N'avisos de baixa ou transferência <b>repetida</b> e de data <b>anterior ao saldo inicial</b> da conta.')
      ,('3.6', '2026-12-25', 24, 'MELHORIA', 'TODOS',
         N'vencimento em dia sem banco, pago até o próximo dia útil, não cobra mais multa nem juros.',
         N'vencimento em <b>dia sem banco</b>, pago até o próximo dia útil, não cobra mais multa nem juros.')
      ,('3.6', '2026-12-25', 25, 'MELHORIA', 'TODOS',
         N'intervalo Semestral ao gerar parcelas; o lançamento de uma ocorrência mensal pode ser alterado e cancelado na ficha; o livro caixa abre mais rápido.',
         N'intervalo <b>Semestral</b> ao gerar parcelas; o lançamento de uma ocorrência mensal pode ser alterado e cancelado na ficha; o livro caixa abre mais rápido.')
      ,('3.6', '2026-12-25', 26, 'CORRECAO', 'TODOS',
         N'estornar uma baixa ou transferência anterior ao saldo inicial da conta mudava o saldo de hoje; agora não muda mais.',
         N'<b>estornar</b> uma baixa ou transferência anterior ao saldo inicial da conta mudava o saldo de hoje; agora não muda mais.')
      ,('3.6', '2026-12-25', 27, 'CORRECAO', 'TODOS',
         N'os parceiros que vieram do Access estavam sem o tipo; agora aparecem como cliente, fornecedor ou funcionário, conforme a marca que já tinham.',
         N'os <b>parceiros que vieram do Access</b> estavam sem o tipo; agora aparecem como cliente, fornecedor ou funcionário, conforme a marca que já tinham.')
      ,('3.6', '2026-12-25', 28, 'CORRECAO', 'TODOS',
         N'o botão Imprimir do menu Saídas não abria a impressão.',
         N'o botão <b>Imprimir</b> do menu Saídas não abria a impressão.')
      ,('3.6', '2026-12-25', 29, 'CORRECAO', 'TODOS',
         N'o botão ? não abria a ajuda em cinco telas do Financeiro (FIN-0011 a FIN-0015).',
         N'o botão <b>?</b> não abria a ajuda em cinco telas do Financeiro (FIN-0011 a FIN-0015).')
      ,('3.5', '2026-12-19', 1, 'NOVO', 'TODOS',
         N'em Bancos › Conciliação, a baixa automática: depois de importar o extrato (OFX), o sistema mostra os recebimentos que têm uma única conta a receber em aberto com o mesmo valor, da mesma empresa e com vencimento próximo. Você confere a lista e clica em Baixar as marcadas. Nada é baixado sem a sua confirmação. Também há o botão Baixa automática e a aba Baixas automáticas, com Estornar a baixa automática se a conta não era aquela.',
         N'em <b>Bancos › Conciliação</b>, a <b>baixa automática</b>: depois de importar o extrato (OFX), o sistema mostra os recebimentos que têm <b>uma única conta a receber</b> em aberto com o mesmo valor, da mesma empresa e com vencimento próximo. Você confere a lista e clica em <b>Baixar as marcadas</b>. Nada é baixado sem a sua confirmação. Também há o botão <b>Baixa automática</b> e a aba <b>Baixas automáticas</b>, com <b>Estornar a baixa automática</b> se a conta não era aquela.')
      ,('3.5', '2026-12-19', 2, 'NOVO', 'TODOS',
         N'na linha do extrato, Baixar conta a pagar / a receber: baixa a conta que já está no sistema, em aberto, na data e na conta do extrato, e concilia.',
         N'na linha do extrato, <b>Baixar conta a pagar / a receber</b>: baixa a conta que já está no sistema, em aberto, na data e na conta do extrato, e concilia.')
      ,('3.5', '2026-12-19', 3, 'NOVO', 'TODOS',
         N'na linha do extrato, Transferência: para resgate e aplicação financeira e transferência entre contas do grupo (não entra como receita nem despesa). A regra de classificação pode ser do tipo transferência.',
         N'na linha do extrato, <b>Transferência</b>: para resgate e aplicação financeira e transferência entre contas do grupo (não entra como receita nem despesa). A regra de classificação pode ser do tipo transferência.')
      ,('3.5', '2026-12-19', 4, 'NOVO', 'TODOS',
         N'Juntar com outras linhas: várias linhas do extrato conciliadas com um movimento só do sistema.',
         N'<b>Juntar com outras linhas</b>: várias linhas do extrato conciliadas com um movimento só do sistema.')
      ,('3.5', '2026-12-19', 5, 'MELHORIA', 'TODOS',
         N'a baixa de várias contas de uma vez sai com uma saída no banco para cada conta, como o banco mostra no extrato (o cheque continua com uma saída só).',
         N'a baixa de várias contas de uma vez sai com <b>uma saída no banco para cada conta</b>, como o banco mostra no extrato (o cheque continua com uma saída só).')
      ,('3.5', '2026-12-19', 6, 'MELHORIA', 'TODOS',
         N'na importação do OFX, quando a aplicação tem o mesmo número da conta corrente, o extrato vai para a conta corrente.',
         N'na importação do OFX, quando a aplicação tem o mesmo número da conta corrente, o extrato vai para a <b>conta corrente</b>.')
      ,('3.5', '2026-12-19', 7, 'NOVO', 'TODOS',
         N'tela Financeiro › Receitas recebidas (FIN-0014): as receitas recebidas no mês por empresa e cliente, para mandar ao contador, com Excel (inclusive um arquivo por empresa).',
         N'tela <b>Financeiro › Receitas recebidas</b> (FIN-0014): as receitas recebidas no mês por empresa e cliente, para mandar ao contador, com Excel (inclusive um arquivo por empresa).')
      ,('3.5', '2026-12-19', 8, 'NOVO', 'TODOS',
         N'tela Financeiro › Aplicações financeiras (FIN-0015): o resgate numa gravação só (rendimento, IR retido e transferência para a corrente) e o demonstrativo do trimestre para o IR e a CSLL.',
         N'tela <b>Financeiro › Aplicações financeiras</b> (FIN-0015): o resgate numa gravação só (rendimento, IR retido e transferência para a corrente) e o demonstrativo do trimestre para o IR e a CSLL.')
      ,('3.5', '2026-12-19', 9, 'MELHORIA', 'TODOS',
         N'no livro caixa contábil, a entrada automática de contrapartida ("Pagamento pelo banco") só entra quando o pagamento foi pela conta padrão da empresa do lançamento.',
         N'no <b>livro caixa contábil</b>, a entrada automática de contrapartida ("Pagamento pelo banco") só entra quando o pagamento foi pela <b>conta padrão da empresa</b> do lançamento.')
      ,('3.5', '2026-12-19', 10, 'MELHORIA', 'TODOS',
         N'a dica dos campos obrigatórios não começa mais com "Obrigatório." quando o campo já está preenchido.',
         N'a dica dos campos obrigatórios não começa mais com "Obrigatório." quando o campo já está preenchido.')
      ,('3.5', '2026-12-19', 11, 'NOVO', 'TODOS',
         N'resumo diário por e-mail às 07:30 para o administrador geral e a administradora: erros, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.',
         N'<b>resumo diário por e-mail</b> às 07:30 para o administrador geral e a administradora: erros, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.')
      ,('3.5', '2026-12-19', 12, 'CORRECAO', 'TODOS',
         N'as rotinas automáticas limpeza da lixeira, geração das ocorrências mensais e conferência das entregas do livro caixa não rodavam; agora rodam todo dia.',
         N'as rotinas automáticas <b>limpeza da lixeira</b>, <b>geração das ocorrências mensais</b> e <b>conferência das entregas do livro caixa</b> não rodavam; agora rodam todo dia.')
      ,('3.4', '2026-12-15', 1, 'NOVO', 'TODOS',
         N'na tela Financeiro › Custo por empresa/obra, a aba Receitas e despesas (por plano): receitas, despesas e saldo de cada conta do plano, com o Anterior, o No período e o Total. As permutas aparecem à parte e ficam fora do total, como no Access.',
         N'na tela <b>Financeiro › Custo por empresa/obra</b>, a aba <b>Receitas e despesas (por plano)</b>: receitas, despesas e saldo de cada conta do plano, com o <b>Anterior</b>, o <b>No período</b> e o <b>Total</b>. As <b>permutas</b> aparecem à parte e ficam fora do total, como no Access.')
      ,('3.4', '2026-12-15', 2, 'NOVO', 'TODOS',
         N'tela Financeiro › Notas fiscais recebidas (FIN-0012): a relação das notas fiscais da obra ou da empresa no período, com imprimir, PDF, Excel e e-mail.',
         N'tela <b>Financeiro › Notas fiscais recebidas</b> (FIN-0012): a relação das notas fiscais da obra ou da empresa no período, com imprimir, PDF, Excel e e-mail.')
      ,('3.4', '2026-12-15', 3, 'NOVO', 'TODOS',
         N'na ficha da conta a receber, o botão Valor atualizado (FIN-0013): simula quanto vale hoje uma parcela vencida, corrigida pelo índice, com multa e juros. É só um cálculo: não muda nada no lançamento.',
         N'na ficha da conta a receber, o botão <b>Valor atualizado</b> (FIN-0013): simula quanto vale hoje uma parcela vencida, corrigida pelo índice, com multa e juros. É só um cálculo: não muda nada no lançamento.')
      ,('3.4', '2026-12-15', 4, 'MELHORIA', 'TODOS',
         N'as listas de contas a pagar e a receber e a movimentação do parceiro não mostram mais os lançamentos só contábil (que não entram no extrato do cliente). Para vê-los, use o filtro Só contábil. Eles continuam no livro caixa contábil.',
         N'as listas de <b>contas a pagar e a receber</b> e a <b>movimentação do parceiro</b> não mostram mais os lançamentos <b>só contábil</b> (que não entram no extrato do cliente). Para vê-los, use o filtro <b>Só contábil</b>. Eles continuam no livro caixa contábil.')
      ,('3.4', '2026-12-15', 5, 'MELHORIA', 'TODOS',
         N'o livro caixa contábil mostra as colunas Data, Documento, Complemento, Parceiro, Entrada, Saída e Saldo; a conta, o plano e o centro de custo ficam em letra menor embaixo do complemento.',
         N'o <b>livro caixa contábil</b> mostra as colunas <b>Data, Documento, Complemento, Parceiro, Entrada, Saída e Saldo</b>; a conta, o plano e o centro de custo ficam em letra menor embaixo do complemento.')
      ,('3.4', '2026-12-15', 6, 'CORRECAO', 'TODOS',
         N'no reajuste das parcelas de venda, a parcela que tem só um crédito abatido (sem pagamento em dinheiro) passa a ser reajustada: o valor do contrato é corrigido e o crédito continua abatendo.',
         N'no <b>reajuste das parcelas de venda</b>, a parcela que tem só um <b>crédito abatido</b> (sem pagamento em dinheiro) passa a ser reajustada: o valor do contrato é corrigido e o crédito continua abatendo.')
      ,('3.4', '2026-12-15', 7, 'MELHORIA', 'TODOS',
         N'nas telas de primeiro acesso e de troca de senha, as explicações ficam fixas abaixo dos campos (não cobrem mais o campo de cima), a lista das regras da senha é conferida enquanto se digita e há a opção Mostrar as senhas digitadas.',
         N'nas telas de <b>primeiro acesso</b> e de <b>troca de senha</b>, as explicações ficam fixas abaixo dos campos (não cobrem mais o campo de cima), a lista das <b>regras da senha</b> é conferida enquanto se digita e há a opção <b>Mostrar as senhas digitadas</b>.')
      ,('3.3', '2026-12-13', 1, 'NOVO', 'TODOS',
         N'tela Financeiro › Custo por empresa/obra (FIN-0011), o relatório "Custo empresa fornec." do Access: despesas pagas da obra ou da empresa no período, com o Anterior, o No período e o Total; visão analítica (cada pagamento, com o acumulado) e sintética (por conta do plano). Até a virada os valores são os mesmos do Access.',
         N'tela <b>Financeiro › Custo por empresa/obra</b> (FIN-0011), o relatório "Custo empresa fornec." do Access: despesas pagas da obra ou da empresa no período, com o <b>Anterior</b>, o <b>No período</b> e o <b>Total</b>; visão <b>analítica</b> (cada pagamento, com o acumulado) e <b>sintética</b> (por conta do plano). Até a virada os valores são os mesmos do Access.')
      ,('3.3', '2026-12-13', 2, 'NOVO', 'TODOS',
         N'menu Saídas em todas as listas e relatórios: Imprimir, Baixar PDF, Baixar Excel e Enviar por e-mail (escolhendo os destinatários: usuários, grupos de e-mail ou os contatos do parceiro, ou digitando o endereço). Sai o que está na tela, com os filtros usados.',
         N'menu <b>Saídas</b> em todas as listas e relatórios: <b>Imprimir</b>, <b>Baixar PDF</b>, <b>Baixar Excel</b> e <b>Enviar por e-mail</b> (escolhendo os destinatários: usuários, grupos de e-mail ou os contatos do parceiro, ou digitando o endereço). Sai o que está na tela, com os filtros usados.')
      ,('3.3', '2026-12-13', 3, 'MELHORIA', 'TODOS',
         N'o Excel agora é uma planilha de verdade (.xlsx): números e datas que dão para somar e filtrar, total e uma aba com os filtros usados (antes era um arquivo .csv).',
         N'o Excel agora é uma <b>planilha de verdade</b> (.xlsx): números e datas que dão para somar e filtrar, total e uma aba com os filtros usados (antes era um arquivo .csv).')
      ,('3.3', '2026-12-13', 4, 'MELHORIA', 'TODOS',
         N'toda impressão, PDF, Excel e e-mail tirado pelo menu Saídas fica registrado (quem tirou, de qual tela, quantas linhas e para quem foi). As ações Imprimir e Enviar podem ser dadas ou tiradas por tela, em Perfis e Usuários.',
         N'toda impressão, PDF, Excel e e-mail tirado pelo menu Saídas fica <b>registrado</b> (quem tirou, de qual tela, quantas linhas e para quem foi). As ações <b>Imprimir</b> e <b>Enviar</b> podem ser dadas ou tiradas por tela, em Perfis e Usuários.')
      ,('3.2', '2026-12-12', 1, 'NOVO', 'TODOS',
         N'na ficha da conta a pagar e a receber, o campo Contabilidade: Integra (vai para a contabilidade e para o livro caixa), Só contábil ou Não integra (por exemplo, pagamento sem nota fiscal).',
         N'na ficha da conta a pagar e a receber, o campo <b>Contabilidade</b>: <b>Integra</b> (vai para a contabilidade e para o livro caixa), <b>Só contábil</b> ou <b>Não integra</b> (por exemplo, pagamento sem nota fiscal).')
      ,('3.2', '2026-12-12', 2, 'NOVO', 'TODOS',
         N'na aba Parcelas, o vencimento que cai em sábado, domingo ou feriado bancário ganha um aviso ("Cai em sábado. Usar 14/12") e o botão Ajustar todas, pela regra da empresa (próximo dia útil ou dia útil anterior).',
         N'na aba Parcelas, o vencimento que cai em <b>sábado, domingo ou feriado bancário</b> ganha um aviso ("Cai em sábado. Usar 14/12") e o botão <b>Ajustar todas</b>, pela regra da empresa (próximo dia útil ou dia útil anterior).')
      ,('3.2', '2026-12-12', 3, 'MELHORIA', 'TODOS',
         N'o livro caixa contábil começa com o saldo de 31/10/2026 de cada empresa (o mesmo do Access e do contador) e, de novembro até a virada, mostra as mesmas linhas do Access, inclusive a contrapartida dos pagamentos feitos pelo banco. Depois da virada, as linhas vêm do SisCMJ e a contrapartida é gerada sozinha.',
         N'o <b>livro caixa contábil</b> começa com o <b>saldo de 31/10/2026</b> de cada empresa (o mesmo do Access e do contador) e, de novembro até a virada, mostra as <b>mesmas linhas do Access</b>, inclusive a contrapartida dos pagamentos feitos pelo banco. Depois da virada, as linhas vêm do SisCMJ e a contrapartida é gerada sozinha.')
      ,('3.2', '2026-12-12', 4, 'MELHORIA', 'TODOS',
         N'os lançamentos só contábil pagos também entram no livro caixa, como no Access.',
         N'os lançamentos <b>só contábil</b> pagos também entram no livro caixa, como no Access.')
      ,('3.2', '2026-12-12', 5, 'CORRECAO', 'TODOS',
         N'o suprimento de caixa (pagamento sem nota fiscal em cheque) vai para o livro da empresa da conta do cheque e não mostra mais o nome do parceiro.',
         N'o <b>suprimento de caixa</b> (pagamento sem nota fiscal em cheque) vai para o livro da <b>empresa da conta do cheque</b> e não mostra mais o nome do parceiro.')
      ,('3.2', '2026-12-12', 6, 'CORRECAO', 'TODOS',
         N'no reajuste das parcelas de venda, o índice de novembro passa a valer a partir das parcelas de dezembro (antes, de janeiro).',
         N'no <b>reajuste das parcelas de venda</b>, o índice de novembro passa a valer a partir das parcelas de <b>dezembro</b> (antes, de janeiro).')
      ,('3.2', '2026-12-12', 7, 'CORRECAO', 'TODOS',
         N'num banco restaurado de outro computador, anexar arquivos, o histórico, o desfazer e a lixeira falhavam (dono do banco); a restauração de teste agora acerta isso sozinha.',
         N'num banco restaurado de outro computador, anexar arquivos, o histórico, o desfazer e a lixeira falhavam (dono do banco); a restauração de teste agora acerta isso sozinha.')
      ,('3.1', '2026-12-08', 1, 'NOVO', 'TODOS',
         N'código de cada tela (por exemplo, FIN-0008 = Livro caixa contábil), em cinza ao lado do caminho; clicar copia. Para pedir uma melhoria ou avisar um problema, basta informar o código. Ele aparece também na janela de erro, no rodapé do que for impresso e no título da ajuda.',
         N'<b>código de cada tela</b> (por exemplo, <b>FIN-0008</b> = Livro caixa contábil), em cinza ao lado do caminho; clicar copia. Para pedir uma melhoria ou avisar um problema, basta informar o código. Ele aparece também na janela de erro, no rodapé do que for impresso e no título da ajuda.')
      ,('3.1', '2026-12-08', 2, 'NOVO', 'TODOS',
         N'a busca do topo abre a tela pelo código (FIN-0008 ou só fin8) ou por parte do nome (livro caixa), só entre as telas que o usuário pode abrir. A busca de clientes e documentos continua para depois.',
         N'a <b>busca do topo</b> abre a tela pelo código (<b>FIN-0008</b> ou só <b>fin8</b>) ou por parte do nome (<b>livro caixa</b>), só entre as telas que o usuário pode abrir. A busca de clientes e documentos continua para depois.')
      ,('3.1', '2026-12-08', 3, 'MELHORIA', 'TODOS',
         N'a tela Sistema › Módulos e telas mostra e procura pelo código de cada tela.',
         N'a tela <b>Sistema › Módulos e telas</b> mostra e procura pelo código de cada tela.')
      ,('3.1', '2026-12-08', 4, 'MELHORIA', 'TODOS',
         N'na digitação, o Enter passa para o próximo campo (como o Tab) em todas as fichas e janelas; no último campo ele vai ao botão Gravar, sem gravar. Quem preferir o jeito antigo desliga em ⚙ Minhas preferências › Digitação.',
         N'na digitação, o <b>Enter passa para o próximo campo</b> (como o Tab) em todas as fichas e janelas; no último campo ele vai ao botão Gravar, sem gravar. Quem preferir o jeito antigo desliga em <b>⚙ Minhas preferências › Digitação</b>.')
      ,('3.1', '2026-12-08', 5, 'NOVO', 'TODOS',
         N'a tela inicial mostra a projeção das ocorrências mensais: os meses das contas que se repetem e ainda não foram lançados aparecem como Projeção (linha roxa), entram nos totais e no saldo previsto e abrem a ficha da ocorrência. A caixa Incluir projeção liga e desliga, e a escolha fica gravada nas preferências.',
         N'a <b>tela inicial mostra a projeção das ocorrências mensais</b>: os meses das contas que se repetem e ainda não foram lançados aparecem como <b>Projeção</b> (linha roxa), entram nos totais e no saldo previsto e abrem a ficha da ocorrência. A caixa <b>Incluir projeção</b> liga e desliga, e a escolha fica gravada nas preferências.')
      ,('3.1', '2026-12-08', 6, 'CORRECAO', 'TODOS',
         N'ao trocar de período depressa na tela inicial, os totais de um período anterior podiam aparecer no lugar dos certos.',
         N'ao trocar de período depressa na tela inicial, os totais de um período anterior podiam aparecer no lugar dos certos.')
      ,('3.1', '2026-12-08', 7, 'NOVO', 'TODOS',
         N'Cadastros › Feriados: feriados fixos, móveis (pela Páscoa) e de data única, por cidade ou de banco; o sistema monta sozinho o calendário de dias úteis e avisa por e-mail quando ele estiver acabando. Os vencimentos que caem em fim de semana ou feriado podem ser ajustados para o dia útil.',
         N'<b>Cadastros › Feriados</b>: feriados fixos, móveis (pela Páscoa) e de data única, por cidade ou de banco; o sistema monta sozinho o calendário de <b>dias úteis</b> e avisa por e-mail quando ele estiver acabando. Os vencimentos que caem em fim de semana ou feriado podem ser ajustados para o dia útil.')
      ,('3.1', '2026-12-08', 8, 'NOVO', 'TODOS',
         N'Financeiro › Ocorrências mensais (contas que se repetem: aluguel, salários, impostos…): cadastro com a regra de repetição, prévia dos meses e lançamento em contas a pagar/receber; as do Access já vêm migradas. Uma rotina diária lança sozinha as que chegaram e avisa por e-mail o que lançou e o que não conseguiu; o valor da ocorrência pode ser atualizado na baixa.',
         N'<b>Financeiro › Ocorrências mensais</b> (contas que se repetem: aluguel, salários, impostos…): cadastro com a regra de repetição, prévia dos meses e lançamento em contas a pagar/receber; as do Access já vêm migradas. Uma rotina diária lança sozinha as que chegaram e avisa por e-mail o que lançou e o que não conseguiu; o valor da ocorrência pode ser atualizado na baixa.')
      ,('3.1', '2026-12-08', 9, 'NOVO', 'TODOS',
         N'Cadastros › Índices de reajuste (INCC-M e IGP-M): todo mês se digita a variação publicada e o sistema calcula o número-índice com 4 casas, como a CMJ faz à mão. O botão Configurar índice (administrador) muda as casas de cada índice.',
         N'<b>Cadastros › Índices de reajuste</b> (INCC-M e IGP-M): todo mês se digita a variação publicada e o sistema calcula o número-índice com <b>4 casas</b>, como a CMJ faz à mão. O botão <b>Configurar índice</b> (administrador) muda as casas de cada índice.')
      ,('3.1', '2026-12-08', 10, 'NOVO', 'TODOS',
         N'Financeiro › Reajuste das parcelas de venda: prévia e reajuste das parcelas em aberto pelo índice do mês (vencidas e a vencer, como no Access), com desfazer, histórico e a planilha do mês seguinte em Excel, uma por empresa. A parcela em processo judicial (Maui) fica fora do reajuste automático.',
         N'<b>Financeiro › Reajuste das parcelas de venda</b>: prévia e reajuste das parcelas em aberto pelo índice do mês (vencidas e a vencer, como no Access), com desfazer, histórico e a <b>planilha do mês seguinte</b> em Excel, uma por empresa. A parcela em processo judicial (Maui) fica fora do reajuste automático.')
      ,('3.1', '2026-12-08', 11, 'NOVO', 'TODOS',
         N'Financeiro › Livro caixa contábil: o livro de cada empresa (como o Extrato Movimento Contábil do Access: só os lançamentos integrados), resumo com os saldos, impressão, planilha em Excel por empresa com as colunas do Access (data do pagamento, histórico, documento, complemento, parceiro, débito e crédito), saldos de abertura e o registro das entregas ao contador (em mãos ou por e-mail), com aviso quando uma entrega fica desatualizada.',
         N'<b>Financeiro › Livro caixa contábil</b>: o livro de cada empresa (como o Extrato Movimento Contábil do Access: só os lançamentos integrados), resumo com os saldos, impressão, <b>planilha em Excel por empresa</b> com as colunas do Access (data do pagamento, histórico, documento, complemento, parceiro, débito e crédito), saldos de abertura e o <b>registro das entregas ao contador</b> (em mãos ou por e-mail), com aviso quando uma entrega fica desatualizada.')
      ,('3.1', '2026-12-08', 12, 'NOVO', 'TODOS',
         N'no livro caixa, a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal (cheque ou saque com cartão) passam a ser gerados sozinhos, a partir da data da virada.',
         N'no livro caixa, a <b>contrapartida</b> dos pagamentos feitos pelo banco e o <b>suprimento de caixa</b> dos pagamentos sem nota fiscal (cheque ou saque com cartão) passam a ser gerados sozinhos, a partir da data da virada.')
      ,('3.1', '2026-12-08', 13, 'NOVO', 'TODOS',
         N'no dia 7 de cada mês, se o livro caixa do mês anterior de alguma empresa ainda não foi registrado como entregue ao contador, sai um e-mail de aviso (o dia fica no parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE).',
         N'no dia <b>7</b> de cada mês, se o livro caixa do mês anterior de alguma empresa ainda não foi registrado como entregue ao contador, sai um <b>e-mail de aviso</b> (o dia fica no parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE).')
      ,('3.1', '2026-12-08', 14, 'NOVO', 'TODOS',
         N'na ficha da empresa, a marcação Vai para a contabilidade (livro caixa contábil) (administrador): só as empresas marcadas entram no livro caixa. Construtora, Holding, Orion, Opera e Music já vêm marcadas.',
         N'na ficha da empresa, a marcação <b>Vai para a contabilidade (livro caixa contábil)</b> (administrador): só as empresas marcadas entram no livro caixa. Construtora, Holding, Orion, Opera e Music já vêm marcadas.')
      ,('3.1', '2026-12-08', 15, 'MELHORIA', 'TODOS',
         N'o backup diário das 23h também é copiado para a pasta do Google Drive da CMJ, separado por ano_mês; quanto tempo guardar (no servidor e no Google Drive) é decisão da empresa, na tela de parâmetros (padrão: 7 dias no servidor e o último mês no Google Drive).',
         N'o <b>backup diário das 23h</b> também é copiado para a pasta do Google Drive da CMJ, separado por <b>ano_mês</b>; quanto tempo guardar (no servidor e no Google Drive) é decisão da empresa, na tela de parâmetros (padrão: 7 dias no servidor e o último mês no Google Drive).')
      ,('3.1', '2026-12-08', 16, 'CORRECAO', 'TODOS',
         N'na tela do livro caixa, trocar de empresa logo depois de mostrar "Todas" podia deixar o livro de "Todas" no lugar e recusar a entrega.',
         N'na tela do livro caixa, trocar de empresa logo depois de mostrar "Todas" podia deixar o livro de "Todas" no lugar e recusar a entrega.')
      ,('3.0', '2026-12-05', 1, 'NOVO', 'TODOS',
         N'tela Sistema › Módulos e telas (só o administrador geral): liga e desliga cada módulo e cada tela do menu, sem comando nenhum. Desligar só esconde: nenhum dado é apagado, e ao ligar de novo tudo volta como estava.',
         N'tela <b>Sistema › Módulos e telas</b> (só o administrador geral): liga e desliga cada módulo e cada tela do menu, sem comando nenhum. Desligar só esconde: nenhum dado é apagado, e ao ligar de novo tudo volta como estava.')
      ,('3.0', '2026-12-05', 2, 'NOVO', 'TODOS',
         N'tela só para teste: uma tela nova pode ficar visível só para os usuários de teste (marcados na própria tela) e para o administrador geral, antes de ser liberada para todos.',
         N'tela <b>só para teste</b>: uma tela nova pode ficar visível só para os <b>usuários de teste</b> (marcados na própria tela) e para o administrador geral, antes de ser liberada para todos.')
      ,('3.0', '2026-12-05', 3, 'NOVO', 'TODOS',
         N'antes de gravar, a tela mostra o que muda junto (módulos que dependem uns dos outros, como Bancos e Financeiro) e quantos usuários perdem o acesso; o motivo de cada decisão fica no histórico da tela.',
         N'antes de gravar, a tela mostra <b>o que muda junto</b> (módulos que dependem uns dos outros, como Bancos e Financeiro) e <b>quantos usuários perdem o acesso</b>; o <b>motivo</b> de cada decisão fica no histórico da tela.')
      ,('3.0', '2026-12-05', 4, 'NOVO', 'TODOS',
         N'telas novas esperando liberação: as telas que chegam numa versão nova vêm desligadas; o administrador geral recebe o aviso depois de entrar (junto do "O que há de novo") e decide ligar, deixar só para teste ou manter desligada.',
         N'<b>telas novas esperando liberação</b>: as telas que chegam numa versão nova vêm desligadas; o administrador geral recebe o aviso depois de entrar (junto do "O que há de novo") e decide ligar, deixar só para teste ou manter desligada.')
      ,('3.0', '2026-12-05', 5, 'MELHORIA', 'TODOS',
         N'módulo fora da licença aparece com cadeado e não pode ser ligado; tela ainda em construção não pode ser ligada.',
         N'módulo fora da licença aparece com cadeado e não pode ser ligado; tela ainda em construção não pode ser ligada.')
      ,('2.9', '2026-12-02', 1, 'NOVO', 'TODOS',
         N'tela Bancos › Conciliação: importe o extrato do banco em arquivo OFX (um ou vários de uma vez, ou lendo a pasta da empresa). O sistema reconhece a conta pelo próprio arquivo, recusa arquivo e linha já importados e mostra lado a lado o saldo do banco e o do sistema.',
         N'tela <b>Bancos › Conciliação</b>: importe o extrato do banco em arquivo <b>OFX</b> (um ou vários de uma vez, ou lendo a pasta da empresa). O sistema reconhece a conta pelo próprio arquivo, recusa arquivo e linha já importados e mostra lado a lado o saldo do banco e o do sistema.')
      ,('2.9', '2026-12-02', 2, 'NOVO', 'TODOS',
         N'conciliação automática: cada linha do extrato é comparada com os pagamentos, recebimentos e transferências do sistema (mesmo valor, data próxima e número do documento ou do cheque). Quando só existe um par possível, ela concilia sozinha; quando há mais de um, mostra as sugestões com a confiança (alta ou média).',
         N'<b>conciliação automática</b>: cada linha do extrato é comparada com os pagamentos, recebimentos e transferências do sistema (mesmo valor, data próxima e número do documento ou do cheque). Quando só existe um par possível, ela concilia sozinha; quando há mais de um, mostra as sugestões com a confiança (alta ou média).')
      ,('2.9', '2026-12-02', 3, 'NOVO', 'TODOS',
         N'nas linhas do extrato é possível confirmar pela sugestão ou procurando outros movimentos (inclusive vários movimentos que somam o valor da linha, como a liquidação de cobrança), aceitar de uma vez as de alta confiança, desfazer, ignorar (a devolução do banco é ignorada em par, a saída junto com a volta) e voltar a pendente, sempre com o motivo guardado.',
         N'nas linhas do extrato é possível <b>confirmar</b> pela sugestão ou procurando outros movimentos (inclusive vários movimentos que somam o valor da linha, como a liquidação de cobrança), <b>aceitar de uma vez as de alta confiança</b>, <b>desfazer</b>, <b>ignorar</b> (a devolução do banco é ignorada em par, a saída junto com a volta) e <b>voltar a pendente</b>, sempre com o motivo guardado.')
      ,('2.9', '2026-12-02', 4, 'NOVO', 'TODOS',
         N'Lançar pela linha: tarifa, IOF, PIX avulso e outras linhas sem par no sistema viram um lançamento já pago ou recebido e conciliado, sem precisar sair da tela.',
         N'<b>Lançar pela linha</b>: tarifa, IOF, PIX avulso e outras linhas sem par no sistema viram um lançamento já pago ou recebido e conciliado, sem precisar sair da tela.')
      ,('2.9', '2026-12-02', 5, 'NOVO', 'TODOS',
         N'regras de classificação: ao lançar uma linha, o sistema aprende a conta do plano e o centro de custo para as próximas com o mesmo histórico. As regras também podem ser criadas e alteradas à mão, e o botão Lançar pelas regras lança várias linhas de uma vez. O lançamento automático já na importação fica desligado e pode ser ligado em Parâmetros de uso (BANCO_REGRA_LANCAR_AUTOMATICO).',
         N'<b>regras de classificação</b>: ao lançar uma linha, o sistema aprende a conta do plano e o centro de custo para as próximas com o mesmo histórico. As regras também podem ser criadas e alteradas à mão, e o botão <b>Lançar pelas regras</b> lança várias linhas de uma vez. O lançamento automático já na importação fica desligado e pode ser ligado em Parâmetros de uso (BANCO_REGRA_LANCAR_AUTOMATICO).')
      ,('2.9', '2026-12-02', 6, 'NOVO', 'TODOS',
         N'na ficha da conta bancária, campo Parceiro padrão na conciliação (normalmente o próprio banco), usado nos lançamentos feitos pela linha do extrato.',
         N'na ficha da conta bancária, campo <b>Parceiro padrão na conciliação</b> (normalmente o próprio banco), usado nos lançamentos feitos pela linha do extrato.')
      ,('2.9', '2026-12-02', 7, 'MELHORIA', 'TODOS',
         N'movimento conciliado fica travado: para estornar a baixa ou mexer na transferência, é preciso primeiro desfazer a conciliação.',
         N'movimento conciliado fica <b>travado</b>: para estornar a baixa ou mexer na transferência, é preciso primeiro desfazer a conciliação.')
      ,('2.9', '2026-12-02', 8, 'MELHORIA', 'TODOS',
         N'a tela de saldos avisa quando uma conta que concilia está sem conciliar há mais dias do que o definido em Parâmetros de uso (BANCO_CONCILIA_ATRASO_DIAS).',
         N'a tela de saldos avisa quando uma conta que concilia está <b>sem conciliar</b> há mais dias do que o definido em Parâmetros de uso (BANCO_CONCILIA_ATRASO_DIAS).')
      ,('2.8', '2026-11-28', 1, 'NOVO', 'TODOS',
         N'ambiente de teste para a instalação de homologação na CMJ: faixa amarela "AMBIENTE DE TESTE" no alto de todas as telas (também no login e na impressão) e "[TESTE]" no título da aba do navegador, para ninguém confundir com o sistema oficial.',
         N'<b>ambiente de teste</b> para a instalação de homologação na CMJ: faixa amarela "AMBIENTE DE TESTE" no alto de todas as telas (também no login e na impressão) e "[TESTE]" no título da aba do navegador, para ninguém confundir com o sistema oficial.')
      ,('2.8', '2026-11-28', 2, 'NOVO', 'TODOS',
         N'no ambiente de teste, todos os e-mails do sistema vão só para os endereços da equipe de teste, com "[TESTE]" no assunto e um quadro no topo dizendo para quem o e-mail iria de verdade. Nenhum e-mail sai para cliente ou fornecedor.',
         N'no ambiente de teste, <b>todos os e-mails do sistema vão só para os endereços da equipe de teste</b>, com "[TESTE]" no assunto e um quadro no topo dizendo para quem o e-mail iria de verdade. Nenhum e-mail sai para cliente ou fornecedor.')
      ,('2.8', '2026-11-28', 3, 'NOVO', 'TODOS',
         N'dicas de configuração nos e-mails do teste: cada e-mail mostra o que pode ser configurado nele (quem recebe, qual parâmetro liga ou desliga, em que tela mexer). A administradora pode desligar as dicas em Parâmetros de uso (AMBIENTE_TESTE_DICAS).',
         N'<b>dicas de configuração</b> nos e-mails do teste: cada e-mail mostra o que pode ser configurado nele (quem recebe, qual parâmetro liga ou desliga, em que tela mexer). A administradora pode desligar as dicas em Parâmetros de uso (AMBIENTE_TESTE_DICAS).')
      ,('2.8', '2026-11-28', 4, 'NOVO', 'TODOS',
         N'as parcelas de venda que vieram do Access guardam a venda de origem (imóvel, obra, cliente e parcela, como estavam no Access). Aparece na ficha do lançamento ("Do Access: ...") e vai servir para ligar as parcelas ao contrato e à unidade no módulo de vendas.',
         N'as parcelas de venda que vieram do Access guardam a <b>venda de origem</b> (imóvel, obra, cliente e parcela, como estavam no Access). Aparece na ficha do lançamento ("Do Access: ...") e vai servir para ligar as parcelas ao contrato e à unidade no módulo de vendas.')
      ,('2.7', '2026-11-27', 1, 'NOVO', 'TODOS',
         N'tela inicial = Agenda financeira: o que vence a pagar e a receber no período (semana, quinzena, mês, bimestre, trimestre, quadrimestre, ano, vários anos ou datas escolhidas), com as setas para andar de período e o botão Hoje. A barra mostra D (a pagar, em vermelho), C (a receber, em azul), o Saldo e o saldo previsto no fim do período.',
         N'<b>tela inicial = Agenda financeira</b>: o que vence a pagar e a receber no período (semana, quinzena, mês, bimestre, trimestre, quadrimestre, ano, vários anos ou datas escolhidas), com as setas para andar de período e o botão Hoje. A barra mostra <b>D</b> (a pagar, em vermelho), <b>C</b> (a receber, em azul), o <b>Saldo</b> e o <b>saldo previsto</b> no fim do período.')
      ,('2.7', '2026-11-27', 2, 'NOVO', 'TODOS',
         N'quadro Em atraso (o que venceu e não foi pago ou recebido, de qualquer data): clique para ver só ele.',
         N'quadro <b>Em atraso</b> (o que venceu e não foi pago ou recebido, de qualquer data): clique para ver só ele.')
      ,('2.7', '2026-11-27', 3, 'NOVO', 'TODOS',
         N'lista da agenda por dia, com o dia de hoje em destaque e os totais de cada dia; clique na linha para abrir o lançamento, e o Voltar da ficha traz de volta ao mesmo ponto da agenda. Exportar Excel de todo o período.',
         N'lista da agenda por dia, com o dia de hoje em destaque e os totais de cada dia; clique na linha para abrir o lançamento, e o Voltar da ficha traz de volta ao mesmo ponto da agenda. Exportar Excel de todo o período.')
      ,('2.7', '2026-11-27', 4, 'NOVO', 'TODOS',
         N'calendário da agenda: os botões Lista | Calendário mostram os totais D, C e S de cada dia (semana, quinzena, mês) ou de cada mês (bimestre ao ano, e uma faixa por ano em vários anos), com hoje em destaque, as vencidas marcadas e o fundo mais forte nos dias de maior saída. Passe o mouse para ver as 3 maiores contas e clique no quadro para ver a lista dele; o Voltar sobe um nível por vez até o calendário. Em Minhas preferências, escolha se a tela inicial abre em lista ou em calendário.',
         N'<b>calendário da agenda</b>: os botões Lista | Calendário mostram os totais D, C e S de cada dia (semana, quinzena, mês) ou de cada mês (bimestre ao ano, e uma faixa por ano em vários anos), com hoje em destaque, as vencidas marcadas e o fundo mais forte nos dias de maior saída. Passe o mouse para ver as 3 maiores contas e clique no quadro para ver a lista dele; o Voltar sobe um nível por vez até o calendário. Em Minhas preferências, escolha se a tela inicial abre em lista ou em calendário.')
      ,('2.7', '2026-11-27', 5, 'NOVO', 'TODOS',
         N'atalhos rápidos na tela inicial (+ conta a pagar, + conta a receber, extrato, fechamento de caixa, transferência), só para quem tem a permissão.',
         N'<b>atalhos rápidos</b> na tela inicial (+ conta a pagar, + conta a receber, extrato, fechamento de caixa, transferência), só para quem tem a permissão.')
      ,('2.7', '2026-11-27', 6, 'NOVO', 'TODOS',
         N'permissão Ver totais da agenda: sem ela, a pessoa vê as contas uma a uma, mas não os valores somados.',
         N'permissão <b>Ver totais</b> da agenda: sem ela, a pessoa vê as contas uma a uma, mas não os valores somados.')
      ,('2.7', '2026-11-27', 7, 'NOVO', 'TODOS',
         N'Minhas preferências (botão ⚙ no alto de qualquer tela): cada pessoa escolhe como a tela inicial abre (período, mostrar também o já pago, saldo previsto). O padrão da empresa fica em Parâmetros de uso.',
         N'<b>Minhas preferências</b> (botão ⚙ no alto de qualquer tela): cada pessoa escolhe como a tela inicial abre (período, mostrar também o já pago, saldo previsto). O padrão da empresa fica em Parâmetros de uso.')
      ,('2.7', '2026-11-27', 8, 'MELHORIA', 'TODOS',
         N'a agenda lembra neste computador o último período usado e se atualiza sozinha de tempos em tempos enquanto está aberta.',
         N'a agenda lembra neste computador o último período usado e se atualiza sozinha de tempos em tempos enquanto está aberta.')
      ,('2.7', '2026-11-27', 9, 'MELHORIA', 'TODOS',
         N'voltar ao início de qualquer tela pelo item 🏠 Início no alto do menu; o caminho acima do título (ex.: Início › Sistema › Configuração) virou atalho: clique num pedaço para abrir aquele grupo no menu.',
         N'<b>voltar ao início de qualquer tela</b> pelo item 🏠 Início no alto do menu; o caminho acima do título (ex.: Início › Sistema › Configuração) virou atalho: clique num pedaço para abrir aquele grupo no menu.')
      ,('2.7', '2026-11-27', 10, 'NOVO', 'TODOS',
         N'tamanho das letras em Minhas preferências (Pequeno, Normal, Grande, Muito grande), para cada pessoa.',
         N'<b>tamanho das letras</b> em Minhas preferências (Pequeno, Normal, Grande, Muito grande), para cada pessoa.')
      ,('2.7', '2026-11-27', 11, 'NOVO', 'TODOS',
         N'botão ☰ no alto para recolher o menu lateral e deixar a tela mais larga (útil em notebook); o sistema lembra a escolha no computador.',
         N'botão <b>☰</b> no alto para recolher o menu lateral e deixar a tela mais larga (útil em notebook); o sistema lembra a escolha no computador.')
      ,('2.7', '2026-11-27', 12, 'NOVO', 'TODOS',
         N'tema claro ou escuro em Minhas preferências: seguir o Windows (troca sozinho junto com ele), sempre claro ou sempre escuro, para cada pessoa. Na impressão e no PDF vale sempre o claro.',
         N'<b>tema claro ou escuro</b> em Minhas preferências: seguir o Windows (troca sozinho junto com ele), sempre claro ou sempre escuro, para cada pessoa. Na impressão e no PDF vale sempre o claro.')
      ,('2.7', '2026-11-27', 13, 'MELHORIA', 'TODOS',
         N'cores revistas para leitura mais fácil (contraste conferido nos dois temas); o vermelho dos valores a pagar ficou um pouco mais escuro.',
         N'cores revistas para leitura mais fácil (contraste conferido nos dois temas); o vermelho dos valores a pagar ficou um pouco mais escuro.')
      ,('2.6', '2026-11-27', 1, 'NOVO', 'TODOS',
         N'pagar e receber (baixa): na ficha do lançamento, o botão Pagar/Receber em cada parcela ou "Baixar marcadas"; na lista de contas, marque várias parcelas (até de parceiros diferentes) e baixe tudo de uma vez. A janela já sugere a conta, a forma de pagamento, os juros e a multa dos atrasados (com carência) e aceita desconto, tarifa e pagamento parcial.',
         N'<b>pagar e receber (baixa)</b>: na ficha do lançamento, o botão Pagar/Receber em cada parcela ou "Baixar marcadas"; na lista de contas, marque várias parcelas (até de parceiros diferentes) e baixe tudo de uma vez. A janela já sugere a conta, a forma de pagamento, os juros e a multa dos atrasados (com carência) e aceita desconto, tarifa e pagamento parcial.')
      ,('2.6', '2026-11-27', 2, 'NOVO', 'TODOS',
         N'proteções na baixa: data fora do período liberado, mês fechado, caixa já fechado, pendência que bloqueia o pagamento e desconto acima do limite só passam com a permissão certa e um motivo, que fica registrado.',
         N'proteções na baixa: data fora do período liberado, mês fechado, caixa já fechado, pendência que bloqueia o pagamento e desconto acima do limite só passam com a permissão certa e um motivo, que fica registrado.')
      ,('2.6', '2026-11-27', 3, 'NOVO', 'TODOS',
         N'estornar uma baixa pela aba Baixas da ficha, com data e motivo; quando o pagamento foi feito em lote, o sistema avisa e estorna o lote inteiro, com a tarifa.',
         N'<b>estornar uma baixa</b> pela aba Baixas da ficha, com data e motivo; quando o pagamento foi feito em lote, o sistema avisa e estorna o lote inteiro, com a tarifa.')
      ,('2.6', '2026-11-27', 4, 'MELHORIA', 'TODOS',
         N'uma baixa estornada não trava mais o lançamento: dá para alterar a parcela e o valor e para cancelar. Excluir continua proibido para quem já teve qualquer baixa, para guardar o histórico.',
         N'uma baixa <b>estornada</b> não trava mais o lançamento: dá para alterar a parcela e o valor e para cancelar. Excluir continua proibido para quem já teve qualquer baixa, para guardar o histórico.')
      ,('2.6', '2026-11-27', 5, 'NOVO', 'TODOS',
         N'tela Extrato e saldos (Bancos): o saldo de cada conta numa data (saldo, limite, disponível, último movimento, fechamento de caixa atrasado) e o extrato da conta com o saldo linha a linha; clique na origem para abrir o lançamento ou a transferência. Na ficha e na lista de contas há o atalho "Ver extrato".',
         N'tela <b>Extrato e saldos</b> (Bancos): o saldo de cada conta numa data (saldo, limite, disponível, último movimento, fechamento de caixa atrasado) e o extrato da conta com o saldo linha a linha; clique na origem para abrir o lançamento ou a transferência. Na ficha e na lista de contas há o atalho "Ver extrato".')
      ,('2.6', '2026-11-27', 6, 'NOVO', 'TODOS',
         N'tela Transferências (Bancos): transferir entre contas com aviso de saldo insuficiente, de transferência entre empresas e de data retroativa; estornar com prévia.',
         N'tela <b>Transferências</b> (Bancos): transferir entre contas com aviso de saldo insuficiente, de transferência entre empresas e de data retroativa; estornar com prévia.')
      ,('2.6', '2026-11-27', 7, 'NOVO', 'TODOS',
         N'tela Fechamento de caixa (Bancos): o sistema mostra o saldo calculado, você digita o valor contado ou conta pelas cédulas e moedas, e a diferença aparece na hora; com diferença, informa o motivo e, se tiver permissão, lança o ajuste. O último fechamento pode ser reaberto com motivo (o ajuste é desfeito).',
         N'tela <b>Fechamento de caixa</b> (Bancos): o sistema mostra o saldo calculado, você digita o valor contado ou conta pelas cédulas e moedas, e a diferença aparece na hora; com diferença, informa o motivo e, se tiver permissão, lança o ajuste. O último fechamento pode ser reaberto com motivo (o ajuste é desfeito).')
      ,('2.5', '2026-11-26', 1, 'NOVO', 'TODOS',
         N'telas Contas a pagar e Contas a receber (Financeiro), com os contadores no topo (vencidas, vencem hoje, a vencer e total em aberto; clique para filtrar), busca, filtros por situação, período (vencimento, emissão ou competência), empresa, parceiro, centro de custo, conta do plano e documento, visão por parcela ou por lançamento e o total do filtro.',
         N'telas <b>Contas a pagar</b> e <b>Contas a receber</b> (Financeiro), com os contadores no topo (vencidas, vencem hoje, a vencer e total em aberto; clique para filtrar), busca, filtros por situação, período (vencimento, emissão ou competência), empresa, parceiro, centro de custo, conta do plano e documento, visão por parcela ou por lançamento e o total do filtro.')
      ,('2.5', '2026-11-26', 2, 'NOVO', 'TODOS',
         N'Meus filtros: cada usuário salva os filtros que usa sempre (ex.: "Vencidos da CMJ") e pode marcar um para a tela já abrir com ele. Sem filtro marcado, a tela abre com os últimos filtros usados.',
         N'<b>Meus filtros</b>: cada usuário salva os filtros que usa sempre (ex.: "Vencidos da CMJ") e pode marcar um para a tela já abrir com ele. Sem filtro marcado, a tela abre com os últimos filtros usados.')
      ,('2.5', '2026-11-26', 3, 'NOVO', 'TODOS',
         N'Exportar Excel das contas a pagar e a receber com todas as linhas do filtro.',
         N'<b>Exportar Excel</b> das contas a pagar e a receber com todas as linhas do filtro.')
      ,('2.5', '2026-11-26', 4, 'NOVO', 'TODOS',
         N'ficha do lançamento: incluir e alterar contas a pagar e a receber com as parcelas (botão "Gerar parcelas" pelo nº de parcelas, 1º vencimento e intervalo), cancelar com motivo, excluir para a lixeira, copiar um lançamento, e as abas Parcelas, Baixas, Anexos e Histórico. Clique na linha da lista para abrir; "+ Incluir" abre um novo.',
         N'<b>ficha do lançamento</b>: incluir e alterar contas a pagar e a receber com as parcelas (botão "Gerar parcelas" pelo nº de parcelas, 1º vencimento e intervalo), cancelar com motivo, excluir para a lixeira, copiar um lançamento, e as abas Parcelas, Baixas, Anexos e Histórico. Clique na linha da lista para abrir; "+ Incluir" abre um novo.')
      ,('2.5', '2026-11-26', 5, 'NOVO', 'TODOS',
         N'pendências dos lançamentos: o sistema aponta sozinho o que falta resolver nas contas em aberto (sem centro de custo, sem conta do plano, sem número de documento, conta a pagar acima de um valor sem anexo, cliente sem cadastro completo para cobrança, parcela vencida há muitos dias), e você também pode marcar pendências ("aguardando nota fiscal", "conferir com o contador"...) com responsável e previsão. Algumas pendências podem impedir o pagamento até serem resolvidas. As regras e os tipos de pendência são configuráveis.',
         N'<b>pendências dos lançamentos</b>: o sistema aponta sozinho o que falta resolver nas contas em aberto (sem centro de custo, sem conta do plano, sem número de documento, conta a pagar acima de um valor sem anexo, cliente sem cadastro completo para cobrança, parcela vencida há muitos dias), e você também pode marcar pendências ("aguardando nota fiscal", "conferir com o contador"...) com responsável e previsão. Algumas pendências podem impedir o pagamento até serem resolvidas. As regras e os tipos de pendência são configuráveis.')
      ,('2.5', '2026-11-26', 6, 'NOVO', 'TODOS',
         N'na lista de contas, os contadores Com pendência e Minhas pendências, o filtro por pendência e uma etiqueta na linha que mostra as pendências ao passar o mouse (vermelha quando a previsão já passou). Na ficha, o quadro Pendências diz como resolver cada uma e leva direto ao campo certo.',
         N'na lista de contas, os contadores <b>Com pendência</b> e <b>Minhas pendências</b>, o filtro por pendência e uma etiqueta na linha que mostra as pendências ao passar o mouse (vermelha quando a previsão já passou). Na ficha, o quadro <b>Pendências</b> diz como resolver cada uma e leva direto ao campo certo.')
      ,('2.5', '2026-11-26', 7, 'NOVO', 'TODOS',
         N'tela Tipos de pendência (Financeiro), para criar os tipos que a empresa usa e dizer quais bloqueiam o pagamento.',
         N'tela <b>Tipos de pendência</b> (Financeiro), para criar os tipos que a empresa usa e dizer quais bloqueiam o pagamento.')
      ,('2.5', '2026-11-26', 8, 'MELHORIA', 'TODOS',
         N'a conferência de CPF/CNPJ ficou mais rápida nas listas.',
         N'a conferência de CPF/CNPJ ficou mais rápida nas listas.')
      ,('2.5', '2026-11-26', 9, 'NOVO', 'TODOS',
         N'aba Movimentação na ficha do Parceiro: o que ele tem a pagar e a receber em aberto, o vencido, o total pago ou recebido nos últimos 12 meses com a média por mês e a data do último pagamento; a lista das parcelas abre o lançamento, e os botões "+ Contas a pagar" e "+ Contas a receber" já trazem o parceiro escolhido.',
         N'aba <b>Movimentação</b> na ficha do Parceiro: o que ele tem a pagar e a receber em aberto, o vencido, o total pago ou recebido nos últimos 12 meses com a média por mês e a data do último pagamento; a lista das parcelas abre o lançamento, e os botões "+ Contas a pagar" e "+ Contas a receber" já trazem o parceiro escolhido.')
      ,('2.5', '2026-11-26', 10, 'NOVO', 'TODOS',
         N'tela Parâmetros de uso (Sistema › Configuração), para os administradores ajustarem os avisos ao lançar, as pendências automáticas, a trava de datas e a lista de contas. Antes de gravar, a tela mostra o efeito (ex.: quantos lançamentos passam a ter uma pendência) e, quando a mudança afrouxa uma proteção, pede o motivo, que fica no histórico do parâmetro.',
         N'tela <b>Parâmetros de uso</b> (Sistema › Configuração), para os administradores ajustarem os avisos ao lançar, as pendências automáticas, a trava de datas e a lista de contas. Antes de gravar, a tela mostra o efeito (ex.: quantos lançamentos passam a ter uma pendência) e, quando a mudança afrouxa uma proteção, pede o motivo, que fica no histórico do parâmetro.')
      ,('2.5', '2026-11-26', 11, 'NOVO', 'TODOS',
         N'avisos contra erro de digitação ao gravar um lançamento: o sistema mostra o que parece erro (valor fora da média, documento repetido, datas distantes...) e só grava depois de você marcar "Estou ciente"; o que é bloqueio não deixa gravar.',
         N'<b>avisos contra erro de digitação</b> ao gravar um lançamento: o sistema mostra o que parece erro (valor fora da média, documento repetido, datas distantes...) e só grava depois de você marcar "Estou ciente"; o que é bloqueio não deixa gravar.')
      ,('2.4', '2026-11-25', 1, 'NOVO', 'TODOS',
         N'telas de Empresas (Cadastros), com busca na Receita pelo CNPJ e no CEP, logomarca, anexos (contrato social, certidões com validade) e as abas das contas bancárias e dos centros de custo da empresa.',
         N'telas de <b>Empresas</b> (Cadastros), com busca na Receita pelo CNPJ e no CEP, logomarca, anexos (contrato social, certidões com validade) e as abas das contas bancárias e dos centros de custo da empresa.')
      ,('2.4', '2026-11-25', 2, 'NOVO', 'TODOS',
         N'rodapé dos e-mails por empresa: um texto livre com os contatos (e-mails, telefones, site), com prévia de como vai aparecer.',
         N'<b>rodapé dos e-mails por empresa</b>: um texto livre com os contatos (e-mails, telefones, site), com prévia de como vai aparecer.')
      ,('2.4', '2026-11-25', 3, 'NOVO', 'TODOS',
         N'telas de Contas bancárias e de Bancos (Bancos). Depois que a conta tem movimento, a empresa, o tipo e o saldo inicial não mudam mais; o saldo inicial também não muda em mês fechado.',
         N'telas de <b>Contas bancárias</b> e de <b>Bancos</b> (Bancos). Depois que a conta tem movimento, a empresa, o tipo e o saldo inicial não mudam mais; o saldo inicial também não muda em mês fechado.')
      ,('2.4', '2026-11-25', 4, 'NOVO', 'TODOS',
         N'tela de Centros de custo (Cadastros), com a data de encerramento (obra entregue): depois dela, lançamento novo no centro é bloqueado ou avisado, conforme a configuração.',
         N'tela de <b>Centros de custo</b> (Cadastros), com a <b>data de encerramento</b> (obra entregue): depois dela, lançamento novo no centro é bloqueado ou avisado, conforme a configuração.')
      ,('2.4', '2026-11-25', 5, 'NOVO', 'TODOS',
         N'Plano de contas em árvore (grupo › subgrupo › conta), com busca, quantidade de lançamentos em cada item e a ficha ao lado para incluir, alterar, desativar e ver o histórico.',
         N'<b>Plano de contas em árvore</b> (grupo › subgrupo › conta), com busca, quantidade de lançamentos em cada item e a ficha ao lado para incluir, alterar, desativar e ver o histórico.')
      ,('2.4', '2026-11-25', 6, 'NOVO', 'TODOS',
         N'escolha com busca de conta do plano, centro de custo e conta bancária: digite parte do nome ou o número e escolha na lista.',
         N'<b>escolha com busca</b> de conta do plano, centro de custo e conta bancária: digite parte do nome ou o número e escolha na lista.')
      ,('2.4', '2026-11-25', 7, 'NOVO', 'TODOS',
         N'na ficha do Parceiro, a conta do plano e o centro de custo padrão, que já vão vir escolhidos nos lançamentos dele.',
         N'na ficha do Parceiro, a <b>conta do plano</b> e o <b>centro de custo padrão</b>, que já vão vir escolhidos nos lançamentos dele.')
      ,('2.3', '2026-11-25', 1, 'NOVO', 'TODOS',
         N'o cadastro de Pessoas passa a se chamar Parceiros (o nome pode ser trocado em parâmetro). Cada parceiro pode ter vários tipos ao mesmo tempo (cliente, fornecedor, funcionário, corretor e outros que a empresa criar).',
         N'o cadastro de Pessoas passa a se chamar <b>Parceiros</b> (o nome pode ser trocado em parâmetro). Cada parceiro pode ter vários <b>tipos</b> ao mesmo tempo (cliente, fornecedor, funcionário, corretor e outros que a empresa criar).')
      ,('2.3', '2026-11-25', 2, 'NOVO', 'TODOS',
         N'tela Tipos de parceiro (Cadastros), para criar e organizar os tipos.',
         N'tela <b>Tipos de parceiro</b> (Cadastros), para criar e organizar os tipos.')
      ,('2.3', '2026-11-25', 3, 'NOVO', 'TODOS',
         N'na lista de Parceiros, o filtro por tipo, a marcação Pendências de cadastro (clientes com parcela em aberto cujo cadastro ainda não serve para boleto) e a coluna Cobrança, que diz o que falta.',
         N'na lista de Parceiros, o filtro por tipo, a marcação <b>Pendências de cadastro</b> (clientes com parcela em aberto cujo cadastro ainda não serve para boleto) e a coluna <b>Cobrança</b>, que diz o que falta.')
      ,('2.3', '2026-11-25', 4, 'NOVO', 'TODOS',
         N'na ficha, o CEP preenche o endereço e o CNPJ preenche razão social, nome fantasia e endereço (pela internet; pergunta antes de trocar o que já foi digitado).',
         N'na ficha, o <b>CEP preenche o endereço</b> e o <b>CNPJ preenche razão social, nome fantasia e endereço</b> (pela internet; pergunta antes de trocar o que já foi digitado).')
      ,('2.3', '2026-11-25', 5, 'NOVO', 'TODOS',
         N'aba Anexos na ficha do parceiro (contratos, documentos, certidões), com validade e aviso de vencido.',
         N'aba <b>Anexos</b> na ficha do parceiro (contratos, documentos, certidões), com validade e aviso de vencido.')
      ,('2.3', '2026-11-25', 6, 'MELHORIA', 'TODOS',
         N'nos contatos, a finalidade (cobrança, compras ou financeiro); escolher cobrança já marca o contato para receber boletos.',
         N'nos contatos, a <b>finalidade</b> (cobrança, compras ou financeiro); escolher cobrança já marca o contato para receber boletos.')
      ,('2.3', '2026-11-25', 7, 'MELHORIA', 'TODOS',
         N'endereço com número e complemento em campos próprios, como o banco exige no boleto.',
         N'endereço com <b>número e complemento</b> em campos próprios, como o banco exige no boleto.')
      ,('2.2', '2026-11-25', 1, 'NOVO', 'TODOS',
         N'tela Versões (Sistema › Monitoramento). A aba Notas mostra, versão por versão, o que é novo, o que melhorou e o que foi corrigido, com busca e exportação; a aba Histórico (só administrador) mostra quando cada atualização foi feita, de qual versão para qual e quanto tempo o sistema ficou fora do ar.',
         N'tela <b>Versões</b> (Sistema › Monitoramento). A aba <b>Notas</b> mostra, versão por versão, o que é novo, o que melhorou e o que foi corrigido, com busca e exportação; a aba <b>Histórico</b> (só administrador) mostra quando cada atualização foi feita, de qual versão para qual e quanto tempo o sistema ficou fora do ar.')
      ,('2.2', '2026-11-25', 2, 'NOVO', 'TODOS',
         N'aviso O que há de novo. Depois de uma atualização, cada usuário vê uma vez, logo depois de entrar, o resumo das novidades, com os botões Entendi e Ver todas as versões.',
         N'aviso <b>O que há de novo</b>. Depois de uma atualização, cada usuário vê uma vez, logo depois de entrar, o resumo das novidades, com os botões <b>Entendi</b> e <b>Ver todas as versões</b>.')
      ,('2.2', '2026-11-25', 3, 'NOVO', 'TODOS',
         N'a versão mostrada no topo das telas passa a abrir a tela de Versões.',
         N'a versão mostrada no topo das telas passa a abrir a tela de Versões.')
      ,('2.2', '2026-11-25', 4, 'NOVO', 'TODOS',
         N'quando o sistema é atualizado, a nota da versão é enviada por e-mail ao grupo de aviso de versões.',
         N'quando o sistema é atualizado, a nota da versão é enviada por e-mail ao grupo de aviso de versões.')
      ,('2.2', '2026-11-25', 5, 'MELHORIA', 'TODOS',
         N'a tela de casos da migração mostra o rótulo abatimento de parcela nos créditos que abatem a parcela.',
         N'a tela de casos da migração mostra o rótulo <b>abatimento de parcela</b> nos créditos que abatem a parcela.')
      ,('2.1', '2026-11-23', 1, 'NOVO', 'TODOS',
         N'tela Lixeira (Sistema › Monitoramento). Mostra o que foi excluído em cada tela, agrupado por módulo, com Recuperar, Manter mais dias e Esvaziar agora, e a aba Prazos por tela (quanto tempo cada tela guarda na lixeira).',
         N'tela <b>Lixeira</b> (Sistema › Monitoramento). Mostra o que foi excluído em cada tela, agrupado por módulo, com <b>Recuperar</b>, <b>Manter mais dias</b> e <b>Esvaziar agora</b>, e a aba <b>Prazos por tela</b> (quanto tempo cada tela guarda na lixeira).')
      ,('2.1', '2026-11-23', 2, 'NOVO', 'TODOS',
         N'tela Auditoria (Sistema › Monitoramento), o histórico geral do sistema, com filtros por período, usuário, tabela, registro, operação e lote, e os botões Desfazer esta operação e Desfazer o lote.',
         N'tela <b>Auditoria</b> (Sistema › Monitoramento), o histórico geral do sistema, com filtros por período, usuário, tabela, registro, operação e lote, e os botões <b>Desfazer esta operação</b> e <b>Desfazer o lote</b>.')
      ,('2.1', '2026-11-23', 3, 'MELHORIA', 'TODOS',
         N'a aba Histórico das fichas de Pessoa, Usuário e Perfil agora agrupa o que foi gravado junto, tem filtros e os botões Voltar para como estava aqui e Desfazer esta operação, sempre com prévia e motivo. O histórico da pessoa inclui contatos, dados bancários e vínculos (inclusive os já apagados); o do perfil e do usuário, as permissões.',
         N'a aba <b>Histórico</b> das fichas de Pessoa, Usuário e Perfil agora agrupa o que foi gravado junto, tem filtros e os botões <b>Voltar para como estava aqui</b> e <b>Desfazer esta operação</b>, sempre com prévia e motivo. O histórico da pessoa inclui contatos, dados bancários e vínculos (inclusive os já apagados); o do perfil e do usuário, as permissões.')
      ,('2.1', '2026-11-23', 4, 'MELHORIA', 'TODOS',
         N'a ficha de Pessoa tem os botões Desativar (sai das listas, sem prazo) e Excluir (vai para a lixeira); a lista de Pessoas tem o atalho Lixeira de Pessoas.',
         N'a ficha de Pessoa tem os botões <b>Desativar</b> (sai das listas, sem prazo) e <b>Excluir</b> (vai para a lixeira); a lista de Pessoas tem o atalho <b>Lixeira de Pessoas</b>.')
      ,('2.0', '2026-11-22', 1, 'NOVO', 'TODOS',
         N'lixeira. O botão Excluir das telas manda o registro para a lixeira, de onde ele pode ser recuperado; depois do prazo (90 dias, ajustável por tela) ele é apagado de vez. Só vai para a lixeira o que não é usado em nenhum lugar; o resto pode ser desativado, como antes.',
         N'<b>lixeira</b>. O botão Excluir das telas manda o registro para a lixeira, de onde ele pode ser recuperado; depois do prazo (90 dias, ajustável por tela) ele é apagado de vez. Só vai para a lixeira o que não é usado em nenhum lugar; o resto pode ser desativado, como antes.')
      ,('2.0', '2026-11-22', 2, 'NOVO', 'TODOS',
         N'aviso por e-mail, um dia antes, do que vai ser apagado de vez da lixeira, com a opção de manter por mais alguns dias.',
         N'aviso por e-mail, um dia antes, do que vai ser apagado de vez da lixeira, com a opção de manter por mais alguns dias.')
      ,('2.0', '2026-11-22', 3, 'NOVO', 'TODOS',
         N'desfazer pelo histórico. Dá para voltar um cadastro para como estava num ponto do histórico, desfazer uma alteração ou desfazer tudo o que um lote fez, sempre com prévia, motivo e registro de quem fez. Nada é desfeito se alguém mexeu depois no mesmo campo.',
         N'<b>desfazer pelo histórico</b>. Dá para voltar um cadastro para como estava num ponto do histórico, desfazer uma alteração ou desfazer tudo o que um lote fez, sempre com prévia, motivo e registro de quem fez. Nada é desfeito se alguém mexeu depois no mesmo campo.')
      ,('2.0', '2026-11-22', 4, 'MELHORIA', 'TODOS',
         N'o antigo botão Excluir passa a se chamar Desativar (o registro continua no histórico e nas movimentações).',
         N'o antigo botão Excluir passa a se chamar Desativar (o registro continua no histórico e nas movimentações).')
      ,('1.9', '2026-11-22', 1, 'NOVO', 'TODOS',
         N'tela de Usuários (Sistema › Segurança). Cada pessoa tem o seu usuário; o administrador inclui, muda o perfil, desativa, reinicia a senha de quem esqueceu e desbloqueia quem errou a senha várias vezes. O histórico mostra quem mudou o quê.',
         N'tela de <b>Usuários</b> (Sistema › Segurança). Cada pessoa tem o seu usuário; o administrador inclui, muda o perfil, desativa, reinicia a senha de quem esqueceu e desbloqueia quem errou a senha várias vezes. O histórico mostra quem mudou o quê.')
      ,('1.9', '2026-11-22', 2, 'NOVO', 'TODOS',
         N'tela de Perfis e permissões. O administrador marca, tela por tela, o que cada perfil pode fazer (ver, incluir, alterar, excluir, exportar e as ações especiais). Também dá para fazer exceções só para uma pessoa.',
         N'tela de <b>Perfis e permissões</b>. O administrador marca, tela por tela, o que cada perfil pode fazer (ver, incluir, alterar, excluir, exportar e as ações especiais). Também dá para fazer exceções só para uma pessoa.')
      ,('1.9', '2026-11-22', 3, 'NOVO', 'TODOS',
         N'perfis prontos Financeiro e Consulta, para começar (podem ser ajustados).',
         N'perfis prontos <b>Financeiro</b> e <b>Consulta</b>, para começar (podem ser ajustados).')
      ,('1.9', '2026-11-22', 4, 'MELHORIA', 'TODOS',
         N'a senha provisória (dada a um usuário novo ou ao reiniciar a senha) vale por 24 horas; depois disso é preciso reiniciar de novo.',
         N'a senha provisória (dada a um usuário novo ou ao reiniciar a senha) vale por 24 horas; depois disso é preciso reiniciar de novo.')
      ,('1.8', '2026-11-22', 1, 'NOVO', 'TODOS',
         N'atualização em um clique. O administrador roda um único arquivo (atualizar.cmd), que faz um backup de segurança, atualiza o banco e o programa, confere se ficou tudo funcionando e, se algo der errado, volta sozinho para a versão anterior.',
         N'atualização em um clique. O administrador roda um único arquivo (<code>atualizar.cmd</code>), que faz um backup de segurança, atualiza o banco e o programa, confere se ficou tudo funcionando e, se algo der errado, volta sozinho para a versão anterior.')
      ,('1.8', '2026-11-22', 2, 'NOVO', 'TODOS',
         N'o sistema guarda o histórico das atualizações (quando, de qual versão para qual, quanto tempo ficou fora do ar e estas notas).',
         N'o sistema guarda o histórico das atualizações (quando, de qual versão para qual, quanto tempo ficou fora do ar e estas notas).')
      ,('1.8', '2026-11-22', 3, 'MELHORIA', 'TODOS',
         N'o menu mostra só as telas que já estão prontas.',
         N'o menu mostra só as telas que já estão prontas.')
      ,('1.8', '2026-11-22', 4, 'NOVO', 'GERAL',
         N'ajuda técnica com instalação, licença, parâmetros, backup, comandos e recuperação.',
         N'ajuda técnica com instalação, licença, parâmetros, backup, comandos e recuperação.')
     ) v (VERSAO, DT_VERSAO, ORDEM, TIPO, PUBLICO, TEXTO, TEXTO_HTML);

MERGE SIS.Versao_Nota AS d
USING #CargaNota AS o
   ON d.VERSAO = o.VERSAO AND d.ORDEM = o.ORDEM
WHEN MATCHED AND (d.TIPO <> o.TIPO OR d.PUBLICO <> o.PUBLICO OR d.TEXTO <> o.TEXTO OR d.TEXTO_HTML <> o.TEXTO_HTML
                  OR d.VERSAO_NUMERO <> o.VERSAO_NUMERO OR ISNULL(d.DT_VERSAO, '19000101') <> ISNULL(o.DT_VERSAO, '19000101')) THEN
    UPDATE SET d.VERSAO_NUMERO = o.VERSAO_NUMERO, d.DT_VERSAO = o.DT_VERSAO, d.TIPO = o.TIPO, d.PUBLICO = o.PUBLICO,
               d.TEXTO = o.TEXTO, d.TEXTO_HTML = o.TEXTO_HTML
WHEN NOT MATCHED BY TARGET THEN
    INSERT (VERSAO, VERSAO_NUMERO, DT_VERSAO, ORDEM, TIPO, PUBLICO, TEXTO, TEXTO_HTML)
    VALUES (o.VERSAO, o.VERSAO_NUMERO, o.DT_VERSAO, o.ORDEM, o.TIPO, o.PUBLICO, o.TEXTO, o.TEXTO_HTML)
WHEN NOT MATCHED BY SOURCE THEN
    DELETE;

DROP TABLE IF EXISTS #CargaNota;
PRINT N'Notas das versões carregadas.';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Versao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : registro da versão do banco em [SIS].[Versao_Banco]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/11/2026
  Descrição   : ÚLTIMA instrução do MASTER (depois da finalização): grava a
                versão que acabou de ser instalada. É a ÚNICA fonte da versão do
                banco: o montar_master.py lê o número daqui para o cabeçalho
                do MASTER, e a API exige o mesmo número
                (Infra/VersaoBanco.cs, VersaoExigida).
                REGRA: toda mudança que vai para o MASTER sobe este número e o
                da API juntos.
                Em banco de desenvolvimento (_LOCAL) grava com ORIGEM
                PACOTE_LOCAL. Rodar de novo grava outra linha (histórico).

  Changelog:
    v1.0 (20/11/2026) - Criação (etapa 03d): versão 1.1 do banco.
    Versões do banco: 1.1 (20/11/2026) limite de login por computador e versão;
                      1.2 (20/11/2026) primeiro acesso da instalação;
                      1.3 (20/11/2026) SIS_Registro_Existe (anexos com o login da API);
                      1.4 (20/11/2026) fn_SIS_Usuario_Id (licença gravada pela API);
                      1.5 (20/11/2026) backup do servidor (SIS.Backup, avisos de atraso).
                      1.6 (20/11/2026) restauração de backup pela tela (SIS.Backup_Restauracao).
                      1.7 (22/11/2026) ajuda exclusiva do administrador geral (SIS_Ajuda_Geral_Obter, tela SIS_AJUDA_GERAL).
                      1.8 (22/11/2026) atualização em um clique (SIS.Atualizacao, SIS_Atualizacao_Registrar).
                      1.9 (22/11/2026) telas de Usuários e Perfis (senha provisória que vence, perfis Financeiro e Consulta).
                      2.0 (22/11/2026) histórico padrão: desfazer pela auditoria e lixeira (P20, etapa 04b).
                      2.1 (23/11/2026) telas da lixeira, do histórico e da auditoria (P20, etapa 04b2).
                      2.2 (25/11/2026) versões e aviso O que há de novo (P22, etapas 04c e 04c2).
                      2.3 (25/11/2026) Parceiros: tipos, CEP/CNPJ, pendências de cobrança e anexos (P10, P12; etapas 04d e 04d2).
                      2.4 (25/11/2026) empresas, contas bancárias, bancos, centros de custo, plano de contas em árvore e escolha com busca (P11; etapa 04e).
                      2.5 (26/11/2026) contas a pagar e a receber, pendências dos lançamentos (P17, P27), movimentação do Parceiro e parâmetros de uso (etapas 04f a 04f2e).
                      2.6 (27/11/2026) baixa e estorno, transferências, extrato e saldos, fechamento de caixa; baixa estornada não trava o lançamento (etapas 04g a 04g5).
                      2.7 (27/11/2026) agenda financeira na tela inicial (lista e calendário), Minhas preferências, tamanho das letras e tema claro/escuro (P03, P04, P06; etapas 04h a 04h4).
                      2.8 (28/11/2026) instalação de teste na CMJ: ambiente de teste (faixa, e-mails desviados com dicas de configuração) e referência da venda do Access nos lançamentos migrados (P28; etapas P28b a P28d).
                      2.9 (02/12/2026) conciliação pelo OFX: importar o extrato, conciliação automática com sugestões, confirmar/desfazer/ignorar, lançar pela linha e regras de classificação aprendidas (etapas 04i a 04i5).
                      3.0 (05/12/2026) tela Sistema › Módulos e telas: ligar e desligar com motivo e histórico, dependências entre módulos, tela só para usuários de teste e aviso de telas novas (P30).
                      3.1 (08/12/2026) feriados, ocorrências mensais, índices e reajuste, livro caixa contábil, código das telas, Enter, backup por mês (P02f).
                      3.2 (12/12/2026) ajustes do teste da Renata: integração na ficha, vencimento em dia útil, livro caixa igual ao Access desde 31/10, suprimento e reajuste (P02g).
                      3.3 (13/12/2026) custo por empresa/obra e menu Saídas (imprimir, PDF, Excel, e-mail) em todas as listas (P39, P42).
                      3.4 (15/12/2026) versão da virada: custo por plano com receitas, notas fiscais recebidas, valor atualizado, só contábil fora das listas, colunas do livro, reajuste com crédito abatido, telas de senha (P44).
                      3.5 (19/12/2026) versão da virada: melhorias da Renata (conciliação: baixar pela linha, transferência, juntar linhas, baixa automática; receitas recebidas; aplicações financeiras; livro), resumo diário e rotinas automáticas.
                      3.6 (25/12/2026) boleto Sicredi pela API, recibo, fechamento contábil, conferência diária, crédito do cliente, renegociação com juros, dados de reajuste, arquivo morto, saldo inicial corrigível, cheque em trânsito, número dos parâmetros, rotinas automáticas, grupos de e-mail e pente fino.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @Versao VARCHAR(20) = '3.6';
INSERT INTO SIS.Versao_Banco (VERSAO, ORIGEM)
VALUES (@Versao, CASE WHEN DB_NAME() LIKE N'%[_]LOCAL' THEN 'PACOTE_LOCAL' ELSE 'MASTER' END);
PRINT N'Versão do banco registrada: ' + @Versao;
GO

PRINT N'Pacote v36v concluído sem erro.';
GO

SET NOEXEC OFF;
GO
