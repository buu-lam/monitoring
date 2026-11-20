# Contexte
Projet Symforesa. Le dossier `monitoring/` contient la stack d'observabilité Docker Compose :
OTel Collector, Tempo, Prometheus, Grafana, Mailpit.
Les alertes sont actuellement gérées par l'alerting intégré de Grafana (voir `monitoring/alerting.md`) :
règle provisionnée sur le p95 et contact point Slack par webhook prévu.

# Objectif
1. Ajouter Loki pour centraliser les logs.
2. Déplacer l'alerting de Grafana vers Prometheus + Alertmanager.

# Tâches
## Loki
- Ajouter un service `loki` (Loki 3.x) dans le docker-compose, avec volume persistant et config dédiée.
- Dans la config de l'OTel Collector, ajouter un pipeline `logs` qui exporte vers Loki en OTLP natif (`otlphttp` vers l'endpoint OTLP de Loki).
- Provisionner Loki comme datasource dans Grafana.
- Configurer les liens entre datasources : traces Tempo vers logs Loki (trace_id), et logs vers traces.

## Alertmanager
- Ajouter un service `alertmanager` dans le docker-compose (port 9093), avec `alertmanager.yml`.
- Dans `prometheus.yml`, déclarer Alertmanager et charger un dossier `rules/`.
- Réécrire la règle p95 existante en règle Prometheus (YAML, avec `for`, labels `severity`, annotations `summary`/`description`).
- Dans `alertmanager.yml` :
  - receiver e-mail via SMTP vers Mailpit (environnement local) ;
  - receiver Slack par webhook, l'URL étant lue depuis une variable d'environnement ou un fichier secret, jamais en dur ;
  - routage par `severity`, avec `group_by`, `group_wait`, `repeat_interval` raisonnables.
- Supprimer la règle et le contact point provisionnés dans Grafana pour éviter les doublons.
- Ajouter Alertmanager comme datasource dans Grafana pour consulter les alertes et gérer les silences.

## Documentation
- Mettre à jour `alerting.md` : nouvelle architecture, emplacement des règles, procédure pour tester une alerte de bout en bout.

# Contraintes
- Tout reste dans `monitoring/`, sans toucher au code applicatif.
- Ne pas casser les métriques et traces existantes.
- Valider les configs (`promtool check rules`, `amtool check-config`) avant de conclure.
- Fournir à la fin la liste des fichiers modifiés et les commandes pour relancer la stack et vérifier que tout fonctionne.