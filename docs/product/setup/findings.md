# Findings and cases

A finding is Nexovue telling you that one of your services has moved away from its own normal: it got
**slower**, started **failing more**, or is **losing traffic**. Nexovue learns each service's normal from your
telemetry and opens a finding when the readings leave it. A finding can also cover a whole project, when several
services move together.

Everything on this page works with AI off. Findings, their facts, cases and alerts are ordinary code. AI is an
optional extra that an owner and an admin turn on ([Connecting your AI provider](ai.md)).

**What this version does not do yet:** no finding names a likely cause. See
[What a finding does not do yet](#what-a-finding-does-not-do-yet).

## The Findings list

**Findings** is the first item under **Respond** in the sidebar, and the console's front door. Beside it, a badge
counts the open findings in the selected project, such as *3 open*, and shows *9+* past nine. It is red when one of
them is critical. It counts nothing that is closed, muted, or part of another finding's case, and it shows nothing
at zero.

The list reads newest first, but anything still wrong or still being worked comes before anything finished:
open findings, then acknowledged ones, then closed findings whose case is still being worked, then the rest. Within
each group, critical comes before warning.

**Each row shows:**

- the finding's title, a sentence such as a service being slower than normal. Click it to open the finding;
- the case, in one sentence, when someone has started one: who took it, or that nobody is assigned;
- the severity in a word (*Critical* or *Warning*) and the service, or *This project*. *Part of a case* links to
  the case it joined;
- small chips for how far it has gone: *Case* or *Resolved*, *Issue #12*, and the furthest of the suggested fix
  and its pull request (*Fix ready*, *Draft PR open*, *PR merged*). A chip in the brand colour is waiting on a
  person;
- a small trend line and how long ago it started, or *Muted* or *Snoozed* when its service is quietened.

A closed row is one quiet line saying how it closed, in plain words: *Recovered*, *Closed as a false alarm*,
*Accepted as the new normal*, *Service stopped sending*, or *Closed: too quiet to judge for 6 hours*. It never
says *Resolved*, because a service that went quiet was not fixed.

**Show** filters the list: **All**, **Active cases**, **Assigned to me** or **Resolved cases**. The three case
filters read every project you can see, so the project selector does not apply to them. On **Active cases** and
**Assigned to me**, members, admins and owners can **Resolve** a case from its row.

**Above the list**, one line says what detection is doing, for example *Learning your services' normal. Judging
starts on …*, or *Detection has not run since …* in red. When nothing is open, the list shows what the project
reported instead, and a link to **See a sample explanation**, a labelled example of a finding's page. If the list
cannot be loaded, it says so: *This is not the same as nothing being wrong.*

Findings that opened while their service was muted stay out of the list. **Muted (N)** under it opens them.

### Get started

A new organization sees a **Get started** box above the list, with a count such as *2 of 6 done*. Each step is
ticked from what is already set up, so nothing is asked twice:

1. **Send telemetry**: a service reports to this project.
2. **Alerts reach you**: a rule sends somewhere you will see it ([Alert channels](alerts/channels.md)).
3. **Verify your email**: alerts go only to a verified address. **Send a new link** resends it.
4. **Report deploys**: so a finding can name the deploy before it ([Releases and deploys](deploys.md)).
5. **Connect GitHub**: turn a finding into an issue, and later a pull request
   ([GitHub issues for cases](trackers/github.md)).
6. **Set up AI (optional)**: plainer words, chat and suggested fixes, with your own AI account ([Connecting your AI provider](ai.md)).

You see only the steps your role can do: steps 4 to 6 are an owner's or an admin's, so a member sees three. The box
goes away when every step you can see is done. **Hide this** hides it in this browser only.

## A finding's page, top to bottom

The back link returns to the list you came from, by name. With chat on, **Ask about this finding** opens
[chat](chat.md) about it.

### The header and the chain

The severity, the title, and one line under it about the cause (see [below](#what-a-finding-does-not-do-yet)).
Then the service, which links to its page, and **Evidence ↓**.

Under the header, a strip of five steps shows where the work stands, from the finding to a pull request:

| Step | What it can say |
|---|---|
| **Finding** | *Open* or *Closed*, with *Critical* or *Warning* |
| **Case** | *Not started* (*Take it to start*), *Being investigated* (who is on it, or *Nobody assigned*), *Resolved* |
| **GitHub issue** | *None*, *Being created*, or the issue's number and whether it is open or closed |
| **Suggested fix** | *Not offered*, *Not asked*, *Being written*, *Files ready to confirm*, *Ready to read*, *Read*, *Draft opened*, *Refused by the checks*, *Could not finish*, *Out of date* |
| **Pull request** | *Not opened*, *Draft open*, *Merged*, *Closed without merging* |

The step that is next is highlighted, and each step links to its own part of the page. A step passed over stays
dimmed. Once the case is resolved, nothing is marked next.

### The case

A case is the work on a finding. Its sentence states two things: whether the problem is still measured (*Open
since 14:02*, *Recovered at 15:10*) and who is working on it (*Nobody has taken this in Nexovue*, *You took this at
14:05*).

The buttons depend on where the case is. Owners, admins and members get them; viewers see the case and change
nothing.

- **Take this** starts the case and makes it yours. On someone else's case it reads **Take over from** *name*.
- **Create an issue** writes one GitHub issue for the case, after you read exactly what it will say. Its status then
  follows the case, and the case follows it ([GitHub issues for cases](trackers/github.md)).
- **Resolve** says the work is done. It asks first if the problem is still measured, or if a GitHub issue is
  linked: then you choose **Resolve and close the issue** or **Resolve here, leave the issue open**.
- **Reopen** brings a resolved case back. **Reopen that case** reopens the service's earlier case, when it ended by
  itself rather than by someone's decision.

**More actions** opens two groups:

- **The case**: **Reassign** to someone else, who is emailed when email is set up, and **Attach an issue** that
  already exists. An attached issue is shown, but never changes the case.
- **The signal**: what you can do to the finding itself and its service. See
  [False alarms, new normals, muting and snoozing](#false-alarms-new-normals-muting-and-snoozing).

**Taking a case does not tell PagerDuty.** If the project has a PagerDuty channel, the page says so after you take
or resolve: acknowledge the page there too, and a live page stays until the signal recovers.

**A case can end by itself**: after 90 days with no activity, or 3 days after the service recovers if nobody added
anything. The page warns before it happens; a note keeps it going. A later finding on the same service can join a
case that is still active; its page then leads with *Part of a case that started at …*.

### What lines up with this: the facts

This is the evidence. It starts with **Release before this**: the release of this service just before the finding,
worded as order (it came first), never as cause, with **Compare the versions** or **Open this release**. Under it,
**Brief for your coding tool** is a text you can copy into your own coding tool. It works with AI off and sends
nothing anywhere.

Then the numbered facts: a slower call to another service, a new error, a failed check, a deploy. Each fact says what
it rests on:

| Label | Means |
|---|---|
| *Signed deploy record* | a deploy notification your pipeline signed ([Releases and deploys](deploys.md)) |
| *Version seen in telemetry* | a version your telemetry reported |
| *Counted from telemetry* | numbers Nexovue counted from your spans, logs or metrics |
| *Read from telemetry text* | read from text such as an error message |
| *Nexovue's own check* | a synthetic check Nexovue ran |

The first five show; **Show all N facts** shows the rest. Each fact links to where you can see it for yourself, and
**Look next** lists the screens worth opening, already set to the finding's time. A missing fact you can fix is named,
for example **Send deploy notifications**.

Owners, admins and members can **Read the facts again**, and answer **Was this useful?**. With AI wording on, *In
plainer words* puts the same facts into sentences, each citing its fact by number ([Connecting your AI provider](ai.md)).

Below the facts: **What moved** (each signal against its normal), **Readings** (charts with the normal band, kept
for 35 days; after that the stored values still read), **Services affected** for a project finding, and **Linked
alerts** from your alert rules. A linked alert is a rule's own record and cannot become a case.

### The suggested fix and the pull request

**Suggested fix** appears only where one is possible: self-hosted, AI on, and the service mapped to a GitHub.com
repository whose code an owner agreed to send. Where it is not possible, the step reads *Not offered*.

1. **Ask for a suggested fix.** Nexovue lists the files it would send, from the error's stack, or you name up to 5.
2. **Send these files** after reading the list. Nothing goes to your AI provider before this click.
3. Read the change. Nexovue checks it against its rules but does not compile or run it: *Provided as is, without
   warranty: you review and you merge.*
4. **Prepare patch** to download it, or **Open draft pull request**. A pull request is always a draft, opened on its
   own branch, and only after a person confirms. The page then follows it: open, merged, or closed.

Viewers do not see the code. The full rules, what is sent and what is kept are in
[Suggested fixes from AI](ai-suggested-fixes.md).

### History and notes

**History and notes** is the record of every opening, closing, act and note, with **Copy as text**. Owners, admins
and members can **Add a note**; a note on a finding with no case starts one, with nobody assigned. Notes are
*Visible to everyone in your organization. Do not paste secrets.* With chat on, notes can be sent to your AI
provider. On a self-hosted install, a resolved case's note can be kept with **Save as runbook**.

You can always delete your own note; an admin or owner can delete anyone's. The timeline keeps that a note was
deleted.

Under it, **Dashboards showing this service**, and, for a finding closed as a false alarm, **Why it was a false
alarm** with the reason given.

## False alarms, new normals, muting and snoozing

Under **More actions → The signal**:

| Action | Who | What it does |
|---|---|---|
| **False alarm** | members and above | Closes it now, and channels told about it hear that it closed. The same signals cannot open a finding again until they read normal for 10 minutes. You may say why |
| **This is the new normal** | admins and owners | Shows the service's new normal in numbers first, then closes the finding. That level opens nothing from now on |
| **Snooze this service** | members and above | 30 minutes to 4 hours. Nothing is sent about it, and reliability target messages are held too. Members can snooze a service for 4 hours in any 24 |
| **Mute this service** | admins and owners | 1 hour to 30 days. No finding about it is sent, then or afterwards. Its findings are still recorded, under **Muted**. Reliability target alerts continue |

**End snooze** and **Unmute** end them early. A false alarm marked by a member keeps its minutes out of the normal;
only an admin's mark returns them. A false alarm on a case with a GitHub issue closes the issue too.

## What a finding does not do yet

- **It does not name a likely cause.** Nexovue's cause rules are held until their accuracy is measured. The line
  under the title reads *The facts that line up with this are below*, or *Not enough evidence to name a likely
  cause* when no rule fired. The facts are all there; deciding is yours.
- **No AI wording and no general suggestion.** Both wait for the same measurement, so with AI on you still see the
  facts, not *In plainer words*.
- **No draft pull request.** A draft needs this service's own signed deploy as its likely cause, so the page says:
  *A draft needs this service's own signed deploy as its likely cause. Download the patch instead.* The patch works.
- **On the hosted service:** no suggested fixes and no GitHub connection. Findings, facts and cases work.
- **GitHub only.** Cases connect to GitHub issues and nothing else.
