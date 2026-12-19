# Guia da Renata – o que fazer e conferir na virada

<!-- Fonte única do guia (P33b3, pedido do Celso em 06/12/2026). Cada etapa que
     criar algo que a Renata precisa fazer ou conferir na virada acrescenta uma
     linha aqui e gera o .docx de novo:
       python docs/virada/gerar_guia_virada.py <raiz do projeto>
     Formato das linhas: "- [quem] texto" (quem = Renata, Celso, Renata e Celso,
     CMJ). Onde fica a tela: use "Menu › Tela". -->

Para: Renata (administradora do sistema). A "virada" é o dia em que a CMJ deixa o Access e passa a usar o SisCMJ oficialmente. Este guia junta tudo o que você precisa fazer ou conferir antes, no dia e logo depois. Marque cada item quando fizer e anote o que achar na coluna da direita. Na dúvida, fale com o Celso antes de mexer.

## Antes da virada

- [Renata] Responder e devolver o questionário do reajuste das parcelas de venda (`CashBookCMJ\Reajuste_INCC\Perguntas_Reajuste_INCC_CMJ_P33a.docx`).
- [Renata] Responder e devolver o questionário do livro caixa contábil (`CashBookCMJ\Livro_Caixa\Perguntas_Livro_Caixa_CMJ_P33b.docx`), com o nome e o e-mail do contador (ou do escritório de contabilidade) que recebe o livro.
- [Renata] Corrigir no Access a data da venda 13514 (está 30/04/2057), para a migração do dia já trazer a data certa. (Feito em 15/12.)
- [Renata] Dar ao Celso os saldos de abertura do livro caixa de cada empresa (e de cada conta, se o contador usar por conta), na data combinada com o contador.

## No dia da virada

- [Renata] Informar o saldo de cada conta bancária e de cada caixa no dia da virada, igual ao extrato do banco (Bancos › Contas bancárias, em cada conta).
- [Renata] Cadastrar o e-mail do contador no grupo de e-mail CONTABILIDADE (Sistema › E-mails › Grupos de e-mail). É para esse grupo que o sistema manda o livro caixa contábil com a planilha anexada. Conferir: o e-mail está escrito certo e o grupo está ativo.
- [Renata] Conferir os saldos de abertura do livro caixa (Financeiro › Livro caixa contábil, aba Saldos de abertura): um por empresa (ou por conta), com a data e o valor que o contador passou.
- [Renata] Conferir os e-mails dos grupos de avisos do sistema (Sistema › E-mails › Grupos de e-mail): "Avisos do sistema" (SISTEMA_AVISO), aviso da lixeira (LIXEIRA_AVISO) e aviso de versão nova (VERSAO_AVISO). Devem estar o seu e o do Celso (ou os que a CMJ escolher). O SISTEMA_AVISO recebe também o **resumo diário** das 07:30 (versão 3.5).
- [Renata e Celso] Conferir a geração automática das ocorrências mensais ligada (Sistema › Parâmetros de uso, FIN_OCORRENCIA_AUTO_ATIVA = S; o script da virada liga). Só no banco definitivo: antes disso o Access ainda lança as contas do mês e ficaria em dobro.
- [Renata e Celso] Decidir a data a partir da qual as pendências automáticas dos lançamentos passam a valer (Sistema › Parâmetros de uso, FIN_PEND_A_PARTIR_DE): a data da virada (só o que for lançado no SisCMJ) ou 01/01/2022 (todo o movimento migrado).

- [Celso] No banco definitivo: `FIN_LIVRO_AUTO_DESDE` = dia da virada (contrapartida e suprimento de caixa automáticos no livro caixa a partir dele), `FIN_OCORRENCIA_AUTO_ATIVA` = S, backup na nuvem em `C:\SisCMJ\Backup` (31 completos, ou o que a CMJ decidir) e todas as telas desenvolvidas habilitadas (como o script `instalacao\teste_cmj\P02f_Habilitar_3_1_Teste.sql` fez no teste).
- [Renata] Dar a permissão do reajuste (Financeiro › Reajuste: gerar e desfazer) só para ela e para a Danielle.
- [Renata] Dinheiro em espécie: usar uma conta de caixa só, do escritório (o cofre), para os recebimentos em dinheiro e as despesas pagas com ele; a Danielle autoriza as retiradas e a Renata lança e decide se vai para a contabilidade; contar o dinheiro no Fechamento de caixa (Bancos › Caixa).
- [Renata] Lançar os pagamentos de obra sem nota fiscal sem integração contábil, com a forma "Cheque" (ou "Cartão" no saque) e o número do cheque: o livro caixa mostra o suprimento de caixa sozinho.

