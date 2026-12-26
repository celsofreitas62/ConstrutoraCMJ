# -*- coding: utf-8 -*-
"""
I6a (26/12/2026): planilhas de unidades por obra (Orion, Opera, Music e Maui), em Documentos_SisCMJ/Imoveis.
Uma linha por unidade, com o que o Access e o contrato da Opera trazem; o que falta fica em branco para a
Renata completar. Os pedidos ficam GUARDADOS: o Celso avisa quando for a hora (ver montar_imoveis.py).
Antes: rodar sql/local/I6_Unidades_Do_Access_LOCAL.sql pelo executor (o resultado tem nome de cliente e fica
fora do Git; por isso nenhum nome aparece aqui).
Se alguém escreveu numa planilha, o script para sem gravar.
Uso: python3 docs/documentos/montar_planilhas_unidades.py  (na pasta C:\\SistemaCMJ)
"""
import os, re, json, hashlib
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter as L
from openpyxl.worksheet.datavalidation import DataValidation

PASTA = os.path.join("Documentos_SisCMJ", "Imoveis")
MARCAS = os.path.join("docs", "documentos", "marcas_paineis.json")
ACCESS = os.path.join("executor_sql", "saida", "I6_Unidades_Do_Access_LOCAL.txt")
# (título na planilha, chave da carga ou None = não entra no sistema, largura). A carga acha a coluna pelo título.
COLUNAS = [
    ("Bloco", "bloco", 11), ("Tipo", "tipo", 14), ("Número", "numero", 10), ("Unidade nº (registro)", "numeroUnidade", 12), ("Pavimento", "pavimento", 11),
    ("Situação", "situacao", 15), ("Vagas (números)", "vagas", 13), ("Dormitórios", "dormitorios", 12), ("Suítes", "suites", 9), ("Banheiros", "banheiros", 11),
    ("Fração ideal %", "fracaoIdeal", 11), ("Área privativa m²", "areaPrivativa", 11), ("Privativa padrão m²", "areaPrivativaPadrao", 11), ("Privativa diferente m²", "areaPrivativaDiferente", 11),
    ("Varanda m²", "areaVaranda", 10), ("Garagem m²", "areaGaragem", 10), ("Área comum m²", "areaComum", 10), ("Área total m²", "areaTotal", 10), ("Área descoberta m²", "areaDescoberta", 12),
    ("Fração do terreno m²", "fracaoTerreno", 11), ("Matrícula", "matricula", 13), ("Cômodos", "comodos", 30), ("Confrontações", "confrontacoes", 30), ("Observação", "observacao", 30),
    ("Comprador no Access (só para conferir)", None, 38), ("Conferir", None, 44), ("Código Access", "codigoAccess", 10)]
VAGAS = [("Bloco", "bloco", 11), ("Número", "numero", 10), ("Local", "local", 22), ("Coberta", "coberta", 11), ("Área m²", "area", 11)]
TIPOS = ["Apartamento", "Sala", "Loja", "Casa", "Lote"]
SITUACOES = ["Disponível", "Reservada", "Vendida", "Permutada", "Fora de venda"]
AMARELO, CINZA, AZUL = (PatternFill("solid", fgColor=c) for c in ("FFF2CC", "EDEDED", "1F4E78"))
TORRES = ["", "Torre I", "Torre II", "Torre III", "Torre IV", "Torre V"]
DEDUZIDA = "Não está no Access como vendida. Tipo, número e pavimento foram deduzidos pela sequência: confirme e informe a situação."

def ler_access():
    linhas = {}
    for t in open(ACCESS, encoding="utf-8-sig"):
        p = [x.strip() for x in t.rstrip("\r\n").split("|")]
        if len(p) == 6 and p[0].isdigit():
            linhas.setdefault(p[0], []).append(dict(cod=int(p[1]), nome=p[2], div=p[3], estilo=p[4], comprador=p[5]))
    if set(linhas) != {"72", "75", "77", "78"}:
        raise SystemExit("PARADO: resultado do Access incompleto em " + ACCESS)
    return linhas

