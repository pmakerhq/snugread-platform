# CLAUDE.md

Behavioral guidelines to reduce common LLM coding mistakes. Merge with project-specific instructions as needed.

**Tradeoff:** These guidelines bias toward caution over speed. For trivial tasks, use judgment.

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.

---

**These guidelines are working if:** fewer unnecessary changes in diffs, fewer rewrites due to overcomplication, and clarifying questions come before implementation rather than after mistakes.

---

# SnugRead — plateforme de lecture d'e-books self-hosted

## Contexte
Bibliothèque d'e-books personnelle, auto-hébergée, avec lecteur web et apps mobiles.
Objectif : une plateforme très simple et propre. La simplicité prime : d'abord une
plateforme qui fonctionne correctement. Toute la bibliothèque doit être
disponible et synchronisée d'un coup sur chaque appareil, progression de lecture comprise.

Développeur : ingénieur senior Rails / Swift / Kotlin / DevOps. Pas besoin d'expliquer
les bases ; privilégier les conventions Rails et la simplicité.

## Stack (décisions prises)
- Ruby on Rails 8, Tailwind CSS, esbuild (jsbundling-rails), Hotwire (Turbo + Stimulus)
- SQLite en production + Solid Queue / Solid Cache / Solid Cable (pas de Postgres, pas de Redis)
- Authentification : générateur Rails 8 intégré + jetons d'API
- Fichiers : Active Storage, disque local

## Distribution self-hosted
Projet communautaire : livrer une image Docker que chacun peut déployer sur sa
propre instance.
- Image Docker multi-stage, assets compilés pendant le `docker build`, jamais commités.
- Au démarrage du conteneur, la base est préparée et les migrations sont lancées
  automatiquement (`bin/docker-entrypoint` → `bin/rails db:prepare`).
- Toute la configuration passe par variables d'environnement.
- Démarrage sans étape manuelle : `docker compose up` doit suffire.
- Image multi-arch (amd64 + arm64), construite et publiée sur GHCR par GitHub Actions.
- `HEALTHCHECK` Docker sur `/up` (endpoint natif Rails).
- Un seul volume persistant : `/rails/storage` (bases SQLite + fichiers Active Storage).

## Conventions
- Toujours suivre les guidelines et conventions Ruby on Rails (Rails Way).
- Avant d'implémenter quoi que ce soit, chercher une gem ou un plugin existant et
  maintenu sur GitHub. Ne pas réécrire ce qui existe déjà. Exemples de gems qui
  apportent structure et simplicité : `view_component`, `strong_migrations`.
- Front-end : Turbo (Drive, Frames, Streams) + Stimulus au maximum, pas de framework
  JS. Réutiliser les contrôleurs Stimulus existants (ex. `tailwindcss-stimulus-components`,
  `stimulus-components`) avant d'en écrire un.
- Tests : RSpec (`rspec-rails`), pas Minitest. Commencer par des tests simples
  (modèles, requêtes) et les étoffer au fil du projet.
- Ajouter une gem : vérifier qu'elle est maintenue et compatible Rails 8, puis le
  signaler.

## Gems et outils retenus
- Tests : `rspec-rails`, `factory_bot_rails`, `shoulda-matchers`, `rubocop-rspec`,
  `rswag` (specs d'API → doc OpenAPI).
- Base de données : `strong_migrations`, `annotaterb`. Recherche plein texte via
  SQLite FTS5 natif.
- Upload : Active Storage + `active_storage_validations` (type et taille validés),
  `image_processing` pour les variantes de couverture, checksum natif des blobs pour
  détecter les doublons.
- Pagination : `pagy`.
- Jobs : `mission_control-jobs` pour superviser Solid Queue.
- Front : `view_component`.
- Self-hosted : `litestream` (sauvegarde continue SQLite).
- Qualité : `i18n-tasks`.

## Import et métadonnées
- Job Solid Queue à l'import : extraction titre / auteur / couverture
- EPUB : gem epub-parser ; PDF : gem pdf-reader ; aperçus via Poppler
- Synchro incrémentale : les clients ne récupèrent que les nouveautés (identifiants
  stables + updated_at)

## Hors périmètre (pour l'instant)
- Lecteur web et flux OPDS : non décidés. Ne rien développer ni proposer à ce sujet.
- Apps mobiles : prévues, mais implémentation non décidée. Ne rien développer ni
  proposer à ce sujet.
- Pas de propositions pour les phases futures : rester sur les priorités ci-dessous.

## API
- REST JSON : liste des livres (pagination, filtre par date de mise à jour),
  téléchargement, couverture, progression.
- Progression stockée au format Readium Locator.
- Bonnes pratiques :
  - Namespace versionné : `Api::V1`, routes `/api/v1/...`, contrôleurs dédiés héritant
    d'un `Api::V1::BaseController` (`ActionController::API` sans session ni CSRF).
  - Authentification par jeton : en-tête `Authorization: Bearer <token>`
    (`authenticate_with_http_token`), jetons stockés hachés, révocables.
  - Sérialisation : `jbuilder`.
  - Pagination `pagy`, métadonnées dans les en-têtes ou le corps, toujours cohérentes.
  - Synchro incrémentale : paramètre `updated_since`, tri stable, cache HTTP natif
    (`fresh_when` / `stale?`, ETag).
  - Erreurs JSON au format unique, codes HTTP corrects (401, 403, 404, 422, 429).
  - Rate limiting natif Rails 8 (`rate_limit`).
  - CORS via `rack-cors`, uniquement si un client d'une autre origine en a besoin.
  - Chaque endpoint couvert par une spec `rswag` ; la doc OpenAPI est générée, jamais
    écrite à la main.

## Modèles de départ
User, Book (fichier attaché, métadonnées, format), ReadingProgress (user, book,
locator JSON, appareil, updated_at), Device / ApiToken.

## Repo public — règles
- Jamais de master.key, de .env ni de secrets commités ; credentials Rails ou variables
  d'environnement.
- Aucun livre dans le repo ; fixtures de test avec des EPUB du domaine public uniquement.
- `app/assets/builds/` dans .gitignore.
- CI GitHub Actions : RSpec, Brakeman, Rubocop.
- README avec un `docker compose up` fonctionnel du premier coup.
- Licence à choisir : AGPL (forks hébergés restent ouverts) ou MIT.

## Priorités
1. Import + extraction des métadonnées
2. API bibliothèque + synchro de progression
