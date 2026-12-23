# R27 – Dados de reajuste na venda nova (desenho aprovado)

23/12/2026. Situação: **APROVADO pelo Celso em 23/12/2026, 09h21** (as seis regras e a divisão em R27a, R27b e R27c). **R27a feito no LOCAL em 23/12, 09h40; R27b em 23/12, 10h07; R27c em 23/12, 10h32**. Módulo fechado.

## O problema
O reajuste mensal do INCC-M só pega parcela que tem os dados em `FIN.Parcela_Reajuste` (índice, mês da data-base, valor do contrato, tipo, nº/total). Hoje só a migração grava esses dados. Venda lançada direto no SisCMJ fica fora do reajuste, sem aviso. Casos esperando: apto. 25 do Music (R26) e Antonio Adriano (Music).

Levantamento (banco do ensaio da virada, 23/12): 722 parcelas em aberto com os dados, 45 delas sem reajuste (valor fixo); cada lançamento migrado tem uma parcela só. Venda nova terá várias parcelas por lançamento.

## A proposta
Botão **Dados de reajuste** na aba Parcelas da ficha do lançamento a receber (FIN-0004). Vale para todas as parcelas em aberto ou só para as marcadas. A janela pede:

| Campo | Já vem preenchido com |
|---|---|
| Sofre reajuste (sim ou não) | sim |
| Índice | INCC-M |
| Mês da data-base | vazio, obrigatório quando sofre reajuste |
| Tipo da parcela (Reserva, Entrada, Aporte, Mensal, Semestral, Anual, Chaves) | o começo do histórico, se reconhecer ("Mensal - Apto. 25") |
| Valor do contrato de cada parcela | o valor da parcela |
| Nº e total | a sequência das parcelas |

Antes de gravar, mostra a lista com o valor de hoje e o valor que ficará.

## Regras aprovadas
1. **Quem pode**: quem já pode aplicar o reajuste (ação GERAR em FIN_REAJUSTE).
2. **Data-base antiga**: se o SisCMJ já aplicou um índice depois da data-base, a janela oferece atualizar as parcelas na hora com esse último índice, com prévia. Sem isso, o cliente pagaria sem a correção até o próximo reajuste. Se nenhum foi aplicado, o próximo reajuste mensal acerta tudo, porque o cálculo parte sempre do valor do contrato.
3. **Valor protegido**: parcela paga, com boleto ativo, com baixa parcial em dinheiro ou de mês fechado aceita os dados, mas o valor não muda (mesmas regras do reajuste).
4. **Corrigir depois**: pode; se a parcela já foi reajustada pelo SisCMJ, pede o motivo. Tudo no histórico, com desfazer.
5. **Tirar ou gerar parcelas de novo**: os dados acompanham a parcela. Hoje o banco recusa apagar parcela que tenha dados de reajuste (chave estrangeira sem exclusão em cascata): acertar na `FIN_Lancamento_Gravar`.
6. **Para ninguém esquecer**: aviso na ficha e lista na tela Reajuste das parcelas de venda com as parcelas de venda em aberto sem os dados. As contas do plano que contam como venda ficam em parâmetro (nº 203; de fábrica 20.1.01).

A data-base, o índice e quais tipos reajustam são informados pela Renata em cada venda.

## Divisão
- **R27a**: banco (gravar com prévia, atualizar pelo último índice, acerto da `FIN_Lancamento_Gravar`) e testes.
- **R27b**: API, botão e janela na ficha.
- **R27c**: aviso, lista na tela do reajuste, ajuda e testes finais. Acrescentado pelo Celso em 23/12: aviso ao mudar à mão o valor de parcela já reajustada (o próximo reajuste volta à conta do contrato).

Só chega à CMJ com a 3.6. Os dados ficam na mesma tabela que a fase 5 (venda de imóveis) vai usar: nada se perde.
