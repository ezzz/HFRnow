package stockage

import (
	"database/sql"
	"net/url"
	"os"
	"path/filepath"
)

// OuvrirLecture ouvre une base existante en lecture seule, pour la page de consultation : ni création, ni schéma,
// ni écriture possible (mode=ro et query_only). À ouvrir et fermer à chaque lecture : aucune transaction ne reste
// ouverte, donc le point de contrôle de la fermeture et de l'effacement n'est pas gêné.
func OuvrirLecture(dossier string) (*Base, error) {
	chemin, err := filepath.Abs(filepath.Join(dossier, FichierBase))
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(chemin); err != nil {
		return nil, err
	}
	q := url.Values{}
	q.Set("mode", "ro")
	q.Add("_pragma", "busy_timeout(5000)")
	q.Add("_pragma", "query_only(1)")
	db, err := sql.Open("sqlite", (&url.URL{Scheme: "file", Path: chemin, RawQuery: q.Encode()}).String())
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	return &Base{db: db, dossier: dossier}, nil
}
