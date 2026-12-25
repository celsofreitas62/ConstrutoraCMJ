# Notas da versão do SisCMJ

Fonte única das notas de cada versão (o que foi corrigido e o que é novo), em linguagem simples, para a CMJ ler.
O `api\publicar.cmd` copia a seção da versão do pacote para `NOTAS_DA_VERSAO.txt`; o `atualizar.cmd` mostra e grava no banco (`SIS.Atualizacao`), base da futura tela **Sistema › Versões** (pedido P22).
**Regra**: toda versão nova ganha a sua seção aqui **antes** de publicar (o publicar recusa pacote sem nota). Título da seção = versão do banco (`## 1.8 (22/11/2026)`). Itens começam por **Novo:**, **Melhoria:** ou **Correção:**.

## 3.6 (25/12/2026)
- Novo: **boleto do Sicredi pelo SisCMJ** (Cobrança › Boletos, COB-0001): emitir com prévia, imprimir ou baixar em PDF com código de barras e QR Code PIX, cancelar, enviar por e-mail a um ou a vários clientes e acompanhar cada boleto pela linha do tempo. O registro no banco começa quando o convênio da empresa for ligado; até lá, os boletos continuam sendo feitos no site do Sicredi.
- Novo: **boletos pagos** com baixa automática no contas a receber, na data do crédito. O que não fecha com a parcela fica pendente para conferir.
- Novo: **segunda via do boleto vencido**, com a multa e os juros até o dia escolhido, no PDF e no e-mail.
- Novo: tela **Cobrança › Convênios** (COB-0002) e, na ficha do lançamento, a marca **Boleto do site**: a parcela que já tem boleto feito no site do Sicredi não recebe outro.
- Novo: **recibo de recebimento** em PDF, na baixa e na aba Baixas do lançamento, para imprimir, baixar ou enviar por e-mail. Preencha a cidade e o endereço na ficha da empresa, para saírem no recibo.
- Novo: tela **Financeiro › Fechamento contábil** (FIN-0016): o que falta no mês em cada empresa, fechar e reabrir o mês e baixar o pacote de arquivos para a contabilidade.
- Novo: tela **Financeiro › Conferência diária** (FIN-0017): toda manhã o sistema procura possíveis erros nos lançamentos e avisa por e-mail só os casos novos. Ele não corrige nada sozinho. O primeiro e-mail traz também casos antigos, vindos do Access.
- Novo: **cliente que paga mais que a parcela**: a sobra vira crédito dele, para usar em outra parcela na mesma empresa. Os créditos ficam na tela **Financeiro › Créditos de clientes** (FIN-0018).
- Novo: **renegociar parcelas em atraso** (botão **Renegociar**, só para administradores): junta parcelas da mesma compra em novas parcelas, com a multa e os juros, com prévia, desfazer e demonstrativo em PDF para assinar.
- Novo: **dados de reajuste na venda nova**: o botão **Dados de reajuste**, na aba Parcelas, informa o índice e a data-base. A tela do reajuste mostra as vendas que ainda estão sem esses dados.
- Novo: tela **Financeiro › Arquivo morto** (FIN-0010): consulta dos lançamentos antigos do Access, com filtros, PDF, Excel e e-mail, e **Retornar ao movimento** para os administradores.
- Novo: **Corrigir saldo inicial** na ficha da conta bancária, mesmo com movimento, com prévia e motivo.
- Novo: **cheque em trânsito** (Bancos › Extrato e saldos): o cheque emitido antes do saldo inicial e ainda não descontado passa a contar no saldo e entra na conciliação, sem mudar a data dele.
- Novo: **Corrigir parceiro** em lançamento já baixado, sem precisar estornar (só para administradores, com motivo).
- Novo: **documentos**: aviso de conta sem nota fiscal e de anexo que vai vencer, no quadro Documentos da tela inicial e por e-mail. No plano de contas, a marca **Dispensa nota fiscal** tira o aviso das contas que não têm nota.
- Novo: na conciliação, o sistema sugere os **recebimentos que somam a linha do extrato**. Nada é conciliado sem o seu clique.
- Novo: **número em cada parâmetro**. O número aparece nas telas, na ajuda e nos e-mails internos, e a tela Parâmetros de uso procura por ele.
- Novo: tela **Sistema › E-mails › Grupos de e-mail** (SIS-0012), para os administradores: quem recebe cada aviso do sistema.
- Novo (só para o administrador geral): tela **Sistema › Configuração › Rotinas automáticas** (SIS-0005): ligar, desligar, mudar o horário, executar agora e ver o histórico das execuções.
- Melhoria: no **resgate de aplicação** (FIN-0015), digite o valor creditado no extrato: o sistema calcula o principal, e o crédito bate com a linha do banco.
- Melhoria: os e-mails a clientes e a terceiros levam no fim os **contatos da empresa** (ficha da empresa, aba Rodapé dos e-mails).
- Melhoria: se outra pessoa alterou a mesma ficha enquanto você editava, o sistema avisa antes de gravar por cima.
- Melhoria: avisos de baixa ou transferência **repetida** e de data **anterior ao saldo inicial** da conta.
- Melhoria: vencimento em **dia sem banco**, pago até o próximo dia útil, não cobra mais multa nem juros.
- Melhoria: intervalo **Semestral** ao gerar parcelas; o lançamento de uma ocorrência mensal pode ser alterado e cancelado na ficha; o livro caixa abre mais rápido.
- Correção: **estornar** uma baixa ou transferência anterior ao saldo inicial da conta mudava o saldo de hoje; agora não muda mais.
- Correção: os **parceiros que vieram do Access** estavam sem o tipo; agora aparecem como cliente, fornecedor ou funcionário, conforme a marca que já tinham.
- Correção: o botão **Imprimir** do menu Saídas não abria a impressão.
- Correção: o botão **?** não abria a ajuda em cinco telas do Financeiro (FIN-0011 a FIN-0015).

