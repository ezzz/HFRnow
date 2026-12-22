// Package consultation sert au PO une page privée, en lecture seule, qui compte les réponses et montre leur contenu.
// Elle n'affiche jamais de pseudo (R9) ni de réponse « limitée » (R13), et ne passe pas par le service public.
package consultation

import (
	"encoding/json"
	"fmt"
	"slices"
	"sort"

	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/contenu"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/reponse"
)

// Barre est une ligne comptée : libellé, nombre et part de l'effectif de la question, en pour cent.
type Barre struct {
	Libelle string
	Nombre  int
	Part    int
}

// SectionTri compte les états donnés à une section de D1.
type SectionTri struct {
	Libelle string
	Nombres []int // dans l'ordre des états du questionnaire
}

// Bilan résume une question fermée.
type Bilan struct {
	ID, Libelle string
	Effectif    int
	Multiple    bool
	Barres      []Barre
	Etats       []string
	Sections    []SectionTri
}

// Texte est une réponse libre, avec le numéro de la réponse d'où elle vient.
type Texte struct {
	Numero int
	Texte  string
}

// Textes regroupe les réponses libres d'une question.
type Textes struct {
	ID, Libelle string
	Liste       []Texte
}

// Champ est une question et sa réponse en clair, dans le détail d'une réponse.
type Champ struct {
	Libelle string
	Valeurs []string
}

// Fiche est une réponse complète.
type Fiche struct {
	Numero      int
	Identifiant string
	RecueLe     string
	Duree       string
	Champs      []Champ
}

// Vue est tout ce que la page affiche.
type Vue struct {
	Total                 int
	Jours                 []Barre
	Bilans                []Bilan
	Libres                []Textes
	Fiches                []Fiche // la plus récente d'abord
	Fermeture, Effacement string
}

func part(n, total int) int {
	if total == 0 {
		return 0
	}
	return (200*n + total) / (2 * total)
}

func libelles(l []contenu.Reponse) map[string]string {
	m := map[string]string{}
	for _, r := range l {
		m[r.Code] = r.Libelle
	}
	return m
}

func ou(m map[string]string, code string) string {
	if l, ok := m[code]; ok {
		return l
	}
	return code
}

