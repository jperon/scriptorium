-- Generateur neutre de fixture : ecrit un document SILE minimal.
return {
  ecrire = function(reglages)
    local dossier = reglages.sortie or "."
    os.execute("mkdir -p \"" .. dossier .. "\"")
    local f = assert(io.open(dossier .. "/livre.sil", "w"))
    f:write("\\begin{document}\nFixture neutre.\n\\end{document}\n")
    f:close()
  end,
}
