# P09 – Pagamento a maior e crédito do cliente (desenho, 24/12/2026)

**Situação: APROVADO pelo Celso e FEITO no LOCAL em 24/12/2026 (P09a, P09b e P09c). Só chega à CMJ com a 3.6.** Pedido original: linha P09 do `Pedidos_Futuros.md`. A parte de valor não contabilizado fica fora: espera o contador.

## O problema
O cliente paga mais do que a parcela. Hoje a baixa recusa ("passa do saldo em aberto"), a linha do extrato também (soma diferente) e o boleto pago a maior fica pendente. No Access, mudava-se o valor da parcela.

## A proposta
O valor da parcela não muda. A parcela é quitada pelo que era devido e a sobra vira **crédito do cliente**, com saldo, para usar na parcela que ele pedir.

Exemplo: parcela de 8.000,00, cliente paga 10.000,00. Entra um só movimento de 10.000,00 na conta, a parcela fica paga e sobram 2.000,00 de crédito. Mais tarde, na parcela das chaves de 50.000,00, usam-se os 2.000,00 e ela fica com 48.000,00 em aberto.

## Como fica por dentro
- O crédito nasce como um lançamento a receber próprio ("Crédito do cliente"), já baixado, no mesmo movimento do banco e no mesmo lote. Copia empresa, parceiro, conta do plano, centro e integração da parcela de origem. Assim livro caixa, receitas recebidas, extrato e conciliação leem o dinheiro sem mudar de regra.
- Usar o crédito é uma baixa de abatimento, sem dinheiro, como já foi feito com Orival e Vanessa (P48).
- Tabelas novas `FIN.Credito` (origem e saldo) e `FIN.Credito_Uso` (cada uso e cada desfazer).

## Regras aprovadas
1. **Só contas a receber**, uma parcela por vez. A sobra só vira crédito depois de a pessoa confirmar o valor, para erro de digitação não virar crédito.
2. **Juros e multa primeiro**: só é crédito o que passar da parcela mais os encargos do dia.
3. **Uso**: em parcela em aberto do mesmo cliente e da mesma empresa, no todo ou em parte. Pode ser no próprio recebimento ou depois. Nada é usado sozinho.
4. **Sem correção**: o crédito fica pelo valor pago. A parcela que recebeu crédito continua no reajuste pelo valor cheio do contrato, e o crédito abate do resultado (regra que a Renata confirmou no P48).
5. **Contabilidade**: o valor inteiro entra no livro caixa e nas receitas recebidas no dia do recebimento. O uso do crédito não entra de novo.
6. **Desfazer**: o uso pode ser desfeito, com motivo. O recebimento que gerou crédito já usado só pode ser estornado depois de desfazer o uso.
7. **Boleto ativo**: parcela com boleto valendo não recebe crédito antes de cancelar o boleto, porque o valor dele ficaria errado.
8. **Permissões**: gerar e usar = quem já pode receber (BAIXAR); desfazer = quem já pode estornar (ESTORNAR).

Fora desta entrega: devolver o crédito em dinheiro ao cliente e passar crédito para outro cliente ou outra empresa.

## Divisão
- **P09a**: banco (crédito, uso, desfazer, travas do estorno) e testes.
- **P09b**: janela de receber com a sobra, e o crédito na ficha do lançamento e na movimentação do parceiro.
- **P09c**: tela Créditos de clientes (FIN-0018), linha do extrato e boleto pagos a maior, regra na Conferência diária, ajuda e testes finais.

Parâmetro nº 230: liga e desliga o crédito. Só chega à CMJ com a 3.6.

## A confirmar com o contador (não trava o desenvolvimento)
**Respondido em 26/12/2026 (Renata, item 20 do painel): a sobra é receita na data do recebimento.** É o que o sistema já faz; nada a mudar. A parte de valor não contabilizado continua fora.
Se a sobra é receita no dia em que entra, como na regra 5, ou só quando for usada.
