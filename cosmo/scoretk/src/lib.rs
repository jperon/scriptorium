// SPDX-License-Identifier: GPL-3.0-only
//! Liaison C de scoretk : une conversion fait ce que fait
//! « scoretk NOM --from DE --to VERS -o … », sans disque ni processus, et rend
//! les mêmes messages et codes de sortie (scoretk-cli, `main.rs`). Aucune
//! option du programme n'est reproduite au-delà de ses valeurs par défaut.
//!
//! La gravure ([`stk_graver`]) lit un `.ly` (ses `\include` par un rappel de
//! l'appelant), fixe la géométrie de page dans `score.engraving.style`, grave,
//! et rend le haut de page du cadre de titre puis un SVG par système. Comme la
//! conversion, elle ne touche ni aux fichiers ni aux fils : c'est l'appelant
//! qui lit les fichiers inclus et écrit les résultats.

use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_int, c_void};
use std::panic::{self, AssertUnwindSafe};

use scoretk::{Format, Options};
use scoretk::{EngraveOptions, SvgOptions};
use scoretk_engrave::PageSpec;

/// Échec : code de sortie du programme et son message.
type Echec = (c_int, String);

/// Exécute `travail` en gardant toute panique Rust de traverser la frontière C.
/// Une panique devient un échec de code 101 et son message.
fn proteger<T>(nom: &str, travail: impl FnOnce() -> Result<T, Echec>) -> Result<T, Echec> {
    // Le message d'une panique est rendu à l'appelant, pas écrit sur stderr.
    panic::set_hook(Box::new(|_| {}));
    panic::catch_unwind(AssertUnwindSafe(travail)).unwrap_or_else(|p| {
        let raison = p
            .downcast_ref::<&str>()
            .map(|s| s.to_string())
            .or_else(|| p.downcast_ref::<String>().cloned())
            .unwrap_or_default();
        Err((101, format!("{nom} : panique interne : {raison}")))
    })
}

fn convertir(octets: &[u8], nom: &str, de: &str, vers: &str) -> Result<Vec<u8>, Echec> {
    // Usage invalide : code 2, comme clap.
    let format = |f: &str| f.parse::<Format>().map_err(|e| (2, e.to_string()));
    let (de, vers) = (format(de)?, format(vers)?);
    let partition = scoretk::read(octets, de).map_err(|e| {
        if e.is_unsupported() {
            (3, format!("entrée non prise en charge : {nom} : {e}"))
        } else {
            (1, format!("{nom} : {e}"))
        }
    })?;
    // La date d'encodage MusicXML est celle du jour, comme dans le programme.
    let options = Options {
        encoding_date: aujourdhui(),
        ..Options::default()
    };
    scoretk::write(&partition, vers, &options).map_err(|e| (1, format!("{nom} → {vers} : {e}")))
}

/// Date du jour en UTC (algorithme `civil_from_days` de Howard Hinnant).
fn aujourdhui() -> String {
    let secondes = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let z = (secondes / 86_400) as i64 + 719_468;
    let ere = z.div_euclid(146_097);
    let jde = z.rem_euclid(146_097);
    let ade = (jde - jde / 1_460 + jde / 36_524 - jde / 146_096) / 365;
    let jda = jde - (365 * ade + ade / 4 - ade / 100);
    let mp = (5 * jda + 2) / 153;
    let jour = jda - (153 * mp + 2) / 5 + 1;
    let mois = if mp < 10 { mp + 3 } else { mp - 9 };
    let an = ade + ere * 400 + i64::from(mois <= 2);
    format!("{an:04}-{mois:02}-{jour:02}")
}

/// Version de scoretk, fixée à la construction (chaîne terminée par zéro).
#[no_mangle]
pub extern "C" fn stk_version() -> *const c_char {
    concat!(env!("SCORETK_VERSION"), "\0").as_ptr().cast()
}

