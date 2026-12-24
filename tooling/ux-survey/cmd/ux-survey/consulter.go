package main

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	uxsurvey "github.com/ezzz/hfrnow/tooling/ux-survey"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/consultation"
	"github.com/ezzz/hfrnow/tooling/ux-survey/internal/contenu"
)

// commandeConsulter sert la page privée du PO, dans un conteneur à part : la base n'y est ouverte qu'en lecture seule.
func commandeConsulter() error {
	cfg, err := contenu.ChargerConfig(os.Getenv)
	if err != nil {
		return err
	}
	q, err := contenu.Charger(uxsurvey.ContenuJSON())
	if err != nil {
		return err
	}
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	s, err := consultation.Nouveau(q, cfg.Donnees, os.Getenv("UX_CONSULTATION_COMPTE"), cfg.Fermeture, cfg.Effacement(), log)
	if err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	srv := &http.Server{
		Addr: cfg.Adresse, Handler: s.Handler(),
		ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 15 * time.Second,
		WriteTimeout: 30 * time.Second, IdleTimeout: 60 * time.Second, MaxHeaderBytes: 16 << 10,
	}
	go func() {
		<-ctx.Done()
		c, annuler := context.WithTimeout(context.Background(), 10*time.Second)
		defer annuler()
		_ = srv.Shutdown(c)
	}()
	log.Info("démarrage de la consultation", "adresse", cfg.Adresse)
	if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		return err
	}
	return nil
}