## 3.5 (19/12/2026)
- Novo: em **Bancos › Conciliação**, a **baixa automática**: depois de importar o extrato (OFX), o sistema mostra os recebimentos que têm **uma única conta a receber** em aberto com o mesmo valor, da mesma empresa e com vencimento próximo. Você confere a lista e clica em **Baixar as marcadas**. Nada é baixado sem a sua confirmação. Também há o botão **Baixa automática** e a aba **Baixas automáticas**, com **Estornar a baixa automática** se a conta não era aquela.
- Novo: na linha do extrato, **Baixar conta a pagar / a receber**: baixa a conta que já está no sistema, em aberto, na data e na conta do extrato, e concilia.
- Novo: na linha do extrato, **Transferência**: para resgate e aplicação financeira e transferência entre contas do grupo (não entra como receita nem despesa). A regra de classificação pode ser do tipo transferência.
- Novo: **Juntar com outras linhas**: várias linhas do extrato conciliadas com um movimento só do sistema.
- Melhoria: a baixa de várias contas de uma vez sai com **uma saída no banco para cada conta**, como o banco mostra no extrato (o cheque continua com uma saída só).
- Melhoria: na importação do OFX, quando a aplicação tem o mesmo número da conta corrente, o extrato vai para a **conta corrente**.
- Novo: tela **Financeiro › Receitas recebidas** (FIN-0014): as receitas recebidas no mês por empresa e cliente, para mandar ao contador, com Excel (inclusive um arquivo por empresa).
- Novo: tela **Financeiro › Aplicações financeiras** (FIN-0015): o resgate numa gravação só (rendimento, IR retido e transferência para a corrente) e o demonstrativo do trimestre para o IR e a CSLL.
- Melhoria: no **livro caixa contábil**, a entrada automática de contrapartida ("Pagamento pelo banco") só entra quando o pagamento foi pela **conta padrão da empresa** do lançamento.
- Melhoria: a dica dos campos obrigatórios não começa mais com "Obrigatório." quando o campo já está preenchido.
- Novo (GERAL): **resumo diário por e-mail** às 07:30 para o administrador geral e a administradora: erros, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.
- Correção (GERAL): as rotinas automáticas **limpeza da lixeira**, **geração das ocorrências mensais** e **conferência das entregas do livro caixa** não rodavam; agora rodam todo dia.

