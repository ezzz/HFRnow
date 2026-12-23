package consultation

import (
	"bytes"
	"crypto/subtle"
	_ "embed"
	"errors"
	"fmt"
	"html/template"
	"io/fs"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/contenu"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/stockage"
)

//go:embed page.html
var pageHTML string

//go:embed page.css
var pageCSS []byte

// EnTeteCompte porte le compte Tailscale du visiteur. « tailscale serve » efface la valeur envoyée par le client et
// pose la vraie ; il ne pose rien pour une visite venue d'Internet par Funnel, qui est donc toujours refusée.
const EnTeteCompte = "Tailscale-User-Login"

// Serveur sert la page de consultation.
type Serveur struct {
	Q                     *contenu.Questionnaire
	Dossier               string
	Compte                string // seul compte Tailscale accepté
	Fermeture, Effacement time.Time
	Log                   *slog.Logger
	page                  *template.Template
}

// Nouveau prépare le serveur ; sans compte, il refuse de démarrer plutôt que d'ouvrir la page à tout le réseau.
func Nouveau(q *contenu.Questionnaire, dossier, compte string, fermeture, effacement time.Time, log *slog.Logger) (*Serveur, error) {
	compte = strings.TrimSpace(compte)
	if compte == "" {
		return nil, fmt.Errorf("UX_CONSULTATION_COMPTE est obligatoire (compte Tailscale autorisé)")
	}
	t, err := template.New("page").Parse(pageHTML)
	if err != nil {
		return nil, err
	}
	return &Serveur{Q: q, Dossier: dossier, Compte: compte, Fermeture: fermeture, Effacement: effacement, Log: log, page: t}, nil
}

// Handler renvoie les routes : / et /page.css pour le compte autorisé, /healthz pour la sonde.
func (s *Serveur) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) { fmt.Fprintln(w, "ok") })
	mux.Handle("GET /{$}", s.reserver(s.accueil))
	mux.Handle("GET /page.css", s.reserver(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/css; charset=utf-8")
		w.Write(pageCSS)
	}))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("Content-Security-Policy", "default-src 'none'; style-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("Cross-Origin-Resource-Policy", "same-origin")
		h.Set("Cache-Control", "no-store")
		h.Set("X-Robots-Tag", "noindex")
		mux.ServeHTTP(w, r)
	})
}

func (s *Serveur) reserver(suite http.HandlerFunc) http.Handler {
	attendu := []byte(strings.ToLower(s.Compte))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		comptes := r.Header.Values(EnTeteCompte)
		if len(comptes) != 1 || subtle.ConstantTimeCompare([]byte(strings.ToLower(comptes[0])), attendu) != 1 {
			s.Log.Warn("consultation refusée") // jamais le compte ni l'adresse
			http.Error(w, "accès réservé", http.StatusForbidden)
			return
		}
		suite(w, r)
	})
}

func (s *Serveur) accueil(w http.ResponseWriter, r *http.Request) {
	v, err := s.lire(r)
	if err != nil {
		s.Log.Error("lecture", "erreur", err.Error())
		http.Error(w, "lecture impossible", http.StatusInternalServerError)
		return
	}
	v.Fermeture, v.Effacement = s.Fermeture.Format("02/01/2006"), s.Effacement.Format("02/01/2006")
	var buf bytes.Buffer
	if err := s.page.Execute(&buf, v); err != nil {
		s.Log.Error("page", "erreur", err.Error())
		http.Error(w, "page impossible", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Write(buf.Bytes())
}

func (s *Serveur) lire(r *http.Request) (*Vue, error) {
	b, err := stockage.OuvrirLecture(s.Dossier)
	if errors.Is(err, fs.ErrNotExist) {
		return Construire(s.Q, nil) // aucune réponse reçue pour l'instant
	}
	if err != nil {
		return nil, err
	}
	defer b.Fermer()
	lignes, err := b.Reponses(r.Context())
	if err != nil {
		return nil, err
	}
	return Construire(s.Q, lignes)
}
