# B5 – Telas do boleto Sicredi (desenho aprovado)

23/12/2026. Situação: **APROVADO pelo Celso em 23/12/2026, 11h27** (as quatro regras e a divisão). **B5a feito no LOCAL em 23/12, 12h20; B5b em 23/12, 13h50; B5c1 em 23/12, 14h45; B5c2 em 23/12, 15h20; B5d em 23/12, 16h00; B5e em 23/12, 16h50; B5f em 23/12, 17h20. Módulo B5 fechado.**

## O que mudou
A Renata informou em 23/12/2026 que os boletos de hoje são feitos **dentro do site do Sicredi**. Então não existe arquivo de retorno para conferir (item 8h). Consequências:

- O B4 (retorno) fica pronto, conferido só com o manual e com arquivo inventado. A conferência com arquivo de verdade passa para a **homologação** e para o **primeiro retorno em produção**, com `testes/retorno/retorno_sicredi.py`. Isso não atrasa o B5.
- **Risco novo**: o SisCMJ não sabe quais parcelas já têm boleto feito no site. A `COBR_Boleto_Emitir` só recusa quando o boleto foi emitido pelo próprio SisCMJ (JA_TEM_BOLETO). Sem uma marca, o cliente poderia receber **dois boletos da mesma parcela**.

## Divisão
| Módulo | O que entrega |
|---|---|
| **B5a** | Marca "Boleto feito no site do Sicredi" na parcela: banco, trava na emissão e botão na ficha do lançamento (uma ou várias parcelas) |
| **B5b** | Tela Convênios de cobrança (COB-0002): dados do banco por empresa, ligar e desligar; aviso de valor mudado em parcela com boleto do site (regra 5) |
| **B5c1** | Aviso de vencimento mudado e de parcela retirada (regra 6); tela Boletos (COB-0001): lista com filtros e linha do tempo |
| **B5c2** | Na tela Boletos: emitir com prévia, cancelar e imprimir; aviso ao cancelar ou excluir o lançamento (regra 7) |
| **B5d** | Remessa na tela Boletos: gerar, baixar, "Já enviei", desfazer e lembrete |
| **B5e** | Retorno na tela Boletos: prévia, gravar, pendentes, boletos de fora, "dar por resolvido", histórico |
| **B5f** | Boleto na movimentação (P14): ícone com a cor da situação, que abre o boleto; ajudas e testes finais |

## Regras aprovadas
1. **Marca do site**: parcela marcada não gera boleto no SisCMJ até alguém tirar a marca. Nosso número do site é opcional.
2. **Quem marca**: quem pode emitir boleto. Marcar e desmarcar ficam no histórico.
3. **Pagamento dos boletos do site**: continua como hoje, pelo extrato (OFX) e pela conciliação. A marca não muda valor, saldo nem baixa.
4. **Antes de ligar a Cobrança de uma empresa**: o sistema mostra as parcelas em aberto sem boleto e sem marca, para a Renata conferir com o site.
5. **Valor mudado** (aprovada pelo Celso em 23/12/2026, 12h32): se o valor de uma parcela com boleto do site mudar, na ficha ou no reajuste do mês, o sistema avisa que o boleto do site ficou com o valor antigo. Só avisa, não bloqueia. Feita no B5b.

## Acréscimo feito no B5b
Na conferência da regra 4, dá para marcar **várias parcelas de uma vez** com "Boleto feito no site". As vendas vindas do Access têm um lançamento por parcela (443 só na Opera), e marcar uma a uma na ficha seria inviável.

## Regra 6 (aprovada pelo Celso em 23/12/2026, 13h50)
Avisar também, sem bloquear, quando mudar só o **vencimento** de parcela com boleto do site, ou quando ela for **retirada da ficha**. Entra no B5c1. O B5c foi dividido em duas partes, também com o OK dele.

## Regra 7 (aprovada pelo Celso em 23/12/2026, 14h45)
Avisar também, sem bloquear, ao **cancelar ou excluir o lançamento inteiro** que tem parcela com boleto do site: o boleto continua valendo no banco e precisa ser cancelado lá. Entra no B5c2.

Acréscimo aprovado pelo Celso em 23/12/2026, 15h22: o mesmo lembrete ao **desfazer a inclusão** do lançamento pela aba Histórico (que também manda para a lixeira). Entra no B5d.

Conferido no B5d: esse caminho não existe. O sistema recusa desfazer a inclusão de um lançamento pelo Histórico (as parcelas travam), então o lembrete não foi programado. Restam Cancelar e Excluir, que já avisam.

## Escolhas do Claude no B5e
- "Dar por resolvido" não baixa nada; pede o motivo e avisa se a parcela continua em aberto. Se o banco recebeu pelo boleto, ele fica como pago.
- Botão **Reabrir**, para o clique por engano.
- Aviso no alto da tela Boletos quando algum título do retorno espera alguém.
- Estornar a baixa de um boleto do SisCMJ não devolve o pagamento para a lista: a rotina automática baixaria de novo no dia seguinte.

## Escolhas do Claude no B5f
- O ícone aparece em Contas a receber, na aba Movimentação do parceiro e nas parcelas da ficha, e abre o boleto em outra aba.
- Qual boleto aparece: o que ainda vale; senão a marca do site (ícone cinza, só avisa); senão o último pago, baixado ou recusado. Cancelado não aparece.
- Na visão por lançamento, só na conta de uma parcela.
- Não feito: segunda via com juros e multa do dia (sugestão do P14). O envio por e-mail é o B6.
