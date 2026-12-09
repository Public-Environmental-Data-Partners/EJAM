# Verbatim mirror of the EJAM-API repo — DO NOT HAND-EDIT

The files in this folder are byte-for-byte copies from
<https://github.com/Public-Environmental-Data-Partners/EJAM-API> (`main` branch):

- `rest_controller.r`    — the API route definitions (the production API)
- `query_pagination.R`   — /query pagination helpers, `source()`d by rest_controller.r
- `assets/`              — static files served at `/assets`

**Synced from commit:** `2ff0ad216b65d88cb285151ad70cfecb5f89b8d0` (2026-12-06)

**Upstream wording:** [EJAM-API#74](https://github.com/Public-Environmental-Data-Partners/EJAM-API/pull/74) (the spelling "EJScreen" and the current docs address in the API title and description) merged into `main` on 2026-12-06; only `rest_controller.r` changed among the mirrored files.

**Upstream ZIP support:** [EJAM-API#61](https://github.com/Public-Environmental-Data-Partners/EJAM-API/pull/61) merged into `main`; the four mirrored files above were re-exported from that merge commit and verified byte-for-byte.

**Upstream warm-up and `/data` scale rule:** [EJAM-API#65](https://github.com/Public-Environmental-Data-Partners/EJAM-API/pull/65) (`GET /warmup`) and [EJAM-API#66](https://github.com/Public-Environmental-Data-Partners/EJAM-API/pull/66) (`/data` requires `scale` unless every FIPS code is a block group) merged into `main` on 2026-11-30; only `rest_controller.r` changed among the mirrored files. Upstream's new `warmup.R` is run by `main.r` at container start, not by `rest_controller.r`, so it is not mirrored.

NOTE: `rest_controller.r` does `source("query_pagination.R")` and `@assets ./assets`
with paths relative to its own directory (the Docker WORKDIR in production), so callers
must `plumber::plumb()` it with the working directory set to THIS folder —
`ejamapi_local()` and `inst/plumber/plumber.R` do this for you.

## Why a verbatim copy

`EJAM::ejamapi_local()` runs this file as the root router so the package can serve the
*same* API locally that is deployed at <https://api.ejanalysis.com> — a stand-in dev server,
since EJAM-API itself has no staging deployment. Because the copy is byte-identical, a plain
`diff` against the EJAM-API repo is always meaningful, and proposed EJAM-API changes can be
developed and tested here, then submitted as an identical diff to the EJAM-API repo.

Draft/experimental endpoints that exist only in the EJAM package live separately in
`../draft/plumber.R` and are mounted at `/draft/...` — never edit this folder to add them.

## How to re-sync (3 steps, from a local EJAM-API clone kept next to this repo)

```sh
git -C ../EJAM-API fetch origin
git -C ../EJAM-API show origin/main:rest_controller.r > inst/plumber/ejam-api/rest_controller.r
git -C ../EJAM-API show origin/main:query_pagination.R > inst/plumber/ejam-api/query_pagination.R
git -C ../EJAM-API show origin/main:assets/communityreport.css > inst/plumber/ejam-api/assets/communityreport.css
git -C ../EJAM-API show origin/main:assets/www/EPA_logo_white_2.png > inst/plumber/ejam-api/assets/www/EPA_logo_white_2.png
git -C ../EJAM-API rev-parse origin/main   # record this SHA above
```

If upstream adds/renames files (check `git -C ../EJAM-API ls-tree --name-only -r origin/main`
for new `.r`/`.R` files or assets referenced by rest_controller.r), mirror those too and
extend this list. (Upstream's `Dockerfile`, `main.r`, `tests/`, and docs are NOT needed here.)

Then update the commit SHA in this file and run the plumber tests
(`tests/testthat/test-plumber-api.R`). A drift-check test in that file compares this copy
against the EJAM-API repo's `main` on GitHub and fails when the mirror is stale.
