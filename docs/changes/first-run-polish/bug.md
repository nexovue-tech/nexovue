# Bug: four things a new self-hosted owner met on rc.2's first run

## Reported behavior

Installing `v0.2.0-rc.2` from its GitHub release with `./nexovue quickstart`, then signing in as the owner it made:

1. **Sign-in lands on an empty Traces page.** It should land on Findings, the front door, where Get started is.
2. **Send your first span shows placeholders.** The endpoint reads `https://…` and the key `nvk_live_…`, so
   **Copy all three** copies text that cannot work.
3. **The AI page's first button reads "Set up ai provider".** Further down the list, the same rule would give
   "Set up owner agreed to send code".
4. **The empty Findings feed promised** that deploy causes "can reach likely once deploy notifications have run for
   7 days". No cause rule is released in 0.2.0, so that promise could not be kept.

## Reproduction

Each case is a test that failed on rc.2's code:

```
× lands on the Findings feed, the front door, on the one answer that carries a session
× finishes the sign-in when the code is accepted
× says the address is verified and offers the way onward
× gives the deployment's own endpoint when there was no sign-up handoff (rc.2 quickstart)
× shows a placeholder rather than an empty value when nothing is known
× gives each step its own button words, not its title lowercased (rc.2 read "Set up ai provider")
× promises no likely cause by a date, since a cause waits on its rule's measured accuracy
```

## Root cause

1. `LoginScreen.tsx`'s `DEFAULT_DESTINATION` still pointed at `/traces`. The front door had already moved to the
   Findings feed (dashboards plan, Step 1). The verify-email screen's way onward did the same.
2. `OnboardingScreen.tsx` read the endpoint and key only from the sign-up handoff. An owner made by
   `nexovue quickstart` never signs up. The deployment's endpoint was readable all along, at `GET system/ingest`,
   which Settings → Ingest keys uses.
3. `SetupChecklist.tsx` built a verb phrase by lowercasing a noun title.
4. The empty feed's sentence promised something tied to a time, not to a rule's release.

## Specification impact

None. Item 1 brings sign-in in line with the recorded front door.

## Fix and validation

1. Sign-in and the verify-email screen go to `/`, which is "Go to Findings".
2. Onboarding reads `system/ingest` when there is no handoff. A key it never had reads `<your key>`, as on
   Settings → Ingest keys.
3. Each setup step carries its own `action` words.
4. The empty feed now reads: "A likely cause is named only once its rule's accuracy has been measured."
5. The e2e sign-in spec now expects Findings first, then follows the sidebar to Traces.

Validated with the web tests and the e2e sign-in and first-span specs. Counts are in [`status.md`](status.md).

## Status

[`status.md`](status.md).
