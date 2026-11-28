# nexovue — one set of verbs, the same for every service.
# `just check` is the quality gate. Run it before every commit; it is what CI would run.

compose := "deploy/compose"

# go.work members. Go tooling runs per-module: `./...` from the root sees no packages.
go_modules := "apps/receiver apps/workers packages/contracts tools/gateseed tools/rebalanceprobe"

# Migration targets. Both default to the dev stack's published ports; override
# either to point at another environment.
postgres_dsn := env("POSTGRES_DSN", "postgresql+asyncpg://nexovue:nexovue_dev@localhost:" + env("POSTGRES_HOST_PORT", "15432") + "/nexovue")
insight_dev_password := env("POSTGRES_INSIGHT_PASSWORD", "nexovue_insight_dev")
connections_dev_password := env("POSTGRES_CONNECTIONS_PASSWORD", "nexovue_connections_dev")
# The setup command (apps/workers/cmd/setup) speaks ClickHouse's native protocol; its migration lock
# lives in Postgres, which it reaches with the plain postgres:// form.
clickhouse_dsn := env("CLICKHOUSE_SETUP_DSN", "clickhouse://nexovue:nexovue_dev@localhost:" + env("CLICKHOUSE_NATIVE_HOST_PORT", "19000") + "/nexovue")
postgres_plain_dsn := replace(postgres_dsn, "postgresql+asyncpg://", "postgres://")
# The dev stack's object store, as the dev compose file gives it to the API (published on the host).
s3_dev_env := "S3_ENDPOINT=http://localhost:" + env("SEAWEEDFS_S3_HOST_PORT", "18333") + " S3_BUCKET=nexovue-dev S3_ACCESS_KEY_ID=nexovue_dev_access S3_SECRET_ACCESS_KEY=nexovue_dev_secret"
# The same command every deployment runs before its services (docs/changes/ready-to-deploy, T1).
setup_go := "cd apps/workers && CLICKHOUSE_DSN=\"" + clickhouse_dsn + "\" POSTGRES_DSN=\"" + postgres_plain_dsn + "\" KAFKA_BROKERS=localhost:" + env("KAFKA_HOST_PORT", "19092") + " SETUP_MIGRATIONS_DIR=../../deploy/clickhouse/migrations go run ./cmd/setup"

_default:
    @just --list --unsorted

# ---------- running ----------

# The scheduler's probe workers were behind a `doors` profile until 2026-09-06, on the
# reasoning that the full stack is rarely needed at once — but `just otel-demo up`
# is the daily traffic source and refuses without them, so the extra step was a
# papercut on the common path. Measured idle: 393 MiB across four containers
# (scheduler-beat runs two replicas and elects a leader).
# Dev stack: infrastructure + every service, hot reloading, probe workers included
dev: stack
    just otel-demo up

# The stores first, then the setup step, then the services — a deployment's order. Started all at
# once on empty volumes, the worker waits for topics and tables nobody has made yet and never turns
# healthy (CI's first runs, 2026-10-28). CI runs this.
# Start the stores, prepare them, then start every service and seed the dev tenant
stack:
    docker compose -f {{compose}}/docker-compose.yaml up -d --build --wait kafka clickhouse postgres seaweedfs
    just topics
    just migrate
    docker compose -f {{compose}}/docker-compose.yaml up -d --build --wait
    just seed
# The hosted layout from images built here, under its own project so its volumes never touch the
# dev data. Settings: deploy/compose/.env.replica (from .env.example).
# Production replica: the hosted install, from images built from this checkout
dev-app:
    GIT_SHA=$(git rev-parse HEAD) docker compose -p nexovue-app --env-file {{compose}}/.env.replica -f {{compose}}/nexovue.yaml -f {{compose}}/nexovue.hosted.yaml -f {{compose}}/nexovue.build.yaml up -d --wait --build
# F3 plan T3.11: build both images and a kit, install it under its own project, and try the AI
# role's fence from inside (AC42), then back up, empty Postgres and restore (AC46). Needs Docker
# with 12 GiB; slow, so its own CI job and never part of `just check`.
# The AI role's fence, on a really installed kit
insight-fence:
    tools/insight-fence/fence.sh
