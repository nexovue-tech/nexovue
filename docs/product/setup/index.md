# Sending data to Nexovue

Nexovue accepts OpenTelemetry. There is no Nexovue agent to install and no
Nexovue SDK to import on the server side: the endpoint speaks OTLP, which is the
same protocol every OpenTelemetry SDK, the OpenTelemetry Collector and most
other observability tools already speak.

That means setup is one of two jobs, and which one you are doing decides where
to go next.

| Where you are | Start here |
|---|---|
| Your service already exports OpenTelemetry somewhere | [If you already export OpenTelemetry](already-instrumented.md) — two variables, a restart, done |
| Your service has never been instrumented | Your language's page under [Languages](#languages) |
| You run an OpenTelemetry Collector | [Using an OpenTelemetry Collector](collector.md) |
| You want page-load, web-vital and JavaScript-error data from a browser | [Browser monitoring](browser.md) |
| You have set it all up and nothing has arrived | [Nothing has arrived](troubleshooting.md) |
| You want to know what a finding is, and how one becomes a case | [Findings and cases](findings.md) — the Findings list, a finding's page, cases, and what a finding does not do yet |
| You want releases, and deploys reported from CI | [Releases and deploys](deploys.md) — a build id in `service.version`, or a signed step in your pipeline |
| You want to say how much failure a service may have, and be told when it is running out | [Reliability targets (SLOs)](reliability-targets.md) — targets, what they do not measure, and where their alerts go |
| You want a case's work to follow a GitHub issue (self-hosted) | [GitHub issues for cases](trackers/github.md) — what crosses, what stays in GitHub, and how to connect |
| You want to connect your own AI provider or model (self-hosted, optional, off by default) | [Connecting your AI provider](ai.md) — the connection chat and suggested fixes use, and what is sent |
| You want to ask questions about your telemetry in a panel beside each screen (self-hosted, optional, off by default) | [Ask: chat about your telemetry](chat.md) — what is sent, turning it on, runbooks, and a model on your own network |
| You want AI to suggest a change to your code on a finding (self-hosted, GitHub.com) | [Suggested fixes from AI](ai-suggested-fixes.md) — what is sent, what is not checked, and what to protect first |
| You want to *read* your data from a script, CI or an AI assistant | [The API and the MCP server](api.md) — API tokens, the read surface, the MCP server |
| You want to see which code a service spends its CPU and memory in | [Continuous profiling](profiling/continuous-profiling.md) (preview) |

## The two variables

Everything on the server side comes down to these, and they are the standard
OpenTelemetry variables rather than Nexovue's own. An SDK, a Collector or a
language agent reads them without knowing Nexovue exists.

```
OTEL_EXPORTER_OTLP_ENDPOINT=https://ingest.nexovue.com
OTEL_EXPORTER_OTLP_HEADERS=x-nexovue-key=nvk_live_xxxxxxxxxxxxxxxxxxxxxx
```

**`OTEL_EXPORTER_OTLP_ENDPOINT`** is the base URL of the Nexovue receiver. It is
a base, not a full path: an OpenTelemetry SDK appends `/v1/traces`, `/v1/logs`
or `/v1/metrics` to it itself. Adding the path yourself produces
`/v1/traces/v1/traces`, which is a 404.

The console shows you the exact value when you sign up, and again on the
onboarding screen. `https://ingest.nexovue.com` above is an example. On a
quickstart install on your own machine it is `http://localhost:4318`.

> **Use the endpoint your own console shows you.** `https://ingest.nexovue.com`
> is the example written throughout this section; the address your account was
> given is on the onboarding screen and under **Settings → Ingest keys**, and it
> is the one to copy. On a quickstart install it is `http://localhost:4318`.

**`OTEL_EXPORTER_OTLP_HEADERS`** carries your ingest key in the header
`x-nexovue-key`. The variable holds a comma-separated list of `name=value`
pairs, so the whole value is `x-nexovue-key=` followed by the key. The key
begins `nvk_live_` and is 31 characters in total.

The key is shown once, at the moment it is created, and never again. Nexovue
stores a SHA-256 hash of it, so nobody — including Nexovue — can read it back.
If you lose it, revoke that key under **Settings → Ingest keys** and mint another.

### The third variable you will probably need

```
OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
```

The endpoint above is OTLP over HTTP. Which protocol an OpenTelemetry SDK picks
when you do not tell it is not the same across languages, and has changed
between versions within a language. An SDK that defaults to gRPC, pointed at an
HTTP endpoint, fails with a connection or protocol error that names neither
problem.

Setting it costs nothing and removes a whole class of first-day failure. Every
page here that configures an SDK through these variables sets it, and so does the
onboarding screen. [Go](languages/go.md) is the one exception: there the exporter
import fixes the protocol, so the variable changes nothing either way.

## What the endpoint accepts

| | |
|---|---|
| Protocol | OTLP over HTTP — `http/protobuf` and `http/json` |
| Paths | `/v1/traces`, `/v1/logs`, `/v1/metrics` |
| Method | `POST` only |
| Content types | `application/x-protobuf`, `application/json` |
| Compression | `gzip`, or none. Nothing else |
| Credential | the `x-nexovue-key` header |
| Request size | 4 MiB on the wire, 16 MiB after decompression |
| Rate | 1000 requests per second per key |

Refusals come back as a `google.rpc.Status` — OTLP's own error shape, which
every OpenTelemetry exporter already understands — and carry a `Retry-After`
header whenever waiting will actually help. [Nothing has arrived](troubleshooting.md)
lists what each status code means.

### OTLP over gRPC

The receiver implements OTLP/gRPC on port 4317, and it works against a local
receiver. **It is not published on the hosted ingest endpoint today.** The TLS
edge in front of the receiver proxies the HTTP paths only; gRPC needs its own
port and its own TLS termination, and that decision has not been taken.

If your exporter is configured for gRPC, switch it to `http/protobuf`. No signal
is missing over HTTP — all three go over both transports.

> **gRPC is not published on the hosted endpoint.** Use `http/protobuf` against
> the address your console shows; gRPC works against a receiver you run
> yourself. Nothing is missing over HTTP — traces, logs and metrics all go over
> both.

## Languages

Each page covers both audiences: the minimum change if the service already
exports OpenTelemetry, and the full path from nothing.

- [Node.js](languages/nodejs.md)
- [Python](languages/python.md)
- [Go](languages/go.md)
- [Java](languages/java.md)

Nothing here is Nexovue-specific beyond the two variables. If your language is
not listed, its OpenTelemetry SDK reads the same variables, and
[If you already export OpenTelemetry](already-instrumented.md) is the whole of what Nexovue
adds.

## Platforms

Where to put the two variables, per place a service runs.

- [Docker](platforms/docker.md)
- [Docker Compose](platforms/docker-compose.md)
- [Kubernetes](platforms/kubernetes.md)
- [AWS ECS](platforms/aws-ecs.md)
- [AWS EC2 and bare metal](platforms/aws-ec2-and-bare-metal.md)
- [AWS Lambda](platforms/aws-lambda.md)

## One rule that applies everywhere

**The ingest key is a secret.** It grants the right to write telemetry into your
project, and anything holding it can spend your plan's monthly allowance. Keep
it out of version control, out of container images and out of anything a browser
downloads. Every platform page above uses that platform's own secret mechanism
rather than a literal in a config file.

The browser is the exception, and it is a different key: a page cannot hold a
secret, so browser monitoring uses a public site key restricted by origin. See
[Browser monitoring](browser.md).
