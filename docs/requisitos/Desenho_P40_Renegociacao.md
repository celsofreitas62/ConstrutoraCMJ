# P40 – Renegociação de parcela vencida, com juros (desenho, 24/12/2026)

**Situação: APROVADO pelo Celso em 24/12/2026, 20h17 (as oito regras; P40a, P40b e P40c em sequência, um commit para cada). FEITO no LOCAL em 24/12/2026.** Pedido original: linha P40 do `Pedidos_Futuros.md` (texto da Renata na Leva 23). Só chega à CMJ com a 3.6.

## O problema
O cliente não paga uma parcela de venda e pede para dividir em mais vezes, com os juros até a data do pedido. Hoje é tudo à mão: cancelar a parcela, lançar as novas e lançar os juros em separado, para o reajuste não pegar neles.

## A proposta
Botão **Renegociar** na ficha da conta a receber (FIN-0004) e na movimentação do parceiro. A pessoa marca a parcela, informa a data do cálculo, em quantas vezes e o primeiro vencimento. O sistema mostra a prévia e, depois de confirmada, encerra a parcela antiga e cria as novas, ligadas a ela.

Cada parcela nova tem duas partes: o **principal**, que continua no reajuste do contrato, e os **encargos** (juros e multa), de valor fixo. O cliente vê um valor só e recebe um boleto só.

## Conferência com o caso real (sala 207, Pedro Augusto)
Parcela de 23.968,67 vencida em 25/10/2026, em 3 vezes a partir de 25/11/2026.

| | Conta do sistema | Renata |
|---|---|---|
| Multa de 2% | 479,37 | |
| Juros de 1% ao mês, 27 dias (cálculo em 21/11/2026) | 215,72 | |
| Encargos em cada parcela | 695,09 ÷ 3 = 231,70 | 231,70 |
| Principal em cada parcela | 7.989,56 | 7.989,56 |
| Primeira parcela | 8.221,26 | 8.221,26 |
| Principal depois do INCC-M de novembro | 8.041,57 | 8.041,57 |
| Parcela depois do reajuste | 8.273,27 | 8.273,27 |

A data de 21/11 foi deduzida: é a que dá os 231,70 da Renata. A última parcela absorve a diferença de centavos.

## Regras propostas
1. **O que pode**: contas a receber com saldo em aberto. Uma parcela, ou várias da mesma compra (mesmo cliente, empresa, centro, conta e data-base). Se já houve pagamento parcial, renegocia-se o saldo.
2. **Encargos**: multa e juros calculados até a data informada, pelos parâmetros nº 44 e nº 41. Podem ser mudados ou zerados, com motivo. São divididos igualmente entre as parcelas novas. Não há juros futuros pelo parcelamento.
3. **Reajuste**: só o principal, pela mesma data-base e índice do contrato. Os encargos nunca são reajustados. Parcela que não sofria reajuste continua sem.
4. **Atraso da parcela nova**: multa e juros sobre o valor inteiro dela, encargos antigos incluídos, porque o boleto só calcula sobre o valor total.
5. **Contabilidade**: a parcela antiga é encerrada sem dinheiro e não entra no livro caixa nem nas receitas recebidas. Cada parcela nova entra quando for paga, e as Receitas recebidas mostram os encargos na coluna de juros. Em pagamento parcial, o dinheiro cobre primeiro os encargos.
6. **Boleto**: parcela com boleto valendo só é renegociada depois de cancelar o boleto. Com boleto feito no site do Sicredi, o sistema avisa e pede confirmação.
7. **Desfazer**: com motivo, enquanto nenhuma parcela nova tiver pagamento ou boleto valendo. A parcela antiga volta como estava. O histórico fica guardado.
8. **Permissão**: ação própria, Renegociar, que nasce só com os administradores.

Fora desta entrega: contas a pagar, trocar de cliente ou de empresa, e distrato.

## Divisão
- **P40a**: banco (renegociar com prévia, desfazer, parte fixa no reajuste e nas receitas recebidas) e testes, com a sala 207 como caso de teste.
- **P40b**: janela Renegociar na ficha e na movimentação do parceiro, com a ligação entre a parcela antiga e as novas.
- **P40c**: demonstrativo da renegociação em PDF, com linha para assinatura (a via assinada é anexada como "Acordo / renegociação"), ajuda e testes finais.

## Por dentro
- A parcela antiga recebe uma baixa só de abatimento, sem dinheiro, como no P09. As novas ficam num lançamento de origem `ACORDO`, que já existe no banco.
- Os encargos fixos ficam em `FIN.Renegociacao_Parcela`, fonte única (no lugar da coluna `VALOR_FIXO` do desenho): valor novo = principal do contrato × fator + encargos. Usam: `FIN_Reajuste_Aplicar`, `FIN_Reajuste_Dados_Gravar`, `FIN_Valor_Atualizado_Listar` e `FIN_Receitas_Recebidas_Listar`.
- A data da renegociação é sempre o dia em que é gravada; a data do cálculo dos juros pode ser outra.
- O lançamento das parcelas novas não se altera pela ficha: para mudar, desfazer e renegociar de novo.
- Tabelas novas `FIN.Renegociacao` e as ligações com as parcelas antigas e novas.
- Parâmetro nº 231: liga e desliga a renegociação. Nº 232: máximo de parcelas. Sem tela nova.
