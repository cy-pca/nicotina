# CI

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs nicotina's tests on every push to
`main` and every pull request:

| Job | What |
|---|---|
| `unit` | `tests/run.sh`: the client against the stub instance (`tests/stub_txwtf.py`) |
| `integration` | `tests/local.sh`: the client against a real txwtf server on a fresh SQLite database. `cy-pca/txwtf-cp312` is installed from cvcpkg.org |
| `packages` | the recipes built, packed and installed (`ci/check-packages.sh`) |
| `web` | `tests/web_smoke.py`: nicotina as an application of libcvc's shell in a web page (arigl-web), in headless Chromium, the page and the stub on one origin |

Both run the `ari` and `arigl` packages from cvcpkg.org (`ci/install-hosts.sh`), as a person
installs them. nicotina targets the stock, packaged hosts, so CI never builds libcvc: a feature
only libcvc master has needs a libcvc release first. The script checks the `ari` it got has the
`.ari` loader, both terminal backends and HTTP, and that neither host misses a library.

[`.github/workflows/llm-gate.yml`](../.github/workflows/llm-gate.yml) fails commits that carry AI
attribution, as in the other cy-pca repositories.

Both run on GitHub-hosted runners only. The repository is public, and a pull request's workflows
must never reach the self-hosted runners on catx-03. Everything comes from cvcpkg; nothing comes
from apt:

- the hosts and their libraries;
- txwtf;
- tmux, Xvfb and Mesa;
- the `web` job's browser: Playwright (`playwright`, its Node package, on cvcpkg's `nodejs22`) and
  the headless Chromium it launches (`playwright-chromium-headless-shell`, Chromium 156; arigl-web
  needs JSPI, 137+). Chromium loads the system's NSS, GBM and X11 client libraries, which the
  runner already has.

**The integration job needs no secret.** cy-pca/txwtf is public and publishes `txwtf-cp312` to
cvcpkg.org's public `cy-pca` organization on every v* tag, so the job installs it anonymously and
pull requests from forks run it too.

## The same, locally

Everything is a published cvcpkg package.

```bash
ci/install-hosts.sh ~/nicotina-ci                            # ari, arigl: ~/nicotina-ci/deps/bin

# txwtf, either published or from a cy-pca/txwtf checkout:
cvcpkg install cy-pca/txwtf-cp312 --prefix ~/nicotina-txwtf --config release --link shared
ci/build-txwtf.sh ~/src/txwtf ~/nicotina-txwtf             # same prefix, built from its recipes/

eval "$(ci/test-env.sh ~/nicotina-ci)"                      # tmux; Xvfb on :99 with Mesa
export PATH=~/nicotina-txwtf/bin:$PATH                      # txwtf's scripts run `env python3.12`
ARI=~/nicotina-ci/deps/bin/ari ARIGL=~/nicotina-ci/deps/bin/arigl tests/run.sh
TXWTF_PREFIX=~/nicotina-txwtf ARI=~/nicotina-ci/deps/bin/ari ARIGL=~/nicotina-ci/deps/bin/arigl tests/local.sh

# the web job: arigl-web, and Playwright with its headless Chromium
cvcpkg install arigl-web --platform wasm --no-deps --prefix ~/nicotina-web
cvcpkg install playwright playwright-chromium-headless-shell --prefix ~/nicotina-ci/playwright \
  --config release --link shared
python3 tests/web_smoke.py ~/nicotina-web/share/arigl-web \
  ~/nicotina-ci/deps/share/libcvc/ariadne/components/shell.ari ~/nicotina-ci/playwright
```

- **Hosts prefix:** the packages are the full libcvc build, so the install brings its whole
  runtime closure: 97 packages, about 240 MB to download and 1.9 GB on disk (ari and arigl
  3.7.8, 2026-11-01). Each job installs it fresh.
- **txwtf prefix:** about 700 MB, installed fresh on each run.

A push to `main` whose `ci` run passes also publishes the browser pages
([deploy/cyberpcangel](../deploy/cyberpcangel/README.md)).