## Na primeira semana depois da virada

- [Renata] Todo dia às 07:30 chega o e-mail **Resumo diário do sistema**. "Tudo certo": nada a fazer. "Atenção": avisar o Celso no mesmo dia (o e-mail diz onde foi o erro).
- [Renata] **Baixa automática na conciliação** (Bancos › Conciliação, `BCO-0007`): depois de importar o OFX, abre a lista dos recebimentos que têm uma única conta a receber com o mesmo valor. Conferir o cliente e a parcela de cada linha, desmarcar o que não for e clicar em **Baixar as marcadas**. O que ficou de fora (ex.: pago com atraso sem os juros) se baixa pelo botão "Baixar conta a receber" da linha.
- [Renata] No fim de cada dia da primeira semana, conferir a aba **Baixas automáticas**. Se alguma conta foi baixada errada: abrir a linha e **Estornar a baixa automática** (pede o motivo) e baixar a conta certa. No fim da semana, contar ao Celso como foi (se não houve estorno, dá para incluir as contas a pagar).

- [Renata] Mostrar aos usuários o código de cada tela (em cinza ao lado do caminho, por exemplo FIN-0008) e pedir que informem esse código ao pedir uma melhoria ou avisar um problema; mostrar também a busca do topo, que abre a tela pelo código ou pelo nome. Avisar que o Enter passa para o próximo campo, como no Access (quem preferir desliga em ⚙ Minhas preferências › Digitação).

- [Renata] Enviar um livro caixa de teste ao contador (Financeiro › Livro caixa contábil, aba Entregas, botão "Registrar / enviar ao contador" › "Enviar por e-mail pelo sistema") e confirmar com ele que recebeu o e-mail e conseguiu abrir a planilha.
- [Renata] Todo mês, para o fiscal do contador: Financeiro › Receitas recebidas (`FIN-0014`), escolher o mês e mandar o Excel (um arquivo por empresa, se preferir) no lugar da planilha feita à mão.
- [Renata] Conferir o primeiro e-mail da geração automática das ocorrências mensais (resumo do que foi lançado ou aviso das recusadas) e se as contas do mês apareceram em Contas a pagar.
- [Renata] Trabalhar a lista "Pendências de cadastro" dos parceiros (Cadastros › Parceiros): endereços sem número, e-mail para boleto e outros dados que faltam.
- [Renata] Conferir os lançamentos com a pendência "Veio da migração – conferir" (Contas a pagar / a receber, filtro Pendência).
- [Renata] Reajuste das parcelas: no primeiro reajuste feito no sistema, comparar alguns valores com a conta manual. Se os centavos não baterem, mudar as casas do fator no parâmetro `FIN_REAJUSTE_CASAS_FATOR` (hoje 8; ex.: 4) ou as casas do número-índice em Cadastros › Índices de reajuste › Configurar índice (hoje 4).
- [Renata] Livro caixa: conferir no livro de novembro o que são as transferências manuais do "Caixa contábil" (em Orion e Opera elas somam negativo) e se os saldos batem com os do Access de 31/10/2026 (Construtora 1.259.769,69; Holding 178.210,07; Orion 1.993.227,48; Opera 1.709.872,97; Music 0).

## Inclusões importantes após a virada

O que foi cadastrado no teste não passa para o sistema definitivo. Estes itens precisam ser feitos de novo, ou pela primeira vez, depois da virada. Aplicações financeiras: os campos de cada tela e um exemplo estão no arquivo `Passo_a_Passo_Aplicacoes_Financeiras_Renata.docx`.

