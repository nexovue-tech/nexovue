# Status: release kit settings

## Lifecycle status

Implemented, in review.

## Completed

- `images.sh` derives its stand-ins from the Compose files; `kit.sh` uses it and fails on a bad listing.
- Regression test seen red, then green.

## Residual risks

The full offline bundle (pull, `docker save`, checksums) still runs only on a tag. The step it failed at now runs on
every check.

## Next action

Merge, then tag `v0.2.0-rc.2`. `v0.2.0-rc.1` stays as it is: its images are published, and it has no release or
kit.

## Open decisions

None.
