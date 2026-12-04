---
navOrder: 64
navLabel: "Data Masking (hiding sensitive data)"
movedAnchors: {"capability-matrix-for-analysts": "/#data-masking"}
---

# Data Masking - Guide

**Who this page is for:** developers redacting sensitive values in logs, callouts, async jobs, and on records before
they are stored; admins configuring which objects and fields are masked, without writing Apex; and security and
compliance reviewers checking masking coverage and exporting a regulated-field inventory.

New to it? Try [Fast Start - Data Masking](Fast%20Start%20-%20Data%20Masking.md) first: it gets masking working in a
few minutes. Deciding whether to use KernDX? See [Why KernDX](Strategic%20Guide%20-%20Overview.md).

## Copy this first

```apex
kern.LOG_Builder.build()
	.info('{"user":"alice","api_key":"sk-live-9f8e7d6c5b4a"}')
	.at('Demo.maskingQuickStart')
	.emit();
// The saved log message keeps "user":"alice" and shows "api_key":"***SECRET***"
```

**What this does:** writes a log message that holds a secret under the `api_key` name. Masking is on by default, so
the log row is saved with `***SECRET***` in place of the secret, and the real value is never written down. The other
values stay as they were. The saved message can list the names in a different order from the one you wrote; the Quick Start shows an example.