## 3.4 (15/12/2026)
- Novo: na tela **Financeiro › Custo por empresa/obra**, a aba **Receitas e despesas (por plano)**: receitas, despesas e saldo de cada conta do plano, com o **Anterior**, o **No período** e o **Total**. As **permutas** aparecem à parte e ficam fora do total, como no Access.
- Novo: tela **Financeiro › Notas fiscais recebidas** (FIN-0012): a relação das notas fiscais da obra ou da empresa no período, com imprimir, PDF, Excel e e-mail.
- Novo: na ficha da conta a receber, o botão **Valor atualizado** (FIN-0013): simula quanto vale hoje uma parcela vencida, corrigida pelo índice, com multa e juros. É só um cálculo: não muda nada no lançamento.
- Melhoria: as listas de **contas a pagar e a receber** e a **movimentação do parceiro** não mostram mais os lançamentos **só contábil** (que não entram no extrato do cliente). Para vê-los, use o filtro **Só contábil**. Eles continuam no livro caixa contábil.
- Melhoria: o **livro caixa contábil** mostra as colunas **Data, Documento, Complemento, Parceiro, Entrada, Saída e Saldo**; a conta, o plano e o centro de custo ficam em letra menor embaixo do complemento.
- Correção: no **reajuste das parcelas de venda**, a parcela que tem só um **crédito abatido** (sem pagamento em dinheiro) passa a ser reajustada: o valor do contrato é corrigido e o crédito continua abatendo.
- Melhoria: nas telas de **primeiro acesso** e de **troca de senha**, as explicações ficam fixas abaixo dos campos (não cobrem mais o campo de cima), a lista das **regras da senha** é conferida enquanto se digita e há a opção **Mostrar as senhas digitadas**.

## 3.3 (13/12/2026)
- Novo: tela **Financeiro › Custo por empresa/obra** (FIN-0011), o relatório "Custo empresa fornec." do Access: despesas pagas da obra ou da empresa no período, com o **Anterior**, o **No período** e o **Total**; visão **analítica** (cada pagamento, com o acumulado) e **sintética** (por conta do plano). Até a virada os valores são os mesmos do Access.
- Novo: menu **Saídas** em todas as listas e relatórios: **Imprimir**, **Baixar PDF**, **Baixar Excel** e **Enviar por e-mail** (escolhendo os destinatários: usuários, grupos de e-mail ou os contatos do parceiro, ou digitando o endereço). Sai o que está na tela, com os filtros usados.
- Melhoria: o Excel agora é uma **planilha de verdade** (.xlsx): números e datas que dão para somar e filtrar, total e uma aba com os filtros usados (antes era um arquivo .csv).
- Melhoria (GERAL): toda impressão, PDF, Excel e e-mail tirado pelo menu Saídas fica **registrado** (quem tirou, de qual tela, quantas linhas e para quem foi). As ações **Imprimir** e **Enviar** podem ser dadas ou tiradas por tela, em Perfis e Usuários.

## 3.2 (12/12/2026)
- Novo: na ficha da conta a pagar e a receber, o campo **Contabilidade**: **Integra** (vai para a contabilidade e para o livro caixa), **Só contábil** ou **Não integra** (por exemplo, pagamento sem nota fiscal).
- Novo: na aba Parcelas, o vencimento que cai em **sábado, domingo ou feriado bancário** ganha um aviso ("Cai em sábado. Usar 14/12") e o botão **Ajustar todas**, pela regra da empresa (próximo dia útil ou dia útil anterior).
- Melhoria: o **livro caixa contábil** começa com o **saldo de 31/10/2026** de cada empresa (o mesmo do Access e do contador) e, de novembro até a virada, mostra as **mesmas linhas do Access**, inclusive a contrapartida dos pagamentos feitos pelo banco. Depois da virada, as linhas vêm do SisCMJ e a contrapartida é gerada sozinha.
- Melhoria: os lançamentos **só contábil** pagos também entram no livro caixa, como no Access.
- Correção: o **suprimento de caixa** (pagamento sem nota fiscal em cheque) vai para o livro da **empresa da conta do cheque** e não mostra mais o nome do parceiro.
- Correção: no **reajuste das parcelas de venda**, o índice de novembro passa a valer a partir das parcelas de **dezembro** (antes, de janeiro).
- Correção (GERAL): num banco restaurado de outro computador, anexar arquivos, o histórico, o desfazer e a lixeira falhavam (dono do banco); a restauração de teste agora acerta isso sozinha.

