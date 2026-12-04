---
navOrder: 10
---

# KernDX - Strategic Overview

A self-assessment of the KernDX Salesforce framework, its design philosophy, and how it compares to alternatives in the Salesforce framework ecosystem, authored by the KernDX team. Where another framework covers an area more thoroughly than KernDX, this guide names that framework and explains the trade-off.

- **What it is:** KernDX is a Salesforce managed-package framework, a single installable package that gives your org ready-made, tested building blocks for the work almost every serious org needs: trigger handling, database queries and writes, web-service integrations, background jobs, validation, logging, data masking, and security checks.
- **Why it exists:** most teams build these themselves over three to five years; KernDX ships them up front so you skip the rebuild.
- **Who should read this:** executives sizing up the framework, architects and tech leads choosing one, developers who will use it day to day, delivery managers weighing cost and risk, and independent software vendors (ISVs, companies that build and sell managed packages).
- **When to use it:** when you want consistent, tested handling of one of these areas or all of them, adopted one feature at a time, and you want to know honestly where another library has something KernDX does not.
- **Where to start:** read this overview, then follow the reading path for your role in the [Who should read what](#who-should-read-what) table at the end.

KernDX is one architectural approach in a maturing Salesforce framework ecosystem. It is a managed-package alternative built for enterprise delivery, managed-package development, and integration-heavy environments. It is not intended to replace every other Apex library in every case. This guide compares KernDX against the alternative Salesforce frameworks the team has surveyed, and it acknowledges that different team constraints lead to different best choices.

---

**How this guide set is organised.** The full picture is split into focused documents so you can read just the part that matters to you, or read them in order for the whole story.

| Document                                                                                    | What's Inside                                                                                                                                                                              |
|---------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Overview** (this document)                                                                | Executive tear sheet, key findings, recommendations, navigation                                                                                                                            |
| **[Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md)** | Design principles, capabilities, Well-Architected alignment, open-source readiness                                                                                                         |
| **[Adoption](Strategic%20Guide%20-%20Adoption.md)**                                         | Enterprise delivery, total cost of ownership (TCO) model, AI tooling alignment, decision matrices, coexistence patterns, brownfield roll-out roadmap                                                                 |
| **[Choosing a Framework](Strategic%20Guide%20-%20Choosing%20a%20Framework.md)**             | Capability-by-capability comparison against the established Apex frameworks (`fflib`, `taf`, `nebula-logger`, …), pick-by-capability guidance, head-to-head trade-offs, organisational fit |
| **[Operations](Strategic%20Guide%20-%20Operations.md)**                                     | Packaging, distribution, exit strategy, post-handover support tiers, performance and governor limits                                                                                       |
| **[Risks](Strategic%20Guide%20-%20Risks.md)**                                               | Risks and mitigations, "when not to use KernDX", adoption gates, hard questions architecture review boards will ask                                                                        |
| **[Personas](Strategic%20Guide%20-%20Personas.md)**                                         | Stakeholder-specific decision views (CTO, architect, developer, PM, ISV)                                                                                                                   |
| **[Glossary](Strategic%20Guide%20-%20Glossary.md)**                                         | Term definitions used in this guide                                                                                                                                                        |
| **[Metrics](Strategic%20Guide%20-%20Metrics.md)**                                           | Framework-internal metrics: class counts, test coverage, metadata totals                                                                                                                  |

---

## What makes KernDX different

Three standards are built in and turned on by default. Each can be switched off for a single call. A bypass made through the framework's builders, triggers or validation rules is recorded, so a later audit has its answer.

**1. Test coverage can't slip.** Code is only released once every Apex class is 100% covered by tests and every Lightning (LWC) component hits 95% of its statements and 95% of its
branches. The check runs automatically on every release build (the `scripts/evaluate-coverage.js` gate). *What this means for your team:* coverage gaps can't reach production through
neglect or a rushed merge. More detail in [Risks](Strategic%20Guide%20-%20Risks.md).

**2. Permission checks are on automatically, on reads and writes.** Every query through `QRY_Builder` and every write through `DML_Builder` runs in `USER_MODE` by default. That
means the current user's own field-level security (which fields they can see and edit) and object permissions (which records they can create, read, update, and delete) are enforced
for both reading AND writing, not just reading. *What this means for your team:* if a profile hides a field, the framework honours that automatically, with no per-class developer effort.
The design reasoning is in [Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md).

**3. Safety-check bypasses are recorded.** When code turns off one of these default-on checks through the query or save builders, a trigger bypass or a validation-rule bypass, the framework writes an audit entry (through
`TRG_Base` and the framework's bypass audit) noting what was bypassed and why. The three lower-level save methods your code can call directly (`DML_Transaction.setAccessLevel(AccessLevel.SYSTEM_MODE)`, `DML_Transaction.commitWork(false)`, and `PROC_ExecuteDML` built with `AccessLevel.SYSTEM_MODE`) write an entry too.

*What this means for your team:* a security-review board can answer "who bypassed a check, where, when, and why?" from the audit log instead of hunting through the codebase. One query lists each distinct bypass with its user and first reason, and a daily summary counts repeats ([how to read it](Security%20-%20Guide.md#how-do-i-see-who-turned-a-check-off)). Bypass entries are saved at every log level while logging is on, so logging only errors in production does not lose them. More on how bypasses are recorded in [Risks](Strategic%20Guide%20-%20Risks.md).

---

## One-page executive tear sheet

**What is KernDX**

| Field | Value |
|---|---|
| **Type** | An enterprise Salesforce managed-package framework |
| **Namespace** | Configurable |
| **API version** | 68.0 |
| **Build status** | An established release line, with every build validated before it is promoted; testing-hardened against 100% per-file Apex coverage, 95% LWC, and an extensive set of end-to-end tests run in a separate org with the package installed the way you would install it ([current build](Strategic%20Guide%20-%20Metrics.md#activity-snapshot)) |
| **Licensing fees** | Zero |
| **Licence** | Open source under the Apache License 2.0 |

- Every build validated before it is promoted; releases tracked in the Metrics doc (linked below)
- Single contributor when the Metrics figures were last taken
- 100% per-file Apex coverage + 95% LWC statements + 95% LWC branches, enforced by `scripts/evaluate-coverage.js` at every release build
- For current class counts, LWC bundle counts, commits and package versions, see the Metrics doc (linked below)

**Capability areas KernDX covers broadly**

Production-ready, end-to-end implementations across all of these areas:

- Trigger Framework
- Query Builder
- DML
- Web Services — Inbound
- Web Services — Outbound
- Resilience
- Security
- Data Masking
- LWC
- Async Patterns
- Utilities
- Health & Self-Diag.
- CI / Tooling

**Where to mix KernDX with other libraries**

| Area | Guidance |
|---|---|
| Logging & Diagnostics | KernDX ships a `LOG_Engine` for capture + audit and the Log Console for browsing past entries (recurring problems grouped, a per-operation drilldown); pair with nebula-logger when you need a choice of how each log is saved, all seven log levels, a retention date per log entry or per scenario, or Big Object archiving. |
| Testing (mock library) | KernDX mocks the query and HTTP layers rather than shipping a mock class family: `TST_Mock` registers in-memory records that framework queries and selectors return instead of running SOQL (WHERE conditions evaluated in memory where a context class is available, plus in-memory ORDER BY and LIMIT), `API_MockFactory` stubs HTTP callouts with call verification and fault simulation, and `TST_InvokeFlowMock` cans Flow responses. There is no DML stubbing: DML-free tests come from intercepting the query layer and building records without insertion. Pair with fflib-mocks when you specifically need Mockito-style behaviour-verification mocking. |
| Domain Patterns | KernDX ships the domain layer through trigger actions, but no service layer or application factory; pair with fflib + at4dx if you need that pattern. |

**When to adopt KernDX**

"Adopt KernDX for one or all of Trigger, Query, DML, Inbound REST, Resilience, Security, Data Masking, LWC, Async, Utilities, Health, Outbound, and CI tooling, in a single managed package you take up one feature at a time. Mix in nebula-logger where you need a choice of how each log is saved, all seven log levels, a retention date per log entry or per scenario, or Big Object archiving; fflib-mocks for behaviour-verification mocking; or fflib + at4dx for the Service / Application factory pattern."

---

## Table of Contents

<details>
<summary>Expand full contents across all documents</summary>

### [Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md)

- [Philosophy & Design Principles](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md#philosophy--design-principles)
- [Capabilities at a Glance](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md#capabilities-at-a-glance)
- [Salesforce Well-Architected Alignment](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md#salesforce-well-architected-alignment)
- [Open-Source Readiness](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md#open-source-readiness)

### [Adoption](Strategic%20Guide%20-%20Adoption.md)

- [Enterprise Delivery](Strategic%20Guide%20-%20Adoption.md#enterprise-delivery)
- [AI & Modern Platform](Strategic%20Guide%20-%20Adoption.md#ai--modern-platform)
- [Decision Matrix & Coexistence](Strategic%20Guide%20-%20Adoption.md#decision-matrix--coexistence)
- [Adoption Roadmap](Strategic%20Guide%20-%20Adoption.md#adoption-roadmap)
- [Conclusion](Strategic%20Guide%20-%20Adoption.md#conclusion)

### [Operations](Strategic%20Guide%20-%20Operations.md)

- [Packaging, Distribution & Exit Strategy](Strategic%20Guide%20-%20Operations.md#packaging-distribution--exit-strategy)
- [Post-Handover Support Model](Strategic%20Guide%20-%20Operations.md#post-handover-support-model)
- [Performance & Governor Limits](Strategic%20Guide%20-%20Operations.md#performance--governor-limits)

### [Risks](Strategic%20Guide%20-%20Risks.md)

- [When NOT to Use KernDX](Strategic%20Guide%20-%20Risks.md#when-not-to-use-kerndx)
- [When a Modular Stack Fits as Well](Strategic%20Guide%20-%20Risks.md#when-a-modular-stack-fits-as-well)
- [Risks, Mitigations & Trade-offs](Strategic%20Guide%20-%20Risks.md#risks-mitigations--trade-offs)

### [Glossary](Strategic%20Guide%20-%20Glossary.md)

### [Personas](Strategic%20Guide%20-%20Personas.md)

### [Metrics](Strategic%20Guide%20-%20Metrics.md)

</details>

---

### What KernDX is and how it compares

**What KernDX is built on.** KernDX follows five design principles (the full design narrative is in the [Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md) doc):

1. **Every feature earns its place.** It ships because it delivers real value today, not because it's clever to have.
2. **Learn one part, you've learned the rest.** Every major part of the framework works the same way: you configure it with a few short chained method calls and finish with one
   call that runs it and returns the result. `TST_Builder`, `QRY_Builder`, `DML_Builder`, `LOG_Builder`, `UTIL_HttpClient`, and the rest all follow that same shape, so learning one
   teaches you the others.
3. **It solves what almost everyone needs.** The work 95%+ of teams will actually do, not the long tail of rare cases.
4. **The parts work together out of the box.** Calls flow through one shared context, so `TRG_Base`, `SEL_Base`, `DML_Builder`, and `LOG_Builder` cooperate without you writing any
   glue code to connect them.
5. **It skips the slow tech-debt build-up.** It's the foundation a well-resourced enterprise team would build up front, given the budget to do it once instead of accreting it over
   years.

> **The headline finding.** KernDX covers most of the framework areas a Salesforce org needs, broadly, meaning it ships a complete, end-to-end implementation you don't have to assemble from separate libraries. That holds for Trigger Framework, Query Builder, DML, Web Services — Inbound, Resilience, Security, Data Masking, LWC, Async Patterns, Health & Self-Diagnostics, and CI / Tooling. On Web Services — Outbound and on Utilities, KernDX ships the broadest implementation of the comparable Apex libraries we surveyed.

Three areas are different. In each, another library has pieces KernDX does not, so you may want to run it alongside KernDX (on Logging, the two are still equal overall):

- **Logging & Diagnostics:** [`nebula-logger`](https://github.com/jongpie/NebulaLogger) and KernDX are equal overall on logging. It has four things KernDX does not: a choice of how each log is saved, all seven log levels, a retention date per log entry or per scenario, and Big Object archiving. KernDX goes deeper on browsing past logs (the Log Console). Run it alongside KernDX when you rely on one of those four.
- **Testing:** KernDX ships broad stubbing, but [`fflib-mocks`](https://github.com/apex-enterprise-patterns/fflib-apex-mocks) covers Mockito-style behaviour verification (checking
  *how* code was called, not just its result), which KernDX has no equivalent for.
- **Domain Patterns:** [`fflib`](https://github.com/apex-enterprise-patterns/fflib-apex-common) ships the Application factory and [`at4dx`](https://github.com/apex-enterprise-patterns/at4dx)
  adds cross-package injection; KernDX ships the domain layer through trigger actions, but no service layer or application factory.

On the outbound mock-library piece specifically, KernDX matches [`apex-fluently-httpmock`](https://github.com/beyond-the-cloud-dev/http-mock-lib), a single-purpose HTTP-mock library, and goes no further on that one piece. On Utilities, `apex-libra` and `nebula-triggers` ship functional, lambda-style helpers for working through collections, which KernDX does not.

Beyond those comparisons, every core capability KernDX claims is shipped, documented, and usable from day one, not stubbed out or aspirational.

**Capability and adoption activity are reported separately, and on purpose.** This guide keeps two questions apart:

- *what does each framework do* (its capability coverage);
- *how active is each framework* (its commits, contributors, tagged releases, days since last release, and outside citations).

The activity track is reported on its own and never decides which framework covers more. KernDX's current contributor, commit, tag, and package-version counts live in the [Metrics](Strategic%20Guide%20-%20Metrics.md) doc, which is the authoritative source.

Some frameworks have a longer track record than KernDX, including [`rflib`](https://github.com/j-fischer/rflib), [`apex-fluently-soql`](https://github.com/beyond-the-cloud-dev/soql-lib) and [`apex-fluently-dml`](https://github.com/beyond-the-cloud-dev/dml-lib), yet cover fewer capabilities. So choosing KernDX is a different decision from choosing `rflib` or `fflib`: weigh capability coverage and track record independently, because they don't move together.

**KernDX is an accelerator you can own, not a product you rent.** There are no licensing fees, and KernDX is open source under the Apache License 2.0, a permissive licence that lets you use the code for anything.

You have three documented ways to walk away from the managed package without losing the framework: keep using the managed package, deploy it as source from the public repository, or repackage it under your own namespace using the tooling KernDX ships. KernDX is one of the few Apex frameworks that documents that repackage-under-your-own-namespace path as a first-class exit; the full analysis is in [Packaging, Distribution & Exit Strategy](Strategic%20Guide%20-%20Operations.md#packaging-distribution--exit-strategy).

**How to read this document.** If a comparison looks wrong or out of date relative to a linked library's current state, please open an issue in this repository.

#### What is KernDX?

KernDX is a Salesforce managed-package framework. It gives you ready-made, integrated handling for trigger logic, data access, database writes (DML), web-service integrations,
background processing, validation, logging, hiding sensitive field values at runtime (data masking), and a set of utilities. You can adopt it on any existing or brand-new org,
either all at once or one piece at a time.

**Key facts:**

| Field                     | Value                                                                                                                                                                                                                                                                                                      |
|---------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Package Type**          | Managed Package (2GP: second-generation managed package)                                                                                                                                                                                                                                                                                  |
| **API Version**           | 68.0 (`sourceApiVersion` per `sfdx-project.json`)                                                                                                                                                                                                                                                          |
| **Licence**               | Apache License 2.0: open source, approved by the Open Source Initiative (OSI), with a patent grant                                                                                                                                                                                                       |
| **Status**                | An established release line, with every build validated before it is promoted; testing-hardened (100% per-file Apex coverage gate + 95% LWC + end-to-end tests in a separate org with the package installed the way you would install it); publicly released under the Apache License 2.0 and promoted for production install, in active use at one known external client engagement when the Metrics figures were last taken, with no named external production deployments yet and public adoption still early |
| **Coverage gate**         | 100% Apex per-file + 95% LWC statements + 95% LWC branches enforced by `scripts/evaluate-coverage.js` at every release build                                                                                                                                                                               |
| **Latest packaged build** | See [Metrics: Activity Snapshot](Strategic%20Guide%20-%20Metrics.md#activity-snapshot) for the current build identifier                                                                                                                                                                                   |

For current Apex class counts, LWC bundle counts, commit and package-version counts, and the full set of framework-internal metrics (Apex method counts, Flow invocables, selectors,
counts of the methods you can call, documentation page counts), see the [Metrics](Strategic%20Guide%20-%20Metrics.md) doc, which is the authoritative source. Other guides link here rather than
carrying their own snapshot counts.

KernDX is open source under the Apache License 2.0, and the source is on the public project repository. You can keep using the managed package,
deploy it as source from the public repository, or repackage it under your own namespace using the repackaging tooling and `Unmanaged.zip` artifact KernDX ships: three documented
exit paths, not just source-on-GitHub. Consulting engagements include direct source delivery and handover support.

#### Key findings

The findings below summarise how KernDX compares against the alternative Salesforce frameworks this guide surveyed. Where another library covers an area more thoroughly, that library
is named together with the specific feature that makes the difference.

**1. KernDX ships a complete, ready-to-use implementation of every core Salesforce capability.** Each core capability a Salesforce org needs is shipped, documented, and usable from
day one, not stubbed out or aspirational. This is broader coverage than the other Apex frameworks the team surveyed:

- Counting every essential capability shipped at any level, [ApexKit](https://github.com/codefriar/ApexKit) comes closest with 17 of 22, then `rflib` and [`apex-libra`](https://github.com/pkozuchowski/Apex-Opensource-Library) with 15 each.
- Counting only implementations shipped in a real, usable way (a score of 3 or 4), `rflib` and `apex-libra` come closest with 6 each.

Three of these capabilities are uncommon among the libraries surveyed:

- inbound REST routing that keeps the routing layer separate from the implementation (a `REST_*` / `API_*` two-class pattern);
- the LWC component framework with its 5 modules, which you switch on by name;
- converting data between LWC and Apex as small purpose-built classes (LWC ↔ Apex DTO marshalling; a DTO, Data Transfer Object, is a small class holding exactly the
  fields you want to move, that converts itself to and from JSON).

**2. KernDX covers most framework areas broadly,** meaning a complete, end-to-end implementation you don't assemble from separate libraries. For each area below, the *decisive
features* are what make the difference in the comparison:

- **Trigger Framework.** Decisive features: each trigger bypass made in code writes an audit log you can monitor; bypass works at four levels (per-object, per-action, per-flow, framework-wide) (the metadata switch is recorded by Setup Audit Trail, not by the bypass audit). Data masking still runs when code or a flow bypasses a trigger.
- **Query Builder.** Decisive features: extensive query API; no SOQL string concatenation needed; field-level security and object permissions (FLS/CRUD) enforced by default,
  with a per-query bypass that's audited.
- **DML.** Decisive features: a multi-step save runs as one all-or-nothing transaction; all five DML operations supported; FLS/CRUD enforced on writes by default, with a
  per-write bypass that's audited.
- **Web Services — Inbound.** KernDX is one of the few Apex frameworks surveyed that ships inbound REST routing. Decisive features: REST routing kept separate from business
  logic; a central dispatcher; uniform error responses. When a request fails, its path, method and body are kept on an API issue, and you can replay it from there through the
  same handler: Retry on the issue, or Retry Selected on the API Issues list for many at once.
- **Resilience.** Decisive features: feature flags via custom metadata or per-user/per-profile settings; read those flags from Apex, Flow, and LWC; an extensible strategy
  design you can plug into.
- **Security.** Decisive features: reads enforce field-level security by default; a master off-switch and per-method opt-out; bypasses are audit-logged.
- **Data Masking.** Decisive features: masks values by regex, by Luhn check (which detects payment-card numbers), by literal string, and by JSON key; four masking modes; three
  failure actions; 18 built-in masking rules; and a Data Masking Advisor console that scans which fields are covered and exports an inventory of regulated fields.
- **LWC.** Decisive features: five built-in LWC component modules you turn on as needed; clear error messages when a module isn't enabled; invalid modules are rejected at
  registration.
- **Async Patterns.** Decisive features: several background steps run as one chain, carrying state from one background transaction to the next, with automatic recovery when a
  background transaction crashes or a step cannot be queued, error and completion handlers, and an emergency off-switch.
    - **On from the moment you use it.** Three protections: each run carries its own key, so a superseded or duplicate copy of a job cannot write over the live run; every chain
      that ends, however it ends, writes a final log entry; and a failed run records why it failed.
    - **Opt-in.** Give a chain a deduplication key (one builder call in code) and a duplicate start of a run already in flight is refused. A step can also opt into a bounded
      number of retries with a widening delay.
    - **Recovery job (one deliberate setup step).** A scheduled recovery job checks whether a chain's work is genuinely still running and recovers the ones it can prove died. It
      runs the stalled step again only when that is safe, and otherwise ends the chain as failed so nothing is done twice. Anything it cannot prove dead is left untouched and
      flagged for a human instead.
    - **Setting up the recovery job.** An admin schedules that job once, and the self-diagnostic offers a one-click way to do it. A restarted run picks up under the framework's
      default settings rather than the ones its original builder set.
    - **Stop action (one deliberate setup step).** A screen action in the Chain Monitor stops a running chain at its next step boundary. It sits behind a permission set that ships
      assigned to nobody, whose holder also needs administrator access to read chain data.
- **Utilities.** Decisive features: 39 utility helpers; null-safe by default; masking helpers that combine with the Data Masking engine.
- **Health & Self-Diagnostics.** KernDX is one of the few Apex frameworks surveyed that ships a health-check capability. `revenant` ships one too (the System Doctor panel of its
  workflow dashboard), and the two are level on this piece. Decisive features: a self-check of twelve things, with results you can act on.
- **CI / Tooling.** Decisive features: [PMD scanner rules](Strategic%20Guide%20-%20Metrics.md#code-quality--scanning) + an ESLint plugin + Node scanners; a coverage gate enforcing 100% Apex per-file and 95% LWC statements /
  95% LWC branches; the `kerndx-pipeline` distribution drops 10 GitHub Actions workflow templates into your repo (including `sfca-quality-gate`, which runs `sf code-analyzer run`
  against `force-app/**`, and a secret-scanning gate that blocks committed credentials) plus 2 branch-rule templates + 6 CI-tool adapters, all via `kerndx init`.
- **Web Services — Outbound.** KernDX ships the broadest implementation of this area among the Apex libraries surveyed. On the mock-library piece, KernDX matches
  `apex-fluently-httpmock`, a single-purpose HTTP-mock library, and `revenant` covers one outbound piece KernDX does not (a transactional outbox) and is level with KernDX on
  two more (both described below). Decisive
  features: the broadest set of outbound features of the Apex libraries surveyed, plus a built-in mock library that matches the dedicated specialty tool.

**3. Where another library goes deeper, or ties KernDX on one piece, and why that distinction matters.** "Covers a whole area more broadly" and "matches KernDX on a single piece of
one area" are two different things, and this guide keeps them apart so each competitor gets the credit it's actually due. The table below summarises the three areas where a
specialist goes deeper; the tie on one feature that sits inside an otherwise broadly-covered area is detailed beneath it.

<details>
<summary>Full table: where a specialist goes deeper, and where one ties KernDX (4 rows, each saying whether it is about the whole area or one feature)</summary>

| Area | What KernDX ships | Where a specialist goes deeper | Across the whole area, or on one feature? |
|---|---|---|---|
| **Logging & Diagnostics** | One delivery path via `LogEntryEvent__e`, 4 log levels, and the Log Console for browsing past entries (recurring problems grouped, a per-operation drilldown) | `nebula-logger`: several ways to record a log (event bus + queueable + REST + synchronous), seven log levels, a retention date per log entry or per scenario with a purge, and Big Object archiving. Run it alongside KernDX; the two coexist. | Whole area: equal overall with KernDX. `nebula-logger` has the four pieces in the previous column that KernDX does not: a choice of how each log is saved, all seven log levels, a retention date per log entry or per scenario, and Big Object archiving. KernDX goes deeper on browsing past logs (the Log Console). |
| **Domain Patterns** | KernDX ships the domain layer through trigger actions, but no service layer or application factory | `fflib` (Application factory): `fflib_Application` with its UnitOfWorkFactory / ServiceFactory / SelectorFactory / DomainFactory inner classes. `at4dx`: cross-package field and process injection. Adopt `fflib` (plus `at4dx`) alongside KernDX. | Whole area: `fflib` + `at4dx` ship a broader implementation than KernDX. |
| **Testing — Mockito-style mocking** | `TST_Mock`: DML-free query interception, a structurally different thing; no Mockito-style equivalent | `fflib-mocks`: 98 argument-matcher factories in `fflib_Match`, and verification modes `times/atLeast/atMost/between/never` via `fflib_VerificationMode`. Add it alongside KernDX `TST_Builder`. | One feature inside Testing. KernDX covers the other four Testing pieces we compared (test-data builders, tests without saved records, async test helpers, assertions on framework records). |
| **Outbound — HTTP-callout mock library** | `API_MockFactory`, plus broader Outbound features than the standalone library | `apex-fluently-httpmock`: 4 ways to resolve a mock (exact match + closest-prefix + a sequential queue + a StaticResource body source), and coverage of 7 HTTP verbs. KernDX matches this. | One feature inside Outbound (an area KernDX otherwise covers broadly). KernDX ties; it does not fall behind. |

</details>

What the four rows say:

- **Logging.** `nebula-logger` and KernDX are equal overall on logging: `nebula-logger` has a choice of how each log is saved, all seven log levels, a retention date per log entry or per scenario, and Big Object archiving, while KernDX goes deeper on browsing past logs (the Log Console).
- **Domain Patterns.** Another library ships a broader implementation than KernDX.
- **Testing and Outbound.** The libraries in these two rows are single-purpose libraries, each working on one piece. Inside Testing, KernDX covers the other four pieces we compared (test-data builders, tests without saved records, async test helpers, assertions on framework records); Outbound is an area KernDX otherwise covers broadly.
- **Who wins each piece.** On the Testing piece, `fflib-mocks` goes further: KernDX has no Mockito-style equivalent. On the Outbound piece, `apex-fluently-httpmock` ties: KernDX matches it and ships broader Outbound features than the standalone library.

**4. Where the picture is more nuanced: single pieces inside areas KernDX covers broadly.**

- **[TAF](https://github.com/mitchspano/trigger-actions-framework)** (a Trigger Framework specialist) ties KernDX on two Trigger pieces (running a Flow as a trigger
  action, and switching individual trigger actions on or off by custom permission), on two Domain Patterns pieces, and on a typed exception hierarchy (Utilities). TAF has one piece KernDX lacks: its Flow trigger actions can take a typed collection input, where KernDX runs Flow actions one record at a time because of a platform limit. That is not a reason to choose TAF: KernDX covers everything else it does.
    - The decisive KernDX difference: KernDX records it when a call opts out, with the user and the reason, while
      `taf` records nothing when a bypass runs; the only trace is the call in your source code.
- **RFLIB** (multi-area) ties KernDX on two Trigger pieces, recursion control and the order trigger handlers run in, and on six pieces elsewhere: aggregate queries,
  Knowledge data-category filtering, browsing past logs, the live log monitor, purging old logs on a retention schedule, and timeout handling.
    - There are no pieces where it goes further on its own, but inside its log viewer it does two things the Log Console does not: it reads archived entries back from a Big Object and exports results
      to CSV.
    - KernDX goes further on switching individual trigger actions on and off, and on safe mode (answering callouts from configured mocks instead of the real system).
      KernDX covers the rest of the Trigger features broadly.
- **`apex-libra`** (multi-area) goes further on two pieces KernDX does not ship at all: a basic stub helper for tests (it sets the answer each method returns, but cannot check afterwards how your code was called; `fflib-mocks` goes further there) and
  functional, lambda-style helpers for working through collections. It ties KernDX on four pieces: purging old logs on a retention schedule, timeout handling, collection
  helpers, and hooks that inject extra domain processes or selector fields. On every other piece it ships, the trigger bypass included, KernDX goes further. The Trigger Framework area as a whole is
  KernDX-covered, not `apex-libra`-covered.
    - The decisive KernDX differences: KernDX enforces FLS/CRUD on writes by default where `apex-libra` enforces none, and KernDX audit-logs
      bypasses where `apex-libra` keeps no record of them.
- **`apex-fluently-soql`** (a Query Builder specialist) ties KernDX on 3 Query Builder pieces and 1 Domain Patterns piece. It has a few pieces KernDX lacks, such as condition logic written as text (`'1 OR (2 AND 3)'`) and `ignoreWhen()` to skip a filter. They are not a reason to choose it: KernDX covers everything else it does.
  The decisive KernDX difference: KernDX records it when a call opts out, with the user and the reason, while `apex-fluently-soql` records nothing when a bypass runs; the only
  trace is the call in your source code.
- **[`revenant`](https://github.com/madmax983/revenant)** (a durable-workflow specialist) goes further on one Web Services — Outbound piece: a transactional outbox, a queue that
  only releases the work once the caller's own transaction has committed, so a rolled-back transaction leaves nothing queued and nothing sent. KernDX has no equivalent.
    - **What limits that credit.** The queue holds `revenant` workflow steps rather than outbound requests, so a callout inherits the guarantee only if it runs inside a step, and `revenant`
      ships no HTTP client at all.
    - **The other seven outbound pieces.** KernDX leads outright on four (the HTTP client, retry with backoff, the circuit breaker, and safe mode, which answers callouts from configured mocks instead of the real system and can be switched on for one service at a time with no code) and is level on three: the HTTP-callout mock library (with `apex-fluently-httpmock`), and
      idempotency keys and a dead-letter queue (with `revenant`, which provides both for its workflow steps). So the Outbound area as a whole is KernDX-covered.
    - **Circuit breaker.** `revenant` also ships a circuit breaker for its workflow steps; KernDX's goes further, because every change of its breaker's state writes a log entry.
    - **Outside Outbound.** `revenant` is level with KernDX on seven more single pieces: chaining background jobs one after another, a health-check screen, a typed exception hierarchy, a tracking ID that follows one piece
      of work across transactions, purging old logs on a retention schedule, timeout handling, and hooks that inject extra domain processes or selector fields.
    - **Domain Patterns and Async Patterns.** It goes further than KernDX on one more piece, a service or application layer, inside Domain Patterns, an area where KernDX ships no service layer. KernDX goes further on the other five Async
      Patterns pieces, so that area as a whole is KernDX-covered too.

**5. Deliberate design trade-offs (per the principle of solving what almost everyone needs).** Three places where KernDX deliberately chose differently from a leading specialist
library:

- **Data masking model.** KernDX masks its own records by default: card numbers and secrets in its log events, API calls, API issues and chain runs, and access tokens in API
  calls and issues. For your own objects you switch masking on object by object, with a master off-switch and room for your own rules (a combined regex/Luhn/literal/JSON-key
  engine, 3 failure actions, caller-scope support). One known gap: the shipped card and secret rules do not read an API call's web address, so keep card numbers and secrets out of it.

  `nebula-logger` applies default-on regex matching to its own log entries, and its default rules include US social security numbers. KernDX ships broader runtime
  masking. If you want your logs to mask more than card numbers and secrets with no setup, adopt `nebula-logger` for that.
- **Mocking model.** KernDX ships DML-free query interception via `TST_Mock`, using the same `of/withOverride/build` shape as `TST_Builder`. `fflib-mocks` ships Mockito-style
  behaviour verification. The two are structurally different, intercepting the query layer vs verifying *how* methods were called. If you need both, run them in parallel.
- **Adopting it in your own namespace.** You extend a base class for trigger actions (`TRG_Base`), selectors (`SEL_Base`), web services (`API_Inbound`,
  `API_Outbound`) and Lightning components (`ComponentBuilder`), and also for scheduled jobs, chain steps and data-transfer classes. The builders (`QRY_Builder`, `DML_Builder`, `LOG_Builder`) are called, not extended.

  The guarantees that
  span layers cover the calls that go through the framework, and they grow with each module you adopt: default-on FLS/CRUD on read AND write, a shared trigger context, one tracking ID
  that follows a single user action across triggers, queries, callouts, and jobs (a correlation ID), and bypass audit logging across the builders, trigger bypasses and validation-rule bypasses. Those guarantees are exactly
  what lets KernDX cover Trigger / Query / DML / Security / Async / LWC broadly.

**6. A note on `fflib`'s activity.** As of 2026-12-04, when the comparison evidence was taken, `fflib` had 49 commits in the last 12 months (a figure lifted by one 2026 batch that merged long-dormant
pull requests rather than by a new release cadence) and no versioned release: its one tag, from 2020-04-05, marks a change of source format, not a version. It remains the
canonical implementation of the Application factory pattern.

If you need that pattern, keep `fflib` for it alongside KernDX; if you have no Domain-layer requirement, you
don't need it. For the rest of your code, staying on `fflib` means selectors that check object read access by default but not field permissions, sharing or writes, and no record when a check is bypassed, against the work of moving that code.

> **Exit strategy.** KernDX transfers at $0 in licence cost. KernDX is open source under the Apache License 2.0, so you own access to the framework from day one. Three documented ways out: keep using the managed package (zero effort), deploy it as source from the public repository, or repackage it under your own namespace using the tooling KernDX ships. See [Packaging, Distribution & Exit Strategy](Strategic%20Guide%20-%20Operations.md#packaging-distribution--exit-strategy) for the full analysis.

#### How the frameworks we compared break down

The 26 Apex frameworks this guide surveyed (KernDX and 25 others) fall into three groups. A single-capability library covers one whole area (logging, triggers, queries); a single-purpose tool does one job inside an area (mocking, promise chaining). The groups: multi-capability frameworks (KernDX, `fflib` + `at4dx`, `apex-libra`, `rflib`, [`sf-bedrock`](https://github.com/force-creators/sf-bedrock), [ApexKit](https://github.com/codefriar/ApexKit), and [`revenant`](https://github.com/madmax983/revenant)); single-capability libraries (the Apex Fluently family, 8 libraries, plus `nebula-logger`, `taf`, and [`nebula-triggers`](https://github.com/Nebula-Consulting/nebula-core)); and single-purpose tools (`fflib-mocks`, [`mask-sobject`](https://github.com/tprouvot/mask-sobject), [`promise`](https://github.com/codefriar/promise), [`apex-chainable`](https://github.com/rsoesemann/apex-chainable), [`apex-promisify`](https://github.com/oguzalp/apex-promisify), [`apex-async-linkable`](https://github.com/scolladon/apex-async-linkable), and [`apex-dml-mocking`](https://github.com/jamessimone/apex-dml-mocking)). The per-area findings above point to the
specific comparisons. For a capability-by-capability comparison with head-to-head trade-offs and pick-by-capability guidance, see
[Choosing a Framework](Strategic%20Guide%20-%20Choosing%20a%20Framework.md).

#### Recommendations by context

A framework's activity track record informs a pick but never decides it; capability coverage is judged on its own.

##### ISV managed packages

**Recommendation:** Adopt KernDX as-is. Decisive features: inbound REST routing that keeps routing separate from implementation (uncommon among the Apex libraries surveyed); a
coverage gate enforcing 100% Apex per-file + 95% LWC per-file at every release build; and metadata-driven trigger registration via custom metadata, with one action record per event.
KernDX was designed for managed-package development.

##### Enterprise org implementations

**Recommendation:** Adopt KernDX as-is. Decisive features: field-level security enforced on reads AND writes by default; each opt-out made through the builders, triggers and validation rules writes an audit log you can monitor, across
triggers, queries, and DML. If a longer public track record weighs most for you, see the per-framework comparisons for `taf`, `apex-fluently-soql`, and `nebula-logger`. Weigh it
against what separate libraries ask of you: you connect them yourself, upgrade and security-review each one, and the Apex of a library you deploy as source counts toward your org's 6 MB Apex limit.

##### Small teams (< 5 developers)

**Recommendation:** Adopt KernDX incrementally, starting with `TRG_*` + `QRY_Builder` + `TST_Builder`. KernDX covers all three of these broadly. Adopting one module costs about as much
as adopting a drop-in library, and the framework's cross-layer guarantees (a shared context, default-on FLS/CRUD, a bypass audit across the builders, trigger bypasses and validation-rule bypasses) add up as you adopt more modules.

If your team already runs `taf` and `apex-fluently-soql`, weigh the costs both ways. Each has pieces KernDX lacks (`taf` one, typed collection input for Flow trigger actions; `apex-fluently-soql` a few, such as condition logic written as text), and none is a reason to choose them: KernDX covers everything else they do.

- **Staying** means bypasses that leave no record, and the work of connecting the two libraries yourself.
- **Moving** means rewriting the trigger registrations and the queries.

`taf` installs as an unlocked package; `apex-fluently-soql` (published as SOQL Lib) installs as a released unlocked package in the `btcdev` namespace (shared by the Beyond The Cloud packages), and you can also deploy it as
source.

The Apex of a library you deploy as source counts toward your org's 6 MB Apex limit. KernDX's modules already work together and share one upgrade path, and
KernDX's code does not count toward your org's 6 MB Apex limit when you install the managed package.

##### Integration-heavy projects

**Recommendation:** Adopt KernDX as-is. Decisive features: KernDX ships the broadest set of Outbound features of the Apex libraries surveyed, and ties `apex-fluently-httpmock` on the
mock-library piece.

KernDX ships:

- a circuit breaker (after an external system keeps failing, the framework stops calling it for a cool-off period, then resumes when it recovers);
- retry with backoff;
- named-credential resolution;
- idempotency keys: each outbound call can carry an explicit key the receiving system uses to spot a repeat. On the inbound side, if the exact same request arrives twice, the framework returns the first result again instead of re-running it, and rejects a repeat that reuses the key with a *different* body, rather than silently masking the change;
- an `ApiStep` that bridges an async chain to an outbound call, wired through `UTIL_AsyncChain`, with that step itself able to opt into a bounded number of retries with a widening delay.

If some callouts use plain `Http` rather than `API_Outbound` or the KernDX HTTP client, `API_MockFactory`
does not mock them; you can add `apex-fluently-httpmock` for those tests.

##### AppExchange applications

**Recommendation:** Adopt KernDX when building a managed package. Decisive features: an enforced coverage gate, plus a ready-to-use implementation of every core capability, both speed
up the security-review path. If you need the smallest possible dependency footprint for the simplest possible security review, don't adopt any framework at all: KernDX adds one
managed-package dependency, and a source library adds its classes to your package, where the review covers them too.

#### Should you migrate off `fflib`?

Use this rough model to decide.

```text
Migration Cost = (Classes Using fflib × Average Refactor Hours) + (Developer Training Hours × Team Size)
Break-Even Point = Migration Cost ÷ (Quarterly Maintenance Savings + Quarterly Velocity Gain)
```

**Migrate if:** you're actively developing (>10 commits/quarter), your team is changing, and break-even is under 4 quarters.
**Do NOT migrate if:** the codebase is in maintenance mode, or break-even is over 6 quarters. (Your team's `fflib` experience already lowers the training hours in the
model.) Staying still costs you selectors that check object read access by default but not field permissions, sharing or writes, and bypasses that leave no record, so count that when you weigh the break-even.
**Freeze-and-contain:** stop expanding `fflib`; adopt KernDX one feature at a time for new work; refactor opportunistically.

`fflib` activity as of 2026-12-04, when the comparison evidence was taken: 49 commits in the last 12 months (a figure lifted by one 2026 batch that merged long-dormant pull requests rather than by a
new release cadence) and no versioned release (its one tag, from 2020-04-05, marks a change of source format, not a version). `fflib` remains the canonical implementation of
the Application factory pattern. See [Migration Checklists](Strategic%20Guide%20-%20Operations.md#migration-checklists) for a worked-example migration cost calculation.

#### Who should read what

| Reader                      | Read                                                                                                                                                                                                                      |
|-----------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Executives**              | This overview + [Decision Matrix & Coexistence](Strategic%20Guide%20-%20Adoption.md#decision-matrix--coexistence)                                                                                                         |
| **Architects**              | [Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md) + [Decision Matrix](Strategic%20Guide%20-%20Adoption.md#decision-matrix--coexistence) + [Risks](Strategic%20Guide%20-%20Risks.md) |
| **Developers**              | This overview's Key findings + [Adoption Roadmap](Strategic%20Guide%20-%20Adoption.md#adoption-roadmap)                                                                                                                   |
| **Product Managers**        | This overview + [Enterprise Delivery](Strategic%20Guide%20-%20Adoption.md#enterprise-delivery) + [Risks & Trade-offs](Strategic%20Guide%20-%20Risks.md#risks-mitigations--trade-offs)                                     |
| **ISV/Package Developers**  | This overview + [Architecture & Philosophy](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md) + [Exit Strategy](Strategic%20Guide%20-%20Operations.md#exit-strategy-0-license-cost)                             |
| **Reviewers / Maintainers** | The Key findings above link inline to the libraries being compared; open an issue if a claim conflicts with current upstream state                                                                                        |

---

[Architecture & Philosophy >](Strategic%20Guide%20-%20Architecture%20%26%20Philosophy.md)