/// Convertit `len` octets. Rend 0 et le résultat dans `sortie`, ou un code de
/// sortie (1 échec, 2 format inconnu, 3 non pris en charge, 101 panique) et le
/// message dans `sortie`. À libérer par [`stk_liberer`].
///
/// # Safety
/// `d` désigne `len` octets, `nom`, `de` et `vers` des chaînes C, `sortie` et
/// `taille` des emplacements inscriptibles.
#[no_mangle]
pub unsafe extern "C" fn stk_convertir(
    d: *const u8,
    len: usize,
    nom: *const c_char,
    de: *const c_char,
    vers: *const c_char,
    sortie: *mut *mut u8,
    taille: *mut usize,
) -> c_int {
    let texte = |p| CStr::from_ptr(p).to_string_lossy();
    let octets = std::slice::from_raw_parts(d, len);
    let (nom, de, vers) = (texte(nom), texte(de), texte(vers));
    let resultat = proteger(&nom, || convertir(octets, &nom, &de, &vers));
    rendre(resultat, sortie, taille)
}

/// Écrit le résultat d'une opération dans `sortie`/`taille` et rend son code.
fn rendre(resultat: Result<Vec<u8>, Echec>, sortie: *mut *mut u8, taille: *mut usize) -> c_int {
    let (code, v) = match resultat {
        Ok(v) => (0, v),
        Err((code, message)) => (code, message.into_bytes()),
    };
    let bloc = v.into_boxed_slice();
    unsafe {
        *taille = bloc.len();
        *sortie = Box::into_raw(bloc).cast();
    }
    code
}

/// Libère un résultat de [`stk_convertir`] ou de [`stk_graver`].
///
/// # Safety
/// `p` et `n` viennent d'un même appel, libéré une fois.
#[no_mangle]
pub unsafe extern "C" fn stk_liberer(p: *mut u8, n: usize) {
    drop(Box::from_raw(std::ptr::slice_from_raw_parts_mut(p, n)));
}

/// Résout un `\include` : rend le texte du fichier et sa longueur dans
/// `taille`, ou NULL s'il est introuvable. `depuis` est le fichier qui inclut,
/// ou NULL. Le texte reste valide jusqu'à l'appel de [`StkLibererInclude`].
pub type StkResoudreInclude = unsafe extern "C" fn(
    contexte: *mut c_void,
    chemin: *const c_char,
    depuis: *const c_char,
    taille: *mut usize,
) -> *mut c_char;

/// Libère le texte rendu par [`StkResoudreInclude`].
pub type StkLibererInclude =
    unsafe extern "C" fn(contexte: *mut c_void, texte: *mut c_char, taille: usize);

/// Géométrie d'une gravure, en points typographiques (1/72 de pouce).
///
/// Pour un score ordinaire, scoretk lit lui-même `line-width`, `indent`,
/// `ragged-right` et `ragged-last` ; seuls la page `fullpage` (que scoretk ne
/// lit ni en `set-paper-size` ni en `\pt`) et les marges viennent d'ici.
#[derive(Clone, Copy)]
struct Geometrie {
    /// Largeur de la page (`fullpage`).
    largeur_pt: f64,
    /// Retrait du premier système.
    retrait_pt: f64,
    /// Hauteur de page, ou 0 pour un score ordinaire (systèmes séparés).
    hauteur_pt: f64,
    /// Marges de la page (`fullpage`), en points.
    gauche_pt: f64,
    droite_pt: f64,
    haut_pt: f64,
    bas_pt: f64,
}

/// Ajoute un champ terminé par zéro.
fn champ(sortie: &mut Vec<u8>, valeur: &[u8]) {
    sortie.extend_from_slice(valeur);
    sortie.push(0);
}

/// Liste des éléments lus mais non gravés, la plus fréquente d'abord.
fn omissions(score: &scoretk::Score, options: &EngraveOptions) -> String {
    let mut comptes = std::collections::BTreeMap::new();
    for perte in scoretk::omitted_elements(score, options).losses {
        *comptes.entry(perte.item).or_insert(0usize) += 1;
    }
    let mut comptes: Vec<_> = comptes.into_iter().collect();
    // Tri stable : à compte égal, l'ordre des noms.
    comptes.sort_by_key(|&(_, n)| std::cmp::Reverse(n));
    comptes
        .iter()
        .map(|(item, n)| format!("{n} {item}"))
        .collect::<Vec<_>>()
        .join(", ")
}

