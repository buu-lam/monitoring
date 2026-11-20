Je veux tester OpenTelemetry en local sur ce projet Symfony, pour repérer les pages lentes.
Le projet tourne avec FrankenPHP installé directement sur mon poste (pas dans Docker),
avec le Caddyfile présent dans le projet.

Vérifications préalables (sans rien modifier) :
- Regarde comment FrankenPHP est installé (binaire statique ou paquet) et lance
  `frankenphp php-cli -m` pour voir si l'extension opentelemetry est présente.
- Si elle manque, explique-moi les options pour l'ajouter selon mon type
  d'installation (build personnalisé ou paquet compatible PECL). Ne lance aucune
  commande sudo, donne-les-moi.
- Regarde si le Caddyfile active le mode worker.

Côté projet :
- Ajoute avec Composer : open-telemetry/sdk, open-telemetry/exporter-otlp,
  open-telemetry/opentelemetry-auto-symfony, open-telemetry/opentelemetry-auto-pdo,
  symfony/http-client et nyholm/psr7. Pas de Guzzle.

Côté infra, crée un dossier monitoring/ contenant :
- un docker-compose.yml avec otel-collector (ports 4317/4318 exposés sur l'hôte),
  Tempo et Grafana (port 3000, accès anonyme admin, c'est uniquement pour du local)
- la config du collecteur (réception OTLP, batch, export vers Tempo)
- la config de Tempo en stockage local
- le provisioning de Tempo comme datasource Grafana par défaut

Caddyfile :
- Ne mets PAS les variables OTEL_* dans les fichiers .env de Symfony :
  l'auto-instrumentation démarre à l'autoload de Composer, avant Dotenv.
- Ajoute-les avec la sous-directive `env` dans le bloc php_server (ou php) :
  autoload activé, nom de service explicite, exporteur OTLP en http/protobuf
  vers http://localhost:4318, métriques et logs désactivés.
- Si le mode worker est actif, propose une variante du Caddyfile sans worker
  pour les tests, sans écraser l'original.

Pour finir :
- Ajoute un script ou une cible Makefile qui démarre la stack de monitoring
  puis FrankenPHP avec le bon Caddyfile.
- Explique-moi comment vérifier qu'une trace arrive bien dans Grafana.

Avant de modifier quoi que ce soit, montre-moi ton plan et attends ma validation.