def vendidas(itens, torres=False):
    """Junta as linhas do Access da mesma unidade: renegociação e antecipação não viram outra."""
    u = {}
    for i in itens:
        m = re.match(r"(Ap[tr]o\.|Sala|Loja)\s*(\d+)", i["nome"])
        if not m:
            raise SystemExit("PARADO: nome que não sei ler: " + i["nome"])
        tipo = {"S": "Sala", "L": "Loja"}.get(m[1][0], "Apartamento")
        n = int(m[2])
        d = u.setdefault((tipo, n), dict(tipo=tipo, numero=n, situacao="Vendida", compradores=[], uni=set(), estilos=[], cods=[]))
        d["cods"].append((0 if i["comprador"] else 1, i["cod"]))
        if i["comprador"] and i["comprador"] not in d["compradores"]:
            d["compradores"].append(i["comprador"])
        x = re.match(r"Unidade (\d+)$", i["div"])
        if x: d["uni"].add(int(x[1]))
        d["estilos"].append(i["estilo"])
    for d in u.values():
        if len(d["uni"]) > 1: raise SystemExit("PARADO: unidade com dois números: %s" % d["numero"])
        d["numeroUnidade"] = d["uni"].pop() if d["uni"] else None
        d["codigoAccess"] = min(d["cods"])[1]          # a venda original: a primeira com parcelas
        av, e = [], " | ".join(d["estilos"]).lower()
        m = re.search(r"(\d) dorm", e)
        if m: d["dormitorios"] = int(m[1])
        m = re.search(r"(\d) su[ií]tes", e)
        if m: d["dormitorios"] = d["suites"] = int(m[1])
        m = re.search(r"vaga (\d+)", e)
        if m: d["vagas"] = m[1]
        else:
            m = re.search(r"(\d) vagas? ?e?g?a?s? (\d+) e (\d+)", e.replace("vegas", "vagas"))
            q = re.search(r"(\d) v[ae]gas?", e)
            if m: d["vagas"] = m[2] + ", " + m[3]
            elif q: av.append("O Access diz %s vaga%s: faltam os números." % (q[1], "" if q[1] == "1" else "s"))
        if len(d["compradores"]) > 1: av.append("Mais de um comprador no Access: são sócios ou houve revenda?")
        if torres: d["bloco"] = TORRES[d["numero"] // 10]
        d["avisos"] = av
    return u

def montar_obra(cod, access):
    u = vendidas(access[cod], torres=cod == "72")
    def nova(tipo, numero, uni, pav):
        d = u.get((tipo, numero))
        if d is None:
            d = u[(tipo, numero)] = dict(tipo=tipo, numero=numero, numeroUnidade=uni, compradores=[], avisos=[DEDUZIDA], deduzida=True)
        elif d["numeroUnidade"] is None:
            d["numeroUnidade"] = uni; d["uni_deduzida"] = True; d["avisos"].append("Número da unidade deduzido pela sequência: confirme.")
        elif d["numeroUnidade"] != uni:
            raise SystemExit("PARADO: a sequência não bate em %s %s" % (tipo, numero))
        d["pavimento"] = pav
    if cod == "75":                                     # Orion: 4 lojas, 2 pavimentos de 12 salas e 8 salas
        for n in range(1, 5): nova("Loja", n, n, "Térreo")
        for n in range(1, 13): nova("Sala", 100 + n, 4 + n, 1); nova("Sala", 200 + n, 16 + n, 2)
        for n in range(1, 9): nova("Sala", 300 + n, 28 + n, 3)
    if cod == "77":                                     # Opera: 5 no térreo e 6 em cada um dos 4 pavimentos (contrato)
        for k, n in enumerate((1, 2, 4, 5, 6), 1): nova("Apartamento", n, k, "Térreo")
        for p in range(1, 5):
            for n in range(1, 7): nova("Apartamento", p * 10 + n, 5 + (p - 1) * 6 + n, p)
        u[("Apartamento", 5)].update(suites=1, banheiros=1, vagas="6, 7", areaPrivativa=124.22, areaPrivativaPadrao=86.34, areaPrivativaDiferente=37.88, areaVaranda=15.8,
            areaGaragem=22.08, areaComum=43.33, areaTotal=167.56, areaDescoberta=22.1, fracaoIdeal=3.69, fracaoTerreno=48.87, avisos=["Preenchida com o contrato: serve de exemplo."],
            comodos="3 dormitórios sendo 1 suíte, 1 banheiro social, 1 lavabo, 1 sala de estar/jantar, 1 cozinha, 1 área de serviço, 1 varanda e 2 vagas de garagem",
            confrontacoes="Frente: área comum de circulação de pedestres; lateral direita: Rua Oliveira; lateral esquerda: academia, brinquedoteca e hall de entrada; fundos: Unidade 5 - Apartamento 6")
    if cod == "78":                                     # Music: 6 por pavimento, até a maior unidade que o Access conhece
        for p in range(0, 5):
            for n in range(1, 7): nova("Apartamento", p * 10 + n, p * 6 + n, p or "Térreo")
        nova("Apartamento", 51, 31, 5)
    if cod == "72":
        for d in u.values():
            d["avisos"].append("Falta o número da unidade no registro e o pavimento.")
    ordem = {"Loja": 0}
    return sorted(u.values(), key=lambda d: (d.get("bloco", ""), ordem.get(d["tipo"], 1), d["numero"]))

OBRAS = [("01", "Orion", "75", "O Access mostra vendidas até a unidade 36 (sala 308). Se a obra tem mais unidades, acrescente nas linhas em branco."),
         ("02", "Opera", "77", "São 29 unidades, pelo contrato. O apto. 5 está completo e serve de exemplo."),
         ("03", "Music", "78", "O Access só conhece 4 vendidas (até a unidade 31, apto. 51). As outras foram deduzidas, com 6 por pavimento: confirme, e acrescente as que faltarem."),
         ("04", "Maui", "72", "Aqui estão só as que o Access mostra vendidas. Acrescente as outras nas linhas em branco. A torre foi deduzida pelo primeiro número do apartamento: confirme.")]

def cabecalho(ws, titulo, nota, colunas):
    ws["A1"] = titulo; ws["A1"].font = Font(name="Calibri", bold=True, size=14)
    ws["A2"] = nota; ws["A2"].font = Font(name="Calibri", size=11)
    for c, (t, _, w) in enumerate(colunas, 1):
        x = ws.cell(4, c, t); x.font = Font(name="Calibri", bold=True, color="FFFFFF"); x.fill = AZUL
        x.alignment = Alignment(wrap_text=True, vertical="center", horizontal="center")
        ws.column_dimensions[L(c)].width = w
    ws.row_dimensions[4].height = 48

def lista(ws, coluna, valores, ate):
    v = DataValidation(type="list", formula1='"' + ",".join(valores) + '"', allow_blank=True, showErrorMessage=True, errorTitle="Escolha na lista", error="Use uma das opções da lista.")
    ws.add_data_validation(v); v.add("%s5:%s%d" % (coluna, coluna, ate))

def montar(num, nome, cod, nota, access):
    dados = montar_obra(cod, access)
    borda = Border(*[Side(style="thin", color="BFBFBF")] * 4)
    wb = Workbook(); ws = wb.active; ws.title = "Leia primeiro"
    ws.column_dimensions["A"].width = 100
    for i, t in enumerate([nome + ": unidades e vagas para o SisCMJ",
        "Não é para agora: o Celso avisa quando for a hora.",
        "1. Na aba Unidades há uma linha por apartamento, sala ou loja. Comece pelas células amarelas.",
        "2. O mais importante é a Situação: Disponível, Reservada, Vendida, Permutada ou Fora de venda (ex.: dos sócios). Linha sem situação não entra no sistema.",
        "3. As que o Access mostra estão como Vendida. Se alguma foi permutada ou voltou para a venda, corrija.",
        "4. Vagas: os números separados por vírgula (ex.: 6, 7). Na aba Vagas ficam o local e se é coberta, e também as vagas livres.",
        "5. As áreas e frações estão no quadro de áreas da incorporação. Se não tiver em mãos, deixe em branco: dá para completar depois.",
        "6. Renegociação e antecipação não são outra unidade: cada unidade aparece uma vez só.",
        "7. As colunas cinza são só para conferir: não precisa mexer nelas.",
        "Quando terminar, acrescente _RESPONDIDO no fim do nome do arquivo e deixe-o nesta mesma pasta. Não mude os títulos das colunas."], 1):
        x = ws.cell(i, 1, t); x.alignment = Alignment(wrap_text=True, vertical="top"); x.font = Font(name="Calibri", size=14 if i == 1 else 12, bold=i <= 2)
        ws.row_dimensions[i].height = 24 if i in (1, 2) else 36
    ws = wb.create_sheet("Unidades")
    cabecalho(ws, nome + ": unidades", nota, COLUNAS)
    ult = 4 + len(dados) + (40 if cod == "72" else 15)
    pos = {(k or t): c for c, (t, k, _) in enumerate(COLUNAS, 1)}
    for r in range(5, ult + 1):
        d = dados[r - 5] if r - 5 < len(dados) else None
        for c, (t, k, _) in enumerate(COLUNAS, 1):
            v = None
            if d:
                v = d.get(k) if k else ("; ".join(d["compradores"]) if t.startswith("Comprador") else " ".join(d["avisos"]))
                if k == "numero": v = str(v)
                elif k == "numeroUnidade" and v is not None: v = str(v)
            x = ws.cell(r, c, v or (0 if v == 0 else None)); x.border = borda
            x.alignment = Alignment(vertical="top", horizontal="left" if k == "pavimento" else None, wrap_text=k in ("comodos", "confrontacoes", "observacao", None))
            if k is None or k == "codigoAccess": x.fill = CINZA
            elif k in ("numero", "numeroUnidade", "vagas", "matricula"): x.number_format = "@"
            elif k and (k.startswith("area") or k.startswith("fracao")): x.number_format = "0.00##"
            if d and (k == "situacao" and not v or d.get("deduzida") and k in ("tipo", "numero", "numeroUnidade", "pavimento") or k == "vagas" and not v or k == "numeroUnidade" and d.get("uni_deduzida")
                      or cod == "72" and k in ("bloco", "numeroUnidade", "pavimento")): x.fill = AMARELO
    lista(ws, L(pos["tipo"]), TIPOS, ult); lista(ws, L(pos["situacao"]), SITUACOES, ult)
    ws.freeze_panes = "D5"
    ws = wb.create_sheet("Vagas")
    cabecalho(ws, nome + ": vagas de garagem", "De qual unidade é a vaga se informa na aba Unidades. Vaga que não estiver em nenhuma unidade fica livre.", VAGAS)
    vagas = [(n, "Subsolo 01" if n <= 40 else "Subsolo 02") for n in range(1, 51)] if cod == "77" else \
            [(int(n), "") for n in sorted({int(x) for d in dados for x in str(d.get("vagas") or "").replace(" ", "").split(",") if x})]
    fim = 4 + len(vagas) + (5 if cod == "77" else 60)
    for r in range(5, fim + 1):
        n, local = vagas[r - 5] if r - 5 < len(vagas) else (None, None)
        for c, v in enumerate((None, str(n) if n else None, local or None, "Sim" if cod == "77" and n else None, None), 1):
            x = ws.cell(r, c, v); x.border = borda
            if c == 2: x.number_format = "@"
            if c == 5: x.number_format = "0.00##"
    lista(ws, "D", ["Sim", "Não"], fim); ws.freeze_panes = "C5"
    for n in ("Unidades", "Vagas"):
        s = wb[n]; s.page_setup.orientation = "landscape"; s.page_setup.fitToWidth = 1; s.page_setup.fitToHeight = 0
        s.sheet_properties.pageSetUpPr.fitToPage = True; s.print_title_rows = "4:4"
    arq = "RENATA_IMOVEIS_%s_Unidades_%s.xlsx" % (num, nome)
    wb.save(os.path.join(PASTA, arq))
    com = sum(1 for d in dados if d.get("situacao"))
    print("%-40s %3d unidades: %d vendidas no Access, %d sem situação" % (arq, len(dados), com, len(dados) - com))
    return arq

def marca(c):
    return hashlib.sha256(open(c, "rb").read()).hexdigest()

if __name__ == "__main__":
    marcas = json.load(open(MARCAS, encoding="utf-8"))
    for num, nome, *_ in OBRAS:
        a = "RENATA_IMOVEIS_%s_Unidades_%s.xlsx" % (num, nome); c = os.path.join(PASTA, a)
        if os.path.exists(c) and marcas.get("Imoveis/" + a) != marca(c):
            raise SystemExit("PARADO: alguém escreveu em " + c + ". Carregar as respostas e arquivar antes de gerar de novo.")
    access = ler_access()
    for o in OBRAS:
        a = montar(*o, access); marcas["Imoveis/" + a] = marca(os.path.join(PASTA, a))
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)