/// Remplace l'en-tête du SVG du titre par la ligne imprimable entière : les
/// crédits sont placés en coordonnées de page à partir de `spec.margin_left`,
/// origine de la ligne, et `spec.printable_width` en est la largeur en
/// 1/1024 d'espace de portée. Seule la hauteur reste serrée sur l'encre.
fn titre_sur_la_ligne(titre: &scoretk::TitleSvg, spec: &PageSpec) -> String {
    let largeur_mm = spec.fixed_to_mm(spec.printable_width);
    let hauteur_mm = spec.fixed_to_mm(titre.height);
    let entete = format!(
        "xmlns=\"http://www.w3.org/2000/svg\" width=\"{largeur_mm:.3}mm\" \
         height=\"{hauteur_mm:.3}mm\" viewBox=\"{} {} {} {}\"",
        spec.margin_left, titre.y, spec.printable_width, titre.height
    );
    let Some(debut) = titre.svg.find("<svg ") else {
        return titre.svg.clone();
    };
    let debut = debut + 5;
    let Some(fin) = titre.svg[debut..].find('>') else {
        return titre.svg.clone();
    };
    let fin = debut + fin;
    format!(
        "{}{}{}",
        &titre.svg[..debut],
        entete,
        &titre.svg[fin..]
    )
}

fn tous_les_systemes(
    graveur: &scoretk::Engraver,
    rendu: &SvgOptions,
) -> Vec<scoretk::SystemSvg> {
    (0..graveur.page_count())
        .flat_map(|page| scoretk::engrave_page_system_svgs(graveur, page, rendu))
        .collect()
}

fn graver(
    octets: &[u8],
    nom: &str,
    geometrie: Geometrie,
    resoudre: StkResoudreInclude,
    liberer: StkLibererInclude,
    contexte: *mut c_void,
) -> Result<Vec<u8>, Echec> {
    let mut resolve = |chemin: &str, depuis: Option<&str>| -> Option<String> {
        let chemin = CString::new(chemin).ok()?;
        let depuis = match depuis {
            Some(d) => Some(CString::new(d).ok()?),
            None => None,
        };
        let mut taille = 0usize;
        let texte = unsafe {
            resoudre(
                contexte,
                chemin.as_ptr(),
                depuis.as_ref().map_or(std::ptr::null(), |d| d.as_ptr()),
                &mut taille,
            )
        };
        if texte.is_null() {
            return None;
        }
        let octets = unsafe { std::slice::from_raw_parts(texte.cast::<u8>(), taille) };
        let rendu = String::from_utf8_lossy(octets).into_owned();
        unsafe { liberer(contexte, texte, taille) };
        Some(rendu)
    };
    let mut score = scoretk::read_lilypond_with_includes(octets, &mut resolve).map_err(|e| {
        if e.is_unsupported() {
            (3, format!("entrée non prise en charge : {nom} : {e}"))
        } else {
            (1, format!("{nom} : {e}"))
        }
    })?;
    let pleine_page = geometrie.hauteur_pt > 0.0;
    {
        let style = &mut score.engraving.style;
        // Un score ordinaire garde la géométrie lue par scoretk : `line-width`,
        // `indent` et `ragged-right`/`ragged-last` ne sont pas réécrits. Pour
        // `fullpage`, scoretk ne lit ni `set-paper-size` ni `paper-height`,
        // `top-margin` ou `bottom-margin` écrits en `\pt` : la page vient de
        // l'appelant.
        if pleine_page {
            let (gauche, droite, haut, bas) = (
                geometrie.gauche_pt.max(0.0),
                geometrie.droite_pt.max(0.0),
                geometrie.haut_pt.max(0.0),
                geometrie.bas_pt.max(0.0),
            );
            style.page_width_in = geometrie.largeur_pt / 72.0;
            style.page_printable_width_in =
                ((geometrie.largeur_pt - gauche - droite).max(1.0)) / 72.0;
            style.page_odd_left_margin_in = gauche / 72.0;
            style.page_even_left_margin_in = gauche / 72.0;
            style.page_odd_right_margin_in = droite / 72.0;
            style.page_even_right_margin_in = droite / 72.0;
            style.page_odd_top_margin_in = haut / 72.0;
            style.page_even_top_margin_in = haut / 72.0;
            style.page_odd_bottom_margin_in = bas / 72.0;
            style.page_even_bottom_margin_in = bas / 72.0;
            style.page_height_in = geometrie.hauteur_pt / 72.0;
            let spatium_pt = style.spatium_mm.max(0.1) * 72.0 / 25.4;
            style.enable_indentation_on_first_system = geometrie.retrait_pt > 0.0;
            style.first_system_indentation_sp = if geometrie.retrait_pt > 0.0 {
                geometrie.retrait_pt / spatium_pt
            } else {
                0.0
            };
        }
        // La page ne répartit pas les systèmes verticalement.
        style.enable_vertical_spread = false;
    }
    let options = EngraveOptions {
        adjust_page_height: !pleine_page,
        ..EngraveOptions::default()
    };
    let omission = omissions(&score, &options);
    let rendu = SvgOptions {
        text_outlines: true,
        background: false,
    };
    let graveur = scoretk::engrave(score, &options)
        .map_err(|e| (1, format!("{nom} : gravure impossible : {e}")))?;
    let mut sortie = Vec::new();
    champ(&mut sortie, omission.as_bytes());
    if pleine_page {
        for page in 0..graveur.page_count() {
            let svg = scoretk::engrave_page_svg_with(&graveur, page, &rendu);
            let texte = String::from_utf8_lossy(&svg);
            if !texte.contains("<path") && !texte.contains("<rect") {
                continue;
            }
            let mut dessin = Vec::with_capacity(svg.len() + 1);
            dessin.push(b'P');
            dessin.extend_from_slice(&svg);
            champ(&mut sortie, &dessin);
        }
    } else {
        if let Some(titre) = scoretk::engrave_title_svg(&graveur, &rendu) {
            let svg = titre_sur_la_ligne(&titre, graveur.spec());
            let mut dessin = Vec::with_capacity(svg.len() + 1);
            dessin.push(b'T');
            dessin.extend_from_slice(svg.as_bytes());
            champ(&mut sortie, &dessin);
        }
        for systeme in tous_les_systemes(&graveur, &rendu) {
            let mut dessin = Vec::with_capacity(systeme.svg.len() + 1);
            dessin.push(b'S');
            dessin.extend_from_slice(systeme.svg.as_bytes());
            champ(&mut sortie, &dessin);
        }
    }
    Ok(sortie)
}