up:
    docker compose -f {{compose}}/docker-compose.yaml up -d --wait
    -./tools/otel-demo/otel-demo.sh up
# Keeps *our* volumes — stores, broker, caches. The demo's go, because they are
# anonymous volumes its images create and its next `up` regenerates.
# Stop everything, keep the volumes. Takes the OpenTelemetry Demo with it.
down:
    -./tools/otel-demo/otel-demo.sh down
    docker compose -f {{compose}}/docker-compose.yaml down

# Destructive. Everything not in a snapshot from `just backup` is gone, including
# Kafka's buffer, and it leaves no schema and no seed — so `just fresh` is usually
# what you actually want. To keep the data, take a backup first.
# Stop everything and delete every volume: stores, broker, caches
down-hard:
    -./tools/otel-demo/otel-demo.sh down-hard
    docker compose -f {{compose}}/docker-compose.yaml down -v

# Run this when the dev stack has drifted into a state you stopped trusting.
# Takes about two and a half minutes, most of it waiting for ClickHouse and Kafka.
#
# The build is here and not in `dev` on purpose. Compose has never rebuilt on a
# changed Dockerfile — docker/compose#1487, open since 2015 — so `--build` is the
# only mechanism, and it costs 47s even fully cached, which is too much on a
# command run many times a day. `fresh` is where it belongs: it is the command
# for a state you stopped trusting, a stale image is exactly that state, and
# `down-hard` has just deleted the Go build cache — so the cold compile that
# follows is the one that fails when an image is missing GOFLAGS=-p=2.
# Wipe everything and rebuild: down-hard, build, up, topics, migrate, seed
fresh: down-hard
    just dev
    @echo
    @echo "  Two screens stay empty until you act: RUM needs a page loaded"
    @echo "  (open http://localhost:8080, or run just load), and Database is"
    @echo "  blocked on the self-hosted Postgres integration."

logs service="":
    docker compose -f {{compose}}/docker-compose.yaml logs -f {{service}}

# The GitHub repository's settings against tools/repo-audit/expected.json (docs/changes/ready-to-deploy,
# Step 0). Needs GITHUB_PERSONAL_ACCESS_TOKEN; never prints it.
# Check the repository's GitHub settings for drift
repo-audit:
    uv run python tools/repo-audit/repo_audit.py

# F6 spec D15: how bursty the demo's failures really are, from the dev stack's rollup. Run after
# `just dev` has run for at least 3 days; writes detection-measure.json.
# Measure the dev stack's failure bursts and variability
detection-measure *args:
    uv run python tools/detection-measure/measure.py {{args}}

# F6 plan T2c.4: 4 weeks of synthetic per-service history for a dev project, written straight into
# the dev ClickHouse (the receiver takes spans only 7 days back), ending where the live data begins.
# Seed a dev project's 4 weeks of detection history
detection-seed *args:
    uv run python tools/detection-seed/seed.py {{args}}

# F22 plan T1.0: make one dev service read slower than normal (`--clear` to recover), so the real
# project job opens and closes a finding - no row is inserted into findings.
# Break or heal one dev service, for judging case management by hand
detection-fault *args:
    uv run python tools/detection-seed/fault.py {{args}}

# F3 plan T1.12: write what one explanation rule reads, open a finding directly (detection does
# not judge it, and the tool says so) and queue its facts' read. Rules 1, 3 and 4 send a signed
# deploy through the dev webhook, so they need `--secret`.
# Show one of F3's rules on a dev finding within minutes
explain-demo *args:
    uv run python tools/detection-seed/explain_demo.py {{args}}

# F6 plan T8.2 (AC29): 200 projects, 2,000 services. In order: tenants, load (keep it running),
# seed, then watch while the scheduler runs. `profile` times project jobs; `remove --yes` closes
# the tenants. Each command's options: `just detection-scale <command> --help`.
# Measure detection at its cost target (tenants, load, seed, watch, profile, remove)
detection-scale *args:
    uv run python tools/detection-measure/scale.py {{args}}

# F28 plan T1.5: releases through the real receiver, with `service.version` shaped by a mode (rolling,
# swap, no-version, rollback, exceptions, cold-start, churn, many-services); `verify` reads the rollups
# back against what was sent. Each command's options: `just release-demo <command> --help`.
# Send demo releases through the receiver, and verify the rollups
release-demo *args:
    uv run python tools/release-demo/send.py {{args}}