// Construire met les réponses en forme. Les numéros suivent la date puis l'identifiant aléatoire : l'ordre
// d'arrivée dans une journée n'est pas connu (M4), et un numéro peut donc changer quand une réponse s'ajoute.
func Construire(q *contenu.Questionnaire, lignes []reponse.Ligne) (*Vue, error) {
	lignes = slices.Clone(lignes)
	lignes = slices.DeleteFunc(lignes, func(l reponse.Ligne) bool { return l.Limitee })
	sort.SliceStable(lignes, func(i, j int) bool {
		if lignes[i].RecueLe != lignes[j].RecueLe {
			return lignes[i].RecueLe < lignes[j].RecueLe
		}
		return lignes[i].Identifiant < lignes[j].Identifiant
	})
	v := &Vue{Total: len(lignes)}
	parJour := map[string]int{}
	comptes := map[string]map[string]int{}
	effectifs := map[string]int{}
	tris := map[string]map[string]map[string]int{}
	libres := map[string][]Texte{}
	compter := func(id, code string) {
		if comptes[id] == nil {
			comptes[id] = map[string]int{}
		}
		comptes[id][code]++
	}
	ids := q.IDsDansLOrdre()

	for i, l := range lignes {
		parJour[l.RecueLe]++
		f := Fiche{Numero: i + 1, Identifiant: l.Identifiant, RecueLe: l.RecueLe,
			Duree: fmt.Sprintf("%d min %02d s", l.DureeS/60, l.DureeS%60)}
		for _, id := range ids {
			qu := q.Questions[id]
			brut, ok := l.Donnees[id]
			if !ok || qu.Type == contenu.TypePseudo {
				continue
			}
			c := Champ{Libelle: qu.Libelle}
			switch qu.Type {
			case contenu.TypeTri:
				var d reponse.D1
				if err := json.Unmarshal(brut, &d); err != nil {
					return nil, fmt.Errorf("%s, %s : %w", l.Identifiant, id, err)
				}
				effectifs[id]++
				if d.ComeAujourdhui {
					compter(id, qu.ReponseSeule.Code)
					c.Valeurs = []string{qu.ReponseSeule.Libelle}
					break
				}
				secs, etats := libelles(qu.Sections), libelles(qu.Etats)
				// Sections classées d'abord, dans l'ordre choisi ; les autres suivent.
				ordre := slices.Clone(d.Sections)
				sort.SliceStable(ordre, func(a, b int) bool {
					ra, rb := ordre[a].Rang, ordre[b].Rang
					return ra > 0 && (rb == 0 || ra < rb)
				})
				for _, s := range ordre {
					if tris[id] == nil {
						tris[id] = map[string]map[string]int{}
					}
					if tris[id][s.Code] == nil {
						tris[id][s.Code] = map[string]int{}
					}
					tris[id][s.Code][s.Etat]++
					t := ou(secs, s.Code) + " : " + ou(etats, s.Etat)
					if s.Rang > 0 {
						t = fmt.Sprintf("%d. %s", s.Rang, t)
					}
					c.Valeurs = append(c.Valeurs, t)
				}
			case contenu.TypeChoixMult:
				var codes []string
				if err := json.Unmarshal(brut, &codes); err != nil {
					return nil, fmt.Errorf("%s, %s : %w", l.Identifiant, id, err)
				}
				effectifs[id]++
				for _, code := range codes {
					compter(id, code)
					c.Valeurs = append(c.Valeurs, ou(libelles(qu.Reponses), code))
				}
			default:
				var s string
				if err := json.Unmarshal(brut, &s); err != nil {
					return nil, fmt.Errorf("%s, %s : %w", l.Identifiant, id, err)
				}
				if qu.Type == contenu.TypeTexte {
					libres[id] = append(libres[id], Texte{Numero: i + 1, Texte: s})
				} else {
					effectifs[id]++
					compter(id, s)
					s = ou(libelles(qu.Reponses), s)
				}
				c.Valeurs = []string{s}
			}
			f.Champs = append(f.Champs, c)
		}
		v.Fiches = append(v.Fiches, f)
	}
	slices.Reverse(v.Fiches)

	jours := make([]string, 0, len(parJour))
	for j := range parJour {
		jours = append(jours, j)
	}
	sort.Strings(jours)
	for _, j := range jours {
		v.Jours = append(v.Jours, Barre{Libelle: j, Nombre: parJour[j], Part: part(parJour[j], v.Total)})
	}
	for _, id := range ids {
		qu := q.Questions[id]
		switch qu.Type {
		case contenu.TypePseudo:
		case contenu.TypeTexte:
			v.Libres = append(v.Libres, Textes{ID: id, Libelle: qu.Libelle, Liste: libres[id]})
		default:
			b := Bilan{ID: id, Libelle: qu.Libelle, Effectif: effectifs[id], Multiple: qu.Type == contenu.TypeChoixMult}
			reps := qu.Reponses
			if qu.Type == contenu.TypeTri {
				reps = []contenu.Reponse{*qu.ReponseSeule}
				for _, e := range qu.Etats {
					b.Etats = append(b.Etats, e.Libelle)
				}
				for _, s := range qu.Sections {
					st := SectionTri{Libelle: s.Libelle}
					for _, e := range qu.Etats {
						st.Nombres = append(st.Nombres, tris[id][s.Code][e.Code])
					}
					b.Sections = append(b.Sections, st)
				}
			}
			for _, r := range reps {
				n := comptes[id][r.Code]
				b.Barres = append(b.Barres, Barre{Libelle: r.Libelle, Nombre: n, Part: part(n, b.Effectif)})
			}
			v.Bilans = append(v.Bilans, b)
		}
	}
	return v, nil
}