## 3.1 (08/12/2026)
- Novo: **código de cada tela** (por exemplo, **FIN-0008** = Livro caixa contábil), em cinza ao lado do caminho; clicar copia. Para pedir uma melhoria ou avisar um problema, basta informar o código. Ele aparece também na janela de erro, no rodapé do que for impresso e no título da ajuda.
- Novo: a **busca do topo** abre a tela pelo código (**FIN-0008** ou só **fin8**) ou por parte do nome (**livro caixa**), só entre as telas que o usuário pode abrir. A busca de clientes e documentos continua para depois.
- Melhoria (GERAL): a tela **Sistema › Módulos e telas** mostra e procura pelo código de cada tela.
- Melhoria: na digitação, o **Enter passa para o próximo campo** (como o Tab) em todas as fichas e janelas; no último campo ele vai ao botão Gravar, sem gravar. Quem preferir o jeito antigo desliga em **⚙ Minhas preferências › Digitação**.
- Novo: a **tela inicial mostra a projeção das ocorrências mensais**: os meses das contas que se repetem e ainda não foram lançados aparecem como **Projeção** (linha roxa), entram nos totais e no saldo previsto e abrem a ficha da ocorrência. A caixa **Incluir projeção** liga e desliga, e a escolha fica gravada nas preferências.
- Correção: ao trocar de período depressa na tela inicial, os totais de um período anterior podiam aparecer no lugar dos certos.
- Novo: **Cadastros › Feriados**: feriados fixos, móveis (pela Páscoa) e de data única, por cidade ou de banco; o sistema monta sozinho o calendário de **dias úteis** e avisa por e-mail quando ele estiver acabando. Os vencimentos que caem em fim de semana ou feriado podem ser ajustados para o dia útil.
- Novo: **Financeiro › Ocorrências mensais** (contas que se repetem: aluguel, salários, impostos…): cadastro com a regra de repetição, prévia dos meses e lançamento em contas a pagar/receber; as do Access já vêm migradas. Uma rotina diária lança sozinha as que chegaram e avisa por e-mail o que lançou e o que não conseguiu; o valor da ocorrência pode ser atualizado na baixa.
- Novo: **Cadastros › Índices de reajuste** (INCC-M e IGP-M): todo mês se digita a variação publicada e o sistema calcula o número-índice com **4 casas**, como a CMJ faz à mão. O botão **Configurar índice** (administrador) muda as casas de cada índice.
- Novo: **Financeiro › Reajuste das parcelas de venda**: prévia e reajuste das parcelas em aberto pelo índice do mês (vencidas e a vencer, como no Access), com desfazer, histórico e a **planilha do mês seguinte** em Excel, uma por empresa. A parcela em processo judicial (Maui) fica fora do reajuste automático.
- Novo: **Financeiro › Livro caixa contábil**: o livro de cada empresa (como o Extrato Movimento Contábil do Access: só os lançamentos integrados), resumo com os saldos, impressão, **planilha em Excel por empresa** com as colunas do Access (data do pagamento, histórico, documento, complemento, parceiro, débito e crédito), saldos de abertura e o **registro das entregas ao contador** (em mãos ou por e-mail), com aviso quando uma entrega fica desatualizada.
- Novo: no livro caixa, a **contrapartida** dos pagamentos feitos pelo banco e o **suprimento de caixa** dos pagamentos sem nota fiscal (cheque ou saque com cartão) passam a ser gerados sozinhos, a partir da data da virada.
- Novo: no dia **7** de cada mês, se o livro caixa do mês anterior de alguma empresa ainda não foi registrado como entregue ao contador, sai um **e-mail de aviso** (o dia fica no parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE).
- Novo: na ficha da empresa, a marcação **Vai para a contabilidade (livro caixa contábil)** (administrador): só as empresas marcadas entram no livro caixa. Construtora, Holding, Orion, Opera e Music já vêm marcadas.
- Melhoria (GERAL): o **backup diário das 23h** também é copiado para a pasta do Google Drive da CMJ, separado por **ano_mês**; quanto tempo guardar (no servidor e no Google Drive) é decisão da empresa, na tela de parâmetros (padrão: 7 dias no servidor e o último mês no Google Drive).
- Correção: na tela do livro caixa, trocar de empresa logo depois de mostrar "Todas" podia deixar o livro de "Todas" no lugar e recusar a entrega.

## 3.0 (05/12/2026)
- Novo: tela **Sistema › Módulos e telas** (só o administrador geral): liga e desliga cada módulo e cada tela do menu, sem comando nenhum. Desligar só esconde: nenhum dado é apagado, e ao ligar de novo tudo volta como estava.
- Novo: tela **só para teste**: uma tela nova pode ficar visível só para os **usuários de teste** (marcados na própria tela) e para o administrador geral, antes de ser liberada para todos.
- Novo: antes de gravar, a tela mostra **o que muda junto** (módulos que dependem uns dos outros, como Bancos e Financeiro) e **quantos usuários perdem o acesso**; o **motivo** de cada decisão fica no histórico da tela.
- Novo: **telas novas esperando liberação**: as telas que chegam numa versão nova vêm desligadas; o administrador geral recebe o aviso depois de entrar (junto do "O que há de novo") e decide ligar, deixar só para teste ou manter desligada.
- Melhoria: módulo fora da licença aparece com cadeado e não pode ser ligado; tela ainda em construção não pode ser ligada.