# F28 plan T1.6: the Step 1a cost run, against a baseline worker; writes JSON for the cost report.
# Each command's options: `just release-measure <command> --help`.
# Measure the version rollup's rows, disk and worker memory
release-measure *args:
    uv run python tools/release-demo/release_measure.py {{args}}

# F6 plan T8.1: the demo's fault flags against detection, scored as AC36's table. A run takes about
# 12 days after its warm-up; see tools/fault-bed/README.md. Needs NEXOVUE_TOKEN, a read API token.
# Drive the demo's fault flags and score detection (check, run, score)
fault-bed *args:
    uv run python tools/fault-bed/fault_bed.py {{args}}

# F4 plan T8.1 (AC80, AC98): hostile chat questions looping 7-day reads beside the fault bed, then
# `summary` (memory, the two poll routes) and `compare` (a chat run's alerts against a chat-idle
# run's). See tools/fault-bed/README.md, *Chat under load*.
# Load chat beside detection and alerts, and compare
chat-load *args:
    uv run python tools/fault-bed/chat_load.py {{args}}

# F3 plan T2.15, T2.16, T6.3: the AI bed. `--run score|tune|payloads|models|forged`; the model runs use
# fake providers unless a real wire format is named, and a real model is the founder's run after Phase 2.
# See tools/ai-eval/run.py. The deploy scheduler and facts log are described in docs/research/f3-rules-report-2026-11.md.
# Score the rules, replay stored facts, run the payloads, fakes and forged spans (--run ...)
ai-eval *args:
    uv run python tools/ai-eval/run.py {{args}}

# F4 plan Step 4: chat's bed (`run`, `render`, `answers`), against the bed's own Postgres and ClickHouse
# with no scheduler running. `--fake` tests the harness; a real option is the founder's run after Phase 2,
# its key in AI_EVAL_KEY. Records and the report stay outside the repository. See tools/ai-eval/chat/bed.py.
# Run chat's question, injection and cost bed (run, render, answers)
chat-bed *args:
    cd tools/ai-eval && uv run --all-packages python -m chat.bed {{args}}

# Known vulnerabilities in what production runs, nothing else (docs/changes/ready-to-deploy):
# govulncheck reports a Go flaw only where our code reaches it; pip-audit reads the Python runtime
# dependencies, not the dev tools; pnpm audit reads the console's and SDK's runtime packages, high
# and critical only. CI runs it on every push, so a flaw in production code cannot pile up unseen.
# Check production dependencies for known vulnerabilities
audit:
    #!/usr/bin/env bash
    set -euo pipefail
    for m in apps/receiver apps/workers packages/contracts; do
        echo "== go: $m"
        (cd "$m" && go run golang.org/x/vuln/cmd/govulncheck@v1.9.0 ./...)
    done
    echo "== python: runtime dependencies"
    requirements=$(mktemp)
    trap 'rm -f "$requirements"' EXIT
    uv export --frozen --no-dev --all-packages --no-emit-workspace --format requirements-txt -o "$requirements" >/dev/null
    uvx pip-audit==2.10.1 --disable-pip --require-hashes -r "$requirements"
    echo "== javascript: runtime packages"
    pnpm audit --prod --audit-level high

# ---------- quality ----------

# Everything CI would run. The pre-commit gate.
check: fmt-check lint test contracts-check bundle-check

fmt:
    #!/usr/bin/env bash
    set -euo pipefail
    for m in {{go_modules}}; do (cd "$m" && go fmt ./...); done
    uv run ruff format .
    pnpm exec biome format --write .

fmt-check:
    #!/usr/bin/env bash
    set -euo pipefail
    unformatted=$(gofmt -l {{go_modules}})
    if [ -n "$unformatted" ]; then echo "not gofmt'd:"; echo "$unformatted"; exit 1; fi
    uv run ruff format --check .
    pnpm exec biome format .

lint: lint-go lint-py lint-web lint-deploy

