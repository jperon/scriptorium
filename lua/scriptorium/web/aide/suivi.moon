-- Guide : partager un document et travailler à plusieurs.

(c) ->
  h, E = c.h, c.E
  {
    {
      id: "commencer", titre: "Garder l’historique d’un document",
      blocs: {
        h.p("Vous pouvez garder l’historique d’un document libre dès sa création, ou ensuite depuis la page Suivi."),
        h.ol({
          c.etape("À la création, cochez « Garder l’historique de ce document (git) ».",
            "en réglages avancés, vous pouvez donner votre nom, votre courriel et le nom de la branche principale."),
          c.etape("Pour un document déjà créé, ouvrez sa page Suivi puis cliquez sur « Commencer le suivi ».",
            "l’état actuel du document deviendra la première version."),
        }),
        h.p("La première version est enregistrée sur la branche principale, puis votre branche de travail est créée pour enregistrer vos changements."),
        h.p("Rien n’est envoyé sur internet à ce stade : tout reste sur votre ordinateur."),
      },
    },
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
      id: "publier", titre: "Créer le dépôt partagé",
      blocs: {
        h.p("Quand votre document est suivi, la page Suivi propose de créer son dépôt partagé sur un site, puis d’y publier la branche principale et votre branche de travail."),
        h.ol({
          c.etape("Dans « Site », choisissez « GitHub », « GitLab » ou « Forgejo ou Gitea (Codeberg…) ».",
            "pour votre propre site, ouvrez « Adresse du site (si c’est votre propre site) » ; laissez vide pour le site officiel."),
          c.etape("Donnez le nom du dépôt, choisissez « Dépôt privé » ou « Dépôt public », puis indiquez le jeton d’accès.",
            "le dépôt privé est choisi par défaut."),
          c.etape("Cliquez sur « Créer le dépôt partagé ».",
            "le dépôt est créé sur le site, puis votre document y est publié."),
        }),
        h.p("Droits du jeton : GitHub, jeton classique avec le droit « repo », ou jeton à granularité fine avec « Administration » et « Contents » en écriture ; GitLab, droits « api » et « write_repository » ; Gitea, droits de création de dépôt."),
        h.p("Le jeton n’est jamais écrit sur le disque ; il est gardé seulement jusqu’à la fermeture de Scriptorium si vous cochez « Retenir le jeton jusqu’à la fermeture de Scriptorium »."),
        h.p("Pour un dépôt d’une organisation ou d’un groupe, créez-le vide sur le site, sans README, puis collez son adresse dans « Adresse du dépôt partagé (https) », cliquez sur « Enregistrer l’adresse », puis sur « Publier le document »."),
        h.p("Si l’envoi a échoué après la création, ne créez pas un deuxième dépôt : si la page dit que le dépôt n’a pas pu être relié, cliquez sur « Relier ce dépôt » ; si la publication a échoué, cliquez de nouveau sur « Publier le document » sur la page affichée. Si le message dit de vérifier sur le site si le dépôt n’a pas été créé quand même, faites-le avant d’essayer encore."),
      },
    },
    {
      id: "echanges", titre: "Recevoir et envoyer",
      blocs: {
        h.p("Le bouton « Recevoir les nouveautés » récupère les changements faits par les autres."),
        h.p("Le bouton « Envoyer mes versions » envoie votre branche de travail sur le dépôt. La page propose ensuite un lien « Terminer la proposition sur … », avec le nom du site."),
        h.p("Si vous n’avez pas le droit d’écrire sur ce dépôt, créez votre copie personnelle (une « fourche ») sur le site du dépôt, puis collez son adresse dans « Ma copie personnelle ». Les envois iront vers votre copie ; les nouveautés continueront à venir du dépôt partagé."),
        h.p { class: "note", "Si la même partie a été modifiée des deux côtés, la réception s’arrête sans rien casser et la page vous l’indique : envoyez votre branche de travail puis réglez le conflit sur le site du dépôt." },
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