## 2.9 (02/12/2026)
- Novo: tela **Bancos › Conciliação**: importe o extrato do banco em arquivo **OFX** (um ou vários de uma vez, ou lendo a pasta da empresa). O sistema reconhece a conta pelo próprio arquivo, recusa arquivo e linha já importados e mostra lado a lado o saldo do banco e o do sistema.
- Novo: **conciliação automática**: cada linha do extrato é comparada com os pagamentos, recebimentos e transferências do sistema (mesmo valor, data próxima e número do documento ou do cheque). Quando só existe um par possível, ela concilia sozinha; quando há mais de um, mostra as sugestões com a confiança (alta ou média).
- Novo: nas linhas do extrato é possível **confirmar** pela sugestão ou procurando outros movimentos (inclusive vários movimentos que somam o valor da linha, como a liquidação de cobrança), **aceitar de uma vez as de alta confiança**, **desfazer**, **ignorar** (a devolução do banco é ignorada em par, a saída junto com a volta) e **voltar a pendente**, sempre com o motivo guardado.
- Novo: **Lançar pela linha**: tarifa, IOF, PIX avulso e outras linhas sem par no sistema viram um lançamento já pago ou recebido e conciliado, sem precisar sair da tela.
- Novo: **regras de classificação**: ao lançar uma linha, o sistema aprende a conta do plano e o centro de custo para as próximas com o mesmo histórico. As regras também podem ser criadas e alteradas à mão, e o botão **Lançar pelas regras** lança várias linhas de uma vez. O lançamento automático já na importação fica desligado e pode ser ligado em Parâmetros de uso (BANCO_REGRA_LANCAR_AUTOMATICO).
- Novo: na ficha da conta bancária, campo **Parceiro padrão na conciliação** (normalmente o próprio banco), usado nos lançamentos feitos pela linha do extrato.
- Melhoria: movimento conciliado fica **travado**: para estornar a baixa ou mexer na transferência, é preciso primeiro desfazer a conciliação.
- Melhoria: a tela de saldos avisa quando uma conta que concilia está **sem conciliar** há mais dias do que o definido em Parâmetros de uso (BANCO_CONCILIA_ATRASO_DIAS).

## 2.8 (28/11/2026)
- Novo: **ambiente de teste** para a instalação de homologação na CMJ: faixa amarela "AMBIENTE DE TESTE" no alto de todas as telas (também no login e na impressão) e "[TESTE]" no título da aba do navegador, para ninguém confundir com o sistema oficial.
- Novo: no ambiente de teste, **todos os e-mails do sistema vão só para os endereços da equipe de teste**, com "[TESTE]" no assunto e um quadro no topo dizendo para quem o e-mail iria de verdade. Nenhum e-mail sai para cliente ou fornecedor.
- Novo: **dicas de configuração** nos e-mails do teste: cada e-mail mostra o que pode ser configurado nele (quem recebe, qual parâmetro liga ou desliga, em que tela mexer). A administradora pode desligar as dicas em Parâmetros de uso (AMBIENTE_TESTE_DICAS).
- Novo: as parcelas de venda que vieram do Access guardam a **venda de origem** (imóvel, obra, cliente e parcela, como estavam no Access). Aparece na ficha do lançamento ("Do Access: ...") e vai servir para ligar as parcelas ao contrato e à unidade no módulo de vendas.

