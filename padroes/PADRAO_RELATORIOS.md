# Padrão de Relatórios do SistemaCMJ

Regras para todo relatório e documento impresso ou enviado (pedido 12 do Celso, 16/11/2026). Mesmo espírito do [PADRAO_EMAIL.md](PADRAO_EMAIL.md): sóbrio, profissional, rastreável. Detalhado na fase 9; aplicar desde o primeiro relatório.

## 1. Formato

1. **Papel A4**, retrato por padrão (paisagem quando a largura das colunas pedir), margens de impressão seguras.
2. **Cabeçalho**: logomarca horizontal da empresa (parâmetro `EMPRESA_LOGO_HORIZONTAL`); quando o relatório é de uma obra, também a **logomarca da obra**; título, filtros usados (período, obra, cliente) e data/hora de emissão.
3. **Tabela** zebrada, valores à direita, datas e códigos centralizados, cabeçalho de coluna repetido em toda página.
4. **Subtotais** por grupo quando couber (obra, conta, mês, cliente) e **total geral** no fim, em negrito.
5. **Rodapé** em toda página: razão social e CNPJ (da licença), "Página X de Y", usuário que emitiu e nome da rotina.
6. Formatos brasileiros: `R$ 1.234,56`, `dd/MM/yyyy`; CPF de cliente mascarado quando o documento vai para terceiros.
7. Cores só dos parâmetros (`EMPRESA_COR_PRINCIPAL`, `EMPRESA_COR_SECUNDARIA`); nada fixo no código.

## 2. Saídas

8. Todo relatório e toda tela de consulta têm o **menu "Saídas ▾"** (componente único `js/saidas.js`, P42 feito no P39a, 13/12/2026): **Imprimir** (ação IMPRIMIR), **Baixar PDF** e **Baixar Excel** (EXPORTAR) e **Enviar por e-mail…** (ENVIAR: PDF ou Excel anexado, pela fila de e-mail; destinatários escolhidos na lista de usuários, grupos de e-mail e contatos do parceiro da tela, ou digitados; cópia para mim). Imprimir usa o mesmo PDF: um layout só.
9. Sai **o que a tela mostra**: as linhas filtradas, as colunas da tela, os filtros no cabeçalho e os quadros de resumo. Excel de verdade (.xlsx): números e datas como número e data, filtro, total com fórmula, aba "Filtros e resumo"; linhas de subtotal ficam fora do Excel (não somam em dobro).
10. O PDF é gerado pela API com o **PDFsharp-MigraDoc** (MIT; nunca QuestPDF) a partir do modelo que a tela manda (`Infra/RelatorioSaida.cs`). Retrato ou paisagem pela largura das colunas; marca d'água **TESTE** no ambiente de teste; limite de linhas no PDF em `SAIDA_PDF_MAX_LINHAS` (acima disso, usar o Excel).
10a. **Toda saída fica registrada** em `SIS.Saida` (quem, tela, ação, formato, filtros, linhas, arquivo com hash, destinatários e o e-mail da fila), pela `SIS_Saida_Gravar`, depois da `SIS_Saida_Obter` (permissão). Sem registro, o arquivo não sai.
10b. Tela nova: pôr o botão `<button id="botao-saidas" hidden>Saídas ▾</button>`, o `saidas.js` e `Saidas.ligar(botao, acoes, modelo)` (ou `Saidas.deLista`); a tela ganha EXPORTAR na carga dos itens e IMPRIMIR/ENVIAR vêm pela `Carga_SIS_Saida_Acoes`. Nada de `Util.exportarCsv` em tela nova.
10c. **Tela com páginas** (AM-b, 21/12/2026): a saída leva todas as linhas do filtro, não só a página. O `modelo(formato)` recebe 'PDF' ou 'XLSX' e busca as linhas no banco, que recusa acima do limite do formato; o PDF pode ter menos colunas que o Excel. Passar também a opção `cabecalho`, para a janela do e-mail abrir sem carregar as linhas. Modelo: `js/fin/arquivo-morto.js`.

## 3. Documentos para clientes e fornecedores

11. **Extrato do cliente** (posição da compra do imóvel): unidade, contrato, parcelas pagas (data, valor, juros/multa/desconto) e a pagar (vencimento, valor atualizado), totais, com logomarca da empresa e da obra. Enviado a pedido do cliente.
12. **Extrato do fornecedor**: valores pagos e a pagar no período, por documento/medição, com totais.
13. Documento para cliente ou fornecedor segue o rodapé "externo" do padrão de e-mail (sem detalhes técnicos, com aviso contra golpe do boleto quando houver boleto).
14. **Recibo de recebimento** (P29b, 22/12/2026): `Infra/ReciboPdf.cs`. Documento numerado: conferir (sem gravar), montar uma vez o PDF e só então emitir, para não gastar número; registrar em `SIS.Saida`. Rodapé com a empresa que emite. Mesmo caminho para o próximo documento numerado. Na tela (P29c), a janela `js/fin/recibo.js`: abrir só confere e mostra o aviso; só Imprimir e Baixar emitem.
15. **Boleto** (B2a a B2c, 22/12/2026): `Infra/BoletoPdf.cs`, em posição exata (PDFsharp), um por página. Ficha nas medidas do manual do Sicredi: não mexer. Via que não se paga leva tarja e sai sem código de barras e sem QR Code; dados que não batem não viram PDF. O que pode sair: só pela `COBR.fn_COBR_Boleto_Impressao`; cada boleto que saiu fica em `COBR.Boleto_Saida`.
