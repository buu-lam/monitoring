# Stack de monitoring partagée

Stack d'observabilité autonome (Docker Compose), déployée sur le VPS `monitoring-test-01`.
Elle reçoit les traces et les logs OpenTelemetry de plusieurs applis, chacune sur son propre VPS,
calcule des métriques de latence et d'erreur par appli et envoie des alertes.

## Contenu

| Service | Rôle | Port (hôte) |
|---|---|---|
| `otel-collector` | point d'entrée OTLP des applis, route traces → Tempo et logs → Loki | `4317` (gRPC), `4318` (HTTP) — **publics** |
| `tempo` | stockage des traces (24 h) ; génère les span-metrics et le service graph | — |
| `prometheus` | métriques (span-metrics par remote write), évaluation des règles d'alerte | `127.0.0.1:9090` |
| `loki` | stockage des logs (72 h) | `127.0.0.1:3100` |
| `alertmanager` | routage des alertes : e-mail (Mailpit), Slack pour `critical` | `127.0.0.1:9093` |
| `mailpit` | serveur SMTP de test : intercepte les e-mails d'alerte | `127.0.0.1:8025` (web), `127.0.0.1:1025` |
| `grafana` | exploration et dashboards (admin anonyme) | `127.0.0.1:3000` |

```text
appli A ─┐
appli B ─┼─ OTLP :4318 ──► otel-collector ──► Tempo ──► Prometheus ──► Alertmanager ──► Mailpit / Slack
   …    ─┘                       └──────────► Loki
                                          Grafana lit Tempo, Prometheus, Loki, Alertmanager
```

Arborescence :

```text
docker-compose.yml          services, volumes, ports
.env.example                modèle du .env (secrets, non versionné)
otel-collector.yaml         réception OTLP, export Tempo / Loki
tempo.yaml  loki.yaml       stockage local, rétention
prometheus.yml              règles, Alertmanager, exemples de scrape externe (commentés)
rules/                      règles d'alerte Prometheus (génériques, par label `service`)
alertmanager/               receivers et routage
grafana/provisioning/       datasources + dashboard « Services : vue d'ensemble »
docs/alerting.md            détails logs / alerting, tests de bout en bout
docs/historique-*.md        prompts d'origine (historique, à ne pas suivre tels quels)
```

## Lancer la stack sur le VPS

```bash
cd monitoring
cp .env.example .env        # puis renseigner SLACK_WEBHOOK_URL (facultatif)
docker compose up -d        # ou ./start.sh
docker compose ps           # tous les services doivent être "running"
```

Le `.env` n'est jamais versionné (`.gitignore`). Sans `SLACK_WEBHOOK_URL`, tout fonctionne sauf l'envoi Slack.

Mise à jour de la config : `docker compose up -d` (services modifiés) ou `docker compose restart <service>`
pour un simple changement de fichier monté (`prometheus`, `alertmanager`, `grafana`…).

## Envoyer les données d'une appli

Chaque appli exporte en OTLP **http/protobuf** vers le port `4318` du VPS de monitoring :

```bash
OTEL_SERVICE_NAME=nom-de-l-appli                    # OBLIGATOIRE et UNIQUE par appli (ex. resa, blog)
OTEL_EXPORTER_OTLP_ENDPOINT=http://<IP de monitoring-test-01>:4318
OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
OTEL_TRACES_EXPORTER=otlp
OTEL_LOGS_EXPORTER=otlp                             # ou none pour n'envoyer que les traces
OTEL_METRICS_EXPORTER=none
```

`OTEL_SERVICE_NAME` est la clé qui sépare les applis partout : label `service` des métriques
(Prometheus, alertes), `service_name` des logs (Loki), service des traces (Tempo) et variable
`service` du dashboard. Deux applis avec le même nom seraient mélangées ; une appli sans nom
apparaît en `unknown_service`.

## Accéder aux interfaces depuis son poste (tunnel SSH)

Grafana, Prometheus, Alertmanager et Mailpit écoutent uniquement sur `127.0.0.1` du VPS
(Grafana est en admin anonyme : **ne jamais les publier**). On y accède par tunnel SSH,
`monitoring` étant un alias de `~/.ssh/config` vers `monitoring-test-01` :

```bash
# Grafana seul
ssh -N -L 3000:localhost:3000 monitoring

# Toutes les interfaces
ssh -N -L 3000:localhost:3000 -L 9090:localhost:9090 -L 9093:localhost:9093 -L 8025:localhost:8025 monitoring
```

Puis, sur le poste :

- Grafana : http://localhost:3000 (dashboard *Applications → Services : vue d'ensemble*, Explore pour Tempo / Loki)
- Prometheus : http://localhost:9090 (alertes : `/alerts`)
- Alertmanager : http://localhost:9093
- Mailpit : http://localhost:8025

Si un port est déjà pris en local, changer le premier nombre (ex. `-L 13000:localhost:3000`).

## Ajouter une nouvelle appli à surveiller

1. **Choisir son nom** : un `OTEL_SERVICE_NAME` court, unique, stable (ex. `blog`).
2. **Ouvrir le pare-feu** du VPS de monitoring sur `4318/tcp` pour l'IP du VPS de l'appli uniquement
   (ex. `ufw allow from <IP appli> to any port 4318 proto tcp`). Attention : Docker publie ses ports
   en contournant `ufw` ; filtrer dans la chaîne `DOCKER-USER` ou au niveau du pare-feu de l'hébergeur.
3. **Configurer l'appli** avec les variables de la section précédente, puis la redémarrer.
4. **Vérifier** : générer du trafic, puis dans Grafana, Explore → Tempo → chercher `service.name = blog`.
   Après une à deux minutes, l'appli apparaît dans la variable `service` du dashboard et ses logs dans Loki
   (`{service_name="blog"}`).
5. **Alertes** : rien à faire, les règles de `rules/` s'appliquent à toutes les applis et chaque alerte
   porte le label `service`. Pour une règle propre à une appli, voir [docs/alerting.md](docs/alerting.md).
6. **Facultatif, métriques système** : installer un exporter (ex. `node_exporter`) sur le VPS de l'appli
   et décommenter / adapter l'exemple de `prometheus.yml` (label `service` = nom de l'appli), puis
   `docker compose restart prometheus`.

## Sécurité : à savoir

- **OTLP sans authentification ni TLS** : les ports `4317/4318` sont publics. Les limiter aux IP des
  applis par pare-feu (voir ci-dessus) ; à terme, ajouter TLS ou un jeton côté collecteur.
- **Mailpit n'envoie aucun e-mail** : il les intercepte (consultables dans son interface). Pour de vraies
  notifications par e-mail, remplacer `smtp_smarthost` dans `alertmanager/alertmanager.yml` par un vrai SMTP.
- **Aucun secret dans le repo** : uniquement dans `.env`.
