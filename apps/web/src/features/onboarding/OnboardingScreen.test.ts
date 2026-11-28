// @vitest-environment jsdom

import {
  createMemoryHistory,
  createRootRoute,
  createRoute,
  createRouter,
  RouterProvider,
} from "@tanstack/react-router";
import { act, createElement } from "react";
import type { Root } from "react-dom/client";
import { createRoot } from "react-dom/client";
import { afterEach, beforeAll, describe, expect, it } from "vitest";

import type { OnboardingViewProps } from "./OnboardingScreen";
import { OnboardingView } from "./OnboardingScreen";

const mounted: Root[] = [];
const clipboard: string[] = [];

beforeAll(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  // jsdom has no clipboard at all, and the copy control is the only way to read
  // back what the screen would hand over.
  Object.defineProperty(navigator, "clipboard", {
    configurable: true,
    value: {
      writeText: (value: string) => {
        clipboard.push(value);
        return Promise.resolve();
      },
    },
  });
});

afterEach(() => {
  for (const root of mounted.splice(0)) act(() => root.unmount());
  document.body.replaceChildren();
  clipboard.length = 0;
});

const ENDPOINT = "https://ingest.example.com";

const BASE: OnboardingViewProps = {
  setup: { apiKey: "nvk_live_abcdefghijklmnopqrstuv", otlpEndpoint: ENDPOINT, projectId: "p-1" },
  deploymentEndpoint: undefined,
  arrived: undefined,
  failed: false,
  silent: false,
};

async function render(overrides: Partial<OnboardingViewProps> = {}): Promise<HTMLElement> {
  const rootRoute = createRootRoute({
    component: () => createElement(OnboardingView, { ...BASE, ...overrides }),
  });
  const children = ["/traces/$traceId", "/synthetics", "/usage"].map((path) =>
    createRoute({ getParentRoute: () => rootRoute, path, component: () => null }),
  );
  const router = createRouter({
    routeTree: rootRoute.addChildren(children),
    history: createMemoryHistory({ initialEntries: ["/onboarding"] }),
  });
  await router.load();

  const container = document.createElement("div");
  document.body.appendChild(container);
  const root = createRoot(container);
  mounted.push(root);
  await act(async () => root.render(createElement(RouterProvider, { router })));
  return container;
}

const readable = async (overrides: Partial<OnboardingViewProps> = {}) =>
  ((await render(overrides)).textContent ?? "").replace(/\s+/g, " ").trim();

describe("the three variables", () => {
  it("hands out the protocol alongside the endpoint and the key", async () => {
    // An SDK whose default is gRPC fails against this HTTP endpoint with an error
    // naming neither problem. Every setup page sets it; so does this screen.
    const text = await readable();

    expect(text).toContain(`OTEL_EXPORTER_OTLP_ENDPOINT=${ENDPOINT}`);
    expect(text).toContain(
      "OTEL_EXPORTER_OTLP_HEADERS=x-nexovue-key=nvk_live_abcdefghijklmnopqrstuv",
    );
    expect(text).toContain("OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf");
  });

  it("copies all three at once, not just the two it used to", async () => {
    const container = await render();
    const copyAll = container.querySelector<HTMLButtonElement>('[aria-label="Copy all three"]');

    await act(async () => copyAll?.click());

    expect(clipboard).toHaveLength(1);
    expect(clipboard[0]?.split("\n")).toHaveLength(3);
    expect(clipboard[0]).toContain("OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf");
  });

  it("shows a placeholder rather than an empty value when nothing is known", async () => {
    // A bare "OTEL_EXPORTER_OTLP_ENDPOINT=" reads as a complete instruction and is
    // copied as one. A missing value has to look missing.
    const text = await readable({ setup: undefined });

    expect(text).toContain("OTEL_EXPORTER_OTLP_ENDPOINT=https://…");
    expect(text).toContain("OTEL_EXPORTER_OTLP_HEADERS=x-nexovue-key=<your key>");
  });

  it("gives the deployment's own endpoint when there was no sign-up handoff (rc.2 quickstart)", async () => {
    // An owner made by `nexovue quickstart` never signs up, so only the deployment knows
    // the endpoint. The key was never shown to them: it reads as one to fill in.
    const text = await readable({ setup: undefined, deploymentEndpoint: "http://localhost:4318" });

    expect(text).toContain("OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318");
    expect(text).toContain("OTEL_EXPORTER_OTLP_HEADERS=x-nexovue-key=<your key>");
  });
});

