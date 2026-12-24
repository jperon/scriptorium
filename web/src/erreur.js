// Marque de la ligne fautive dans l'éditeur.
import { StateEffect, StateField } from "@codemirror/state";
import { Decoration, EditorView } from "@codemirror/view";

const poser = StateEffect.define();

export const marqueErreur = StateField.define({
  create: () => Decoration.none,
  update(marques, transaction) {
    let r = marques.map(transaction.changes);
    for (const effet of transaction.effects) {
      if (effet.is(poser)) {
        r = effet.value;
      }
    }
    return r;
  },
  provide: (champ) => EditorView.decorations.from(champ),
});

// Début de la ligne (comptée depuis 1), ou null. La colonne de SILE, décalée
// selon la construction, n'est pas suivie.
export function position(doc, ligne) {
  return ligne >= 1 && ligne <= doc.lines ? doc.line(ligne).from : null;
}

// La transaction qui marque la ligne, ou efface la marque sans ligne connue.
export function marquer(state, ligne, message) {
  const debut = position(state.doc, ligne);
  const marques =
    debut === null
      ? Decoration.none
      : Decoration.set([
          Decoration.line({
            class: "cm-ligne-fautive",
            attributes: { title: message || "" },
          }).range(debut),
        ]);
  return { effects: poser.of(marques) };
}
