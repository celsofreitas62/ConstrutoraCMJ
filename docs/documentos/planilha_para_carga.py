# -*- coding: utf-8 -*-
"""
I6a (26/12/2026): lê uma planilha de unidades e monta o script que chama a IMOB_Unidade_Carga_Gravar, para rodar
pelo executor no LOCAL. Serve até a tela de Unidades ter o botão de importar (I6b). O script gerado tem dados da
CMJ: gravar só em executor_sql/entrada (fora do Git).
Uso: python3 docs/documentos/planilha_para_carga.py <planilha.xlsx> <código do centro de custo> <saida.sql> [gravar]
"""
import sys, json
from openpyxl import load_workbook
from montar_planilhas_unidades import COLUNAS, VAGAS

def ler(ws, colunas):
    chaves = {t.lower(): k for t, k, _ in colunas if k}
    linhas = list(ws.iter_rows(values_only=True))
    topo = next(i for i, l in enumerate(linhas) if "número" in [str(x).strip().lower() for x in l if x])
    cab = [chaves.get(" ".join(str(x or "").split()).lower()) for x in linhas[topo]]
    if set(chaves.values()) - set(cab):
        raise SystemExit("PARADO: faltam colunas na aba " + ws.title + ": " + ", ".join(sorted(set(chaves.values()) - set(cab))))
    saida = []
    for n, l in enumerate(linhas[topo + 1:], topo + 2):
        d = {}
        for k, v in zip(cab, l):
            if k and v is not None and str(v).strip():
                d[k] = str(int(v)) if isinstance(v, float) and v.is_integer() else str(v).strip()
        if d: saida.append(dict(d, linha=n))
    return saida

if __name__ == "__main__":
    wb = load_workbook(sys.argv[1], data_only=True)
    j = lambda o: "N'" + json.dumps(o, ensure_ascii=False).replace("'", "''") + "'"
    un, vg = ler(wb["Unidades"], COLUNAS), ler(wb["Vagas"], VAGAS)
    s = """-- EXECUTOR: BANCO=SISTEMACMJ_LOCAL
SET NOCOUNT ON;
DECLARE @x TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_NOVAS INT, QTD_ALTERADAS INT, QTD_IGUAIS INT, QTD_FORA INT, QTD_VAGAS INT, QTD_ERROS INT, ITENS NVARCHAR(MAX), ID_LOTE BIGINT);
DECLARE @O INT = (SELECT e.ID_EMPREENDIMENTO FROM IMOB.Empreendimento e JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO WHERE c.CODIGO = '%s');
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
INSERT @x EXEC IMOB.IMOB_Unidade_Carga_Gravar @IdUsuario = @Geral, @IdEmpreendimento = @O, @Unidades = %s, @Vagas = %s, @SomenteConferir = %d;
SELECT SUCESSO, MENSAGEM, QTD_ERROS, ID_LOTE FROM @x;
SELECT j.* FROM @x CROSS APPLY OPENJSON(ITENS) WITH (grupo VARCHAR(10), linha INT, nome NVARCHAR(60), acao VARCHAR(10), situacao NVARCHAR(20), detalhe NVARCHAR(250)) j WHERE j.acao IN ('ERRO', 'FORA', 'ALTERA');
SELECT CODIGO, NIVEL, MENSAGEM FROM IMOB.fn_IMOB_Empreendimento_Conferencia(@O) ORDER BY ORDEM;
""" % (sys.argv[2], j(un), j(vg), 0 if len(sys.argv) > 4 and sys.argv[4] == "gravar" else 1)
    open(sys.argv[3], "w", encoding="utf-8-sig", newline="\r\n").write(s)
    print(len(un), "unidades,", len(vg), "vagas")