## 2.7 (27/11/2026)
- Novo: **tela inicial = Agenda financeira**: o que vence a pagar e a receber no período (semana, quinzena, mês, bimestre, trimestre, quadrimestre, ano, vários anos ou datas escolhidas), com as setas para andar de período e o botão Hoje. A barra mostra **D** (a pagar, em vermelho), **C** (a receber, em azul), o **Saldo** e o **saldo previsto** no fim do período.
- Novo: quadro **Em atraso** (o que venceu e não foi pago ou recebido, de qualquer data): clique para ver só ele.
- Novo: lista da agenda por dia, com o dia de hoje em destaque e os totais de cada dia; clique na linha para abrir o lançamento, e o Voltar da ficha traz de volta ao mesmo ponto da agenda. Exportar Excel de todo o período.
- Novo: **calendário da agenda**: os botões Lista | Calendário mostram os totais D, C e S de cada dia (semana, quinzena, mês) ou de cada mês (bimestre ao ano, e uma faixa por ano em vários anos), com hoje em destaque, as vencidas marcadas e o fundo mais forte nos dias de maior saída. Passe o mouse para ver as 3 maiores contas e clique no quadro para ver a lista dele; o Voltar sobe um nível por vez até o calendário. Em Minhas preferências, escolha se a tela inicial abre em lista ou em calendário.
- Novo: **atalhos rápidos** na tela inicial (+ conta a pagar, + conta a receber, extrato, fechamento de caixa, transferência), só para quem tem a permissão.
- Novo: permissão **Ver totais** da agenda: sem ela, a pessoa vê as contas uma a uma, mas não os valores somados.
- Novo: **Minhas preferências** (botão ⚙ no alto de qualquer tela): cada pessoa escolhe como a tela inicial abre (período, mostrar também o já pago, saldo previsto). O padrão da empresa fica em Parâmetros de uso.
- Melhoria: a agenda lembra neste computador o último período usado e se atualiza sozinha de tempos em tempos enquanto está aberta.
- Melhoria: **voltar ao início de qualquer tela** pelo item 🏠 Início no alto do menu; o caminho acima do título (ex.: Início › Sistema › Configuração) virou atalho: clique num pedaço para abrir aquele grupo no menu.
- Novo: **tamanho das letras** em Minhas preferências (Pequeno, Normal, Grande, Muito grande), para cada pessoa.
- Novo: botão **☰** no alto para recolher o menu lateral e deixar a tela mais larga (útil em notebook); o sistema lembra a escolha no computador.
- Novo: **tema claro ou escuro** em Minhas preferências: seguir o Windows (troca sozinho junto com ele), sempre claro ou sempre escuro, para cada pessoa. Na impressão e no PDF vale sempre o claro.
- Melhoria: cores revistas para leitura mais fácil (contraste conferido nos dois temas); o vermelho dos valores a pagar ficou um pouco mais escuro.

## 2.6 (27/11/2026)
- Novo: **pagar e receber (baixa)**: na ficha do lançamento, o botão Pagar/Receber em cada parcela ou "Baixar marcadas"; na lista de contas, marque várias parcelas (até de parceiros diferentes) e baixe tudo de uma vez. A janela já sugere a conta, a forma de pagamento, os juros e a multa dos atrasados (com carência) e aceita desconto, tarifa e pagamento parcial.
- Novo: proteções na baixa: data fora do período liberado, mês fechado, caixa já fechado, pendência que bloqueia o pagamento e desconto acima do limite só passam com a permissão certa e um motivo, que fica registrado.
- Novo: **estornar uma baixa** pela aba Baixas da ficha, com data e motivo; quando o pagamento foi feito em lote, o sistema avisa e estorna o lote inteiro, com a tarifa.
- Melhoria: uma baixa **estornada** não trava mais o lançamento: dá para alterar a parcela e o valor e para cancelar. Excluir continua proibido para quem já teve qualquer baixa, para guardar o histórico.
- Novo: tela **Extrato e saldos** (Bancos): o saldo de cada conta numa data (saldo, limite, disponível, último movimento, fechamento de caixa atrasado) e o extrato da conta com o saldo linha a linha; clique na origem para abrir o lançamento ou a transferência. Na ficha e na lista de contas há o atalho "Ver extrato".
- Novo: tela **Transferências** (Bancos): transferir entre contas com aviso de saldo insuficiente, de transferência entre empresas e de data retroativa; estornar com prévia.
- Novo: tela **Fechamento de caixa** (Bancos): o sistema mostra o saldo calculado, você digita o valor contado ou conta pelas cédulas e moedas, e a diferença aparece na hora; com diferença, informa o motivo e, se tiver permissão, lança o ajuste. O último fechamento pode ser reaberto com motivo (o ajuste é desfeito).

