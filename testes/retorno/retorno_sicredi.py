#!/usr/bin/env python3
"""Retorno CNAB 240 do Sicredi: leitor independente e montador do arquivo de teste (B4a, 23/12/2026).
Autor: Celso de Freitas / Refatorado: Claude

Nao usa nada do SisCMJ: a tabela abaixo foi copiada do manual CNAB 240 v2.9 (capitulo 9).

Uso:
  python retorno_sicredi.py ARQUIVO...           le um retorno real, confere com o manual e lista os titulos
  python retorno_sicredi.py --manual MANUAL.txt  confere a tabela com o texto do manual (pdftotext -layout)
  python retorno_sicredi.py --teste TESTE.sql    monta o arquivo inventado e grava no meio do teste B4a
Tipos: N = numeros; B = em branco; A = texto livre; D = data; Z = data ou zeros; V = valor ou branco; =xxx = fixo.
"""
import re
import sys
from datetime import datetime

DET = [(1, 3, "=748"), (4, 7, "N"), (8, 8, "=3"), (9, 13, "N")]
LAYOUT = {
    "0": [(1, 3, "=748"), (4, 7, "=0000"), (8, 8, "=0"), (9, 17, "B"), (18, 18, "N"), (19, 32, "N"), (33, 52, "B"), (53, 57, "N"), (58, 58, "B"), (59, 70, "N"),
          (71, 71, "N"), (72, 72, "B"), (73, 102, "A"), (103, 132, "=SICREDI"), (133, 142, "A"), (143, 143, "=2"), (144, 151, "D"), (152, 157, "N"), (158, 163, "N"),
          (164, 166, "=081"), (167, 171, "=01600"), (172, 191, "B"), (192, 211, "B"), (212, 240, "B")],
    "1": [(1, 3, "=748"), (4, 7, "=0001"), (8, 8, "=1"), (9, 9, "=T"), (10, 11, "=01"), (12, 13, "B"), (14, 16, "=040"), (17, 17, "B"), (18, 18, "N"), (19, 33, "N"),
          (34, 53, "B"), (54, 58, "N"), (59, 59, "B"), (60, 71, "N"), (72, 72, "N"), (73, 73, "B"), (74, 103, "A"), (104, 143, "B"), (144, 183, "B"), (184, 191, "N"),
          (192, 199, "D"), (200, 207, "Z"), (208, 240, "B")],
    "T": DET + [(14, 14, "=T"), (15, 15, "B"), (16, 17, "A"), (18, 22, "N"), (23, 23, "B"), (24, 35, "N"), (36, 36, "N"), (37, 37, "B"), (38, 57, "A"), (58, 58, "N"),
          (59, 73, "A"), (74, 81, "Z"), (82, 96, "N"), (97, 99, "V"), (100, 104, "V"), (105, 105, "B"), (106, 130, "A"), (131, 132, "N"), (133, 133, "N"), (134, 148, "N"),
          (149, 188, "A"), (189, 198, "B"), (199, 213, "V"), (214, 223, "A"), (224, 240, "B")],
    "U": DET + [(14, 14, "=U"), (15, 15, "A"), (16, 17, "A"), (18, 32, "V"), (33, 47, "V"), (48, 62, "V"), (63, 77, "V"), (78, 92, "V"), (93, 107, "V"), (108, 122, "V"),
          (123, 137, "V"), (138, 145, "Z"), (146, 153, "Z"), (154, 157, "B"), (158, 165, "B"), (166, 180, "V"), (181, 210, "B"), (211, 213, "V"), (214, 233, "V"), (234, 240, "B")],
    "Y": DET + [(14, 14, "=Y"), (15, 15, "B"), (16, 17, "A"), (18, 19, "=04"), (20, 69, "B"), (70, 71, "B"), (72, 80, "A"), (81, 81, "A"), (82, 158, "A"), (159, 193, "A"), (194, 240, "B")],
    "5": [(1, 3, "=748"), (4, 7, "N"), (8, 8, "=5"), (9, 17, "B"), (18, 23, "N"), (24, 29, "V"), (30, 46, "V"), (47, 52, "V"), (53, 69, "V"), (70, 75, "V"), (76, 92, "V"),
          (93, 98, "V"), (99, 115, "V"), (116, 123, "A"), (124, 240, "B")],
    "9": [(1, 3, "=748"), (4, 7, "=9999"), (8, 8, "=9"), (9, 17, "B"), (18, 23, "=000001"), (24, 29, "N"), (30, 35, "V"), (36, 240, "B")],
}
CAPITULOS = {"0": "9.2 Registro Header do Arquivo", "1": "9.3 Registro Header do Lote", "T": "9.4 Registro Detalhe Segmento T", "U": "9.5 Registro Detalhe Segmento U",
             "Y": "9.6 Registro Detalhe Segmento Y04", "5": "9.7 Registro Trailler de Lote", "9": "9.8 Registro Trailler de Arquivo"}


