-- Guide : partager un document et travailler à plusieurs.

(c) ->
  h, E = c.h, c.E
  {
    {
      id: "recuperer", titre: "Récupérer un document partagé",
      blocs: {
        h.p("Le suivi permet de garder l’historique d’un document et de le partager avec d’autres personnes, grâce à un dépôt partagé (un endroit sur internet qui garde les versions)."),
        h.p { class: "note", "Sécurité : ne récupérez un document que si vous faites confiance à la personne qui l’a partagé. Un document peut contenir des programmes qui s’exécutent à la gravure." },
        h.ol({
          c.etape("Sur la page d’accueil, ouvrez « Récupérer un document partagé (dépôt git) ».",
            "le formulaire demande l’adresse du dépôt, un titre, et si besoin un jeton d’accès."),
          c.etape("Collez l’adresse du dépôt, puis cliquez sur « Récupérer ».",
            "le document s’ouvre. S’il a déjà été préparé, vous pouvez le graver."),
        }),
        h.p("Si le dépôt est privé, indiquez le jeton d’accès qu’on vous a donné. Le jeton n’est pas enregistré sur le disque ; il est gardé seulement jusqu’à la fermeture de Scriptorium."),
      },
    },
    {
      id: "enregistrer", titre: "Enregistrer une version",
      blocs: {
        h.p("Dans la page « Suivi » du document, vous voyez les fichiers modifiés."),
        h.ol({
          c.etape("Cochez les fichiers à garder, écrivez un court message (ce que vous avez changé), puis cliquez sur « Enregistrer une version ».",
            "la version apparaît dans l’historique."),
        }),
        h.p("Votre nom et votre courriel seront visibles par les personnes qui ont accès au dépôt."),
      },
    },
    {
      id: "echanges", titre: "Recevoir et envoyer",
      blocs: {
        h.p("Le bouton « Recevoir les nouveautés » récupère les changements faits par les autres."),
        h.p("Le bouton « Envoyer mes versions » envoie votre travail sur le dépôt. La page propose ensuite un lien pour terminer la proposition sur le site du dépôt."),
        h.p("Si vous n’avez pas le droit d’écrire sur ce dépôt, créez votre copie personnelle (une « fourche ») sur le site du dépôt, puis collez son adresse dans « Ma copie personnelle ». Les envois iront vers votre copie ; les nouveautés continueront à venir du dépôt partagé."),
        h.p { class: "note", "Si la même partie a été modifiée des deux côtés, la réception s’arrête sans rien casser et la page vous l’indique : envoyez votre branche puis réglez le conflit sur le site du dépôt." },
      },
    },
    {
      id: "branches", titre: "Essayer une variante (branches)",
      blocs: {
        h.p("Une branche est une variante du document, pour essayer sans toucher au reste."),
        h.p("Créez une branche avec « Créer une branche » : les modifications en cours sont emportées sur la nouvelle branche."),
        h.p("La branche principale sert à regarder ; pour enregistrer, créez une branche."),
        h.p("Utilisez « Comparer » pour voir ce qu’une branche change par rapport à une autre ; en inversant les deux branches, les lignes ajoutées deviennent retirées."),
        h.p("« Supprimer… » demande confirmation : les versions propres à la branche sont annoncées avant la suppression."),
      },
    },
  }