# The install script, the backup scripts and the monitor's rules (docs/changes/ready-to-deploy,
# T14, T24). Run from pinned images, so a laptop and CI check with the same versions.
lint-deploy:
    docker run --rm -v "$PWD:/src:ro" -w /src koalaman/shellcheck:v0.11.0 -x -S warning deploy/nexovue deploy/install.sh deploy/backup/backup.sh deploy/backup/restore-postgres.sh deploy/backup/restore-clickhouse.sh deploy/backup/verify.sh deploy/release/kit.sh deploy/release/images.sh
    docker run --rm -v "$PWD/deploy/monitoring:/m:ro" -w /m --entrypoint promtool prom/prometheus:v3.15.1 check rules rules/nexovue.yml
    docker run --rm -v "$PWD/deploy/monitoring:/m:ro" -w /m/tests --entrypoint promtool prom/prometheus:v3.15.1 test rules nexovue_test.yml
    docker run --rm -v "$PWD/deploy/monitoring:/m:ro" --entrypoint amtool prom/alertmanager:v0.34.1 check-config /m/alertmanager.yml

lint-go:
    #!/usr/bin/env bash
    set -euo pipefail
    for m in {{go_modules}}; do (cd "$m" && golangci-lint run ./...); done
    # Images build each module alone (GOWORK=off, as the pipeline image does), where go.work no
    # longer lends a missing go.sum line; tidy here, outside the workspace, is that build's view.
    for m in {{go_modules}}; do (cd "$m" && GOWORK=off go mod tidy -diff) || { echo "$m: run 'GOWORK=off go mod tidy' there"; exit 1; }; done

lint-py:
    uv run ruff check .
    uv run mypy .

lint-web:
    pnpm exec biome check .
    # biome does not typecheck, so without this a type error passes every gate.
    pnpm -r --if-present run typecheck

test: test-go test-py test-web

# The console's chunks stay under 500 kB each (group 9, D3).
bundle-check:
    pnpm --filter @nexovue/web build > /dev/null
    node apps/web/scripts/check-chunk-sizes.mjs

test-go:
    #!/usr/bin/env bash
    set -euo pipefail
    # -count=1 because a cached "ok" is not evidence a test ran, and this gate
    # has twice reported green on a suite that executed nothing (rule 12).
    # `vet -tags storeprobe` compiles the tagged probes without running them:
    # they need a live control plane, but a file nothing compiles rots unseen.
    for m in {{go_modules}}; do (cd "$m" && go vet -tags storeprobe ./... && go test -count=1 ./...); done

# Put the telemetry the live read suites need into the dev stack, through the
# ingest path a customer uses. Idempotent, and a no-op under NEXOVUE_SKIP_LIVE_TESTS.
gate-seed:
    go run ./tools/gateseed

# FILES, when given, are the test files to run instead of every one: CI passes one shard's.
test-py *FILES: gate-seed
    #!/usr/bin/env bash
    set -uo pipefail
    # `.env` if it exists, because the live suites need what it holds. Every
    # other one gates on a service `just dev` starts and reachable on a known
    # localhost port; the mail suite gates on a credential, which no compose
    # file can provide. Without this it raises during collection and takes the
    # offline suites with it — a gate that fails for a reason unrelated to the
    # code is a gate people learn to ignore.
    [ -f .env ] && { set -a; . ./.env; set +a; }
    # **Six workers, distributed by file.** The suite is 80% waiting on real
    # Postgres, ClickHouse and Kafka, so it parallelises almost perfectly:
    # measured 2026-09-21, 248s serial, 71s at four, 61s at six, 63s at eight —
    # past six the shared development stack is the limit, not this machine
    # (`docs/changes/faster-gate/`).
    #
    # `--dist loadfile` rather than spreading tests: a file's tests share its
    # fixtures, and a suite whose fixture writes rows for one tenant must not have
    # two workers inside it at once. It is not in `addopts`, so running one file
    # by hand stays serial and readable.
    # A bound below CI's 60-minute job limit (the suite takes about 20): a run that hangs is
    # interrupted here, so pytest prints what was running and the step fails with its log kept,
    # instead of the job being cancelled mid-step with no log at all.
    # A watchdog in plain bash, not coreutils' `timeout`, which macOS does not ship: the founder's
    # Mac runs this recipe too. pytest stays in the foreground, because a background job ignores
    # INT; the watchdog sends INT to this shell's children (pytest prints the stacks), then KILL.
    timed_out=$(mktemp)
    (
      trap 'kill "$nap" 2>/dev/null; exit 0' TERM
      sleep 2400 & nap=$!; wait "$nap"
      echo yes > "$timed_out"; pkill -INT -P $$
      sleep 60 & nap=$!; wait "$nap"
      pkill -KILL -P $$
    ) &
    watchdog_pid=$!
    uv run pytest -n 6 --dist loadfile {{FILES}}
    code=$?
    kill "$watchdog_pid" 2>/dev/null
    if [ -s "$timed_out" ]; then echo "test-py did not finish in 40 minutes: a test hung; see the stacks above"; code=124; fi
    rm -f "$timed_out"
    if [ $code -eq 5 ]; then echo "no tests collected yet — see the testing policy"; exit 0; fi
    exit $code

