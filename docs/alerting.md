# Logs et alerting

## Architecture

```text
Applis (OTLP) ──► otel-collector ──► Tempo ──remote write──► Prometheus ──► Alertmanager ──► Mailpit (e-mail)
                       │ (traces)       (span-metrics)          (règles)          └──────────► Slack (critical)
                       └──► Loki (logs, OTLP natif)
Grafana : datasources Tempo, Prometheus, Loki, Alertmanager (consultation, silences) + dashboard « Services »
```

- **Identification des applis** : chaque appli envoie son `service.name` (`OTEL_SERVICE_NAME`).
  Il devient le label `service` dans les span-metrics Prometheus et `service_name` dans Loki.
- **Logs** : le collecteur a un pipeline `logs` qui exporte en OTLP vers Loki (`http://loki:3100/otlp`).
  Loki range `trace_id` et `span_id` en métadonnées structurées.
- **Corrélation** : depuis un span Tempo, « Logs for this span » ouvre les logs Loki portant le même `trace_id` ;
  depuis une ligne de log Loki, le champ dérivé `trace_id` ouvre la trace dans Tempo.
- **Alerting** : Prometheus évalue les règles et les envoie à Alertmanager. Grafana n'évalue aucune règle.

> Une appli n'envoie ses logs que si elle a `OTEL_LOGS_EXPORTER=otlp` (sinon traces seulement).

## Emplacement des fichiers

| Fichier | Rôle |
|---|---|
| `rules/*.yml` | règles d'alerte Prometheus (chargées par `rule_files`) |
| `prometheus.yml` | déclaration d'Alertmanager, des règles, exemples de scrape externe |
| `alertmanager/alertmanager.yml` | receivers (mail, Slack), routage par `severity`, inhibition |
| `loki.yaml` | config Loki (stockage local, rétention 72 h) |
| `grafana/provisioning/datasources/` | Tempo, Prometheus, Loki, Alertmanager |
| `grafana/provisioning/dashboards/` | dashboard « Services : vue d'ensemble » (variable `service`) |

## Règles et routage

- `RequetesLentes` (`rules/latency.yml`) : p95 des spans serveur > 1 s pendant 5 min, `severity=warning`.
  Évaluée **par appli** (`sum by (le, service)`) : chaque alerte porte le label `service` de l'appli concernée.
- `severity=warning` → e-mail vers Mailpit (`alertes@monitoring.local`), répété toutes les 4 h.
- `severity=critical` → e-mail + Slack, répété toutes les heures. Une alerte critique masque la warning
  de même nom **et même service**.
- Alertmanager groupe par `alertname` et `service` : les alertes de deux applis ne sont pas fusionnées.

Pour une règle propre à une seule appli, filtrer sur son label : `{service="nom-de-l-appli", ...}`.

Après modification d'une règle : `docker compose restart prometheus`
(le rechargement à chaud `/-/reload` n'est pas activé).

## Webhook Slack

L'URL n'est jamais dans le repo. Dans `.env` (ignoré par `.gitignore`, modèle `.env.example`) :

```bash
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/XXX/YYY/ZZZ
```

Au démarrage, le conteneur Alertmanager écrit cette valeur dans `/alertmanager/slack_webhook_url`,
lu par `api_url_file`. Sans variable, la stack démarre quand même ; seul l'envoi Slack échoue.
Après modification : `docker compose up -d alertmanager`.

## Valider les configs

Depuis le dossier de la stack (sous Git Bash Windows, préfixer par `MSYS_NO_PATHCONV=1` et remplacer `$(pwd)` par `$(pwd -W)`) :

```bash
docker run --rm --entrypoint promtool -v "$(pwd)/rules:/r:ro" prom/prometheus:v2.55.1 check rules /r/latency.yml
docker run --rm --entrypoint amtool -v "$(pwd)/alertmanager:/a:ro" prom/alertmanager:v0.27.0 check-config /a/alertmanager.yml
```

## Tester une alerte de bout en bout

1. Acheminement seul (Alertmanager → Mailpit / Slack), sans attendre de vraie lenteur :

   ```bash
   docker compose exec alertmanager \
     amtool alert add TestAlerte severity=warning service=test --alertmanager.url=http://localhost:9093
   ```

   Après `group_wait` (30 s), un mail `[FIRING:1] TestAlerte` arrive dans Mailpit (http://localhost:8025 via tunnel).
   Avec `severity=critical`, le message part aussi sur Slack.

2. Chaîne complète (trafic → Tempo → Prometheus → Alertmanager) : abaisser temporairement le seuil
   de `rules/latency.yml` (par ex. `> 0.01`) et le `for` (`1m`), redémarrer Prometheus, générer du trafic
   sur une appli, puis suivre l'alerte : *Pending* puis *Firing* dans http://localhost:9090/alerts,
   puis dans Grafana (Alerting → source Alertmanager) et dans Mailpit. Remettre les valeurs ensuite.

3. Silences : Grafana → Alerting → Silences, source de données « Alertmanager ».