## 2.5 (26/11/2026)
- Novo: telas **Contas a pagar** e **Contas a receber** (Financeiro), com os contadores no topo (vencidas, vencem hoje, a vencer e total em aberto; clique para filtrar), busca, filtros por situação, período (vencimento, emissão ou competência), empresa, parceiro, centro de custo, conta do plano e documento, visão por parcela ou por lançamento e o total do filtro.
- Novo: **Meus filtros**: cada usuário salva os filtros que usa sempre (ex.: "Vencidos da CMJ") e pode marcar um para a tela já abrir com ele. Sem filtro marcado, a tela abre com os últimos filtros usados.
- Novo: **Exportar Excel** das contas a pagar e a receber com todas as linhas do filtro.
- Novo: **ficha do lançamento**: incluir e alterar contas a pagar e a receber com as parcelas (botão "Gerar parcelas" pelo nº de parcelas, 1º vencimento e intervalo), cancelar com motivo, excluir para a lixeira, copiar um lançamento, e as abas Parcelas, Baixas, Anexos e Histórico. Clique na linha da lista para abrir; "+ Incluir" abre um novo.
- Novo: **pendências dos lançamentos**: o sistema aponta sozinho o que falta resolver nas contas em aberto (sem centro de custo, sem conta do plano, sem número de documento, conta a pagar acima de um valor sem anexo, cliente sem cadastro completo para cobrança, parcela vencida há muitos dias), e você também pode marcar pendências ("aguardando nota fiscal", "conferir com o contador"...) com responsável e previsão. Algumas pendências podem impedir o pagamento até serem resolvidas. As regras e os tipos de pendência são configuráveis.
- Novo: na lista de contas, os contadores **Com pendência** e **Minhas pendências**, o filtro por pendência e uma etiqueta na linha que mostra as pendências ao passar o mouse (vermelha quando a previsão já passou). Na ficha, o quadro **Pendências** diz como resolver cada uma e leva direto ao campo certo.
- Novo: tela **Tipos de pendência** (Financeiro), para criar os tipos que a empresa usa e dizer quais bloqueiam o pagamento.
- Melhoria: a conferência de CPF/CNPJ ficou mais rápida nas listas.
- Novo: aba **Movimentação** na ficha do Parceiro: o que ele tem a pagar e a receber em aberto, o vencido, o total pago ou recebido nos últimos 12 meses com a média por mês e a data do último pagamento; a lista das parcelas abre o lançamento, e os botões "+ Contas a pagar" e "+ Contas a receber" já trazem o parceiro escolhido.
- Novo: tela **Parâmetros de uso** (Sistema › Configuração), para os administradores ajustarem os avisos ao lançar, as pendências automáticas, a trava de datas e a lista de contas. Antes de gravar, a tela mostra o efeito (ex.: quantos lançamentos passam a ter uma pendência) e, quando a mudança afrouxa uma proteção, pede o motivo, que fica no histórico do parâmetro.
- Novo: **avisos contra erro de digitação** ao gravar um lançamento: o sistema mostra o que parece erro (valor fora da média, documento repetido, datas distantes...) e só grava depois de você marcar "Estou ciente"; o que é bloqueio não deixa gravar.

## 2.4 (25/11/2026)
- Novo: telas de **Empresas** (Cadastros), com busca na Receita pelo CNPJ e no CEP, logomarca, anexos (contrato social, certidões com validade) e as abas das contas bancárias e dos centros de custo da empresa.
- Novo: **rodapé dos e-mails por empresa**: um texto livre com os contatos (e-mails, telefones, site), com prévia de como vai aparecer.
- Novo: telas de **Contas bancárias** e de **Bancos** (Bancos). Depois que a conta tem movimento, a empresa, o tipo e o saldo inicial não mudam mais; o saldo inicial também não muda em mês fechado.
- Novo: tela de **Centros de custo** (Cadastros), com a **data de encerramento** (obra entregue): depois dela, lançamento novo no centro é bloqueado ou avisado, conforme a configuração.
- Novo: **Plano de contas em árvore** (grupo › subgrupo › conta), com busca, quantidade de lançamentos em cada item e a ficha ao lado para incluir, alterar, desativar e ver o histórico.
- Novo: **escolha com busca** de conta do plano, centro de custo e conta bancária: digite parte do nome ou o número e escolha na lista.
- Novo: na ficha do Parceiro, a **conta do plano** e o **centro de custo padrão**, que já vão vir escolhidos nos lançamentos dele.

## 2.3 (25/11/2026)
- Novo: o cadastro de Pessoas passa a se chamar **Parceiros** (o nome pode ser trocado em parâmetro). Cada parceiro pode ter vários **tipos** ao mesmo tempo (cliente, fornecedor, funcionário, corretor e outros que a empresa criar).
- Novo: tela **Tipos de parceiro** (Cadastros), para criar e organizar os tipos.
- Novo: na lista de Parceiros, o filtro por tipo, a marcação **Pendências de cadastro** (clientes com parcela em aberto cujo cadastro ainda não serve para boleto) e a coluna **Cobrança**, que diz o que falta.
- Novo: na ficha, o **CEP preenche o endereço** e o **CNPJ preenche razão social, nome fantasia e endereço** (pela internet; pergunta antes de trocar o que já foi digitado).
- Novo: aba **Anexos** na ficha do parceiro (contratos, documentos, certidões), com validade e aviso de vencido.
- Melhoria: nos contatos, a **finalidade** (cobrança, compras ou financeiro); escolher cobrança já marca o contato para receber boletos.
- Melhoria: endereço com **número e complemento** em campos próprios, como o banco exige no boleto.

