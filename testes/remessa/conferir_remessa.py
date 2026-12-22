#!/usr/bin/env python3
"""Leitor independente da remessa CNAB 240 do Sicredi (B3b, 22/12/2026).
Autor: Celso de Freitas / Refatorado: Claude

Nao usa nada do SisCMJ: a tabela abaixo foi copiada do manual CNAB 240 v2.9 (capitulo 8),
campo por campo, e cada linha do arquivo e lida por ela.

Uso:
  python conferir_remessa.py ARQUIVO...            arquivo de remessa, ou a saida do teste B3b
  python conferir_remessa.py --manual MANUAL.txt   confere a tabela com o texto do manual
                                                   (pdftotext -layout manual.pdf MANUAL.txt)
Tipos: N = so numeros; B = em branco; A = texto; D = data DDMMAAAA; Z = data ou zeros;
       =xxx = valor fixo; /a/b = um destes valores.
"""
import re
import sys
from datetime import datetime

ACEITOS = set("0123456789 !*-$()[]{},.;:/\\#%&@+=ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
MOVIMENTOS = "/01/02"

def detalhe(seg, mov=MOVIMENTOS):
    return [(1, 3, "=748"), (4, 7, "=0001"), (8, 8, "=3"), (9, 13, "N"), (14, 14, "=" + seg), (15, 15, "B"), (16, 17, mov)]

LAYOUT = {
    "0": [(1, 3, "=748"), (4, 7, "=0000"), (8, 8, "=0"), (9, 17, "B"), (18, 18, "/1/2"), (19, 32, "N"), (33, 52, "B"), (53, 57, "N"), (58, 58, "B"),
          (59, 70, "N"), (71, 71, "N"), (72, 72, "B"), (73, 102, "A"), (103, 132, "=SICREDI"), (133, 142, "B"), (143, 143, "=1"), (144, 151, "D"),
          (152, 157, "N"), (158, 163, "N"), (164, 166, "=081"), (167, 171, "=01600"), (172, 191, "B"), (192, 211, "B"), (212, 240, "B")],
    "1": [(1, 3, "=748"), (4, 7, "=0001"), (8, 8, "=1"), (9, 9, "=R"), (10, 11, "=01"), (12, 13, "B"), (14, 16, "=040"), (17, 17, "B"), (18, 18, "/1/2"),
          (19, 33, "N"), (34, 53, "B"), (54, 58, "N"), (59, 59, "B"), (60, 71, "N"), (72, 72, "N"), (73, 73, "B"), (74, 103, "A"), (104, 143, "B"),
          (144, 183, "B"), (184, 191, "N"), (192, 199, "D"), (200, 207, "=00000000"), (208, 240, "B")],
    "P": detalhe("P") + [(18, 22, "N"), (23, 23, "B"), (24, 35, "N"), (36, 36, "N"), (37, 37, "B"), (38, 57, "A"), (58, 58, "=1"), (59, 59, "=1"),
          (60, 60, "/1/2"), (61, 61, "=2"), (62, 62, "=2"), (63, 77, "A"), (78, 85, "D"), (86, 100, "N"), (101, 105, "=00000"), (106, 106, "B"),
          (107, 108, "/03/05/06/07/12/13/16/17/19/32/99"), (109, 109, "/A/N"), (110, 117, "D"), (118, 118, "/1/2/3"), (119, 126, "Z"), (127, 141, "N"),
          (142, 142, "=0"), (143, 150, "=00000000"), (151, 165, "=" + "0" * 15), (166, 180, "=" + "0" * 15), (181, 195, "=" + "0" * 15), (196, 220, "A"),
          (221, 221, "=3"), (222, 223, "=00"), (224, 224, "=1"), (225, 227, "=000"), (228, 229, "=09"), (230, 239, "=" + "0" * 10), (240, 240, "B")],
    "Q": detalhe("Q") + [(18, 18, "/1/2"), (19, 33, "N"), (34, 73, "A"), (74, 113, "A"), (114, 128, "B"), (129, 136, "N"), (137, 151, "A"), (152, 153, "A"),
          (154, 154, "=0"), (155, 169, "B"), (170, 209, "B"), (210, 212, "=000"), (213, 232, "B"), (233, 240, "B")],
    "R": detalhe("R", "=01") + [(18, 18, "=0"), (19, 26, "=00000000"), (27, 41, "=" + "0" * 15), (42, 42, "=0"), (43, 50, "=00000000"), (51, 65, "=" + "0" * 15),
          (66, 66, "/1/2"), (67, 74, "D"), (75, 89, "N"), (90, 99, "B"), (100, 139, "B"), (140, 179, "B"), (180, 199, "B"), (200, 207, "=00000000"),
          (208, 210, "=000"), (211, 215, "=00000"), (216, 216, "=0"), (217, 228, "=" + "0" * 12), (229, 229, "B"), (230, 230, "B"), (231, 231, "=0"), (232, 240, "B")],
    "Y": detalhe("Y", "=01") + [(18, 19, "=04"), (20, 69, "B"), (70, 71, "B"), (72, 80, "B"), (81, 81, "B"), (82, 158, "A"), (159, 193, "B"), (194, 240, "B")],
    "5": [(1, 3, "=748"), (4, 7, "=0001"), (8, 8, "=5"), (9, 17, "B"), (18, 23, "N"), (24, 29, "=000000"), (30, 46, "=" + "0" * 17), (47, 52, "=000000"),
          (53, 69, "=" + "0" * 17), (70, 75, "=000000"), (76, 92, "=" + "0" * 17), (93, 98, "=000000"), (99, 115, "=" + "0" * 17), (116, 123, "B"), (124, 240, "B")],
    "9": [(1, 3, "=748"), (4, 7, "=9999"), (8, 8, "=9"), (9, 17, "B"), (18, 23, "=000001"), (24, 29, "N"), (30, 35, "=000000"), (36, 240, "B")],
}
# capitulo do manual de cada linha
CAPITULOS = {"0": "8.2 Registro Header do Arquivo", "1": "8.3 Registro Header do Lote", "P": "8.4 Registro Detalhe Segmento P", "Q": "8.5 Registro Detalhe Segmento Q",
             "R": "8.6 Registro Detalhe Segmento R", "Y": "8.9 Registro Detalhe Segmento Y04", "5": "8.10 Registro Trailler do Lote", "9": "8.11 Registro Trailler do Arquivo"}


def data(t):
    try:
        return datetime.strptime(t, "%d%m%Y").date()
    except ValueError:
        return None


def modulo11(t):
    soma = sum(int(c) * (2 + i % 8) for i, c in enumerate(reversed(t)))
    d = 11 - soma % 11
    return 0 if d > 9 else d


def cpf_cnpj_ok(t):
    t = t[-11:] if t[:-11].strip("0") == "" else t[-14:]
    n = [int(c) for c in t]
    if len(set(n)) == 1:
        return False
    for corte in (len(n) - 2, len(n) - 1):
        pesos = list(range(corte + 1, 1, -1)) if len(n) == 11 else [2 + i % 8 for i in range(corte)][::-1]
        r = sum(a * b for a, b in zip(n, pesos)) % 11
        if n[corte] != (0 if r < 2 else 11 - r):
            return False
    return True


def ler_campos(nome, chave, linha, erros, n):
    campos = {}
    for de, ate, tipo in LAYOUT[chave]:
        v = linha[de - 1:ate]
        campos[de] = v
        ok = (v.strip() == "" if tipo == "B" else v.isdigit() if tipo == "N" else data(v) is not None if tipo == "D"
              else (v == "00000000" or data(v) is not None) if tipo == "Z" else (v.strip() != "" and v[0] != " ") if tipo == "A"
              else v.rstrip() == tipo[1:] if tipo[0] == "=" else v in tipo[1:].split("/"))
        if not ok:
            erros.append(f"{nome} linha {n} ({chave}), posicoes {de} a {ate}: '{v}' fora do manual ({tipo})")
    return campos


def conferir(nome, linhas):
    erros, boletos, atual = [], [], None
    for n, linha in enumerate(linhas, 1):
        if len(linha) != 240:
            erros.append(f"{nome} linha {n}: {len(linha)} posicoes")
            continue
        fora = {c for c in linha if c not in ACEITOS}
        if fora:
            erros.append(f"{nome} linha {n}: caractere nao aceito {sorted(fora)}")
        chave = "0" if n == 1 else "1" if n == 2 else "5" if n == len(linhas) - 1 else "9" if n == len(linhas) else linha[13]
        if chave not in LAYOUT:
            erros.append(f"{nome} linha {n}: segmento '{chave}' inesperado")
            continue
        antes = len(erros)
        c = ler_campos(nome, chave, linha, erros, n)
        if len(erros) > antes:   # campo fora do manual: nao da para interpretar o resto
            return erros, boletos
        if chave in "PQRY" and int(c[9]) != n - 2:
            erros.append(f"{nome} linha {n}: sequencia {c[9]}")
        if chave == "0":
            cab = c
            if not cpf_cnpj_ok(c[19]):
                erros.append(f"{nome}: CNPJ da empresa invalido")
        elif chave == "1":
            if (int(c[19]), c[54], c[60], c[72], c[74], int(c[184]), c[192]) != (int(cab[19]), cab[53], cab[59], cab[71], cab[73], int(cab[158]), cab[144]):
                erros.append(f"{nome}: cabecalho do lote diferente do cabecalho do arquivo")
        elif chave == "P":
            atual = {"seu": c[63].strip(), "nosso": c[38].strip(), "mov": c[16], "venc": data(c[78]), "valor": int(c[86]) / 100, "especie": c[107], "juros": int(c[127]) / 100, "segs": "P", "multa": 0.0, "pix": ""}
            boletos.append(atual)
            if (c[18], c[24], c[36]) != (cab[53], cab[59], cab[71]):
                erros.append(f"{nome} linha {n}: conta diferente do cabecalho")
            if len(atual["nosso"]) != 9 or not atual["nosso"].isdigit() or atual["nosso"][2] == "1":
                erros.append(f"{nome} linha {n}: nosso numero {atual['nosso']}")
            if " " in atual["seu"] or len(atual["seu"]) > 10:
                erros.append(f"{nome} linha {n}: seu numero {atual['seu']}")
            if atual["valor"] <= 0:
                erros.append(f"{nome} linha {n}: valor zerado")
            espera = "3" if atual["juros"] == 0 else "2"
            if c[118] != espera or (c[119] == "00000000") != (atual["juros"] == 0) or (atual["juros"] and (data(c[119]) - atual["venc"]).days != 1):
                erros.append(f"{nome} linha {n}: juros incoerentes")
        elif chave in "QRY":
            atual["segs"] += chave
            if c[16] != atual["mov"]:
                erros.append(f"{nome} linha {n}: instrucao diferente do segmento P")
            if chave == "Q":
                atual.update(nome=c[34].strip(), cidade=c[137].strip())
                if not cpf_cnpj_ok(c[19]) or (c[18] == "1") != (c[19][:4] == "0000" and cpf_cnpj_ok(c[19][-11:])):
                    erros.append(f"{nome} linha {n}: CPF/CNPJ do pagador")
            if chave == "R":
                atual["multa"] = int(c[75]) / 100
                if (data(c[67]) - atual["venc"]).days != 1:
                    erros.append(f"{nome} linha {n}: data da multa")
            if chave == "Y":
                atual["pix"] = c[82].strip()
                if not re.fullmatch(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}", atual["pix"]):
                    erros.append(f"{nome} linha {n}: chave PIX")
    if int(linhas[-2][17:23]) != len(linhas) - 2 or int(linhas[-1][23:29]) != len(linhas):
        erros.append(f"{nome}: quantidade de registros no fim")
    for b in boletos:
        if b["segs"] not in ("PQ", "PQR", "PQY", "PQRY"):
            erros.append(f"{nome} boleto {b['seu']}: segmentos {b['segs']}")
    print(f"{nome}: remessa {int(linhas[0][157:163])}, {len(linhas)} linhas, {sum(b['mov'] == '01' for b in boletos)} entradas, "
          f"{sum(b['mov'] == '02' for b in boletos)} baixas, R$ {sum(b['valor'] for b in boletos if b['mov'] == '01'):.2f}")
    return erros, boletos


def conferir_manual(caminho):
    txt = open(caminho, encoding="utf-8", errors="replace").read()
    marcas = sorted((txt.rindex(t), k) for k, t in CAPITULOS.items())
    faltas = 0
    for i, (ini, k) in enumerate(marcas):
        fim = marcas[i + 1][0] if i + 1 < len(marcas) else ini + 6000
        fim = min([fim] + [p for p in (txt.find("8.7 Registro Detalhe Segmento S", ini), txt.find("9.1 Tipos de segmentos do arq", ini)) if p > 0])
        nums = {(int(a), int(b)) for a, b in re.findall(r"(?<!\d)(?=(\d{1,3})\s+(\d{1,3})\s+\d{1,3}(?!\d))", txt[ini:fim])}
        pos = 1
        for de, ate, _ in LAYOUT[k]:
            if de != pos:
                print(f"{k}: buraco na posicao {pos}"); faltas += 1
            if (de, ate) not in nums:
                print(f"{k}: {de} a {ate} nao achado no manual"); faltas += 1
            pos = ate + 1
        if pos != 241:
            print(f"{k}: termina em {pos - 1}"); faltas += 1
    print(f"Tabela x manual: {sum(len(v) for v in LAYOUT.values())} campos, {faltas} diferencas")
    return faltas


def main():
    if sys.argv[1:2] == ["--manual"]:
        return 1 if conferir_manual(sys.argv[2]) else 0
    erros = []
    for caminho in sys.argv[1:]:
        bruto = open(caminho, "rb").read()
        if b"@@" in bruto:   # saida do teste B3b
            t = bruto.decode("utf-8-sig")
            arqs, todos = {}, []
            for num, linha in re.findall(r"@@(\d+H?)\[([^\]]*)\]", t):
                arqs.setdefault(num, []).append(linha)
            for num, linhas in arqs.items():
                e, b = conferir("remessa " + num, linhas)
                erros += e; todos += b
            fichas = {}
            for m in re.findall(r"##(\d+)\|(\d+)\|(\d{9})\|(\d{47})\|(\d{8})\|([\d.]+)\|([\d.]+)\|([\d.]+)\|(\d)\|(\w+)", t):
                fichas[m[1]] = m
            for b in todos:   # contra a linha digitavel, que e o que o cliente paga
                f = fichas.get(b["seu"])
                if not f:
                    erros.append(f"boleto {b['seu']} sem ficha"); continue
                linha = f[3]
                campo = linha[4:9] + linha[10:20] + linha[21:31]
                venc = data(f[4])
                fator = (venc - datetime(1997, 10, 7).date()).days
                fator = fator if fator <= 9999 else (fator - 1000) % 9000 + 1000
                if campo[2:11] != b["nosso"] or int(linha[37:]) != round(b["valor"] * 100) or int(linha[33:37]) != fator or venc != b["venc"]:
                    erros.append(f"boleto {b['seu']}: arquivo diferente da linha digitavel")
                if b["mov"] == "01" and (float(f[6]) != b["multa"] or (f[8] == "1") != bool(b["pix"])):
                    erros.append(f"boleto {b['seu']}: multa ou PIX diferente")
                if float(f[7]) != b["juros"]:
                    erros.append(f"boleto {b['seu']}: juros diferente")
            print(f"{len(todos)} boletos comparados com a linha digitavel")
        else:
            if not bruto.endswith(b"\r\n") or bruto.count(b"\n") != bruto.count(b"\r\n"):
                erros.append(f"{caminho}: fim de linha")
            e, _ = conferir(caminho, bruto.decode("ascii").split("\r\n")[:-1])
            erros += e
    for e in erros:
        print("ERRO", e)
    print("RESULTADO:", "OK" if not erros else f"{len(erros)} erro(s)")
    return 1 if erros else 0


if __name__ == "__main__":
    sys.exit(main())
