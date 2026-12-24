package consultation

import (
	"context"
	"io"
	"log/slog"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/reponse"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/stockage"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/testutil"
)

const compte = "po@exemple.fr"

func serveur(t *testing.T, dossier string) *Serveur {
	t.Helper()
	f := time.Date(2027, 1, 15, 23, 0, 0, 0, time.UTC)
	s, err := Nouveau(testutil.Questionnaire(t), dossier, compte, f, f.AddDate(0, 2, 0), slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	return s
}

func page(s *Serveur, entetes ...string) *httptest.ResponseRecorder {
	r := httptest.NewRequest("GET", "/", nil)
	for _, e := range entetes {
		r.Header.Add(EnTeteCompte, e)
	}
	w := httptest.NewRecorder()
	s.Handler().ServeHTTP(w, r)
	return w
}

func ecrire(t *testing.T, b *stockage.Base, n int, pseudo string, m map[string]any) string {
	t.Helper()
	q := testutil.Questionnaire(t)
	norm, err := (&reponse.Validateur{Q: q}).Valider(testutil.Envoi(t, q, testutil.Jeton(n), m))
	if err != nil {
		t.Fatal(err)
	}
	norm.Pseudo = pseudo
	id, err := b.Ecrire(context.Background(), stockage.Envoi{Normalisee: *norm, Version: q.Version, Jeton: testutil.Jeton(n),
		EmpreinteIP: testutil.Jeton(n), MaxParIP: 3, RecueLe: "2026-12-20"})
	if err != nil {
		t.Fatal(err)
	}
	return id
}

func TestAccesReserve(t *testing.T) {
	s := serveur(t, t.TempDir())
	for nom, e := range map[string][]string{"sans en-tête (Funnel)": nil, "autre compte": {"autre@exemple.fr"},
		"vide": {""}, "en-tête en double": {compte, "autre@exemple.fr"}} {
		if w := page(s, e...); w.Code != 403 || strings.Contains(w.Body.String(), "<html") {
			t.Errorf("%s : %d", nom, w.Code)
		}
	}
	if w := page(s, "PO@exemple.fr"); w.Code != 200 || !strings.Contains(w.Body.String(), "Aucune réponse pour l") {
		t.Errorf("compte autorisé, base absente : %d", w.Code)
	}
	if _, err := Nouveau(s.Q, "", " ", time.Time{}, time.Time{}, nil); err == nil {
		t.Error("démarrage accepté sans compte")
	}
}

func TestContenu(t *testing.T) {
	dossier := filepath.Join(t.TempDir(), "donnees")
	b, err := stockage.Ouvrir(dossier) // reste ouverte : le service public écrit pendant la lecture
	if err != nil {
		t.Fatal(err)
	}
	defer b.Fermer()
	s := serveur(t, dossier)
	ecrire(t, b, 1, "PseudoSecret", map[string]any{"P1": "ipad", "G1": "<script>alert(1)</script>", "X1": []string{"recherche_barre", "lignes_icones"},
		"D1": testutil.D1(false, testutil.Sec("favoris", "garder", 1), testutil.Sec("reglages", "ecarter", 0))})
	ecrire(t, b, 2, "", map[string]any{"P1": "iphone", "C12": "adore"})
	limitee := ecrire(t, b, 3, "", map[string]any{"P1": "duo", "G1": "texte-limite"})
	if err := b.Limiter(context.Background(), limitee, true); err != nil {
		t.Fatal(err)
	}
	h := page(s, compte).Body.String()
	for _, attendu := range []string{"<strong>2</strong> réponses", "&lt;script&gt;", "1. Favoris : Dans la barre", "Recherche dans la barre du bas"} {
		if !strings.Contains(h, attendu) {
			t.Errorf("absent de la page : %q", attendu)
		}
	}
	for _, interdit := range []string{"PseudoSecret", "<script", "texte-limite", limitee} {
		if strings.Contains(h, interdit) {
			t.Errorf("présent dans la page : %q", interdit)
		}
	}
	ecrire(t, b, 4, "", nil)
	if h := page(s, compte).Body.String(); !strings.Contains(h, "<strong>3</strong> réponses") {
		t.Error("une réponse arrivée après la première lecture n'apparaît pas")
	}
}

func TestLectureSeule(t *testing.T) {
	dossier := filepath.Join(t.TempDir(), "donnees")
	b, err := stockage.Ouvrir(dossier)
	if err != nil {
		t.Fatal(err)
	}
	defer b.Fermer()
	id := ecrire(t, b, 1, "", nil)
	l, err := stockage.OuvrirLecture(dossier)
	if err != nil {
		t.Fatal(err)
	}
	defer l.Fermer()
	if err := l.SupprimerReponse(context.Background(), id); err == nil {
		t.Error("écriture acceptée par la base en lecture seule")
	}
}

func TestComptes(t *testing.T) {
	q := testutil.Questionnaire(t)
	l := func(id string, m map[string]any) reponse.Ligne {
		return reponse.Ligne{Identifiant: id, RecueLe: "2026-12-20", Donnees: testutil.Reponses(t, m)}
	}
	v, err := Construire(q, []reponse.Ligne{l("a", map[string]any{"P1": "ipad"}), l("b", map[string]any{"P1": "iphone"}), l("c", map[string]any{"P1": "iphone"})})
	if err != nil {
		t.Fatal(err)
	}
	p1 := v.Bilans[0]
	if p1.ID != "P1" || p1.Effectif != 3 || p1.Barres[0].Nombre != 2 || p1.Barres[0].Part != 67 || p1.Barres[1].Nombre != 1 {
		t.Errorf("P1 : %+v", p1)
	}
}