def data(t):
    try:
        return datetime.strptime(t, "%d%m%Y").date()
    except ValueError:
        return None


def campo_ok(v, tipo):
    if tipo == "A": return True
    if tipo == "B": return v.strip() == ""
    if tipo == "N": return v.isdigit()
    if tipo == "V": return v.strip() == "" or v.isdigit()
    if tipo == "D": return data(v) is not None
    if tipo == "Z": return v.strip("0 ") == "" or data(v) is not None
    return v.rstrip() == tipo[1:]


def conferir(nome, bruto):
    linhas = [x for x in bruto.decode("latin-1").replace("\r", "").replace("\x1a", "").split("\n") if x.strip()]
    erros, titulo = [], None
    for n, linha in enumerate(linhas, 1):
        if len(linha) != 240:
            erros.append(f"linha {n}: {len(linha)} posicoes")
        linha = linha.ljust(240)
        chave = linha[7] if linha[7] in "0159" else linha[13]
        if chave not in LAYOUT:
            erros.append(f"linha {n}: segmento '{chave}' nao esta no manual"); continue
        for de, ate, tipo in LAYOUT[chave]:
            if not campo_ok(linha[de - 1:ate], tipo):
                erros.append(f"linha {n} ({chave}), posicoes {de} a {ate}: '{linha[de - 1:ate]}' ({tipo})")
        c = lambda de, ate: linha[de - 1:ate].strip()
        v = lambda de, ate: int(c(de, ate) or 0) / 100
        if chave == "0":
            print(f"{nome}: retorno {c(158, 163)}, gerado em {c(144, 151)}, conta {c(59, 71)}, {len(linhas)} linhas")
        elif chave == "T":
            titulo = f"  {c(16, 17)} nosso {c(38, 57)} seu {c(59, 73)} venc {c(74, 81)} valor {v(82, 96):.2f} tarifa {v(199, 213):.2f} motivos '{c(214, 223)}' uso '{c(106, 130)}'"
        elif chave == "U":
            print(f"{titulo} | acresc {v(18, 32):.2f} desc {v(33, 47):.2f} pago {v(78, 92):.2f} liquido {v(93, 107):.2f} ocorr {c(138, 145)} credito {c(146, 153)}")
        elif chave == "Y":
            print(f"     PIX {c(82, 158)} txid {c(159, 193)}")
    if int(linhas[-1][23:29]) != len(linhas):
        erros.append("quantidade de linhas no fim do arquivo")
    return erros


def conferir_manual(caminho):
    txt = open(caminho, encoding="utf-8", errors="replace").read()
    marcas = sorted((txt.rindex(t), k) for k, t in CAPITULOS.items())
    faltas = 0
    for i, (ini, k) in enumerate(marcas):
        fim = marcas[i + 1][0] if i + 1 < len(marcas) else ini + 6000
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
    print(f"Tabela x manual: {sum(len(x) for x in LAYOUT.values())} campos, {faltas} diferencas")
    return faltas


# ------------------------------------------------------------------ arquivo inventado do teste B4a

def linha(chave, **campos):
    """campos = pNN (posicao inicial) -> texto; o resto sai como o manual pede."""
    r = ""
    for de, ate, tipo in LAYOUT[chave]:
        n = ate - de + 1
        x = campos.pop(f"p{de}", None)
        if x is None:
            x = tipo[1:] if tipo[0] == "=" else "0" * n if tipo in "NVZD" else ""
        r += str(x).rjust(n, "0") if tipo in "NVZD" else str(x).ljust(n)
    assert len(r) == 240 and not campos, (chave, len(r), campos)
    return r


def nosso(seq, byte=2):
    b = f"26{byte}{seq:05d}"
    soma = sum(int(c) * (2 + i % 8) for i, c in enumerate(reversed("0999" + "11" + "12345" + b)))
    d = 11 - soma % 11
    return b + str(0 if d > 9 else d)


def url(seq):
    return f"pix-qrcode.sicredi.com.br/qr/v2/cobv/{seq:032x}"


