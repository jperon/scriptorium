compare = require("scriptorium.web.gregobase_compare")

assertion = (nom, cond) ->
  if not cond
    io.stderr\write("ECHEC: " .. nom .. "\n")
    os.exit(1)
  io.stderr\write("ok: " .. nom .. "\n")

-- Casse/accents du premier mot ignorés.
a = "name:Populus;\n%%\n(c4) PO(g)pu(g)lus(g) Do(h)mi(i)nus(j)\n"
b = "name:Populus;\n%%\n(c4) Pó(g)pu(g)lus(g) Do(h)mi(i)nus(j)\n"
assertion("premier mot casse/accent", compare.normaliser(a) == compare.normaliser(b))

-- Syllabation différente = différent.
c = "name:Exsultet;\n%%\n(c4) exSUL(g)TET(g) iam(h)\n"
d = "name:Exsultet;\n%%\n(c4) Ex(g)súl(g)tet(g) iam(h)\n"
assertion("syllabation differente", compare.normaliser(c) != compare.normaliser(d))

-- Étoile : <c>✳</c> et ✳ et * comparés pareil.
e = "name:A;\n%%\n(c4) A(g)men(g) <c>✳</c>(::)\n"
f = "name:A;\n%%\n(c4) A(g)men(g) *(::)\n"
g = "name:A;\n%%\n(c4) A(g)men(g) ✳(::)\n"
assertion("etoile <c>✳</c>", compare.normaliser(e) == compare.normaliser(f))
assertion("etoile ✳", compare.normaliser(g) == compare.normaliser(f))

-- Tilde en tête de mot retirée.
h1 = "name:K;\n%%\n(c4) Ký(f)ri(g)e(h) ~e(i)lé(j)i(k)son(l)\n"
h2 = "name:K;\n%%\n(c4) Ký(f)ri(g)e(h) e(i)lé(j)i(k)son(l)\n"
assertion("tilde tete de mot", compare.normaliser(h1) == compare.normaliser(h2))

-- Une note changée = différent.
n1 = "name:N;\n%%\n(c4) A(g)men(h)\n"
n2 = "name:N;\n%%\n(c4) A(g)men(g)\n"
assertion("note changee", compare.normaliser(n1) != compare.normaliser(n2))

-- Fusion : garde en-têtes et casse locale, prend musique distante.
local_src = "name:Local;\noffice-part:Antienne;\n%%\n(c4) PO(g)pu(g)lus(g) <c>✳</c>(::)\n"
distant = "name:Distant;\noffice-part:Autre;\n%%\n(c4) Pó(g)pu(g)lus(g) *(::Z)\n"
fusion = compare.fusionner(local_src, distant)
assertion("fusion garde en-tete local", fusion\match("^name:Local;") != nil)
assertion("fusion garde office-part local", fusion\match("office%-part:Antienne;") != nil)
assertion("fusion prend musique distante", fusion\match("%(::Z%)") != nil)
assertion("fusion garde casse locale premier mot", fusion\match("PO%(g%)pu%(g%)lus") != nil)
assertion("fusion garde etoile locale", fusion\find("<c>✳</c>", 1, true) != nil)

print("gregobase_compare_test: ok")
