# Bug: the release kit could not list its images

## Reported behavior

The `v0.2.0-rc.1` release (run 46155050240) built, published and signed both images, then failed in the `kit`
job, so no GitHub release was made:

```
error while interpolating services.api.environment.CONNECTION_SECRET_KEY: required variable CONNECTION_SECRET_KEY is missing a value: set CONNECTION_SECRET_KEY
docker: 'docker save' requires at least 1 argument
```

## Reproduction

`deploy/release/images.sh 1.2.3 deploy/compose` with the stand-in list `kit.sh` carried, run by
`apps/api/tests/test_release_images.py`:

```
required variable POSTGRES_CONNECTIONS_PASSWORD is missing a value: set POSTGRES_CONNECTIONS_PASSWORD
FAILED tests/test_release_images.py::test_the_bundle_lists_both_of_our_images_at_the_release_s_version
```

## Root cause

`deploy/release/kit.sh` lists the images by rendering `nexovue.yaml` with a hand-typed stand-in for each required
variable. Phase 2 made `CONNECTION_SECRET_KEY` and `POSTGRES_CONNECTIONS_PASSWORD` required, and the list was not
updated. Two things hid it until a tag:

- The listing ran inside `mapfile < <(…)`, whose failure `set -e` does not see. So the error surfaced as
  `docker save` with no images.
- Only `release.yml` runs the bundle step. `tools/insight-fence/fence.sh` runs `kit.sh` with no architectures,
  which skips it.

The installer was never affected: `deploy/nexovue` generates both secrets.

## Specification impact

None.

## Regression test

`apps/api/tests/test_release_images.py` runs the listing on every check and asserts both of our images at the
version. It was seen failing on the old list (above) and passing on the fix.

## Fix plan and validation

- **`deploy/release/images.sh`** (new) lists the images. It reads the stand-ins from the Compose files
  themselves: every `${NAME}` or `${NAME:?…}`. Variables with a default keep it, such as the registry.
- **`kit.sh`** calls it once, before any bundle, in a command substitution that `set -e` stops on. The
  hand-typed list is deleted.
- **`justfile`:** `lint-deploy` now runs shellcheck over both release scripts.

Validated:

- shellcheck clean.
- The test passes; the listing names all nine images.
- `kit.sh 0.0.0-test <dir>` still builds a kit without Docker.

## Status

[`status.md`](status.md).