# seq, movimento, motivos, valor, vencimento, acrescimo, desconto, pago, ocorrencia, credito, extras
CASOS = [
    (1, "02", "00", 101, "10012027", 0, 0, 0, "22122026", "", {"pix": 1}),
    (2, "02", "00", 102, "10012027", 0, 0, 0, "22122026", "", {}),
    (3, "03", "4846", 103, "10012027", 0, 0, 0, "22122026", "", {}),
    (4, "06", "04", 104, "22122026", 0, 0, 104, "21122026", "22122026", {"zeros": 1}),
    (5, "06", "00", 1000, "10122026", 24, 0, 1024, "22122026", "23122026", {}),
    (6, "61", "61", 106, "22122026", 0, 0, 106, "21122026", "21122026", {}),
    (7, "06", "00", 107, "22122026", 0, 0, 107, "21122026", "22122026", {}),
    (8, "09", "10", 108, "10012027", 0, 0, 0, "22122026", "", {}),
    (9, "36", "60", 109, "10012027", 0, 0, 0, "22122026", "", {}),
    (10, "06", "00", 110, "22122026", 0, 10, 100, "21122026", "22122026", {}),
    (11, "02", "00", 111, "10012027", 0, 0, 0, "22122026", "", {"pix": 1}),
    (12, "17", "00", 112, "22122026", 0, 0, 112, "21122026", "22122026", {}),
    (13, "06", "00", 113, "22122026", 0, 0, 113, "21122026", "22122026", {}),
    (14, "06", "00", 114, "22122026", 0, 0, 114, "21122026", "22122026", {}),
    (14, "06", "00", 114, "22122026", 0, 0, 114, "21122026", "22122026", {}),
    (15, "06", "00", 999, "22122026", 0, 0, 999, "21122026", "22122026", {}),
    (16, "06", "00", 116, "22122026", 0, 0, 116, "21122026", "22122026", {"byte": 1}),
    (0, "28", "13", 0, "", 0, 0, 0, "22122026", "", {"tarifa": 328}),
    (18, "99", "", 118, "10012027", 0, 0, 0, "22122026", "", {}),
    (19, "06", "00", 119, "22122026", 0, 0, 119, "23122026", "24122026", {}),
    (20, "03", "63", 120, "10012027", 0, 0, 0, "22122026", "", {}),
    (21, "P1", "", 121, "10012027", 0, 0, 0, "22122026", "", {"pix": 1}),
    (22, "06", "00", 122, "22122026", 5, 0, 127, "22122026", "23122026", {}),
    (23, "06", "00", 123, "22122026", 0, 0, 123, "21122026", "22122026", {}),
    (24, "06", "00", 124, "22122026", 0, 0, 124, "21122026", "", {}),
    (25, "06", "00", 125, "10122026", 1, 0, 126, "21122026", "22122026", {}),
    (26, "06", "00", 126, "22122026", 0, 0, 126, "21122026", "22122026", {}),
]


def montar():
    conta = dict(p53="00999", p59="12345", p71="6")
    ls = [linha("0", p18="2", p19="11222333000181", **conta, p73="EMPRESA B4A LTDA", p144="23122026", p152="063000", p158="7"),
          linha("1", p18="2", p19="11222333000181", p54="00999", p60="12345", p72="6", p74="EMPRESA B4A LTDA", p184="7", p192="23122026", p200="23122026")]
    seq = 0
    for s, mov, motivo, valor, venc, acr, desc, pago, ocor, cred, ex in CASOS:
        nn = nosso(s, ex.get("byte", 2)) if s else ""
        seq += 1
        ls.append(linha("T", p4="0001", p9=seq, p16=mov, p18="00999", p24="12345", p36="6", p38=nn.zfill(20) if "zeros" in ex else nn, p58="1", p59=str(s) if s else "",
                        p74=venc or "0", p82=valor * 100, p106=f"<<ID{s:02d}>>" if s and "byte" not in ex else "", p131="09", p133="1", p134="52998224725",
                        p149="CLIENTE B4A", p199=ex.get("tarifa", 0), p214=motivo))
        seq += 1
        ls.append(linha("U", p4="0001", p9=seq, p16=mov, p18=acr * 100, p33=desc * 100, p78=pago * 100, p93=pago * 100, p138=ocor, p146=cred or "0"))
        if "pix" in ex:
            seq += 1
            ls.append(linha("Y", p4="0001", p9=seq, p16=mov, p82=url(s), p159=f"TXID{s:026d}"))
    ls.append(linha("5", p4="0001", p18=len(ls)))
    ls.append(linha("9", p24=len(ls) + 1))
    return ls


def main():
    if sys.argv[1:2] == ["--manual"]:
        return 1 if conferir_manual(sys.argv[2]) else 0
    if sys.argv[1:2] == ["--teste"]:
        ls = montar()
        erros = conferir("arquivo de teste", "\r\n".join(ls).encode("ascii") + b"\r\n")
        t = open(sys.argv[2], encoding="utf-8-sig", newline="").read()
        ini, fim = "-- <arquivo do montador>\r\n", "-- </arquivo do montador>\r\n"
        a, b = t.index(ini) + len(ini), t.index(fim)
        corpo = "".join(f"SET @F += CAST('{x.rstrip()}' AS CHAR(240)) + CHAR(13) + CHAR(10);\r\n" for x in ls)
        open(sys.argv[2], "w", encoding="utf-8-sig", newline="").write(t[:a] + corpo + t[b:])
    else:
        erros = []
        for caminho in sys.argv[1:]:
            erros += [f"{caminho}: {e}" for e in conferir(caminho, open(caminho, "rb").read())]
    for e in erros:
        print("ERRO", e)
    print("RESULTADO:", "OK" if not erros else f"{len(erros)} erro(s)")
    return 1 if erros else 0


if __name__ == "__main__":
    sys.exit(main())
