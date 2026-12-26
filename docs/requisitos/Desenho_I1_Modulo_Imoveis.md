# I1 – Módulo Imóveis (desenho, 25/12/2026)

**Situação: APROVADO (o Celso abriu a conversa da I2 em 25/12/2026, 09h04, sem mudar nenhuma regra). I2 e I3a FEITAS no LOCAL em 25/12/2026; I3b, I4a, I4b, I5, I6a e I6b em 26/12/2026.** É a base do módulo de Vendas (fase 5).

## O problema
Hoje o SisCMJ não sabe quais apartamentos, salas e lojas existem. A unidade vendida aparece só no texto do lançamento. Ninguém vê no sistema o que ainda está à venda, por quanto e em que condição.

## O que o Access mostrou
- **O cadastro de imóveis do Access não é uma lista de unidades.** Ele tem 389 linhas, e várias são renegociações: a sala 105 do Orion aparece 5 vezes (venda, parcelamentos e antecipação).
- **Só há unidades vendidas.** As que faltam vender não estão lá:

| Obra | Unidades com número no Access | Maior número achado | Total da obra |
|---|---|---|---|
| Orion | 29 | 36 | a confirmar |
| Opera | 23, mais o apto. 43, sem o número da unidade | 29 | 29 (contrato) |
| Music | 4 | 31 | a confirmar |

- Cada imóvel do Access guarda uma **condição de pagamento** (entrada, mensais, semestrais, chaves). O reajuste dos disponíveis multiplica cada valor por um percentual ou fator e **apaga o valor anterior**.
- O contrato pede, de cada unidade: número da unidade e do apartamento, pavimento, cômodos, vagas numeradas, áreas, fração ideal e confrontações.

## A proposta
1. **Empreendimento**: um por obra, ligado ao centro de custo que já existe. Guarda endereço, logomarca, matrícula, registro da incorporação, CNO, datas (início, entrega prevista, carência e habite-se), índices de reajuste, comissão padrão e regime de tributação (RET ou Lucro Presumido).
2. **Unidade**: apartamento, sala, loja, casa ou lote, com bloco, pavimento, cômodos, áreas, fração ideal e o texto que vai para o contrato.
3. **Vagas**: cadastro próprio, com número e local. Cada vaga pertence a uma unidade ou fica livre.
4. **Tabela de preços**: uma por empreendimento e mês-base, com o preço de cada unidade e a condição de pagamento padrão da obra.
5. **Espelho de vendas**: o prédio na tela, pavimento por pavimento. Cada unidade mostra a situação por cor **e por texto**. Um clique abre a ficha.

## Telas

| Tela | Para quê |
|---|---|
| Imóveis › Empreendimentos | lista e ficha da obra |
| Imóveis › Unidades | lista com filtros, ficha, vagas e inclusão em lote por pavimento |
| Imóveis › Tabela de preços | criar, reajustar com prévia, pôr em vigor e imprimir |
| Imóveis › Espelho de vendas | o mapa da obra e a posição das vendas |

Os códigos seguem o prefixo `IMB` (IMB-0001 em diante). Listas e relatórios saem em PDF, Excel, impressão e e-mail. Isso atende dois pedidos da Renata (R03): **posição das vendas** e **reajuste dos imóveis disponíveis**. O terceiro, pagamento dos compradores, fica para Vendas.