## 2.2 (25/11/2026)
- Novo: tela **Versões** (Sistema › Monitoramento). A aba **Notas** mostra, versão por versão, o que é novo, o que melhorou e o que foi corrigido, com busca e exportação; a aba **Histórico** (só administrador) mostra quando cada atualização foi feita, de qual versão para qual e quanto tempo o sistema ficou fora do ar.
- Novo: aviso **O que há de novo**. Depois de uma atualização, cada usuário vê uma vez, logo depois de entrar, o resumo das novidades, com os botões **Entendi** e **Ver todas as versões**.
- Novo: a versão mostrada no topo das telas passa a abrir a tela de Versões.
- Novo: quando o sistema é atualizado, a nota da versão é enviada por e-mail ao grupo de aviso de versões.
- Melhoria: a tela de casos da migração mostra o rótulo **abatimento de parcela** nos créditos que abatem a parcela.

## 2.1 (23/11/2026)
- Novo: tela **Lixeira** (Sistema › Monitoramento). Mostra o que foi excluído em cada tela, agrupado por módulo, com **Recuperar**, **Manter mais dias** e **Esvaziar agora**, e a aba **Prazos por tela** (quanto tempo cada tela guarda na lixeira).
- Novo: tela **Auditoria** (Sistema › Monitoramento), o histórico geral do sistema, com filtros por período, usuário, tabela, registro, operação e lote, e os botões **Desfazer esta operação** e **Desfazer o lote**.
- Melhoria: a aba **Histórico** das fichas de Pessoa, Usuário e Perfil agora agrupa o que foi gravado junto, tem filtros e os botões **Voltar para como estava aqui** e **Desfazer esta operação**, sempre com prévia e motivo. O histórico da pessoa inclui contatos, dados bancários e vínculos (inclusive os já apagados); o do perfil e do usuário, as permissões.
- Melhoria: a ficha de Pessoa tem os botões **Desativar** (sai das listas, sem prazo) e **Excluir** (vai para a lixeira); a lista de Pessoas tem o atalho **Lixeira de Pessoas**.

## 2.0 (22/11/2026)
- Novo: **lixeira**. O botão Excluir das telas manda o registro para a lixeira, de onde ele pode ser recuperado; depois do prazo (90 dias, ajustável por tela) ele é apagado de vez. Só vai para a lixeira o que não é usado em nenhum lugar; o resto pode ser desativado, como antes.
- Novo: aviso por e-mail, um dia antes, do que vai ser apagado de vez da lixeira, com a opção de manter por mais alguns dias.
- Novo: **desfazer pelo histórico**. Dá para voltar um cadastro para como estava num ponto do histórico, desfazer uma alteração ou desfazer tudo o que um lote fez, sempre com prévia, motivo e registro de quem fez. Nada é desfeito se alguém mexeu depois no mesmo campo.
- Melhoria: o antigo botão Excluir passa a se chamar Desativar (o registro continua no histórico e nas movimentações).

## 1.9 (22/11/2026)
- Novo: tela de **Usuários** (Sistema › Segurança). Cada pessoa tem o seu usuário; o administrador inclui, muda o perfil, desativa, reinicia a senha de quem esqueceu e desbloqueia quem errou a senha várias vezes. O histórico mostra quem mudou o quê.
- Novo: tela de **Perfis e permissões**. O administrador marca, tela por tela, o que cada perfil pode fazer (ver, incluir, alterar, excluir, exportar e as ações especiais). Também dá para fazer exceções só para uma pessoa.
- Novo: perfis prontos **Financeiro** e **Consulta**, para começar (podem ser ajustados).
- Melhoria: a senha provisória (dada a um usuário novo ou ao reiniciar a senha) vale por 24 horas; depois disso é preciso reiniciar de novo.

## 1.8 (22/11/2026)
- Novo: atualização em um clique. O administrador roda um único arquivo (`atualizar.cmd`), que faz um backup de segurança, atualiza o banco e o programa, confere se ficou tudo funcionando e, se algo der errado, volta sozinho para a versão anterior.
- Novo: o sistema guarda o histórico das atualizações (quando, de qual versão para qual, quanto tempo ficou fora do ar e estas notas).
- Melhoria: o menu mostra só as telas que já estão prontas.
- Novo (só para o administrador geral): ajuda técnica com instalação, licença, parâmetros, backup, comandos e recuperação.
