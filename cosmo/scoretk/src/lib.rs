// SPDX-License-Identifier: GPL-3.0-only
//! Liaison C de scoretk : une conversion fait ce que fait
//! « scoretk NOM --from DE --to VERS -o … », sans disque ni processus, et rend
//! les mêmes messages et codes de sortie (scoretk-cli, `main.rs`). Aucune
//! option du programme n'est reproduite au-delà de ses valeurs par défaut.

use std::ffi::CStr;
use std::os::raw::{c_char, c_int};
use std::panic::{self, AssertUnwindSafe};

use scoretk::{Format, Options};

/// Échec : code de sortie du programme et son message.
type Echec = (c_int, String);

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
    // Le message d'une panique est rendu à l'appelant, pas écrit sur stderr.
    panic::set_hook(Box::new(|_| {}));
    let resultat = panic::catch_unwind(AssertUnwindSafe(|| convertir(octets, &nom, &de, &vers)))
        .unwrap_or_else(|p| {
            let raison = p
                .downcast_ref::<&str>()
                .map(|s| s.to_string())
                .or_else(|| p.downcast_ref::<String>().cloned())
                .unwrap_or_default();
            Err((101, format!("{nom} : panique interne : {raison}")))
        });
    let (code, v) = match resultat {
        Ok(v) => (0, v),
        Err((code, message)) => (code, message.into_bytes()),
    };
    let bloc = v.into_boxed_slice();
    *taille = bloc.len();
    *sortie = Box::into_raw(bloc).cast();
    code
}

/// Libère un résultat de [`stk_convertir`].
///
/// # Safety
/// `p` et `n` viennent d'un même appel à [`stk_convertir`], libéré une fois.
#[no_mangle]
pub unsafe extern "C" fn stk_liberer(p: *mut u8, n: usize) {
    drop(Box::from_raw(std::ptr::slice_from_raw_parts_mut(p, n)));
}