test-web:
    pnpm -r --filter '!@nexovue/e2e' test

# Deliberately NOT part of `just check`: the mail suite sends two real messages
# per run, and a gate that runs on every change spends a month's allowance in a
# working session. Run it before a release, or when the mail chain changed.
#
# Suites that spend a metered third-party quota
test-billable:
    #!/usr/bin/env bash
    set -uo pipefail
    [ -f .env ] && { set -a; . ./.env; set +a; }
    NEXOVUE_BILLABLE_LIVE_TESTS=1 uv run pytest apps/api/tests/test_notifications_live.py

# Alert email from the dev stack: `real` sends through the provider in `.env` — every
# Send test and every alert spends a real message — and `log` writes it to
# `docker logs nexovue-scheduler-deliveries-1` again. Only the alert worker changes;
# the next `just dev` is back to `log`.
alert-email mode:
    #!/usr/bin/env bash
    set -euo pipefail
    case "{{mode}}" in
      real)
        [ -f .env ] || { echo "no .env: real alert email needs the EMAIL_* values from .env.example" >&2; exit 1; }
        set -a; . ./.env; set +a
        for name in EMAIL_API_KEY EMAIL_SENDING_DOMAIN EMAIL_FROM_ADDRESS EMAIL_REPLY_TO; do
          [ -n "${!name:-}" ] || { echo "$name is empty in .env: a real provider needs all four EMAIL_* values" >&2; exit 1; }
        done
        export NEXOVUE_ALERT_EMAIL_PROVIDER="${EMAIL_PROVIDER:-resend}"
        [ "$NEXOVUE_ALERT_EMAIL_PROVIDER" != console ] || NEXOVUE_ALERT_EMAIL_PROVIDER=resend
        export NEXOVUE_ALERT_EMAIL_API_KEY="$EMAIL_API_KEY"
        export NEXOVUE_ALERT_EMAIL_SENDING_DOMAIN="$EMAIL_SENDING_DOMAIN"
        export NEXOVUE_ALERT_EMAIL_FROM_ADDRESS="$EMAIL_FROM_ADDRESS"
        export NEXOVUE_ALERT_EMAIL_REPLY_TO="$EMAIL_REPLY_TO"
        ;;
      log) ;;
      *) echo "alert-email takes real or log, not {{mode}}" >&2; exit 2 ;;
    esac
    docker compose -f {{compose}}/docker-compose.yaml up -d --no-deps --wait scheduler-deliveries
    provider=$(docker compose -f {{compose}}/docker-compose.yaml exec -T scheduler-deliveries printenv EMAIL_PROVIDER)
    if [ "$provider" = console ]; then
      echo "Alert email goes to the log: docker logs -f nexovue-scheduler-deliveries-1 2>&1 | grep 'mail was rendered'"
    else
      echo "Alert email is REAL ($provider, from $NEXOVUE_ALERT_EMAIL_FROM_ADDRESS). Every alert and Send test spends a message. 'just alert-email log' to stop."
    fi

# ---------- end to end ----------

# Deliberately NOT part of `just check` — the pre-commit gate must not require docker.
# Playwright against the running stack (P1-60). Bring the stack up first.
e2e:
    pnpm --filter @nexovue/e2e test

# The same suite with a visible browser, for working on a failing spec
e2e-headed:
    pnpm --filter @nexovue/e2e test --headed