## Regras propostas
1. **Uma unidade é cadastrada uma vez só.** Renegociação, antecipação e distrato são da venda e não criam outra unidade.
2. **Situações**: Disponível, Reservada, Vendida, Permutada e Fora de venda (ex.: unidade dos sócios). No distrato, a unidade volta a Disponível e o histórico fica.
3. **Quem muda a situação**: até o módulo de Vendas ficar pronto, a administradora, com motivo. Depois, só a própria venda. "Fora de venda" continua manual.
4. **Preço nunca é apagado.** Reajuste cria uma tabela nova, com prévia, por índice, percentual ou valor digitado. A anterior fica no histórico, e só uma fica em vigor por obra.
5. **O reajuste da tabela não mexe em unidade vendida** nem nas parcelas dos clientes.
6. **Condição de pagamento**: um modelo por obra, em percentual do preço (ex.: entrada, mensais, semestrais, chaves). A unidade pode ter uma condição própria. O total tem de fechar com o preço.
7. **Conferência das áreas e frações**: o sistema soma as frações ideais da obra e avisa se não derem 100%. Avisa também de unidade ou vaga repetida.
8. **Incorporação sem registro**: o sistema avisa ao pôr a obra à venda se o número do registro no cartório estiver vazio. Em parâmetro, a CMJ escolhe entre avisar e bloquear.
9. **Permissão**: consulta para todos com acesso ao módulo. Preço, situação e tabela só para os administradores. O módulo nasce desligado na CMJ.

## Carga das unidades
- Entram as obras com parcelas em aberto: **Orion, Opera, Music e Maui**. As antigas continuam só para consulta no Arquivo morto.
- O Claude monta uma planilha por obra com o que o Access tem, uma linha por unidade, e deixa em branco o que falta. A Renata completa, principalmente as unidades não vendidas. O **quadro de áreas da incorporação** (o documento registrado no cartório) traz quase tudo: pedir uma cópia de cada obra poupa digitação.
- A ligação de cada unidade vendida com o cliente e com as parcelas já lançadas é do módulo de Vendas. A referência já está guardada em `FIN.Lancamento_Venda_Access`.

## Fora desta entrega
Reserva, contrato, geração de parcelas, comissão, permutas e distrato (Vendas); custo e medição da obra (Custos de obra); aluguel dos imóveis próprios.

## Divisão, um commit para cada
- **I2**: banco de empreendimentos, blocos, unidades e vagas, com testes.
- **I3a**: tela de empreendimentos. **I3b**: tela de unidades e vagas.
- **I4a**: banco da tabela de preços e do reajuste, com prévia. **I4b**: tela.
- **I5**: espelho de vendas e posição das vendas.
- **I6a**: planilhas para a Renata e banco da carga, com prévia. **I6b**: baixar e importar a planilha na tela de Unidades.

A planilha da I6 fica na pasta `Documentos_SisCMJ/Imoveis`, com os outros pedidos à CMJ. Só vai para a Renata quando o Celso avisar (25/12/2026). Até lá, o módulo avança com o que já temos.

## Por dentro
- Schema `IMOB`: `Empreendimento` (1 para 1 com `CAD.Centro_Custo` do tipo OBRA), `Bloco`, `Unidade`, `Vaga`, `Unidade_Situacao` (histórico), `Tabela_Preco`, `Tabela_Preco_Item`, `Condicao` e `Condicao_Item`.
- Os dados gerais da obra ficam em `IMOB.Empreendimento`, e não em `OBRA.Obra`, como dizia o `Modelo_CAD.md`: fonte única. O módulo Custos de obra vai ler daqui.
- A empresa vem do centro de custo. O regime de tributação da obra tem data de início (resposta do contador, 23/11/2026).
- Índices: `CAD.Indice`, o mesmo do reajuste das parcelas. O mês-base da tabela vira a data-base do contrato em Vendas.
- O gatilho da troca de INCC-M para IGP-M espera a pergunta D1 de `Documentos_SisCMJ/Imoveis/RENATA_IMOVEIS_00_Pendencias.docx`. Em 07/12 ela citou a entrega (Orion em maio/2027); o contrato fala na certidão de construção. A ficha guarda as duas datas.
- Logomarca: `SIS.Anexo`, tipo LOGOMARCA. Parâmetros nº 234 a 237 (I2) e 238 a 241 (I4a); próximo livre: 242.
- I4a: a condição de pagamento pertence à tabela de preços (cópia a cada tabela nova), para a anterior guardar a que valia. Tabela em vigor não se altera: correção é outra tabela.
