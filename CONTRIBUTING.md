# Contributing to SnugRead

Thanks for your interest in SnugRead! This guide explains how to propose changes.

## Ground rules

- Be respectful: this project follows the [Code of Conduct](CODE_OF_CONDUCT.md).
- Everything in the repository is written in English: code, comments, docs, commits.
- Keep it simple. SnugRead favors the Rails Way and existing, maintained gems over
  custom code.
- Security issues are never reported in public issues: see [SECURITY.md](SECURITY.md).

## Before you start

- **Bugs**: open an issue with the bug report template.
- **Features**: open an issue first to discuss the idea before writing code, so the
  work matches the project scope.

## Development setup

Requirements: Ruby (see `.ruby-version`), Node.js (see `.node-version`), Yarn,
libvips.

```sh
bin/setup --skip-server
bin/dev
```

## Making a change

1. Fork the repository and create a branch from `main`.
2. Write tests with RSpec for any behavior change.
3. Run the full CI locally before pushing:

   ```sh
   bin/ci
   ```

   It runs RuboCop, i18n-tasks, bundler-audit, yarn audit, Brakeman and RSpec.
4. Write clear commit messages in English, in the imperative mood
   ("Add book import job", not "Added ...").
5. Open a pull request against `main` and fill in the template. Pull requests are
   squash-merged.

## Database migrations

Migrations are checked by `strong_migrations`. Keep them safe to run on existing
self-hosted instances: they run automatically when the container starts.

## License

By contributing, you agree that your contributions are licensed under the
[AGPL-3.0](LICENSE).