/// Grave un `.ly` de `len` octets et rend, dans `sortie` (à libérer par
/// [`stk_liberer`]), des champs séparés par zéro : éléments non gravés (texte,
/// peut être vide), puis un dessin par champ : « T » suivi du SVG du cadre de
/// titre, « S » suivi du SVG d'un système.
///
/// `largeur`, `retrait` et `hauteur` sont en points (1/72 de pouce) ;
/// `hauteur` nulle (ou négative) grave un score ordinaire (systèmes séparés) ;
/// positive, c'est la page `fullpage`, avec ses marges `gauche`, `droite`,
/// `haut` et `bas`.
///
/// Rend 0 ou un code de sortie (1 échec, 3 non pris en charge, 101 panique) et
/// le message dans `sortie`.
///
/// # Safety
/// `ly` désigne `len` octets, `nom` une chaîne C, `resoudre` et `liberer` sont
/// fournis ensemble, et `sortie`/`taille` des emplacements inscriptibles.
#[no_mangle]
#[allow(clippy::too_many_arguments)]
pub unsafe extern "C" fn stk_graver(
    ly: *const u8,
    len: usize,
    nom: *const c_char,
    largeur: f64,
    retrait: f64,
    hauteur: f64,
    gauche: f64,
    droite: f64,
    haut: f64,
    bas: f64,
    resoudre: StkResoudreInclude,
    liberer: StkLibererInclude,
    contexte: *mut c_void,
    sortie: *mut *mut u8,
    taille: *mut usize,
) -> c_int {
    let nom = CStr::from_ptr(nom).to_string_lossy().into_owned();
    let octets = std::slice::from_raw_parts(ly, len);
    let geometrie = Geometrie {
        largeur_pt: largeur,
        retrait_pt: retrait,
        hauteur_pt: hauteur,
        gauche_pt: gauche,
        droite_pt: droite,
        haut_pt: haut,
        bas_pt: bas,
    };
    let resultat = proteger(&nom, || {
        graver(octets, &nom, geometrie, resoudre, liberer, contexte)
    });
    rendre(resultat, sortie, taille)
}