# F3 plan T5.9 (AC48, A77): with `scheduler-insight` stopped, every screen that is not AI's, and
# the specs for the ones most likely to notice, still pass. Stops the role, runs them, and
# starts it again whatever the result. Bring the stack up first. Run by hand: no CI job runs
# Playwright, so its result is written in the feature's status.md.
e2e-insight-stopped:
    #!/usr/bin/env bash
    set -uo pipefail
    compose=(docker compose -f {{compose}}/docker-compose.yaml)
    "${compose[@]}" stop scheduler-insight
    trap '"${compose[@]}" start scheduler-insight' EXIT
    pnpm --filter @nexovue/e2e test non-ai-screens alerts errors first-span logs members \
        profiles rum service-map services sign-in synthetics top-bar

# The OpenTelemetry Demo — 16 services, 10 languages — against our receiver (P1-62).
# Never part of `just check` or `just e2e`: it wants ~2.5 GB and several minutes,
# and it is a realism gate run deliberately, not a dependency of anything.
# Bring the stack up first. `just otel-demo down` stops only the demo.
otel-demo command="up":
    ./tools/otel-demo/otel-demo.sh {{command}}

# Destructive by design, and never part of `just check`.
# Kill the broker and the store under load; assert nothing acknowledged was lost (P1-27).
# -count=1 is load-bearing, not a habit: without it Go serves a cached pass and
# the suite reports success having executed nothing. That has now happened three
# times here — a missing build tag, a self-skipping suite, and this.
chaos:
    cd tools/chaos && go test -tags chaos -v -count=1 -timeout 20m ./...

# ---------- contracts ----------

# The dead-letter topics: `just dlq list -topic logs-dlq`, or
# `just dlq replay -topic logs-dlq -from 12 -to 14` once the cause is fixed.
# Runbook: docs/operations/dead-letters.md.
dlq *args:
    cd apps/workers && go run ./cmd/dlq {{args}}

# Regenerate Go and Python bindings from the envelope proto
contracts:
    cd packages/contracts && buf generate

# Lint the proto and fail on any change that would break consumers
contracts-check:
    cd packages/contracts && buf lint
    cd packages/contracts && buf breaking --against '../../.git#branch=main,subdir=packages/contracts'

# ---------- data ----------

# Apply all migrations: Postgres then ClickHouse
# Auto-creation is off on the broker, so a wiped Kafka volume comes back with no
# topics and the receiver refuses every export with UNKNOWN_TOPIC_OR_PARTITION —
# silently, at ~330 refusals a minute. `fresh` calls this; run it by hand after
# any `down-hard`.
# Create the ingestion topics on the running broker
topics:
    {{setup_go}} topics

# Apply all migrations: Postgres then ClickHouse
migrate: migrate-pg migrate-ch

# `POSTGRES_INSIGHT_PASSWORD` and `POSTGRES_CONNECTIONS_PASSWORD`: the AI and tracker roles'
# accounts, which setup creates (F3; F22 T8.7); the dev compose file's `scheduler-insight` and
# `scheduler-connections` sign in with the same development values.
# Postgres to the newest migration, and the object store's bucket: the deploy step's Python half.
migrate-pg:
    POSTGRES_DSN="{{postgres_dsn}}" POSTGRES_INSIGHT_PASSWORD="{{insight_dev_password}}" POSTGRES_CONNECTIONS_PASSWORD="{{connections_dev_password}}" {{s3_dev_env}} uv run --package nexovue-api python -m nexovue_api.setup

migrate-ch:
    {{setup_go}} clickhouse

# Roll ONE store back one step, to prove that store's migrations are reversible.
#
# There is deliberately no combined `migrate-down`. A migration belongs to one
# store, so "one step back in each" is never a coherent operation — it just took
# the other store down a version and back, recreating whatever tables that
# migration owns and losing their rows. It caught two people and cost
# `project_first_traces` its rows. Name the store you mean.

migrate-down-pg:
    POSTGRES_DSN="{{postgres_dsn}}" uv run --package nexovue-api alembic -c apps/api/alembic.ini downgrade -1

migrate-down-ch:
    {{setup_go}} clickhouse-down 1