**Read next:** [What is masked with no setup](#what-ships-masked-by-default),
[Mask a field on your own object](#masking-records-on-your-own-objects), [Test masking](#testing),
[What masking is not](#what-masking-is-not).

---

## Quick Navigation

| I need to...                                                    | Go to...                                                                     |
|-----------------------------------------------------------------|------------------------------------------------------------------------------|
| Understand what is masked out of the box                        | [What Ships Masked by Default](#what-ships-masked-by-default)                |
| Find out why a call, a retry or a chain run was refused after masking | [What happens when a rule hides a value KernDX needs later?](#what-happens-when-a-rule-hides-a-value-kerndx-needs-later) |
| Find out how long a hidden value is kept for a retry, or switch keeping off | [How long is a kept value used?](#how-long-is-a-kept-value-used), [How do I stop keeping new values?](#how-do-i-stop-keeping-new-values) |
| Mask fields on my own object                                    | [Masking Records on Your Own Objects](#masking-records-on-your-own-objects)  |
| Find out why a field on my object is not masked                 | [The Three Gates](#the-three-gates)                                          |
| Choose what happens when a rule fails                           | [Failure Actions](#failure-actions)                                          |
| See every shipped rule, or switch one on                        | [The Shipped Rules](#the-shipped-rules)                                      |
| Write or tune a rule of my own                                  | [Rule Fields](#rule-fields)                                                  |
| Mask one service's API calls and issues only                    | [Caller-Class Scoping](#caller-class-scoping)                                |
| Deploy the rules and targets                                    | [Deploying the Configuration](#deploying-the-configuration)                  |
| Review coverage without writing Apex                            | [The Data Masking Advisor](#the-data-masking-advisor)                        |
| Answer an auditor: which fields hold regulated data             | [Exporting a Regulated-Field Inventory](#exporting-a-regulated-field-inventory) |
| Check masking state from Apex, or catch a refused save          | [Programmatic Access](#programmatic-access)                                  |
| Test masking                                                    | [Testing](#testing)                                                          |
| Mask very large payloads within the CPU and memory limits       | [Performance](#performance)                                                  |
| Understand the limits of masking                                | [What Masking Is Not](#what-masking-is-not)                                  |
| See the masking story from a security angle                     | [Security - Guide](Security%20-%20Guide.md#data-masking)                     |
| See why KernDX is worth using                                   | [Why KernDX: the data masking example](/#data-masking)                       |

---

## Quick Start

Pick what you need:

| You want to...                                                       | What to do                                                                    |
|----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| Keep secrets out of the framework's own logs, callouts and background jobs | Nothing: it is on by default. The first sample below shows it            |
| Mask a sensitive field on one of your own objects                    | Put the object on the KernDX trigger framework with a trigger setting that has **Apply Masking** checked ([Step 1](#step-1---enable-masking-on-the-object)), then assign rules in the Data Masking Advisor, as the last step below shows |

**See the default redaction (no setup).** This is the [Copy this first](#copy-this-first) sample. Its comment shows
one order the saved message can take:

```apex
kern.LOG_Builder.build()
    .info('{"user":"alice","api_key":"sk-live-9f8e7d6c5b4a"}')
    .at('Demo.maskingQuickStart')
    .emit();
// The persisted LogEntry message reads, for example: {"api_key":"***SECRET***","user":"alice"}
```

**Confirm masking is enabled** from anywhere (your own Apex, anonymous Apex, a test):

```apex
Boolean maskingOn = kern.UTIL_FeatureFlag.isEnabled('MaskingFramework_Enabled'); // true by default
```

**Mask a field on your own object.** The recommended path is the Data Masking Advisor. Open **Data Masking Advisor** from the App Launcher, pick your object,
assign a rule to the sensitive field, and click **Export** to download a ready-to-deploy configuration. The Advisor writes the metadata for you, and you deploy it. See
[The Coverage Workflow](#the-coverage-workflow).

> **Namespaces in code samples:** `kern.` on a class and `kern__` on an object, field, or metadata type mark the managed package's namespace.
> On the managed package, framework references need those prefixes even where a sample omits them; repackaged under your own namespace, replace `kern`/`kern__`
> with your prefix; on an unmanaged deploy, drop them. See [How to read the code samples](Installation.md#how-to-read-the-code-samples).

---

## What problem does this solve?

Sensitive values (a credit-card number, an API secret, a Social Security number) have a way of leaking into places they should never be stored: debug logs, saved API request bodies, background-job records, or a free-text field on a record.

Data masking replaces those values with a harmless marker so the real data is never written down. KernDX does this two
ways:

- It redacts secrets in its own logs and integration records with no setup from you.
- For any object you choose, once the object is on the KernDX trigger framework, it blanks a sensitive field on the record just before it is saved.

Admins and security reviewers configure all of this through a point-and-click console, with no Apex beyond the one-line trigger that puts your object on the KernDX trigger framework.

Read this guide when you need to keep sensitive data out of logs and stored records, prove what is covered for an
audit, or mask a field on one of your own objects.

Set expectations early: masking is one-way redaction, not encryption and not access control, so it sits alongside
Salesforce Shield and field-level security rather than replacing them.

One exception keeps KernDX's own retries working: when a rule hides a value in the data KernDX sends or runs again
later (an outbound call's parameters, a chain run's context), KernDX keeps the real value encrypted on that record for
up to 14 days, for its own use only. See
[What happens when a rule hides a value KernDX needs later?](#what-happens-when-a-rule-hides-a-value-kerndx-needs-later)

---

## Mental model

Think of masking as a black marker held over a value on its way to being written down.

- As the value passes through one of the framework's own paths (a log, an outbound call, a background job), or as a
  record is about to be saved, the marker strikes out the sensitive part and leaves a harmless placeholder in its place.
- The pen only works at the moment of writing: it does not go back over pages already filed.
- Once a value is struck out, there is no way to read what was underneath.
- For the few records KernDX must use again (a call it will send later, a chain step it will run), it first seals the
  original in an envelope that only KernDX can open, and only for 14 days.

---

## Use this when

- You want secrets kept out of the framework's own logs, callout records, and background-job records. This is already on, with nothing to configure.
- You want a known-sensitive field on one of your own objects (an SSN, a bank account) blanked the moment a record is saved.
- You need to show an auditor which fields hold regulated data and which of them are protected today.
- You want admins or security reviewers to manage coverage through a point-and-click console rather than Apex.

## Don't use this when

- You need to control *who can see* a field. That is field-level security and sharing, not masking. A masked field is still visible to anyone whose permissions let them read it.
- You need the original value back. Masking is one-way with no decrypt path for you. The encrypted copy KernDX keeps
  for its own retries is opened only by KernDX, only to send or run that work. For reversible, at-rest protection, use
  Shield Platform Encryption.
- You need to scrub data that is *already stored*. Masking only acts at write time. For a one-off clean-up of existing rows, use a batch tool such as the `mask-sobject` open-source library.
- You need to mask a number, date, picklist, or other non-text field. Only text-shaped fields can be masked.

---

## What does masking do?

KernDX masking replaces a sensitive value with a harmless marker before it is stored, so it is not written somewhere
you do not want it. It does this in **two ways**:

1. **In the framework's own logs and integration records (on by default).** You configure nothing to get this
   protection; it is already running. Whenever KernDX writes its own data, it redacts credit-card numbers and
   secret-bearing JSON keys before saving them:
   - its own data is debug logs, outbound API call records, async-chain execution records, and platform events;
   - JSON Web Tokens are redacted too, on API call records and API issues.

2. **On records of objects you choose (you opt in).** For any object you set up with a masking target, the sensitive value is blanked **on the record itself**, in the moment just before it is saved (the `before insert` / `before update` window). Both your other trigger logic and the saved row see the masked value, not the original.

Both ways run through one engine and one shared set of rules. The only difference is *where* the value gets redacted: while it passes through one of the framework's own paths, or on a record you own.

> The single source of truth for the two-mode scope is the Advisor's own banner:
>
> *"Masking redacts sensitive values in two ways: as the framework's own data
> flows out (debug logs, outbound API callouts, async jobs, and platform events), and — for any object you configure with a masking target — on the record
> itself, just before it is inserted or updated.*
>
> *It is not encryption-at-rest: it does not change values that are already stored, and it does not restrict who
> can view a field beyond your field-level security."*

### What Masking Is Not

Masking is one-way redaction, and that is all it is. Where a boundary below applies, use the control in the last column:

| Masking is **not**...    | Because...                                                                                                                                              | Use instead                                  |
|--------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------|
| **Retroactive**          | Record-value masking runs on `before insert` / `before update` only. It redacts records as they are written. It does **not** scan or rewrite rows already stored. | A one-time batch scrub for existing data     |
| **Reversible**           | The transform is a regex / literal / JSON-key substitution with no key and no ciphertext. There is no decrypt path; the original value is not retained. The one exception is the encrypted copy KernDX keeps, for up to 14 days, of data it sends or runs again (see [When does KernDX keep the real value?](#when-does-kerndx-keep-the-real-value)); only KernDX opens it, to do that work. | Shield Platform Encryption (at-rest, reversible) |
| **Encryption**           | Masking replaces characters with a marker; it does not encrypt. Distinct from Shield Platform Encryption and from Salesforce Data Mask (sandbox-only).  | Shield, for encryption-at-rest               |
| **Access control**       | A masked field is still visible to anyone whose field-level security lets them read it. Masking changes the stored or emitted *value*, not *who can see it*.       | Field-Level Security, sharing                |
| **For non-text fields**  | Only text-shaped fields can be masked (see [What Record-Value Masking Does Not Do](#what-record-value-masking-does-not-do)).                              | A validation rule or a different field type  |

For scrubbing **existing** data on a schedule (a sandbox refresh, or periodic anonymisation), use a batch tool such as the `mask-sobject` open-source library.
That is a different job than this framework's in-flight redaction.

### How does it work?

Three moving parts do the work, and a console manages them:

```text
┌──────────────────────────────────────────────────────────────────┐
│  Rules (MaskingRule__mdt)        — WHAT to look for + how to redact│
│  18 shipped (3 active; 15 dormant: 14 templates, 1 older rule)     │
├──────────────────────────────────────────────────────────────────┤
│  Targets (MaskingTarget__mdt)    — WHERE to apply a rule           │
│  Rule × Object × Field (+ optional caller scope)                   │
├──────────────────────────────────────────────────────────────────┤
│  Engine                          — applies active targets          │
│  Framework paths (logger / DML / outbound)  +  before-save records │
└──────────────────────────────────────────────────────────────────┘
            ▲
            │  reviewed and configured with no Apex via
┌──────────────────────────────────────────────────────────────────┐
│  Data Masking Advisor (LWC console)  — review coverage, assign     │
│  rules, export a deployable configuration                          │
└──────────────────────────────────────────────────────────────────┘
```

Read the three parts as *what*, *where*, and *do it*:

| Part        | What it does                                                                                                     |
|-------------|------------------------------------------------------------------------------------------------------------------|
| **Rule**    | Says *what* a sensitive value looks like and *how* to redact it                                                  |
| **Target**  | Says *where* to apply a rule: an object, optionally a specific field, optionally a specific calling class        |
| **Engine**  | Does the work, applying every active target on the paths shown above                                             |
| **Advisor** | Sits above them: a point-and-click console for reviewing coverage and producing a configuration you can deploy; on its own it never changes your org |

---

## What Ships Masked by Default

You get protection on day one with no configuration. The framework handles credit-card numbers, API secrets and access tokens on your behalf all the time (in logs, callouts, and background jobs), so it must never write those values down. Three rules do that masking work on the framework's own objects:

| Active rule        | Redacts                                                   | Wired to                                                                 |
|--------------------|-----------------------------------------------------------|--------------------------------------------------------------------------|
| `MaskPaymentCard`  | 13–19 digit payment-card numbers that pass the Luhn check | `ApiCall__c`, `ApiIssue__c`, `AsyncChainExecution__c`, `LogEntryEvent__e` |
| `MaskSecretKeys`   | Values under secret-bearing JSON keys (`password`, `token`, `api_key`, `authorization`, `bearer`, `client_secret`, `access_token`, `refresh_token`, …) | the same four framework objects |
| `MaskJwt`          | JSON Web Tokens, the signed access tokens many APIs pass around. Each one starts with `eyJ` and has three dot-separated parts | `ApiCall__c`, `ApiIssue__c` |

These are wired through **10 masking targets**: one payment-card target and one secret target on each of the four
framework objects, plus one JSON Web Token target on each of `ApiCall__c` and `ApiIssue__c`.

Each is an *object-wide wildcard* (no specific field named, so every text-shaped field on the object is covered,
whoever saves the record; see [Step 2](#step-2---declare-a-masking-target) for the few fields it leaves out).
Concretely, this is what gets redacted before it is saved:

- **Logs:** `LogEntryEvent__e` messages and context (the logger path).
- **Outbound API records:** `ApiCall__c` request content, including request bodies stored as attachments (the outbound path).
- **API issues and async-chain records:** `ApiIssue__c` and `AsyncChainExecution__c` payloads.

Each request and response on an API call is masked once when the call is saved. When a payload is too long for its field, the whole masked text is saved in a file
attached to the call, so the file carries the same redaction as the record.

Some of this data is not only a log: the framework reads it back later and uses it again, for example to send a
queued call or to run a chain's next step. When a rule hides a value there, the framework marks the record and refuses
to reuse it. See [What happens when a rule hides a value KernDX needs later?](#what-happens-when-a-rule-hides-a-value-kerndx-needs-later)

**Not covered yet: card numbers and secrets in a call's web address.** The shipped card rule and secret-key rule do not
read an API call's URL field (`URL__c`).

- A card number or a secret in an inbound call's query string, or in an outbound call's query parameters, is stored
  there readable. When the address is longer than the field, it is also saved readable in a file attached to the call.
- The same card number in the call's parameters is masked. A secret in an inbound call's query string is masked there
  only under a key name the secret-key rule knows, such as `password` or `token`. A secret in an outbound call's query
  parameters is readable there too: the parameters keep them as text, and the secret-key rule does not read inside that
  text.
- A masking target of your own that names `URL__c` with the shipped card rule does not hide it.
- Keep secrets in a Named Credential or an External Credential. Do not put a secret in the request body, the web
  address or the query parameters, and do not put a card number in the web address or the query parameters.

A fourth rule also ships, switched off: `MaskCreditCard`, the original credit-card rule that `MaskPaymentCard`
replaces. Its four framework targets (`ApiCall_All_Card`, `Chain_All_Card`, `Event_All_Card` and `Issue_All_Card`)
ship switched off too.

The newer rule finds the same cards, and the older rule has a cost: on a long text full of digits, its pattern can
use so much processing time that the save stops with an error no code can catch.

If you decide to use the older rule, switch it and its four targets on together. To stop using it, switch all five off together. A target that is on while its rule
is off masks nothing, and the Advisor and Health Check both flag it.

Your own customisations always win. If you change a setting that decides what a card rule masks (its pattern, mode,
replacement, case setting, minimum input length or field types), that change takes effect:

- a customised `MaskCreditCard` runs everywhere it is switched on and wired;
- customising `MaskPaymentCard` switches the takeover off, so both rules run.

A changed failure action does not count as a customisation. It decides what happens when a rule fails, not what the
rule masks, so the payment-card rule still does the work.

> **No business object is masked out of the box.** None of the shipped targets point at Contact, Account, Case, or any custom object. Masking records on your own
> objects is opt-in: see [Masking Records on Your Own Objects](#masking-records-on-your-own-objects).

The whole subsystem has one master off-switch: the `MaskingFramework_Enabled` feature flag, which defaults **on**. Turning it off disables all masking. That is useful only for a
deliberate, temporary diagnostic.

---

## What happens when a rule hides a value KernDX needs later?

Masking replaces a value with a marker, and the marker cannot be turned back into the value. That is fine for a log.
But the framework reads some of its saved data back and uses it again: it sends a queued call from the call's saved
parameters, and it runs a chain's next step from the saved context.

If the framework sent or ran on the rule's replacement text, such as `[CARD_REDACTED]`, the other system would get the
wrong data, and the call could still end Completed. So in that data, and only there, KernDX does one of two things:

- **It keeps the real value encrypted on the same record** (the record says **Encrypted**). The record shows the mask,
  as always. When KernDX sends the call or runs the next step, it opens the real value in memory and uses it. This is
  what usually happens, for up to 14 days.
- **It refuses** (the record says **Masked**) when the value could not be kept. The call is not sent, or the chain
  stops, with a message that says why.

An example. Your code queues an outbound call whose parameters hold a card number. The save masks the number in the
parameters and keeps the real parameters encrypted in a hidden field of the call. When the call is sent, KernDX opens
them and sends the real number. The call record still shows `[CARD_REDACTED]`. When the call ends, the hidden field is
emptied.

A call sent at once sends what your code wrote, and only its saved record is masked. If that call fails, its API issue
keeps the real parameters encrypted, so **Retry** on the issue sends the real value too.

### What does the Reusable Data Protection field mean?

The **Reusable Data Protection** field (`ReusableDataProtection__c`) is on the API Call, API Issue and Async Chain
Execution objects. It says whether a masking rule hid a value in the data the framework sends again or runs from.

| Value | What it means |
|---|---|
| **Encrypted** | A masking rule hid a value in that data, and the real value is kept encrypted on this record. A retry, or the next step of a chain, uses it while it can still be used (see [How long is a kept value used?](#how-long-is-a-kept-value-used)). It does not mean the record is ready to retry: once the value can no longer be used, the record still says Encrypted and is refused. |
| **Masked** | A masking rule hid a value in that data, and the real value is not kept. A retry, a replay or a next step from this record is refused. |
| *blank* | Nothing in that data needed hiding, or the record was saved before the field existed. |

- A record moves from **Encrypted** to **Masked** when its work ends, or when a later
  save hides a value that cannot be kept (see
  [When is a kept value emptied?](#when-is-a-kept-value-emptied)), never the other way.
- A value masked only in a logged request or response (such as `Request__c` on an outbound call) does not set the
  field. Those fields are only shown, never reused.
- KernDX never sets the field back to blank, also when a trigger is bypassed or masking is switched off.
- The field is read-only in the package's permission sets. No masking target ever changes it, not even a target that
  names it.

### Which fields set it?

The field is set when a rule hides a value in one of these fields. A blank **Direction** counts as outbound.

| Record | Fields that set it |
|---|---|
| An outbound API call | `RequestParameters__c` |
| An inbound API call | `RequestParameters__c`, `URL__c`, and `Response__c` when the call has an Idempotency-Key (a header a caller sends so a repeated request is answered once, not run twice; a repeat is answered with that response) |
| An outbound API issue | `RequestParameters__c` |
| An inbound API issue | `RequestParameters__c`, `RequestBody__c`, `RequestPath__c`, `RequestMethod__c` |
| A chain run (`AsyncChainExecution__c`) | `ContextData__c`, `InitialContextData__c` |

When an outbound call fails and its issue is written, the issue gets the call's value of the field and its kept value.
For a call sent at once, the issue's own save keeps the real parameters, so the issue says **Encrypted** while its
call, saved Failed, says **Masked**. An inbound issue
keeps its own value: it can be blank while its call is **Masked**, and a replay checks both. To find inbound requests
that will be refused, filter API Calls as well as API Issues.

A value too long for its field that the rule did not change does not set it, even though the field cuts the text.

### When does KernDX keep the real value?

KernDX keeps a real value in one field of each object, the field it sends or runs from:

| Record | Field whose real text is kept | Hidden field that holds it, encrypted |
|---|---|---|
| An outbound API call | `RequestParameters__c` | **Hidden Request Parameters** (`HiddenRequestParameters__c`) |
| An outbound API issue | `RequestParameters__c` | **Hidden Request Parameters** (`HiddenRequestParameters__c`) |
| A chain run (`AsyncChainExecution__c`) | `ContextData__c` | **Hidden Context Data** (`HiddenContextData__c`) |

- The text is encrypted with AES-256 and a check that fails when anything in it was changed. One key, made for your
  org the first time a value is kept, is used for every record.
- The hidden fields are on no page layout, and their history is not tracked.
- Users with the System Administrator profile can see the encrypted text (an install for administrators gives that
  profile read and edit access), and so can anyone who holds the Kern Administrator permission set (the set has View All
  Fields on these objects). It cannot be read without the key.
- Nobody can read the real text from the record. KernDX opens it only in memory, at the moment it sends the call or
  runs the step, and never logs it, shows it on a screen or puts it in an error message.

A value is kept at the save in which a rule hides it. The record is only masked (it says **Masked**) when:

- it is an inbound call or an inbound issue. Nothing on the inbound side is kept;
- its work ends in that same save, for example a call saved Completed;
- the text is too long for the hidden field once it is encrypted. The field holds 131,072 characters, room for about
  98,000 characters of plain text, and less for text with many quote marks, accents or non-Latin letters;
- the switch is off and the record keeps nothing yet (see [How do I stop keeping new values?](#how-do-i-stop-keeping-new-values));
- your org's key can be neither read nor made.

A chain run's first context (`InitialContextData__c`) is masked but never kept, so a chain run with a hidden value
cannot be restarted (see [What are the limits of a kept value?](#what-are-the-limits-of-a-kept-value)).

### How long is a kept value used?

**For 14 days from the moment it was first kept.** The 14 days are fixed, the same for every service and chain.

Copies KernDX makes carry the same first moment: the issue of a failed call, and the new call of a Retry. So a Retry
never starts the 14 days again.

Each time KernDX is about to use a kept value, it checks all of these, and refuses when one fails:

- the 14 days have not passed;
- the value belongs to this record: the same service (or chain) and, for a call or an issue, the same triggering record (the business record the
  work is for, in `TriggeringRecordId__c`), and the record still shows the exact masked text the value was kept for;
- your org's encryption key can be read;
- masking is on for the object the real value is put into: API Call for a call and for an issue, Async Chain
  Execution for a chain run.

A refusal uses the reason from the Custom Label `HiddenValue_NoLongerUsableReason`:

> A masking rule hid a value in the data this record keeps. The real value was kept encrypted, but it can no longer be
> used: the time it was kept for is over, the work is finished, it does not belong to this record, the encryption key
> is missing, or masking is switched off. Send or start the work again from its source.

A warning in the log names the record's Id and which check failed, so support can tell the cases apart. It never holds
any of the text.

### What does the framework do with an Encrypted record?

| What tries to use the record | While the value can be used | When it can no longer be used |
|---|---|---|
| An outbound call sent from its saved record: queued, batched, a scheduled retry, or a call an administrator sets back to **Queued** | Sent with the real value. The record keeps showing the mask | Not sent. Saved as **Aborted**: "This call was not sent." followed by the reason above |
| Retry, Retry Selected or the bulk retry on an outbound issue | Sends the real value | Refused before any call is made: "This issue was not retried." followed by the reason above. The issue stays open |
| A chain's next step, and the chain's error handler (`onError`) | Runs from the real context | The run ends **Failed** before the step: "The chain stopped before its next step." followed by the reason above. The error handler is not run |
| Retry on the Chain Monitor, for a Failed run | The button is on. The run goes on from its failed step with the real context | Refused when you press it: "This chain run cannot be retried." followed by the reason above. The run is left as it was |
| Restart on the Chain Monitor | Switched off, with the reason from the label `ChainMonitor_RestartUnavailableHiddenValue`: a restart begins from the run's first context, which is not kept | The same |

### When is a kept value emptied?

| Record | The hidden field is emptied, and the record says **Masked**, when it is saved |
|---|---|
| API call | Completed, Failed or Aborted |
| API issue | Resolved: a Retry that works, a later success that closes it, or **Dismiss** |
| Chain run | Completed or Aborted |
| Any of these | A later save hides a value that cannot be kept |

A failed call's issue keeps its own copy, so Retry on the issue still works after the call is emptied.

**A value whose 14 days have passed is not emptied on its own.** It stays encrypted on its record, and every read
refuses it, until the record's work ends or the record is deleted. If you want it gone sooner:

- **An open API issue you will not retry:** press **Dismiss**. The issue is Resolved, and its hidden field is emptied.
- **A Stalled chain run:** abort it from the Chain Monitor (see
  [Stopping a chain from the Chain Monitor](Async%20Processing%20-%20Guide.md#stopping-a-chain-from-the-chain-monitor)).
  A Failed run cannot be aborted; purge it.
- **Old records in bulk:** purge old API calls, API issues and chain runs on a schedule with `SCHED_PurgeRecords`. See
  [Purging old chain records safely](Async%20Processing%20-%20Guide.md#purging-old-chain-records-safely), and for calls
  and issues [Who can delete an API call or an API issue](Web%20Services%20-%20Guide.md#who-can-delete-an-api-call-or-an-api-issue).
  A deleted record, its hidden field with it, stays in the Recycle Bin until the bin is emptied.

### How do I stop keeping new values?

Keeping is switched by the feature flag record **Keep Newly Hidden Values for Reuse**
(`KeepHiddenValuesForReuse_Enabled`). It is on when KernDX is installed.

- **To switch it off,** open the record in Setup (Custom Metadata Types, Feature Flag) and untick **Is Active**.
- **What changes:** a value a rule newly hides is only masked. The record says **Masked**, and a retry or next step
  from it is refused.
- **What does not change:** a value already kept is still used until its 14 days pass or its work ends. A record
  that already keeps a value goes on keeping it: when a rule hides a value in a later save of that record, the newer
  text is kept in place of the old one.

Masking itself stays on. To switch all masking off, see the `MaskingFramework_Enabled` flag above.

### What are the limits of a kept value?

- **A copy of the record can send the same work again.** The encrypted text opens wherever the service (or chain), the
  triggering record of a call or an issue, and the masked text match. A copy made by something that copies every field (a flow, an import, a
  restore) can therefore send the same request again, as a copy of a call with nothing hidden can. It cannot send the
  value for another service or another record.
- **Who can see the encrypted text.** Users with the System Administrator profile can see the encrypted text (an
  install for administrators gives that profile read and edit access to the three fields), and so can anyone who holds
  the Kern Administrator permission set (the set has View All Fields on these objects). It cannot be read without the
  key. An export of the records carries it. In an org that installed KernDX unmanaged (from
  source, with no namespace), an administrator can also read the key.
- **Some Encrypted issues have no fingerprint.** An issue normally stores a fingerprint (a short hash) of its request,
  so a later success of the same request closes it, and the bulk retry sends one request once. Two kinds of issue say
  Encrypted but were written without the real text, so they have no fingerprint: the issue the retry watchdog writes
  for a lost call, and the issue of a kept call that was refused when it was read. A later success does not close
  them, and the bulk retry does not group them with others. A **Retry** that works, or **Dismiss**, closes them.
- **An issue that says Masked** keeps the plain fingerprint of its parameters, so a later success still closes it. It
  cannot be retried.
- **Two Idempotency-Keys for one request.** When a service makes an Idempotency-Key from the request (a header that
  lets the other system answer a repeated request once), the key of a kept call is made from the text on the record,
  which is the mask. The same request sent once from memory and once from a stored call gets two different keys. Two
  different requests do not share a key when the hidden value is part of the address or the body, because those are in
  the same hash and carry the real value.
- **An edit of the masked parameters refuses the next retry.** If someone changes the parameters of an Encrypted call
  or issue, they no longer match the kept value. Example: the call shows `{"card":"[CARD_REDACTED]","amount":150}` and
  an administrator changes the amount to 250. KernDX sends neither the kept request with 150 nor the mask with 250.
  Send the work again from its source.
- **Automation that rewrites the parameters.** A flow or workflow field update that writes the parameters of an
  Encrypted call again, with nothing in them for a rule to hide, leaves the call refused at its next send. When it
  writes a whole new real text in which a rule hides a value, the new text is kept in place of the old one. When it
  edits the masked text and adds a value a rule hides, the edited text is kept as it arrived, with the old
  placeholders, such as `[CARD_REDACTED]`, still in it, and a retry sends what the automation wrote. KernDX cannot tell
  that text from a new real one; KernDX's own flows never write it.
- **A masking target on API Call only.** The issue of a call sent at once stores what the issue's own targets leave.
  Give a target that covers API Call one on API Issue too. The shipped targets cover both objects.
- **A chain run with a hidden value cannot be restarted.** A restart starts from the run's first context, which is
  masked and not kept. Retry from the failed step works.
- **A new masking rule and open retries.** When you switch on a rule that matches something in the masked parameters
  of a record that keeps a value, that record's next save keeps the masked text as if it were real, and a later retry
  sends it with the masks in it. Before you switch on a new rule, let open retries of the services it affects finish,
  or dismiss them.
- **One more query for services that close issues on success.** A service with **Resolve Issues** on reads your org's
  key row once per transaction, the first time one of its calls succeeds, even in an org that never kept a value. It
  is one SOQL query, so the closing finds issues by either fingerprint (see the Web Services guide's
  [Automatic resolve](Web%20Services%20-%20Guide.md#automatic-resolve)).

### What does the framework do with a Masked record?

Each refusal except Restart on the Chain Monitor uses the same reason, from the Custom Label `HiddenValue_Reason`:

> A masking rule hid a value in the data this record keeps, so the real value is no longer stored. The record shows the
> rule's replacement text where the value was. Send or start the work again from its source. If this keeps happening,
> change the form of the value, or set the masking target to name its fields one by one instead of covering every
> field.

| What tries to use the record | What happens | The message starts with |
|---|---|---|
| An outbound call sent from its saved record: queued, batched, or a scheduled retry | Not sent. The call is saved as **Aborted**, with no next retry and its retry count unchanged. Its saved parameters stay as they were. An issue is written when the service's API setting logs issues. | "This call was not sent." (on the call and its issue) |
| A saved call of the generic HTTP client (`UTIL_HttpClient`) with no handler | As above, but no issue is written: the setting that asks for an issue is inside the parameters that were refused. The call record says why. | "This call was not sent." |
| A call made through a handler (`UTIL_HttpClient.useHandler(...)`), sent again | The retry goes straight to the handler and is refused, as above. An issue is written when the handler's own API setting logs issues. | "This call was not sent." |
| Retry or Retry Selected on an outbound issue | Not sent. The issue stays as it was. | "This issue was not retried." |
| A repeat of an inbound request with the same Idempotency-Key | The request is not run and the stored response is not sent. The caller gets HTTP 409, and no issue is written. | See below |
| Running an inbound request again: Retry on its issue or its call, or Retry Selected | Not run. | "This request was not run again." |
| A chain's next step | The run ends **Failed** before the step runs, also when chain processing is switched off. The chain's error handler (`onError`) is not run. | "The chain stopped before its next step." |
| Retry or Restart on the Chain Monitor | Each button is switched off, and the page shows why. When both are off for this reason, the page shows the reason once. | "This chain run cannot be retried." / "This chain run cannot be restarted. A restart begins again from the run's first context ..." |

The message on screen is the start shown in the table, followed by the reason above. Restart is the exception: its
message is the whole text of the label `ChainMonitor_RestartUnavailableHiddenValue`, with no reason added.

**The 409 answer to an inbound repeat.** The caller is a system, so the text is fixed and not a Custom Label. The body
is `{"error": "<text>", "originalApiCallId": "<the first call's Id>"}`, where the text is:

> The earlier response for this Idempotency-Key cannot be sent again, because a masking rule hid a value in the stored call.

Two checks come first and keep their own answers. A key reused with a different request body still gets its own 409.
A switched-off inbound API answers HTTP 400.

**On the Chain Monitor,** a run that has no Retry or Restart today keeps its usual answer. A Completed run still cannot
be restarted for that reason, and a run whose chain does not allow a restart shows no Restart button.

### What should I do when a record is refused?

1. **Start the work again from its source.** Queue a new call, or start a new chain, from the real data. The refused
   record cannot be repaired: the real value is gone, or the copy KernDX kept can no longer be used.
2. **Find out which value was hidden.** Open the record and look for the rule's replacement text, such as
   `[CARD_REDACTED]` or `***SECRET***`, in the fields listed above.
3. **If it keeps happening, change what you send or what is masked:**
   - Change the form of the value, so the rule does not read it as a secret. For example, store a time as ISO 8601
     text (`2026-11-27T14:32:17Z`) rather than as 13 digits.
   - Keep credentials out of call parameters and chain contexts. Use a Named Credential instead.
   - Or replace the target that covers every field with targets that name fields one by one, and leave out the field
     that is reused. That field is then stored as it was written, readable to anyone who can read the record. Choose
     this only when the value is not sensitive.

**Do not repair or save a refused API call in your own code.** API call records are KernDX's own log: your code reads
them and hands them to KernDX (`API_Dispatcher.execute` or an API flow action), and KernDX saves them. KernDX may set
the Reusable Data Protection field, which is read-only for users, on the record you passed, so your code's own update
of that record in user mode can be refused.

### How do I find these records?

- **List view:** on API Calls, API Issues or Async Chain Executions, add a filter **Reusable Data Protection** equals
  **Masked** (refused) or **Encrypted** (a real value is kept). To find kept values whose 14 days have passed, add a
  second filter, **Created Date** earlier than 14 days ago. A record kept from a copy, such as an issue
  or the call of a Retry, counts its 14 days from an earlier record, so it can expire before its own date says so.
  A chain run whose context was first kept after the run started expires later than its date says.
- **Report:** in a report on one of the three objects, filter on the same field.
- **On the record:** KernDX's own record pages for the three objects show the field, read-only, next to the fields
  that explain retry and restart.
- **Page layouts:** a package upgrade does not change a page layout already in your org. To see the field on the phone
  or in Salesforce Classic, add **Reusable Data Protection** to your API Call, API Issue and Async Chain Execution page
  layouts.

### Which identifier fields does a target that covers every field leave alone?

A target that covers every field (a wildcard, with `Field__c` blank) does not mask these five fields. The framework
finds its own records by them, and a rewritten value would no longer match:

- the Idempotency-Key of an API issue (`ApiIssue__c.IdempotencyKey__c`): a retry sends it to the other system again;
- the Triggering Record Id of an API call and of an API issue (`TriggeringRecordId__c`);
- a chain run's deduplication key (`DeclaredDeduplicationKey__c`) and chain name (`ChainName__c`).

A long number in one of these fields is stored as it was given. A target that names one of them is applied, as for
any field that identifies its record.

In the Advisor's [regulated-field inventory](#exporting-a-regulated-field-inventory), one of these fields appears only
when it is rated Sensitive or Possibly Sensitive, or has a target of its own. Under a target that covers every field,
the inventory then shows it as not masked today. A target that names the field masks it.

### What does the field not tell you?

- **Records saved before the field existed have a blank field,** whatever masking did to them. They cannot be told
  apart from clean records. Before you upgrade, look at API calls at **Queued** or **Retry** for a rule's replacement
  text, such as `[CARD_REDACTED]`, in their request parameters. Such a call was saved before the field existed, so it is
  still sent with that text in place of the value. Abort it and send it again from the real data.
- **A record your own code builds or changes in memory is used as it is.** The framework reads the field on the copy
  of the record it is handed.
  - If your code saves a call and then sends it from the same record in memory, that record holds the real value and a
    blank field, so the real value is sent.
  - If a masking rule hid a value in that saved call, the send fails, and your code sends the same record from memory
    again, the second send is refused and the call ends **Aborted**. By then the record carries the address KernDX
    saved, so KernDX cannot tell that its values are real, and it sends nothing rather than risk a masked value. Build
    the call again from your own data instead. A clean call re-sent this way is still sent.
- **A saved API call your code queried without Reusable Data Protection gets the saved call's value.** A call that
  says Masked is refused. A call that says Encrypted is sent with its kept value while that value can be used.
- **A copy from a flow's Get Records with chosen fields that leave the field out, or a call built from its Id, is
  compared by text.** KernDX reads the saved call. When its field is not blank and the copy carries its stored request
  parameters, address or response unchanged, the copy is treated like the saved call: a copy of a call that says Masked
  is refused, and a copy of a call that says Encrypted is sent with its kept value while that value can be used.
  - A copy whose text was changed after it was read, even by one character, a letter's case or a space, no longer
    matches the saved text, and neither does a copy of a call saved again in between. Such a copy is sent as it stands.
- **A record made from a masked one may read as clean.** A record rebuilt from JSON, or a standard Clone (the field is
  read-only, and a Clone may leave it out), can be saved or used with a blank field, and its masked text is used.
- **An inbound call saved by an older version, with no Idempotency-Key and no body hash,** is run again from its
  stored request with no check of what masking did to it.
- **The field speaks for the whole record.** A value hidden in an inbound call's query parameters also stops its stored
  response from being sent to a repeat. A **Masked** or **Encrypted** chain run cannot be restarted, even when the hidden value was only
  in a context written after the run started.

---

## Masking Rules

A rule is the recipe for finding and hiding one kind of sensitive value: what to look for, what to replace it with, and what to do if something goes wrong. Each rule lives in a `MaskingRule__mdt` record. KernDX ships 18 ready-made rules, and you can add your own.

### Modes

The mode decides *how* a rule recognises a sensitive value, so picking the right one is the difference between catching real secrets and accidentally scrubbing innocent text. Every rule runs in exactly one of four **modes** (`Mode__c`):

| Mode         | What it matches                                                                                                            |
|--------------|----------------------------------------------------------------------------------------------------------------------------|
| `Regex`      | A standard regular expression. Matched substrings are replaced. Honours the rule's `CaseSensitive__c` flag.                 |
| `CreditCard` | A regex **plus** a Luhn (mod-10) checksum, so only matches that look like real card numbers get redacted. A 13-digit number that starts with 0, 1, 2 or 3 is left alone. See [Which numbers does a card rule leave alone?](#which-numbers-does-a-card-rule-leave-alone) |
| `JsonKey`    | Treats the value as JSON and redacts the value under each matching **key**, recursing into nested objects. Text that is not JSON goes to a text search for `"key":"value"` pairs (see [How does a JSON-key rule read a value?](#how-does-a-json-key-rule-read-a-value)). The rule does not look inside JSON that is stored as text in another JSON value. |
| `ExactMatch` | The pattern is matched as a literal substring (no regex metacharacters).                                                    |

An unrecognised mode does nothing at all: the value passes through unchanged.

#### Which numbers does a card rule leave alone?

A `CreditCard` rule hides a number only when it looks like a real card number: 13 to 19 digits (spaces and hyphens
between them are allowed) that pass the Luhn check, the checksum built into every card number. On top of that:

- **A 13-digit number that starts with 0, 1, 2 or 3 is left alone.** No card brand in the published lists of card
  number ranges issues a 13-digit number that starts with those digits.
- **A time in milliseconds stays readable.** A value such as `Datetime.now().getTime()` has 13 digits and starts with 1
  until May 2033, with 2 until January 2065 and with 3 until October 2096. So a time in milliseconds that stands on its
  own, with no other digit joined to it by a space or a hyphen, is left alone when it is among the first 50 numbers the
  `MaskPaymentCard` pattern finds in the value (runs of 13 to 19 digits).
- **Some South African identity numbers stay too.** Such a number has 13 digits with a Luhn check digit and starts with
  the last two digits of the holder's birth year. It is left alone when the holder was born from 2000 to 2039, or
  before 1940. The numbers of holders born from 1940 to 1999 are still hidden. KernDX ships no rule for South African
  identity numbers: add your own in `Regex` mode.

What is still hidden:

- **Digits joined by a space or a hyphen count as one number.** With the `MaskPaymentCard` pattern, a single space or
  hyphen joins the digits on both sides into one number of up to 19 digits: `19 1795087137000` is read as one number
  of 15 digits, judged by the Luhn check alone, and hidden when it passes.
- **Other long numbers are judged by the Luhn check alone.** Numbers of 14 to 19 digits, or of 13 digits that start
  with 4 to 9, such as order numbers or transaction IDs, are hidden when they pass the Luhn check: about one in ten of
  them. The first digits are not checked from 14 digits up, because cards of every one of those lengths start with many
  different digits.
- **Only the first 50 numbers the rule's pattern finds in one value are checked.** A number that is left alone still counts as one of
  the 50. The rest are hidden without the check: in a list of 60 times in milliseconds, the first 50 stay and the last
  10 are hidden (see **Luhn before replace** under [Performance](#performance)).

If you choose the format of such a value, store a time as ISO 8601 text (`2026-11-27T14:32:17Z`) or as whole seconds
(10 digits). Neither is read as a card number on its own.

### How does a JSON-key rule read a value?

The shipped `MaskSecretKeys` rule is a JSON-key rule, so this is how secrets in API payloads and logs get found. How the rule reads a value depends on its shape
and size:

1. **A quick check before reading JSON.** If no key name the rule matches can appear anywhere in a JSON value, the value is left as it is, without reading it.
   - A value longer than 16,384 characters is checked in pieces of that length. Two pieces in a row share 512
     characters.
   - So a key name that your rule matches, and that is longer than 512 characters, can be missed where one piece ends
     and the next begins. The value under that key is then not masked. This cannot happen with the shipped
     `MaskSecretKeys` rule, whose key names are short.
   - The check is skipped, and the value is always read, when the value holds a backslash, or when your pattern has an
     open-ended repeat (`*`, `+` or `{n,}`) or a repeat with an upper count of three or more digits.
2. **Most JSON is read as a whole.** A JSON object or list with up to 500 opening brackets (`{` and `[` counted together) is read whole, and every key is checked
   down to 50 levels deep. A matching key nested deeper than 50 levels in such a value is not masked.
3. **Large or deeply nested JSON is read one piece at a time.** A JSON value with more than 500 opening brackets is read one name or value at a time, so every key is checked at
   any depth, however deep the nesting.
   - If such a value holds a number outside the range Apex can hold, such as `1e9999999999` or `-1e-9999999999`, anywhere
     other than under a matching key, it goes to the text search (item 4) instead. Every plain value under a matching
     key is masked there, and the number is kept as written.
   - In that case, when a matching key holds an object or a list, the whole field is saved as `[MASKING_FAILURE]`, as
     the text search below describes. No secret is stored.
4. **Everything else goes to a text search.** Text that does not start and end like a JSON object or list (including JSON followed by other text, such as
   `{"token":"a"} and more`), and JSON that the platform's reader refuses, is searched as text for `"key":"value"` pairs.
   So is a value with up to 500 opening brackets that holds two JSON values one after the other, such as one object per
   line: the platform's reader would read only the first one. A larger value, read one piece at a time, has every value
   in it checked.

The text search masks every plain value under a matching key: a text, a number, `true`, `false` or `null`.

When a matching key holds an object, a list, or a value whose end the search cannot find, the search cannot hide it
safely, so the whole field is saved as `[MASKING_FAILURE]` instead. The field loses its detail, but no secret is
stored.

A value counts as ended only when a comma, a closing brace or bracket, a space or the end of the text follows it. So
`{"password":"x"}.` is masked in place, but in `{"password":"x".}` a full stop follows the secret text, and the whole
field gets the marker.

**Long JSON in a synchronous save.** In a save that someone waits for (a user's click, or an API request), JSON longer
than 196,608 characters also goes to the text search, because reading it as JSON takes too long.

- A request that runs longer than 5 seconds counts toward a platform limit on long-running requests, and new requests
  are refused once that limit is reached.
- With the text search, a 2 MB JSON body masks in about 3 seconds in a synchronous save.
- Queueable, Batch, future and Scheduled jobs have no one waiting, so they read JSON as JSON at any length.

The text search has these limits:

- **Keys written with escapes.** A key written with JSON escapes (for example `p\u0061ssword` for `password`) is read
  by the name it stands for.
  - A key with a backslash that JSON cannot read gives the search no name to check, so the whole field gets
    `[MASKING_FAILURE]`.
  - Ordinary text with such a key does too: for example, a Windows path written as `"C:\path": 1`.
- **Very long keys.** The search reads long values in overlapping pieces. A key written longer than 512 characters (escapes count as written) can be missed where
  one piece ends and the next begins.
- **Values the search cannot read whole.** When the search cannot read a key together with its whole value, it cannot tell what the value holds, so the
  whole field gets `[MASKING_FAILURE]`. This can happen to a value that holds no secret too. Nothing secret is stored.
- **Key patterns with an open-ended or large repeat.** A key pattern with a repeat that has no upper limit, such as
  `.*secret.*`, can take so many steps on text full of quotes that the platform stops the save.
  - A repeat whose upper count has three or more digits, such as `{1,100}`, is treated the same way, because the
    search cannot tell how many steps it takes.
  - So the text search does not run with such a pattern: every value that goes to the text search and holds a quote
    gets `[MASKING_FAILURE]`.
  - Nothing secret is stored, and the marker tells you the rule needs a narrower pattern, such as
    `^(secret|client_secret)$`.

#### What does a JSON-key rule not read?

A JSON-key rule, the shipped `MaskSecretKeys` included, reads JSON. In other text it finds only a key in double quotes
followed by a colon, such as `"password":"hunter2"`. It does not read text that is not JSON, for example:

- an Apex map printed into a log, such as `{password=hunter2, user=bob}` (what `String.valueOf` gives for a map);
- keys in single quotes or with no quotes, such as `{'password':'hunter2'}` or `{password: "hunter2"}`;
- a form-encoded body, such as `grant_type=password&client_secret=hunter2&username=bob`;
- a sentence, such as `Login failed: password: hunter2`.

Such a value is stored as it came. No failure marker is written and nothing is logged.

To cover text like this, add a `Regex` mode rule of your own. Build it like the shipped `MaskAuthHeader` rule: the
pattern keeps the key name in its first group, and the replacement keeps that group and replaces only the value. This
pattern covers the common secret key names:

```text
(?i)(["']?(?:password|passwd|secret|token|api[_-]?key|client[_-]?secret|access[_-]?token|refresh[_-]?token)["']?\s*[:=]\s*["']?)[^\s"',&}\]]+
```

Use `$1***` as the replacement. Then add a masking target for the rule on each object where such text is saved (see
[Step 2](#step-2---declare-a-masking-target)). This is what the rule saves:

| The value                                                | Saved as                                             |
|----------------------------------------------------------|------------------------------------------------------|
| `{password=hunter2, user=bob}`                           | `{password=***, user=bob}`                           |
| `Request failed for {password=hunter2, user=bob}`        | `Request failed for {password=***, user=bob}`        |
| `grant_type=password&client_secret=hunter2&username=bob` | `grant_type=password&client_secret=***&username=bob` |
| `Login failed: password: hunter2`                        | `Login failed: password: ***`                        |
| `{'password':'hunter2'}`                                 | `{'password':'***'}`                                 |
| `{password: "hunter2"}`                                  | `{password: "***"}`                                  |
| `{"token_type":"bearer","expires":3600}`                 | unchanged                                            |
| `Your token expired, please sign in again`               | unchanged                                            |
| `{"user":"bob","city":"Paris"}`                          | unchanged                                            |

What this pattern does not cover:

- **A secret that holds a space.** The pattern masks a value only up to the next space, quote, comma, `&`, `}` or `]`.
  So `password=correct horse` is saved as `password=*** horse`: the part after the space stays readable.
- **Other key names.** It finds only the key names in its list. Add the names your systems use, such as `pwd`.

Try the rule on your own values with [Testing a Rule](#testing-a-rule) before you switch it on.

### Failure Actions

A rule's `FailureAction__c` field decides what happens when masking hits an error while processing a value (for
example, a rule whose pattern cannot compile). The choice is a real trade-off: keep the original value, save a visible
failure marker in its place, or refuse the save.

Every shipped rule uses `WriteFailureMarker` or `BlockDml`, and `WriteFailureMarker` is the field's default for a rule
you create.

| Action               | What happens to the value                                                                                       | What your code sees                                                    |
|----------------------|-----------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------|
| `LogAndContinue`     | The value is saved as it is, unmasked. The rule is then skipped for the rest of the transaction, so every later value it covers is saved unmasked too. | The save goes ahead, and a warning log entry names the rule.            |
| `WriteFailureMarker` | The value the rule failed on is saved as `[MASKING_FAILURE]`, and no later rule changes it. The rule keeps running on every other value. If the rule's pattern cannot compile, the rule can never mask anything, so every value it covers gets the marker. | The save goes ahead, the field holds `[MASKING_FAILURE]`, and a warning log entry names the rule. |
| `BlockDml`           | The value is not saved. The rule keeps blocking for the rest of the transaction, so every later save it meets is refused too. | It depends on what was being saved (see the list below).               |

The warning is written once for each rule in a transaction, so a bulk save that fails on many values adds one log entry, not hundreds. A failure on a log entry itself writes no warning, so the logger cannot start a loop.

What a `BlockDml` rule refuses depends on what was being saved:

- **A record save** (a record on your own object, or one of the framework's own records): the save fails with `kern.UTIL_Exceptions.MaskingBlockedException`, which your code can catch (see [Programmatic Access](#programmatic-access)).
- **The files an outbound call attaches for content too long for the call record:** no files are attached, the block is recorded among the call's errors, and the call still returns its answer to your code.
- **A log entry:** that one entry is dropped instead of being published unmasked, and the rest of your transaction carries on.

**The card rules ship with `WriteFailureMarker`.** Both `MaskPaymentCard` and `MaskCreditCard` use it.

- If a card rule fails on a value, the field holds `[MASKING_FAILURE]`, which means masking failed on that value and
  the original was not stored. The save goes ahead, so an API call's log record is still saved.
- On `BlockDml`, the same failure would refuse the call's log record, and the whole save that carries it would fail.
  The Data Masking Advisor flags a card rule that is set to `BlockDml` (see [Card rule findings](#card-rule-findings)).

### The Shipped Rules

KernDX ships **18 rules**, so you do not have to write rules for common sensitive values:

- Three are **active** (wired to the framework objects above).
- The other **15 are dormant**: 14 templates (ready-made patterns you switch on when you need them), and the older
  card rule `MaskCreditCard`, which ships switched off together with its four targets (see
  [What Ships Masked by Default](#what-ships-masked-by-default)).

Activating a template takes two things: an active target that references it, and (because it is one of the dormant
rules) setting the rule's own `IsActive__c` to true.

<details>
<summary>All 18 shipped rules</summary>

| Rule                        | Mode       | Active | Redacts                                                            |
|-----------------------------|------------|--------|-------------------------------------------------------------------|
| `MaskPaymentCard`           | CreditCard | Yes    | 13–19 digit Luhn-valid card numbers → `[CARD_REDACTED]`           |
| `MaskSecretKeys`            | JsonKey    | Yes    | Secret-bearing JSON key values → `***SECRET***`                    |
| `MaskJwt`                   | Regex      | Yes    | `eyJ`-prefixed JSON Web Tokens → `[JWT_REDACTED]`                 |
| `MaskCreditCard`            | CreditCard | No     | Issuer-prefixed card numbers (replaced by `MaskPaymentCard`; ships switched off with its four targets) |
| `MaskAddress`               | Regex      | No     | Whole field → `[ADDRESS_REDACTED]`                                 |
| `MaskAuthHeader`            | Regex      | No     | HTTP `Authorization` header value (consumes a `Bearer` prefix)    |
| `MaskAwsAccessKey`          | Regex      | No     | `AKIA` / `ASIA` AWS access-key IDs                                 |
| `MaskEmail`                 | Regex      | No     | Email local part (keeps the domain)                               |
| `MaskFreeText`              | Regex      | No     | Whole field → `[TEXT_REDACTED]`                                   |
| `MaskHealthKeywords`        | JsonKey    | No     | PHI JSON keys (`diagnosis`, `mrn`, `rx_number`, …) → `***PHI***`  |
| `MaskIban`                  | Regex      | No     | IBAN account numbers                                              |
| `MaskIpv4Private`           | Regex      | No     | RFC 1918 + loopback IPv4 addresses                                |
| `MaskMedicareBeneficiaryId` | Regex      | No     | 11-character CMS Medicare Beneficiary Identifiers                 |
| `MaskPhoneInternational`    | Regex      | No     | Whole field → `[PHONE_REDACTED]`                                  |
| `MaskPhoneUS`               | Regex      | No     | US-format phone numbers                                           |
| `MaskSsn`                   | Regex      | No     | US Social Security Numbers → `XXX-XX-XXXX`                        |
| `MaskSwiftBic`              | Regex      | No     | 8/11-character SWIFT/BIC codes                                    |
| `MaskUrlBasicAuth`          | Regex      | No     | `user:password@` credentials embedded in URLs                     |

</details>

> **A note on the whole-field redactors.** `MaskAddress`, `MaskFreeText`, and `MaskPhoneInternational` use the pattern `(?s).+`, which redacts the *entire field
> value*. They are named for the kind of field you would point them at, not for a value-shaped pattern they detect.
>
> They are the natural choice for record-value
> masking, where you want a known-sensitive field blanked rather than just a substring scrubbed out of free text. `MaskPhoneUS`, by contrast, detects US phone-number
> *shapes* inside a larger string.

### Rule Fields

When you create or tune a rule, you set these fields on its `MaskingRule__mdt` record:

<details>
<summary>Every rule field</summary>

| Field                      | Purpose                                                                                                                      |
|----------------------------|-----------------------------------------------------------------------------------------------------------------------------|
| `Mode__c`                  | One of the four modes above.                                                                                                 |
| `Pattern__c`               | The regex (Regex / CreditCard), key pattern (JsonKey), or literal (ExactMatch).                                              |
| `Replacement__c`           | The text written in place of a match (e.g. `***SECRET***`).                                                                  |
| `IsActive__c`              | Whether the rule may run at all.                                                                                             |
| `FailureAction__c`         | `LogAndContinue` / `WriteFailureMarker` / `BlockDml`.                                                                        |
| `CaseSensitive__c`         | Whether matching is case-sensitive (default false).                                                                          |
| `Order__c`                 | Rules run in ascending `Order__c` (lower numbers first).                                                                     |
| `MinInputLength__c`        | The engine skips inputs shorter than this length before running the rule (e.g. `MaskPaymentCard` uses `13`). Blank = no floor. A `JsonKey` rule never uses it, on any value: JSON, broken JSON, two JSON values one after the other, or plain text with `"key":"value"` pairs. |
| `ApplicableFieldTypes__c`  | A semicolon list (`STRING;TEXTAREA;URL;EMAIL;PHONE;ENCRYPTEDSTRING`) limiting which field types the rule fires on. Blank = all text-shaped types. |
| `Description__c`           | Free-text description shown in the Advisor.                                                                                  |
| `Category__c`              | Optional short category label (up to 40 characters) shown beside the rule in the Advisor. Shipped rules use Contact, Personal, Payment, Health, Credentials, Financial, Identity or Network; reuse one, or enter your own. |
| `Replaces__c`              | On a shipped replacement rule: the developer name of the older rule it replaces. While both rules still carry their original shipped values, the newer rule does the work wherever both are wired to the same object. Managed by the package, so leave it blank on your own rules. |
| `ReplacesFingerprint__c`   | Fingerprint of the replaced rule's original shipped values. Any customisation you make to the older rule keeps it running. Managed by the package. |
| `ShippedFingerprint__c`    | Fingerprint of this rule's own shipped values. Customising the replacement rule turns the takeover off, so both rules then run. Managed by the package. |

</details>

### Naming Your Own Rules

Give every rule you create a developer name no shipped rule already uses. A unique name keeps your rule from
accidentally colliding with a shipped one, which is what causes the most common avoidable mistake here.

That common mistake happens when you customise a *packaged* rule through a metadata deployment:

- To update the packaged rule, the record name needs the namespace prefix (`kern__MaskingRule.kern__MaskPaymentCard`).
- Deploy the same record under the unprefixed name (`kern__MaskingRule.MaskPaymentCard`) instead, and the platform
  does not update the packaged rule at all: it creates a second, org-local rule with the same developer name.
- Editing a packaged rule's values in Setup carries no such risk.

A duplicate name is tolerated, so masking keeps running:

- The engine notices the clash and switches to a slightly slower read of the masking configuration, and a warning
  appears in the stored log entries listing the duplicated names. That tells you exactly which org-local record to
  rename or remove.
- Treat the warning as housekeeping, not an emergency: nothing stops masking, but the slower read repeats in every
  transaction until the duplicate is gone.
- The same tolerance covers duplicated masking-target names.

---

## Masking Records on Your Own Objects

Masking a record you own is opt-in: you turn it on with configuration records.
The only Apex is the one-line trigger that puts the object on the KernDX trigger framework, and you skip it if the
object is already on it.

Use record masking when you want a sensitive field on one of your own objects (say a `Contact.SSN__c` or an `Application__c.Bank_Account__c`)
blanked before it is ever saved. Redaction on the framework's own paths is automatic.

### The Three Gates

Record-value masking fires for a record only when **all three** of these hold, and only when the operation is
`before insert` or `before update`. If your field is not getting masked, it is almost always because one of these
conditions is not met:

1. The `MaskingFramework_Enabled` feature flag is on (it is, by default).
2. At least one of the object's `TriggerSetting__mdt` records has `ApplyMasking__c` checked and `BypassExecution__c`
   not checked (see [An object with more than one trigger setting](#an-object-with-more-than-one-trigger-setting)).
3. At least one **active** masking target resolves a field on that object.

Masking runs as a pre-step **before** your configured trigger actions. That ordering is deliberate: it means every downstream handler, and the stored row itself, sees the redacted value rather than the original.

**A trigger bypass does not switch masking off.** When code or a Flow bypasses the object's trigger (`TRG_Base.bypass`,
or the Trigger Bypass Flow action (`FLOW_BypassTrigger`)), the trigger actions are skipped. The records are still masked
before insert and before update, under the three gates above.

- A `BlockDml` rule that fails still refuses the save.
- To save records without masking, use one of the
  [three ways to switch masking off](#an-object-with-more-than-one-trigger-setting): the feature flag, Apply Masking, or
  Bypass Execution.
- A bypass lasts only until the end of the transaction. The flag and the settings stay as you set them, for every user
  they apply to, until you switch them back.

### Step 1 - Enable Masking on the Object

An object with no KernDX trigger, or no trigger setting, is **not** masked, so first make sure the object
has both, with masking on.

The catch is subtle. `ApplyMasking__c` (a checkbox on `kern__TriggerSetting__mdt`) defaults to **true**, but that
default only reaches objects that *already have* a `TriggerSetting__mdt` record. The shipped trigger settings cover the
framework's own objects, so a business object such as `Contact` typically has **no** `TriggerSetting__mdt` yet.

So the first step for a business object is to give it a `kern__TriggerSetting__mdt` record with `kern__ApplyMasking__c = true`. If the object already runs
through the KernDX trigger framework (it has a trigger setting because you use trigger actions on it), masking is already enabled there; just confirm the checkbox is on.

> The Data Masking Advisor's export bundle does not include this trigger setting. Create it yourself as described above, whether you deploy your targets from the Advisor's bundle or by hand.

#### An object with more than one trigger setting

An object can have more than one trigger setting. For example, you add your own setting to one of the framework's
objects to run [your own trigger actions there](Triggers%20-%20Guide.md#how-do-i-add-actions-to-kerndxs-own-objects).

- Masking is on for the object when **any** of its trigger settings has Apply Masking ticked.
- A setting's Required Feature Flag and Bypass Feature Flag switch that setting's actions on and off. They never change
  masking.
- A setting with Bypass Execution ticked is left out entirely, so its Apply Masking does not count.

There are three ways to switch masking off:

| To switch masking off for | Do this |
|---|---|
| One object | Untick Apply Masking on every trigger setting for that object |
| One setting, with all its actions | Tick Bypass Execution on that setting. The setting is left out entirely, so masking stays on only if another setting for the object has Apply Masking ticked |
| Every object in your org | Turn off the `MaskingFramework_Enabled` feature flag (Masking Framework Enabled) |

In the managed package, the trigger setting of the framework's own objects, such as `ApiCall__c`, is protected, so you
cannot tick Bypass Execution there. On those objects, only the `MaskingFramework_Enabled` feature flag, or making the
object's masking targets or their rules inactive, switches masking off.

### Step 2 - Declare a Masking Target

A `MaskingTarget__mdt` record points a rule at the exact place it should run. It has five fields:

| Field             | Meaning                                                                                                                          | Required |
|-------------------|---------------------------------------------------------------------------------------------------------------------------------|----------|
| `Rule__c`         | The `MaskingRule__mdt` to apply (its developer name, e.g. `MaskSecretKeys`).                                                     | Yes      |
| `SObjectType__c`  | The object API name (e.g. `kern__ApiCall__c`, or your own `Contact`).                                                            | Yes      |
| `Field__c`        | A specific field. **Leave blank for an object-wide wildcard** (every text-shaped field on the object, whoever saves the record, except the fields explained below). | No       |
| `CallerClass__c`  | One service's API calls and API issues only (blank = any caller). See [Caller-Class Scoping](#caller-class-scoping).             | No       |
| `IsActive__c`     | Turn the target on or off without deleting it. Defaults to true.                                                                  | No       |

A **specific-field** target (one with `Field__c` set) takes precedence over a wildcard target for the same rule and caller. That lets you blanket an object and still carve out
exceptions.

A wildcard never touches a field that identifies the record (a unique field or an external id), however text-shaped
it is. Masking rewrites the value it matches; on a key, that rewrite destroys the key:

- A correlation id or order number long enough to look like a card number would come out as `[CARD_REDACTED]`.
- The next record whose key masks to the same constant would fail to save on a unique index.

If you really do want a rule on such a field, name it explicitly in `Field__c`. An explicit target is honoured; only
the wildcard steps around it.

**Which fields a wildcard covers.** A wildcard covers every text field of the object: Text, Text Area, Long Text Area,
Rich Text Area, URL, Email, Phone and Encrypted Text.

- It leaves out a formula, a roll-up summary, an auto-number, a field that identifies the record (above), two
  fields the framework uses to track a chain run (`RunKey__c` and `CurrentJobId__c`), and the five fields the
  framework finds its own records by (see
  [Which identifier fields does a target that covers every field leave alone?](#which-identifier-fields-does-a-target-that-covers-every-field-leave-alone)).
- No target changes the Reusable Data Protection field (`ReusableDataProtection__c`) of an API call, an API issue or a
  chain run, not even a target that names it.
- On a platform event it covers custom fields only.
- The list depends on what each field is, never on who saves the record. A user who cannot see or edit a field, such
  as an integration user or the Automated Process user, has that field masked all the same.
- A few standard text fields pass these tests although no one can write them (for example the contact email on a
  case, which the platform copies from the contact).
  - If the platform refuses the masked value for such a field, the framework skips the field for the rest of the
    transaction and writes one warning, and the save goes ahead.

Here is a shipped wildcard target, the secret-key target on `ApiCall__c`, as a worked example of the XML shape:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
    <label>Secret / ApiCall__c.*</label>
    <protected>false</protected>
    <values>
        <field>CallerClass__c</field>
        <value xsi:nil="true"/>          <!-- blank = applies to every caller -->
    </values>
    <values>
        <field>Field__c</field>
        <value xsi:nil="true"/>          <!-- blank = object-wide wildcard -->
    </values>
    <values>
        <field>IsActive__c</field>
        <value xsi:type="xsd:boolean">true</value>
    </values>
    <values>
        <field>Rule__c</field>
        <value xsi:type="xsd:string">MaskSecretKeys</value>
    </values>
    <values>
        <field>SObjectType__c</field>
        <value xsi:type="xsd:string">ApiCall__c</value>
    </values>
</CustomMetadata>
```

> **In your own org**, the type is `kern__MaskingTarget__mdt`, and its fields and the packaged rule name carry the `kern__` prefix (`kern__Rule__c`,
> `kern__SObjectType__c`, and a packaged rule reference such as `kern__MaskSecretKeys`).
>
> Getting these namespace forms exactly right by hand is fiddly, which is why
> the **Advisor export is the recommended path**: it generates the correct metadata for your org, namespacing and all.

### Caller-Class Scoping

The `CallerClass__c` field narrows a target to calls coming from one Apex class. Use it when one integration needs a
field redacted while other code may legitimately store the same field in full.

- Leave it blank and the target applies to every caller. All shipped targets leave it blank.
- Set it to a class name and the target fires only when that class invoked the masking path.

A target with `CallerClass__c` set can only fire where the masking knows which class is calling. That is true in two places:

- **API call and API issue records** (`ApiCall__c` and `ApiIssue__c`). The calling class is the handler class that
  your API setting names for the record's service.
  - Write the class name in `CallerClass__c` the same way the API setting writes it.
  - A target scoped this way masks that service's calls and issues, and no others.
  - A service with no API setting, or a setting with no class name, has no calling class.
- **The Advisor's Test this rule preview**, which masks your sample for the caller class the target names.

Saves of every other object have no calling class: your own objects, async-chain records and log events. So an active target on any other object is
refused when it is saved with `CallerClass__c` set, with the message "Caller Class works only on API Call and API Issue targets." To fix it, clear
`CallerClass__c` or make the target inactive.

A target saved before this check stays as it is until someone edits it, and it masks nothing. You can find it in two places:

- **Health Check** counts it with the other targets that mask nothing.
- **The Advisor** lists it as a finding. It also refuses to export a change that would make such a target active again until you clear its caller class.

### What Record-Value Masking Does Not Do

Agree these limits with your stakeholders up front, so no one expects a control masking does not provide:

- **It is write-time, not retroactive.** Masking changes the record in the `before` window, just before it is saved. It never scans or rewrites rows already in the
  database. Existing data stays as it is until the record is next inserted or updated.
- **It is destructive.** The masked value overwrites the field. The original plaintext is not kept anywhere, and there is no reverse mapping back to it.
- **It only applies to text-shaped fields:** Text, Text Area, Long Text Area, Rich Text Area, URL, Email, Phone, and Encrypted Text. Numbers, dates, checkboxes, picklists,
  lookups, and formula or read-only fields cannot be masked.
- **A `BlockDml` rule aborts the whole save.** If a `BlockDml` rule cannot redact a value, it throws `MaskingBlockedException` and the insert or update fails. That is by
  design, so an unmaskable secret never lands.
- **It is not encryption and not access control.** See [What Masking Is Not](#what-masking-is-not).

### Deploying the Configuration

Your masking rules and targets are custom metadata, so they take effect once you deploy them, in one of two ways:

- **Recommended: the Advisor export.** The [Data Masking Advisor](#the-data-masking-advisor) generates a deployable bundle (the targets, plus an
  activation file for each dormant rule you choose to switch on; the trigger setting is not included) and shows you the exact CLI line to run from the unzipped folder,
  with the org alias you type filled in:

  ```shell
  sf project deploy start --metadata-dir metadata -o YourOrgAlias
  ```

- **By hand.** Write the `MaskingTarget__mdt` XML (and, if needed, `MaskingRule__mdt` and `TriggerSetting__mdt`) under your project's `customMetadata/` directory and
  deploy with the standard targeted command:

  ```shell
  sf project deploy start -o YourOrgAlias -m "CustomMetadata:MaskingTarget.YourRecordName"
  ```

Because the Advisor produces drift-free, correctly-namespaced metadata, prefer it for anything beyond a one-line tweak.

---

## The Data Masking Advisor

The Data Masking Advisor is a point-and-click Lightning console for seeing what is masked, assigning rules to fields,
and producing a configuration you can deploy. It is the front door for admins and security reviewers who do not write
Apex, and the tool to use if you would rather not hand-write metadata.

### Where It Lives

Open it from the **App Launcher** (search "Data Masking Advisor") or navigate directly to `/lightning/n/DataMaskingAdvisor`. A masking finding also surfaces in the
KernDX **Health Check** console, where a **Review masking** action links straight through to the Advisor.

### The Coverage Workflow

To go from "I think this object has sensitive fields" to deployable masking configuration, you work through one object at a time:

1. **Pick an object.** The picker lists customisable, trigger-capable objects (masking runs through the trigger framework, so objects that cannot have triggers are excluded).
2. **Review its fields.** The Advisor classifies each field, using Salesforce's native data classification where it is present and a name-and-type heuristic where it is not, then
   groups them into **Ready to mask**, **Needs review**, and **Other**. Each field shows whether a target already covers it.
3. **Assign rules.** Pick a masking rule per field from a searchable dropdown. The masking cell shows the assignment as a chip.
4. **Export.** Click **Export** to download a deployable bundle (the targets, plus an activation file for each dormant rule you chose to switch on) plus the CLI line to deploy it. The bundle
   does not include the object's trigger setting: create that separately, as the step that enables masking on the object describes.

### Scanning Custom Objects

Rather than review objects one by one, you can ask the Advisor to find the gaps for you. It sweeps your custom objects
for likely-sensitive fields that have no masking.

- The scan is **on-demand**: you press **Scan**, and it works through a few objects at a time using the same field
  analysis.
- It reports the objects that need attention, and can be cancelled at any point while keeping what it has found so far.
- It is bounded rather than exhaustive, and it changes nothing in your org.

### Exporting a Regulated-Field Inventory

When an auditor asks "which fields hold regulated data, and which of them are protected?", you can answer with a single
export. The Advisor produces a **regulated-field inventory**: a spreadsheet-ready list of fields that hold (or likely
hold) regulated data, each row marked whether it is masked today. You choose:

- the scope: custom objects scanned, objects with masking configured, or all objects;
- a format: **CSV (spreadsheet)** or **JSON**;
- an optional **Sensitive fields only** filter that narrows the export to fields classified Sensitive.

The export is read-only, so nothing changes in your org.

### Testing a Rule

The Advisor's rule detail offers a live **Test this rule** preview, so you can check a rule does what you expect
before you commit to it: type a sample value, pick a rule, and see the masked output.

For a JSON-key rule it prompts for JSON input. The preview runs the real engine against your sample, and it never
reads or writes record data.

### Card Rule Findings

The Advisor's **Configuration health** list checks the two card rules the package ships, and adds up to one finding for each. A finding has no title: the
Advisor shows its message, which explains the problem and what to do. The first column below gives the opening words of each message.

| The message starts with                    | When it shows                                                                                                                                                                    | What to do                                                                                                                                                       |
|--------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Masking rule "MaskCreditCard" is the older card number rule, and it still runs. | `MaskCreditCard` is switched on and the payment-card rule does not replace it: `MaskPaymentCard` is off, or a setting that decides what one of the two rules masks was changed. A changed failure action does not count. | Keep `MaskPaymentCard` on. Switch `MaskCreditCard` off together with its four targets. If you decide to keep the older rule, switch the rule and its targets on together. |
| Masking rule "MaskPaymentCard" has the failure action Block DML. | `MaskPaymentCard` runs with the failure action `BlockDml`. If it fails on a value, the save stops: for an API call, the call's log record is refused and the whole save that carries it fails. | Change the rule's failure action to `WriteFailureMarker`. The field then holds the marker that says masking failed, and the original value is not stored. |

When the older rule both runs and is set to `BlockDml`, its one finding carries both pieces of advice. The older rule matters because, on a long text with many
digits, its pattern can use up all the processing time a save is allowed, and then the save fails.

### What the Advisor Does Not Do

- **It never writes to your org.** Every output (the export bundle and the inventory) is generated text that you download and deploy yourself. The Advisor has no
  "apply" button that changes metadata.
- **Its counts are as-configured, not a field scan.** "Objects with masking configured" reflects the masking targets you have set up, not a field-by-field crawl of
  your schema. The custom-object scan is the one place it actively inspects fields, and only on demand.
- **It is a point-in-time review tool, not continuous monitoring.** It analyses when you open it or press a button. It is not a background watcher or a compliance
  scanner. KernDX is an accelerator, and ongoing org monitoring belongs to tools built for that job (Salesforce Shield, Security Health Check, and the like).

> **One classification nuance to know:** the Advisor flags a field as Sensitive whenever it carries *any* non-blank Salesforce data classification, including
> `Public` or `Internal`. If a field you consider low-risk shows up as Sensitive in the inventory or coverage scan, check its **Compliance Categorization** and
> **Data Sensitivity Level** in the field's setup. The Advisor is simply reflecting that metadata.

### Health Check Cards

The KernDX Health Check shows masking as two cards, so you spot masking problems even when you are not actively
reviewing:

- **Masking configuration:** flags masking targets that are active but point at an inactive or missing rule, so they silently mask nothing despite looking
  configured.
- **Masking coverage (custom objects):** a bounded sweep that lists custom objects holding likely-sensitive fields with no masking.

Both cards link into the Advisor so you can resolve what they find.

---

## Programmatic Access

The supported programmatic surface is deliberately small. It covers the two things you genuinely need from Apex:
checking that masking is on, and reacting when a blocking rule refuses a save.

Masking is **configuration-driven by design**: you set it up with custom metadata and the Advisor rather than by
calling code (the note at the end of this section says why).

**Confirm masking is enabled.** This is the supported probe, and you can call it from your own Apex, anonymous Apex, or a test:

```apex
if (kern.UTIL_FeatureFlag.isEnabled('MaskingFramework_Enabled'))
{
    // masking is active
}
```

**Catch a blocking failure.** A `BlockDml` rule that cannot redact a value throws an exception you can catch:

```apex
try
{
    insert sensitiveRecord;
}
catch (kern.UTIL_Exceptions.MaskingBlockedException e)
{
    // a BlockDml rule refused to let an unmasked value persist
}
```

**Redact an ad-hoc string.** For the occasional case where you need to scrub a string in your own code (not record or framework masking), `kern.UTIL_String`
exposes string helpers such as `maskString` and `abbreviate`. These are general-purpose string utilities, not the masking engine, so use configuration-driven
masking for anything that should be governed by your rule catalogue.

> The right way to mask a field you own is a `MaskingTarget__mdt` plus `ApplyMasking__c`, reviewed in the Advisor, rather than an Apex call. That keeps masking
> declarative, auditable, and visible in the Advisor's coverage view.

---

## Testing

You test masking the way it actually runs: by checking the resulting behaviour, not by calling the engine directly.

**Assert the flag state** drives a code path:

```apex
@IsTest
static void maskingIsEnabledByDefault()
{
    Assert.isTrue(kern.UTIL_FeatureFlag.isEnabled('MaskingFramework_Enabled'), 'Masking should be enabled by default');
}
```

**Assert a `BlockDml` rule aborts a save** by expecting the exception:

```apex
@IsTest
static void blockDmlRuleStopsTheInsert()
{
    Test.startTest();
    try
    {
        insert recordThatTripsABlockDmlRule;
        Assert.fail('Expected MaskingBlockedException');
    }
    catch (kern.UTIL_Exceptions.MaskingBlockedException e)
    {
        // expected
    }
    Test.stopTest();
}
```

**Assert the stored value is redacted** after a masked write. Read the record back through your selector and assert the field no longer contains the sensitive value (and, where applicable,
that it contains the rule's replacement marker). Because masking runs in the `before` window, the redaction is present the moment the record is committed.

> Toggle masking off for a control test by deploying the `MaskingFramework_Enabled` flag off for that scenario, or use an object with no masking
> target as your negative case.

---

## Performance

You can leave masking on without worrying that it will slow your triggers and bulk saves to a crawl. It is built to run inside triggers and bulk DML without becoming the bottleneck, in four ways:

- **Per-transaction caching.** The engine builds each object's masking plan once and reuses it across all the records in a transaction, so a 200-record bulk update
  resolves rules and targets once, not 200 times.
- **Cheap gates first.** A record is only examined when the master flag is on and the object opts in. An input shorter than a rule's `MinInputLength__c` is skipped
  before the more expensive pattern runs. A `JsonKey` rule ignores `MinInputLength__c`.
- **Luhn before replace.** Credit-card masking validates the checksum, and for a 13-digit number the first digit, on
  each candidate match before redacting, so it
  does not rewrite numbers that merely look card-shaped.
  - The check has a budget: in one value, the first 50 numbers the rule's pattern finds are checked, and every number
    it finds after those 50 is hidden without the check.
  - A text with that many long numbers is not an ordinary message, so some numbers that are not cards can be hidden
    there too.
- **Long values are searched in pieces.** A pattern (`Regex`) rule searches a value longer than 131,072 characters in
  pieces of that length, each piece overlapping the one before by 32,768 characters, so one search never takes so many
  steps that the platform stops the save.
  - A single match longer than 32,768 characters can be cut where two pieces meet, and its tail is then left unmasked.
  - No JSON Web Token comes near that length; it matters only for a pattern of your own that can match very long text.
  - A pattern with a start or end anchor (`^`, `$`, `\A`, `\Z`, `\z` or `\G`) needs the whole value at once, so it
    cannot be searched in pieces. On a value longer than 131,072 characters the rule does not run, and the whole field
    is saved as `[MASKING_FAILURE]`, even when the pattern would not have matched. Nothing secret is stored, and the
    save goes on. The rule's Failure Action does not change this, and no log entry is written.
  - This holds in line mode (`(?m)`) too. A `^` or `$` inside square brackets, such as `[^&]` or `[$]`, and an escaped
    `\^` or `\$`, are not anchors: those patterns are searched in pieces as usual.
  - Only an API request or response body can be that long. No field on a record holds more than 131,072 characters.
  - To mask a whole value, write `(?s).+`. Otherwise, take the anchor out of the pattern.
  - A look-around (a part of a pattern that checks the text next to a match without matching it) that stands for the
    start or end of the value, such as `(?![\s\S])`, is not read as an anchor. Such a pattern is still searched in
    pieces, so a match longer than 32,768 characters can leave its tail unmasked, as above, and on a long value the
    search can also stop the save.

**Large and unusual input.** The shipped rules are built so that none of the inputs measured below ends your save, but
very large payloads still have limits (see **Large API responses and memory** below).

Masking a value takes CPU time, and a save that runs out of CPU time fails as a whole, not only its masking, so this
matters most for fields that hold what another system sent.

Measured on a development org, with each field filled to its full 131,072 characters (the 2,000-level nest is 12,003),
times in your org will differ with its data and setup:

| What the field held | What that looks like in real life | CPU time masking took |
|---|---|---|
| About 7,700 card numbers, one space apart | a payment batch, a card export or a test file pasted into a request | about 140 ms |
| About 6,500 numbers of 19 digits (the longest a card number can be) that pass the card checksum | a list of gift-card or loyalty numbers | about 125 ms |
| One long run of single digits with a space or a hyphen between each | a fixed-width file, a table of quantities or codes: no card in it, but a card number may contain spaces and hyphens, so every digit could be where one starts | about 80 ms (most of the digits are hidden: see **Luhn before replace** above) |
| A JSON list of about 9,000 entries, each holding a value under the key `token` | an API response that lists access tokens or keys | about 500 ms |
| The same list, cut short | a long response stored cut to the length of its field, which is no longer valid JSON | about 150 ms; the whole field is saved as `[MASKING_FAILURE]` |
| JSON nested 2,000 or 21,000 levels deep | rarely real data: a broken payload, or one built to break the receiver | 21 to 41 ms |
| A whole API save with a request, parameters and response each holding one of the inputs above (the worst mix measured) | an integration that sends or receives bulk data | about 990 ms for the save |

A 2 MB request body masks in about 1 to 3 seconds in a synchronous save (one someone waits for), with no secret left in it. Each API call
payload is masked once per save.

- These figures hold for the rules and patterns the package ships: a pattern of your own, or the older card rule
  `MaskCreditCard` if you switch it on, can still end the save on such text.
- The secret-key rule does not mask a key and its value written as JSON inside another JSON text value, with each
  quote escaped as `\"` (for example `{"title":"{\"password\":\"x\"}"}`). This is true in every field and in the
  attached file. Card numbers in such text are still masked.

To benchmark your own configuration, run masking under a representative bulk load and watch CPU time. The cost scales with the number of *active targets* and
the size of the text being scanned, not with the size of the rule catalogue (dormant rules cost nothing).

**Large API responses and memory.** Masking a large payload needs room in memory (the platform calls it heap) for the
text and its masked copy.

- Two 2 MB responses in one synchronous `kern.API_Dispatcher.execute` call reach the platform's 10 MB heap limit for a
  synchronous transaction.
- A Queueable job has 25 MB: two such responses fit, and three reach the limit.

If your integrations receive large responses, make fewer calls in each transaction or job, and run them in a Queueable
job rather than while a user waits.

**Seeing the time masking takes.** Masker performance logging is off by default (see the [Logging - Guide](Logging%20-%20Guide.md)). When you switch it on, each
masking run that takes at least your threshold writes one log entry, and the entry's class and method name (`ClassMethod__c`) says what was masked:

- `UTIL_MaskerPerformanceTimer/<object>` (for example `UTIL_MaskerPerformanceTimer/Foobar__c`): masking a batch of records in a trigger.
- `UTIL_MaskerPerformanceTimer/ApiCall__c.<field>` (for example `UTIL_MaskerPerformanceTimer/ApiCall__c.Request__c`): masking an API call payload that is too long
  for its field, once, when it is written to the call.
- `UTIL_MaskerPerformanceTimer/ContentVersion`: the step that builds a call's payload files had to mask a payload again.

---

## Anti-Patterns

The common mistakes (the tempting-but-wrong ways to use masking), and what to do instead:

| Anti-Pattern                                                        | Problem                                                                 | Better Approach                                                            |
|---------------------------------------------------------------------|-------------------------------------------------------------------------|----------------------------------------------------------------------------|
| **Masking to hide a field from a user**                             | Masking changes the stored/emitted value for everyone, not visibility   | Use Field-Level Security or sharing                                        |
| **Expecting masking to scrub existing rows**                        | Masking is write-time; old data is untouched                            | Run a one-time batch scrub, then let masking keep new writes clean         |
| **Masking a number/date/picklist field**                            | Only text-shaped fields are maskable                                    | Store the sensitive value in a text field, or use a different control      |
| **Hand-authoring `MaskingTarget__mdt` XML for many fields**         | Namespace and field-reference mistakes are easy and silent              | Use the Advisor export, which generates correct metadata                     |
| **Treating the Advisor as a compliance monitor**                    | It is a point-in-time review tool, not a background scanner             | Pair it with a monitoring product for ongoing posture                      |
| **Trying to drive masking from Apex instead of configuration**      | Masking is configuration-driven by design, so an Apex call is the wrong tool and bypasses the Advisor's coverage view | Configure `MaskingTarget__mdt` + `ApplyMasking__c`; probe the flag         |

---

## Best Practices

**Do:**

- Let the default framework-path redaction run: keep `MaskingFramework_Enabled` on.
- Use the Advisor to review coverage and export configuration, then deploy the metadata it produces.
- Choose the failure action deliberately:
  - `WriteFailureMarker` is the shipped choice: a failure leaves a visible marker instead of the sensitive value, and
    the save still goes ahead.
  - Choose `BlockDml` when an unmasked value must never be stored and a refused save is the better outcome.
  - Choose `LogAndContinue` only for a field where keeping the original value matters more than a missed redaction.
- Add a `TriggerSetting__mdt` with `ApplyMasking__c` for any business object you mask.
- Test masking through behaviour: the flag probe, the exception, and the stored value.

**Don't:**

- Don't rely on masking for access control or to protect data already stored.
- Don't expect a decrypt path; masking is one-way.
- Don't try to drive masking from Apex; configure it with metadata instead.

---

## Related Documentation

| Document                                                                | Description                                              |
|-------------------------------------------------------------------------|----------------------------------------------------------|
| [Fast Start - Data Masking](Fast%20Start%20-%20Data%20Masking.md)       | Get masking working in a few minutes                     |
| [Security - Guide](Security%20-%20Guide.md#data-masking)                | Masking in the broader security picture                  |
| [Triggers - Guide](Triggers%20-%20Guide.md)                             | `ApplyMasking__c` and the trigger framework              |
| [Web Services - Guide](Web%20Services%20-%20Guide.md)                   | A worked masking example on outbound callouts            |
| [LWC - Guide](LWC%20-%20Guide.md)                                       | The Data Masking Advisor component family                |
| [Objects & Metadata - Guide](Objects%20%26%20Metadata%20-%20Guide.md)   | `MaskingRule__mdt` and `MaskingTarget__mdt` schema       |
