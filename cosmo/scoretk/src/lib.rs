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
use scoretk_engrave::{DisplayList, ItemKind, SourceRef};
use scoretk_render_svg::render_page_with;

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
#[derive(Clone, Copy)]
struct Geometrie {
    /// Taille de portée (`#(set-global-staff-size N)`) : `spatium_mm` vaut N/4.
    portee_pt: f64,
    /// Largeur de ligne.
    largeur_pt: f64,
    /// Retrait du premier système.
    retrait_pt: f64,
    /// Hauteur de page, ou 0 pour une page très haute (tous les systèmes).
    hauteur_pt: f64,
    /// `ragged-right` / `ragged-last` : le dernier système n'est pas justifié.
    drapeau: bool,
    /// Marges de la page (fullpage : `paper-width` et `*-margin`), en points.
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
    // Un point vaut 1/72 de pouce ; le spatium est le quart de la portée.
    let spatium_mm = (geometrie.portee_pt.max(1.0) / 4.0) * 25.4 / 72.0;
    let spatium_pt = spatium_mm * 72.0 / 25.4;
    let pleine_page = geometrie.hauteur_pt > 0.0;
    {
        let style = &mut score.engraving.style;
        style.spatium_mm = spatium_mm;
        style.page_width_in = geometrie.largeur_pt / 72.0;
        let (gauche, droite, haut, bas) = if pleine_page {
            (
                geometrie.gauche_pt.max(0.0),
                geometrie.droite_pt.max(0.0),
                geometrie.haut_pt.max(0.0),
                geometrie.bas_pt.max(0.0),
            )
        } else {
            (0.0, 0.0, 0.0, 0.0)
        };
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
        if pleine_page {
            style.page_height_in = geometrie.hauteur_pt / 72.0;
        } else {
            // Une page très haute (sans débordement de i32 en 1/1024 sp)
            // contient tous les systèmes, rendus ensuite un par un.
            let max_in = (i32::MAX as f64) * spatium_mm / (1024.0 * 25.4);
            style.page_height_in = 1000.0_f64.min(max_in / 4.0).max(1.0);
        }
        // La page ne répartit pas les systèmes verticalement.
        style.enable_vertical_spread = false;
        style.last_system_fill_limit = if geometrie.drapeau { 100.0 } else { 0.0 };
        style.enable_indentation_on_first_system = geometrie.retrait_pt > 0.0;
        style.first_system_indentation_sp = if geometrie.retrait_pt > 0.0 {
            geometrie.retrait_pt / spatium_pt
        } else {
            0.0
        };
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
    // La partition est rendue deux fois au plus : le nombre de systèmes ne se
    // connaît qu'après gravure, et un système unique garde sa largeur naturelle.
    let copie = score.clone();
    let mut graveur = scoretk::engrave(score, &options)
        .map_err(|e| (1, format!("{nom} : gravure impossible : {e}")))?;
    if graveur.systems().len() == 1 && !geometrie.drapeau {
        let mut copie = copie;
        copie.engraving.style.last_system_fill_limit = 100.0;
        graveur = scoretk::engrave(copie, &options)
            .map_err(|e| (1, format!("{nom} : gravure impossible : {e}")))?;
    }
    let hauteur_titre = graveur.spec().title_frame_height;
    let mut sortie = Vec::new();
    champ(&mut sortie, hauteur_titre.to_string().as_bytes());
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
        if hauteur_titre > 0 {
            let page = graveur.page(0);
            let mut titre = DisplayList::new(0);
            let mut haut = i32::MAX;
            let mut bas = i32::MIN;
            for item in page.items.iter() {
                if item.kind == ItemKind::Text && item.source == SourceRef::none() {
                    if let Some((_, y0, _, y1)) = item.bbox(&page) {
                        haut = haut.min(y0);
                        bas = bas.max(y1);
                    }
                    titre.items.push(item.clone());
                }
            }
            if haut <= bas {
                let mut spec = graveur.spec().clone();
                spec.page_height = hauteur_titre;
                let svg = render_page_with(&titre, &spec, &rendu);
                let svg = recadrer_viewbox(&svg, haut, bas - haut);
                let mut dessin = Vec::with_capacity(svg.len() + 1);
                dessin.push(b'T');
                dessin.extend_from_slice(svg.as_bytes());
                champ(&mut sortie, &dessin);
            }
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

/// Recadre le viewBox vertical d'un SVG sur la boîte d'encre du titre.
fn recadrer_viewbox(svg: &str, haut: i32, hauteur: i32) -> String {
    let Some(debut) = svg.find("viewBox=\"") else {
        return svg.to_owned();
    };
    let debut = debut + 9;
    let Some(fin) = svg[debut..].find('"') else {
        return svg.to_owned();
    };
    let fin = debut + fin;
    let champs: Vec<&str> = svg[debut..fin].split_whitespace().collect();
    if champs.len() != 4 {
        return svg.to_owned();
    }
    let nouveau = format!("{} {} {} {}", champs[0], haut, champs[2], hauteur.max(1));
    format!("{}{}{}", &svg[..debut], nouveau, &svg[fin..])
}

/// Grave un `.ly` de `len` octets et rend, dans `sortie` (à libérer par
/// [`stk_liberer`]), des champs séparés par zéro : hauteur du cadre de titre
/// (1/1024 d'espace de portée), éléments non gravés (texte, peut être vide),
/// puis un dessin par champ : « T » suivi du SVG de la page pour le cadre de
/// titre, « S » suivi du SVG d'un système.
///
/// `portee`, `largeur`, `retrait` et `hauteur` sont en points (1/72 de pouce) ;
/// `hauteur` nulle (ou négative) met tous les systèmes sur une page très
/// haute. `drapeau` non nul est `ragged-right`.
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
    portee: f64,
    largeur: f64,
    retrait: f64,
    hauteur: f64,
    drapeau: c_int,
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
        portee_pt: portee,
        largeur_pt: largeur,
        retrait_pt: retrait,
        hauteur_pt: hauteur,
        drapeau: drapeau != 0,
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