- [Renata] Cadastrar a conta da aplicação de cada empresa que tiver (Bancos › Contas, `BCO-0001`): tipo Aplicação, mesma agência e número da conta corrente, "Concilia pelo extrato" desmarcado. Saldo inicial = só o valor aplicado que ainda não foi resgatado (o principal), no dia da virada, sem o rendimento acumulado. Conferir bem: depois do primeiro movimento o saldo inicial não muda mais.
- [Celso, na virada] A conta "IRRF sobre aplicações financeiras" (subgrupo 14.1, hoje 14.1.11) é criada pelo script `sql/local/R10_Plano_IRRF.sql`, depois da migração do plano de contas (ele também acerta o parâmetro FIN_APLIC_PLANO_IRRF). A Renata só confere em Cadastros › Plano de contas (`CAD-0008`).
- [Renata] Criar um centro de custo só para as aplicações em cada empresa que tiver (Cadastros › Centros de custo, `CAD-0006`), por exemplo "Orion – aplicações financeiras", do tipo Administrativo e sem marcar "Vai para a contabilidade". Assim o rendimento e o IR não entram no custo da obra.
- [Renata] Conferir a ficha de cada conta corrente (`BCO-0001`): marcar "Concilia pelo extrato" nas que usam o OFX (a Sicredi Orion veio do Access desmarcada) e escolher o banco em "Parceiro padrão na conciliação".
- [Renata] Criar de novo as regras de classificação (Bancos › Conciliação, `BCO-0007`), uma regra por conta bancária, porque o centro de custo é fixo na regra. Resgate de aplicação: a regra tem que ser do tipo **Transferência** (botão "Transferência" com "Lembrar", ou "A linha vira: Transferência entre contas"), nunca de lançamento: resgate não é receita.
- [Renata] Incluir de novo a pendência "Aguardando contrato" na venda da Music (Antonio Adriano Couto Junior), se o contrato ainda não estiver assinado. Se já estiver, acertar os vencimentos e passar a data-base ao Celso.
- [Renata] Em cada importação de extrato (`BCO-0007`): escolher a conta corrente na tela antes de importar o OFX, porque a aplicação tem o mesmo número.
- [Renata] Em cada resgate: Financeiro › Aplicações financeiras (`FIN-0015`), botão **+ Resgate**, com o extrato do investimento (data, principal, rendimento bruto e IR retido). O sistema lança o rendimento e o IR ("Não integra", baixados na Aplicação) e a transferência do líquido para a conta corrente. Depois confirmar a sugestão na conciliação (`BCO-0007`). Na conciliação, o botão **Transferência** com "Lembrar" faz a regra do resgate (só a transferência, sem o rendimento).
- [Renata] Em cada nova aplicação: só a transferência da conta corrente para a Aplicação (`BCO-0004`).
- [Renata] Todo mês: conferir se o saldo da conta Aplicação (`BCO-0005`) é igual ao valor aplicado que ainda não foi resgatado (o principal). O saldo do banco é maior, porque inclui o rendimento ainda não resgatado.
- [Renata] Todo trimestre, para o IR e a CSLL: Financeiro › Aplicações financeiras (`FIN-0015`), escolher o ano e o trimestre e clicar em Mostrar: rendimento bruto, IR retido e líquido por empresa e mês. Excel ou PDF pelo menu Saídas.
- [Renata] Conferir se a Opera e a Music (e as outras empresas com cliente permutante) têm a conta do tipo Permuta (Bancos › Contas, `BCO-0001`); se não tiverem, cadastrar: tipo Permuta, sem banco nem agência.
- [Renata] Receita de permuta (ex.: Pamafer Ferro e Aço na Opera, Ricardo JR Areia na Music), até existir o módulo de permutas: **uma receita por NF** em Contas a receber (`FIN-0003`), no cliente permutante e na empresa/obra que vendeu, conta de receita de permuta, centro de custo da obra, **Documento = nº da NF** (o mesmo da despesa no Contas a pagar) e histórico "Permuta – NF nº – cliente". **Vencimento** na data escolhida a partir de janeiro; se o valor pesar no imposto, dividir o lançamento em parcelas pelos meses seguintes.
- [Renata] Quando chegar a data de cada receita de permuta: fazer a baixa com a forma Permuta, pela conta Permuta da empresa (o sistema não aceita baixa muito no futuro, por isso a baixa é feita no dia). A NF da despesa continua no Contas a pagar, no mês da NF, com baixa pelo livro caixa.