describe("the three states", () => {
  it("waits without offering a diagnosis nothing has arrived to support", async () => {
    const text = await readable();

    expect(text).toContain("Listening for your first span");
    expect(text).toContain("Nothing has arrived yet");
    expect(text).not.toContain("The service has not restarted");
  });

  it("offers the checks once the silence has gone on too long", async () => {
    const text = await readable({ silent: true });

    expect(text).toContain("Still nothing");
    expect(text).toContain("The service has not restarted");
    expect(text).toContain("The endpoint has a path on it");
    expect(text).toContain("The key is missing, or shaped wrong");
    expect(text).toContain("The exporter is speaking gRPC");
    expect(text).toContain("Nothing is getting out");
  });

  it("names none of the checks as the cause", async () => {
    // Nothing has reached us, so there is nothing to diagnose with. The screen
    // must offer the list without claiming to know which item applies.
    const text = await readable({ silent: true });

    expect(text).toContain("We cannot tell you which — nothing has reached us to look at.");
  });

  it("gives the one reachability check, aimed at the real endpoint", async () => {
    const text = await readable({ silent: true });

    expect(text).toContain(`${ENDPOINT}/v1/traces`);
    expect(text).toContain("405 is the answer you want");
  });

  it("keeps trying rather than diagnosing when the check itself failed", async () => {
    // A failed read says nothing about the customer's exporter, so the checklist
    // would be advice about the wrong problem.
    const text = await readable({ silent: true, failed: true });

    expect(text).toContain("We could not check just now");
    expect(text).not.toContain("The service has not restarted");
  });

  it("says what arrived and where it went", async () => {
    const text = await readable({
      arrived: { trace_id: "t-1", root_service: "checkout", root_name: "POST /orders" },
    });

    expect(text).toContain("Your first span arrived.");
    expect(text).toContain("checkout");
    expect(text).toContain("POST /orders");
    expect(text).not.toContain("Listening for your first span");
  });
});

describe("the way out for a service that is not instrumented", () => {
  it("offers the language and platform starting points on the screen itself", async () => {
    const text = await readable();

    expect(text).toContain("My service is not instrumented yet");
    expect(text).toContain("opentelemetry-instrument python app.py");
    expect(text).toContain("Where these variables go, per platform");
    expect(text).toContain("Kubernetes");
  });

  it("links to the published documentation and invents no hostname", async () => {
    // This used to assert the repository path, because there was no site and a
    // link that does not resolve is worse than a path a reader can check. The
    // pages are published now — at a route of this same app, which is why there
    // is still no hostname to invent.
    const text = await readable();

    expect(text).toContain("the setup documentation");
    expect(text).not.toMatch(/docs\.nexovue/);
    expect(text).not.toContain("docs/product/setup/");
  });

  it("names what its last copy button copies, not a bare Copy (UX review, 2026-11-28)", async () => {
    const container = await render();
    const labels = [...container.querySelectorAll("button")].map((button) => button.textContent);
    expect(labels).toContain("Copy all three");
  });

  it("lets a reader leave for the console, warning that the key is not shown again", async () => {
    const container = await render();
    expect(container.textContent).toContain("Go to the console now");
    expect(container.textContent).toContain("copy the key first");
  });

  it("names the settings screen a new key is issued on by its menu name", async () => {
    const container = await render({ setup: undefined });
    expect(container.textContent).toContain("Settings → Ingest keys");
  });
});
