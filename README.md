# Wiblio Reviews

[![Discourse Plugin](https://github.com/voebb/wiblio-review/actions/workflows/discourse-plugin.yml/badge.svg?branch=main)](https://github.com/voebb/wiblio-review/actions/workflows/discourse-plugin.yml?query=branch%3Amain)

Wiblio testers can report an issue from the Discourse header, redact a screenshot and send it with a comment. Reporters can read their own reports. Administrators can review all reports, update their status and sign off on fixes.

## Installation

The repository is called `wiblio-review`. The Discourse plugin ID and the existing route prefix are both `wiblio-reviews`. Clone into the matching directory from the Discourse root.

```sh
git clone https://github.com/voebb/wiblio-review.git plugins/wiblio-reviews
```

The plugin uses libvips to validate and re-encode PNG files. The storage helper runs under `/usr/bin/python3` with the standard SQLite module. The Discourse service account needs write access to the configured storage directory.

## Site access and storage

The API requires a signed-in user and checks `DISCOURSE_HOSTNAME`. [The storage configuration](lib/wiblio_reviews/store.rb) keeps the sites separate.

| Host             | Access                           | Database                                        |
| ---------------- | -------------------------------- | ----------------------------------------------- |
| `dev.enstef.de`  | Enabled                          | `~/code/wiblio-dev-runtime/reviews/dev.sqlite3` |
| `team.enstef.de` | Requires `WIBLIO_TEAM_REVIEWS=1` | `/srv/wiblio/reviews/team.sqlite3`              |

Other hosts receive a 404. Treat the databases and backups as private. They contain screenshots, comments, reporter information and review history. Keep them outside the checkout.

## Checks

From the Discourse root, run the request specs with plugins enabled. They use a temporary database.

```sh
LOAD_PLUGINS=1 bin/rspec plugins/wiblio-reviews/spec/requests
```

[Plugin CI](.github/workflows/discourse-plugin.yml) tests `release` and `latest`. The [compatibility workflow](.github/workflows/d-compat-branch.yml) checks the newest stable series starting with 2026.11. Its [shared template](https://github.com/voebb/discourse-workflows/blob/main/templates/d-compat-branch.yml.in) lives in `voebb/discourse-workflows`.