# Create one org, one owner, a production project and a known dev API key
seed:
    POSTGRES_DSN="{{postgres_dsn}}" uv run --package nexovue-api python -m nexovue_api.seed

# Key rotation (readiness blocker 8; docs/operations/key-rotation.md). Run inside
# the API container, because the keys live in its environment and nowhere else.

# How many sealed values each encryption key holds: current, previous, unreadable
keys-status:
    docker compose -f {{compose}}/docker-compose.yaml exec -T api uv run --package nexovue-api python -m nexovue_api.keys status

# Re-seal every value under a previous key with the current one
keys-reseal:
    docker compose -f {{compose}}/docker-compose.yaml exec -T api uv run --package nexovue-api python -m nexovue_api.keys reseal

# The ingest stop valve (P1-52). Three recipes rather than one variadic one:
# `just` re-splits *ARGS on whitespace, so a quoted reason arrives as several
# arguments — found by running it. Named parameters are quoted individually.
# A terminal rather than a screen on purpose: naming *who* closed a valve needs
# an operator identity Phase 1 does not have. See migration 0018.

# List every organization whose ingest is currently suspended
suspend-show:
    POSTGRES_DSN="{{postgres_dsn}}" uv run --package nexovue-api python -m nexovue_api.suspend show

# Stop one organization's ingest at the receiver. The reason is required.
suspend-close slug reason:
    POSTGRES_DSN="{{postgres_dsn}}" uv run --package nexovue-api python -m nexovue_api.suspend close "{{slug}}" --reason "{{reason}}"

# Resume one organization's ingest. Data refused while it was closed is gone.
suspend-open slug:
    POSTGRES_DSN="{{postgres_dsn}}" uv run --package nexovue-api python -m nexovue_api.suspend open "{{slug}}"

# ---------- backup ----------

# Snapshots land here. Outside every Docker volume on purpose: `just down-hard`
# deletes volumes, and a backup that dies with the thing it protects is a file.
backup_dir := env("NEXOVUE_BACKUP_DIR", justfile_directory() / ".backups")

# Writes a Postgres dump, a ClickHouse archive, a manifest of every table's row
# count and both schema revisions, and checksums. Safe to run on a live stack;
# stop ingest first if you want the manifest's row counts to be exact.
# Snapshot both stores into .backups/<timestamp>/
backup:
    NEXOVUE_BACKUP_DIR="{{backup_dir}}" ./deploy/backup/backup.sh

# List the snapshots taken so far
backups:
    @ls -1 "{{backup_dir}}" 2>/dev/null || echo "no snapshots yet — run: just backup"

# Restore ONE store from a snapshot, into an empty one. There is deliberately no
# combined `restore`, for the reason `migrate-down` gives one section up: the two
# stores fail separately, are restored separately, and the operator has to know
# which one they mean.
#
# Neither takes a migration first — both snapshots carry their own schema and the
# revision that produced it. Stop the writers, restore, then check, in that
# order.

# Restore the control plane from a snapshot
restore-pg snapshot:
    NEXOVUE_BACKUP_DIR="{{backup_dir}}" ./deploy/backup/restore-postgres.sh {{snapshot}}

# Restore the telemetry store from a snapshot
restore-ch snapshot:
    NEXOVUE_BACKUP_DIR="{{backup_dir}}" ./deploy/backup/restore-clickhouse.sh {{snapshot}}

# Compares row counts per table, both schema revisions, and that no ingest
# watermark sits above the broker offset it names. This is what "the restore
# worked" means; the restore commands exiting 0 is not.
# Check a running stack against a snapshot's manifest
backup-verify snapshot:
    NEXOVUE_BACKUP_DIR="{{backup_dir}}" ./deploy/backup/verify.sh {{snapshot}}

# ---------- performance ----------

# Runs on this machine, not in a container, and that is not incidental: its
# endpoint defaults to localhost:14318, which is the receiver's published port
# here and nothing at all inside a container. A `just dev-tools` that got this
# wrong shipped for months sending zero spans.
# Measure against the latency budgets
load:
    go run ./tools/loadgen

# ---------- setup ----------

# Install every toolchain dependency
setup:
    go work sync
    uv sync --all-packages
    pnpm install
