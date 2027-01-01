#!/usr/bin/env python3
# Lance la commande reçue et rend son vrai code de sortie.
# Sous Windows, un programme cosmopolitan rend son code multiplié par 256,
# que Git Bash tronque à 0 : un échec passerait pour une réussite.
import subprocess
import sys

r = subprocess.run(sys.argv[1:]).returncode
sys.exit((r >> 8) & 255 if r > 255 else r)
