# Kern 1.13 Release Notes

**Platform:** Salesforce API 68.0 (Winter '27) · **Namespace:** `kern` (rebrandable via [Installation](../docs/Installation.md))
**Release status:** released. Kern 1.13.0-3 is the production-installable 1.13 line.

## The headlines

> **What to check before and after the upgrade**
>
> Most of 1.13 works when you upgrade, with nothing to do. Check these, in case one applies to you:
>
> **Check before you upgrade**
>
> 1. **If outbound API calls wait at Queued or Retry:** look in their request parameters for a rule's replacement
>    text, such as `[CARD_REDACTED]`. Such a call was saved before the upgrade, so it is still sent with that text in
>    place of the value. Abort it and send it again from the real data.
>    [Details](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
> 2. **If your data holds South African identity numbers:** add your own `Regex` mode rule that hides them, with a
>    target on each object where the card rule runs. From 1.13 the card rule leaves alone those that start with 0 to
>    3, and until you add the rule they are saved readable.
>    [Details](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number)
> 3. **If a flow or Apex passes an org-wide address to Send Email:** check in Setup, Organization-Wide Addresses that
>    each address exists, is verified, and may be used by the users who run the flow (through their profile or a
>    permission set). From 1.13 the email goes from that address, and when one of these is not true, nothing is sent.
>    A flow that passes another address to mean "the running user" must leave it empty instead.
>    [Details](#send-email-who-the-email-comes-from)
> 4. **If your own `IF_Search` class serves the `searchLookup` component:** add it to the profile or a permission set
>    of every user who searches with it. Other users now get an error. A session-based permission set does not count.
>    [Details](#components-a-user-sees-only-what-they-may-read-and-run)
> 5. **If a data load or a job relied on a trigger bypass to save values without masking:** use one of masking's
>    own switches. Records are now masked under a bypass, and a failing `BlockDml` rule refuses the save.
>    [Details](#data-masking-when-a-trigger-is-bypassed)
> 6. **If your code calls `setAccessLevel` inside a save hook (a method such as `onDMLFinished` that KernDX calls
>    during `commitWork`), or inside a method KernDX calls from one:** move the call to before the save. It now throws
>    while `commitWork` runs.
>    [Details](#saves-the-access-level-while-a-save-runs)
> 7. **If your org puts a sensitive value in an identifier field** (an API issue's Idempotency-Key, the Triggering
>    Record Id of an API call or an API issue, a chain run's deduplication key or chain name): add a masking target
>    that names that field. From 1.13 a target that covers every field no longer masks these five, so until you add
>    the target the value is saved readable.
>    [Details](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
>
> **Permissions and configuration**
>
> 8. **If you set up `createForm` forms:** check new forms as a user with Customize Application. Only such a user now
>    sees the "field is not valid" warning. [Details](#components-a-user-sees-only-what-they-may-read-and-run)
> 9. **Add Reusable Data Protection to your API Call, API Issue and Async Chain Execution page layouts.** An upgrade
>    does not change a layout already in your org. Give Read on the field to your own permission sets whose users
>    should see it. [Details](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
> 10. **If you do not want KernDX to keep real values encrypted for a retry:** untick **Is Active** on the feature flag
>     `KeepHiddenValuesForReuse_Enabled`. It is on after the upgrade.
>     [Details](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)
> 11. **If your handler, or your own flow or trigger, saves records on each outbound call of a queued job:** lower
>     `BatchSize__c` on the Asynchronous Job Setting record `kern_FLOW_CallApiAsync` so that the sum in the Web
>     Services guide stays at 150 or fewer. A job now sends at most 22 calls, and those saves are not counted in the 22.
>     [Details](#outbound-calls-a-queued-job-fits-the-save-limit)
> 12. **If your org has a class type resolver (a `ClassTypeResolver__mdt` record) and you schedule your own `public`
>     classes:** type two characters or more of the class name in the Scheduled Job editor. Those classes are no longer
>     in the list the field opens with.
>     [Details](#the-scheduled-job-editor-in-an-org-with-many-apex-classes)
>
> **Data masking**
>
> 13. **Before you switch on a new masking rule:** let open retries of the services it affects finish, or dismiss
>     them. [Details](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)
> 14. **If you want kept values gone before their record's work ends:** dismiss open API issues you will not retry,
>     abort Stalled chain runs, or purge old records on a schedule. A kept value past its 14 days is not removed on its
>     own. [Details](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)
>
> **Your Apex code**
>
> 15. **If your outbound handler saves records in a transaction of their own, with the running user's permissions, from
>     `onSuccess()`:** move that save to `onDMLFinished()`, after `super.onDMLFinished()`. Otherwise later calls of a
>     queued job fail. This was already so in 1.12; the upgrade does not change it.
>     [Details](#outbound-calls-a-queued-job-fits-the-save-limit)
> 16. **If your code hands calls to `kern.API_Dispatcher.execute` or to an API flow action:** check two cases.
>     - Do not save such a call yourself: an update that runs with the running user's permissions (user mode) can now
>       be refused. KernDX saves its own call records.
>     - If your code sends a call record it still holds in a variable, the send fails, and your code sends that same
>       record again: the second send now ends Aborted when a masking rule hid a value in the saved call. Build the
>       call again from your own data.
>       [Details](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
> 17. **If an outbound service lets KernDX build its Idempotency-Key (the header that lets the other system answer a
>     repeated request once), and a masking rule hides a value in its parameters:** stamp your own key with
>     `withIdempotencyKey(...)` when the other system must see one key for every attempt. The first send, made from
>     the request your code has just built, and a later send of the same request from its saved call now get two
>     different keys.
>     [Details](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)
> 18. **If a trigger action's entry formula, or a validation rule, compares dates or uses `NOT(CONTAINS(...))` or
>     `NOT(BEGINS(...))`:** check it. A formula that gives no answer on a blank field now counts as not true. A direct
>     call of `kern.UTIL_FormulaFilter.filter()` leaves such a record out and no longer throws.
>     [Details](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer)
> 19. **If a flow or Apex of yours waits for the job in `jobId` of Retry Selected:** read the Status of the issues
>     instead. That job is now only the first one. [Details](#retry-selected-on-many-inbound-issues)
> 20. **If you use Retry Selected, and an inbound handler calls another system:** make sure the other system accepts
>     the same request twice. When a Retry Selected job fails, its inbound requests run again, and the handler calls
>     the other system again. [Details](#retry-selected-on-many-inbound-issues)
>
> **Logging and reports**
>
> 21. **If a log alert matches the warning `N API issue(s) deferred: callout budget exhausted`:** change it. The
>     warning now reads `N API issue(s) continue in a new job: this job can make no more callouts`.
>     [Details](#retry-selected-on-many-inbound-issues)
> 22. **If a report or a check reads `IsIdempotencyHit__c` as "the stored answer was sent":** read the call's status
>     too. A ticked call saved as Aborted was refused.
>     [Details](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests)
> 23. **If you fill sandboxes or scratch orgs with `kern.TST_Builder` or `kern.TST_Factory` from a script:** expect new
>     bypass entries from those runs, with `AnonymousBlock` as the caller.
>     [Details](#saves-the-access-level-while-a-save-runs)
>
> **Tests**
>
> 24. **If your tests mock a query or an inbound service, count SOQL queries, save under a trigger bypass, or hand
>     `kern.API_Dispatcher.execute` a call that was not inserted:** six test behaviours changed.
>     [Details](#changes-that-can-affect-code-you-have-written)
>
> **Workarounds you can now remove**
>
> 25. **If you set up one of these only to work around a problem 1.13 fixes, you can remove it:**
>     - an Asynchronous Job Setting named `kern_FLOW_CallApiAsync` with a Batch Size of 10 or less, created only for
>       Retry Selected on many inbound issues (keep it if you also set it so that the calls of one job fit in the 120
>       seconds of callout time a job has).
>       [Details](#retry-selected-on-many-inbound-issues)
>     - the shipped card target on API Call switched off, with the card rule on the body fields only: switch the
>       target back on, or a card number in an API call's parameters is not hidden.
>       [Details](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number)
>     - a class list stored under the org cache key `SchedulableClasses` only because the Scheduled Job editor was slow.
>       [Details](#the-scheduled-job-editor-in-an-org-with-many-apex-classes)
>     - an email sent with `Messaging.SingleEmailMessage` and `setOrgWideEmailAddressId` only because Send Email did
>       not send from the org-wide address. [Details](#send-email-who-the-email-comes-from)

**Kern 1.13: a value a masking rule has hidden is no longer sent or run as its replacement text, and in most cases
KernDX keeps the real value encrypted so a retry still works.** Masking cannot be undone. Until now, a call sent later
from its saved record sent text such as `[CARD_REDACTED]` to the other system, and a chain's next step ran on it.

- KernDX keeps the real value encrypted on the same record for 14 days, and uses it. A queued call, a Retry on an
  issue and a chain's next step send or run the real value, while the record shows only the mask.
- When the value was not kept, or can no longer be used, KernDX refuses and says why: the call is saved as Aborted,
  the Retry is refused, or the chain run ends Failed before its next step.
- The new field Reusable Data Protection on API Call, API Issue and Async Chain Execution says which records a rule
  masked, and which keep the real value encrypted.
- The feature is on after the upgrade, with nothing to set up. The feature flag `KeepHiddenValuesForReuse_Enabled`
  switches it off.

Read more: [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
and [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works).

**Kern 1.13: users see only what they may read and run, and a save keeps its access level to the end.** Some code and
settings that worked in 1.12 are now refused. The box above says what to check.

- `createForm` and the components that read field details leave out every object and field the user cannot read.
- `searchLookup` runs your `IF_Search` class only for a user who has access to that class.
- The access level of a save through `kern.DML_Transaction` cannot be changed while the save runs.
- Records are masked when a trigger is bypassed, and a switched-off inbound API refuses a repeated or mocked request.

Read more: [Components: a user sees only what they may read and run](#components-a-user-sees-only-what-they-may-read-and-run),
[Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs),
[Data masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed) and
[Inbound APIs: a switched-off API and repeated or mocked requests](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests).

**Kern 1.13 fixes saves and jobs that failed: Retry Selected on many inbound issues, large queued jobs of outbound
calls, and formulas that give no answer.**

- A Retry Selected job stops before it runs out of its limits, and the rest continues in a new job. This was a known
  issue in 1.12 ([kerndx#39](https://github.com/JVB-Consulting/kerndx/issues/39)).
- A queued job of outbound calls sends at most 22 calls, so KernDX's own saves stay under the limit of 150 save
  statements.
- A formula that gives no answer (null) for a record counts as not true, so the save goes through.
- The card rule no longer hides a time in milliseconds as a card number, so a test that used the current time no
  longer fails at random.
- The Scheduled Job editor opens quickly in an org with many Apex classes.

Read more: [Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues),
[Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit),
[Trigger actions and validation rules: a formula that gives no answer](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer),
[Data masking: a time in milliseconds is not hidden as a card number](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number)
and [The Scheduled Job editor in an org with many Apex classes](#the-scheduled-job-editor-in-an-org-with-many-apex-classes).

**Kern 1.13: the Send Email Flow action sends from the org-wide address you give it.** Until now, every email came
from the running user's own address, so people outside your org could see it
([kerndx#84](https://github.com/JVB-Consulting/kerndx/issues/84)).

- A named address that your org does not have, or has not verified, is now refused, and nothing is sent.
- Salesforce decides whether the running user may use the address. When it says no, nothing is sent either.
- Sender Org Wide Email Address is now optional. Leave it empty to send from the running user.

Read more: [Send Email: who the email comes from](#send-email-who-the-email-comes-from).

---

## Table of Contents

<details>
<summary>Expand</summary>

1. [The headlines](#the-headlines)
2. [At a glance](#at-a-glance)
3. [Behaviour changes at a glance](#behaviour-changes-at-a-glance)
4. [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
    - [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)
5. [Data masking: a time in milliseconds is not hidden as a card number](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number)
6. [Inbound APIs: a switched-off API and repeated or mocked requests](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests)
7. [Data masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed)
8. [Data masking: a long JSON body with a very large number](#data-masking-a-long-json-body-with-a-very-large-number)
9. [The package masking tests in an org that changed a shipped rule](#the-package-masking-tests-in-an-org-that-changed-a-shipped-rule)
10. [Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues)
11. [Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit)
12. [The Scheduled Job editor in an org with many Apex classes](#the-scheduled-job-editor-in-an-org-with-many-apex-classes)
13. [Send Email: who the email comes from](#send-email-who-the-email-comes-from)
14. [Your tests: a mocked query with an empty list](#your-tests-a-mocked-query-with-an-empty-list)
15. [Logging from a Flow: flood control](#logging-from-a-flow-flood-control)
16. [Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs)
17. [Components: a user sees only what they may read and run](#components-a-user-sees-only-what-they-may-read-and-run)
18. [Logging from components: limits on one send](#logging-from-components-limits-on-one-send)
19. [Trigger actions and validation rules: a formula that gives no answer](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer)
20. [Known issue: a card number or a secret in a call's web address](#known-issue-a-card-number-or-a-secret-in-a-calls-web-address)
21. [Changes that can affect code you have written](#changes-that-can-affect-code-you-have-written)
    - [The access level of a save cannot be changed while the save runs](#the-access-level-of-a-save-cannot-be-changed-while-the-save-runs)
    - [Calls with a value a masking rule has hidden](#calls-with-a-value-a-masking-rule-has-hidden)
    - [More SOQL queries when you send API calls](#more-soql-queries-when-you-send-api-calls)
    - [A save in an outbound handler's onSuccess()](#a-save-in-an-outbound-handlers-onsuccess)
    - [A formula that gives no answer, and UTIL_FormulaFilter.filter()](#a-formula-that-gives-no-answer-and-util_formulafilterfilter)
    - [Retry Selected: the job in jobId is only the first job](#retry-selected-the-job-in-jobid-is-only-the-first-job)
    - [A mocked query with an empty list returns no record](#a-mocked-query-with-an-empty-list-returns-no-record)
    - [A test that mocks a switched-off inbound service is refused](#a-test-that-mocks-a-switched-off-inbound-service-is-refused)
    - [A test that saves records under a trigger bypass gets masked values](#a-test-that-saves-records-under-a-trigger-bypass-gets-masked-values)
    - [Send Email from Apex](#send-email-from-apex)
22. [Guides corrected](#guides-corrected)
    - [What the secret-keys rule does not read](#what-the-secret-keys-rule-does-not-read)
    - [What a mocked query does not check](#what-a-mocked-query-does-not-check)
    - [What an entry formula does when no record matches](#what-an-entry-formula-does-when-no-record-matches)
23. [Find what you need in the docs faster](#find-what-you-need-in-the-docs-faster)
24. [Upgrading & compatibility](#upgrading--compatibility)

</details>

---

## At a glance

Find your row, read across, and follow the link for more.

| # | What's new | Who it's for | In one line |
|---|------------|--------------|-------------|
| 1 | **[A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)** | Admins · Developers | A value a masking rule hides in a call's parameters or a chain's context is kept encrypted on the record for 14 days, so a queued call, a Retry or the next step still sends or runs the real value |
| 2 | **[Values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)** | Admins · Developers · Security | KernDX no longer sends or runs a rule's replacement text in place of the value the rule hid: it refuses and says why, and the new Reusable Data Protection field shows which records a rule masked |
| 3 | **[A time in milliseconds is not a card number](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number)** | Admins · Developers · Security | The card rule no longer hides a 13-digit number that starts with 0, 1, 2 or 3, such as a time in milliseconds |
| 4 | **[Inbound APIs that are switched off](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests)** | Admins · Developers | A switched-off inbound API refuses a repeated request and a mocked request with HTTP 400, as it refuses every other request |
| 5 | **[Masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed)** | Admins · Developers · Security | Records are masked before insert and before update also when a trigger is bypassed. The trigger's actions are still skipped |
| 6 | **[A long JSON body with a very large number](#data-masking-a-long-json-body-with-a-very-large-number)** | Admins · Security | A JSON-key rule no longer fails on a long JSON value that holds a number Apex cannot hold |
| 7 | **[Package masking tests after a shipped rule changes](#the-package-masking-tests-in-an-org-that-changed-a-shipped-rule)** | Admins · Developers | The package's own tests no longer fail when you changed a shipped masking rule or target |
| 8 | **[Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues)** | Admins · Support · Developers | A Retry Selected job stops before it runs out of its limits, and the rest continues in a new job. The 1.12 known issue is fixed |
| 9 | **[A queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit)** | Admins · Developers | A queued job of outbound calls sends at most 22 calls, so KernDX's own saves stay under the limit of 150 save statements |
| 10 | **[The Scheduled Job editor](#the-scheduled-job-editor-in-an-org-with-many-apex-classes)** | Admins | The editor opens quickly in an org with many Apex classes, searches class names as you type when your org has a class type resolver, and says why it refuses a name |
| 11 | **[Send Email from an org-wide address](#send-email-who-the-email-comes-from)** | Admins · Developers · Security | The Send Email Flow action sends from the org-wide address you give it, refuses one your org does not have or has not verified, and the address may now be left empty to send from the running user |
| 12 | **[A mocked query with an empty list](#your-tests-a-mocked-query-with-an-empty-list)** | Developers | In a test, a mocked query built from an empty list returns no record, as the real query does |
| 13 | **[Flood control in a Flow](#logging-from-a-flow-flood-control)** | Admins · Developers | The two Flow log actions have a new optional Fingerprint input, so repeats of one problem no longer fill the log |
| 14 | **[The access level while a save runs](#saves-the-access-level-while-a-save-runs)** | Developers · Security | The access level of a save cannot be changed while the save runs, and a save by the test data builders outside a test is recorded in the bypass audit |
| 15 | **[Components show only what a user may read and run](#components-a-user-sees-only-what-they-may-read-and-run)** | Admins · Developers · Security | `createForm` leaves out what the user cannot read, and `searchLookup` runs your search class only for users who have access to it |
| 16 | **[Limits on one send of the component logger](#logging-from-components-limits-on-one-send)** | Developers | The server saves at most 100 entries from one send, and reads nothing from a send longer than 500,000 characters |
| 17 | **[A formula that gives no answer](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer)** | Admins · Developers | A formula that gives no answer (null) counts as not true, so the save goes through |
| 18 | **[Known issue: a call's web address](#known-issue-a-card-number-or-a-secret-in-a-calls-web-address)** | Admins · Security | The shipped card rule and secret-key rule do not read an API call's web address |
| 19 | **[Guides corrected](#guides-corrected)** | Everyone | The Data Masking, Selectors and Triggers guides now say what a rule, a mock and an entry formula do not do |
| 20 | **[Find what you need in the docs faster](#find-what-you-need-in-the-docs-faster)** | Everyone | The instructions for AI coding agents and the guides name three more features |

---

## Behaviour changes at a glance

Every change that can affect code, configuration or a check you own, and what to do about it. Each row links to the
full explanation.

| Area | What changed | What to do | Read more |
|------|--------------|------------|-----------|
| Data masking | A queued, batched or retried outbound call whose saved parameters hold a value a rule hid is not sent: it is saved as Aborted. Retry and Retry Selected on such an outbound issue are refused, a chain run whose context holds one ends Failed before its next step, an inbound repeat of such a call gets HTTP 409, and its replay is refused. In most cases the real value is kept encrypted instead, and nothing is refused | Add **Reusable Data Protection** to your page layouts. Before the upgrade, abort calls at Queued or Retry whose parameters hold a rule's replacement text. If work is refused, start it again from the real data | [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record) |
| Data masking | A target that covers every field no longer masks five identifier fields: an API issue's Idempotency-Key, the Triggering Record Id of an API call and of an API issue, and a chain run's deduplication key and chain name | If your org puts a sensitive value in one of them, add a masking target that names that field | [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record) |
| Data masking | A `CreditCard` rule, the shipped `MaskPaymentCard` included, no longer hides a number of exactly 13 digits that starts with 0, 1, 2 or 3, such as a time in milliseconds, when it is among the first 50 long numbers in one value. Until now about one in ten such numbers passed the Luhn check (the checksum built into card numbers) and was saved as `[CARD_REDACTED]` | Only if your data holds South African identity numbers: add your own `Regex` mode rule that hides them, with a target on each object where the card rule runs. If you switched off the shipped card target on API Call to work around this, you can switch it back on | [Data masking: a time in milliseconds is not hidden as a card number](#data-masking-a-time-in-milliseconds-is-not-hidden-as-a-card-number) |
| Send Email | `kern.FLOW_SendEmail` sends from the org-wide address in Sender Org Wide Email Address, not from the running user. A named address your org does not have, or has not verified, is refused, and a user Salesforce does not allow to use the address gets Salesforce's message; in both cases nothing is sent and Send Successful is false. The input is now optional: an empty address sends from the running user. When Salesforce stops a send, Errors holds Salesforce's own sentence instead of "Flow Invocation Failed: An unhandled fault has occurred..." | Check that each address your flows name exists, is verified and may be used by the users who run them. Leave the address empty where you passed another address to mean the running user. Check Send Successful, not the words in Errors | [Send Email: who the email comes from](#send-email-who-the-email-comes-from) |
| Components | `searchLookup` runs your `IF_Search` class only for a user who has that class through their profile, a permission set or group (not one switched on in a session), or Author Apex. Other users get an error | Add each search class of yours to the profile or a permission set of the users who search with it | [Components: a user sees only what they may read and run](#components-a-user-sees-only-what-they-may-read-and-run) |
| Data masking | Records are masked before insert and before update also under a trigger bypass. A `BlockDml` rule that fails now refuses a bypassed save | If a data load or a job relied on a bypass to save values without masking, use one of masking's own switches | [Data masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed) |
| Saves | While `commitWork` runs, `kern.DML_Transaction.setAccessLevel` throws a `kern.UTIL_Exceptions.IllegalStateException`, and the level stays as it was. This covers a call from the five save hooks and from any method a hook calls | Set the level before you call `commitWork`, or in an override of `commitWork(Boolean enforceSharing)` before `super.commitWork` | [Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs) |
| Outbound calls | A queued job of outbound calls, from the Invoke Callout Asynchronously flow action or Retry Selected, sends at most 22 calls, so KernDX's own saves stay under the limit of 150 save statements. A larger `BatchSize__c` on the `kern_FLOW_CallApiAsync` record is lowered to 22, so the same calls take more jobs (more queued Apex jobs a day and a longer chain), even where your calls succeed and the larger size worked. A very large single run moves to one chain of jobs sooner, as it already does at the default of 20 | Nothing, unless your handler, or your own flow or trigger, saves records on each call: those saves are not counted in the 22. Then lower `BatchSize__c` by the sum in the Web Services guide | [Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit) |
| Data masking | A value a masking rule hides in an outbound call's parameters or a chain run's context was thrown away in 1.12. It is now kept encrypted on the record for 14 days, by default. A service with Resolve Issues on reads your org's key row once in a transaction, on a successful send: one more SOQL query | Nothing to set up. If you do not want real values kept, untick **Is Active** on the feature flag `KeepHiddenValuesForReuse_Enabled`. If a test counts the SOQL queries of such a send, allow one more | [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works) |
| Retry Selected | The job in `jobId` is now only the first job: a job passes on the inbound requests it did not reach to a new job. The warning `N API issue(s) deferred: callout budget exhausted` is replaced by `N API issue(s) continue in a new job: this job can make no more callouts` | If a flow or Apex of yours waits for the job in `jobId`, read the Status of the issues instead. If a log alert of yours matches the old warning text, change it | [Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues) |
| Trigger actions and validation rules | A formula that gives no answer (null) on a blank field counts as not true. The action skips that record, or the rule does not fire, and the save goes through. A direct call of `kern.UTIL_FormulaFilter.filter()` leaves the record out and no longer throws | Check entry formulas that compare dates, and formulas written as `NOT(CONTAINS(...))` or `NOT(BEGINS(...))` | [Trigger actions and validation rules: a formula that gives no answer](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer) |
| API calls | Saving API calls at Queued uses one more SOQL query for each batch of up to 200 calls saved, and one for each batch in the background job that sends them. A call your code handed to `kern.API_Dispatcher.execute` or to an API flow action can now be refused when your code updates it in user mode. A call whose Id has no saved call behind it ends Aborted | Allow for the extra queries in tests that count them. Do not save such calls yourself. In a test, insert a call before you hand it over, or hand over a call with no Id | [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record) |
| Inbound APIs | While an off switch is on for an inbound service, a repeat of a completed request and a mocked request get HTTP 400 with the switch's error, as every other request does. A refused repeat writes no issue, and `IsIdempotencyHit__c` is ticked on it | In a test that mocks a switched-off service, switch it back on or expect the refusal. A report that reads `IsIdempotencyHit__c` should read the call's status too | [Inbound APIs: a switched-off API and repeated or mocked requests](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests) |
| Components | `createForm` leaves out objects and fields the user cannot read and shows a message in their place. Its "field is not valid" warning shows only to users with Customize Application | Set up and check new forms as a user with Customize Application | [Components: a user sees only what they may read and run](#components-a-user-sees-only-what-they-may-read-and-run) |
| Testing | A mocked query whose condition is built from an empty list (`isIn()` or `includes()`) returns no record, and `count()` returns 0. Until now it returned every mock record | Give the list the values the test means to match, or expect no record | [Your tests: a mocked query with an empty list](#your-tests-a-mocked-query-with-an-empty-list) |
| Logging | Outside a test, a save by `kern.TST_Builder` or by the `kern.TST_Factory` methods that save users and permission set assignments writes one bypass entry for each object it saves | If you fill sandboxes from a script with the builders, expect these entries, with `AnonymousBlock` as the caller | [Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs) |
| Components | The server saves at most 100 log entries from one send of the component logger, and reads nothing from a send longer than 500,000 characters. One warning entry says what happened | Nothing: `utilityLogger` sends every 20 entries | [Logging from components: limits on one send](#logging-from-components-limits-on-one-send) |
| Scheduled jobs | With a class type resolver, your `public` Schedulable classes are no longer in the editor's first list: type two characters or more to search for them. A list stored under the org cache key `SchedulableClasses` is now added to the first list instead of replacing it. KernDX no longer keeps a class list in the org Platform Cache | Type the class name. Reload the page to see a class you have just deployed | [The Scheduled Job editor in an org with many Apex classes](#the-scheduled-job-editor-in-an-org-with-many-apex-classes) |

---

## Data masking: values a rule has hidden in a saved record

**Changed: KernDX no longer sends or runs a rule's replacement text in place of the value the rule hid.** Masking
cannot be undone, so a value the rule replaced, such as a card number saved as `[CARD_REDACTED]`, is gone.

Until now, a call sent later from its saved record sent the replacement text to the other system, and a chain's next
step ran on it. Now the framework refuses and says why.

In most cases it no longer needs to refuse: KernDX keeps the real value encrypted on the record and uses it (see
[A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)).
What follows is what happens when the value was not kept. When a kept value can no longer be used, the same refusals
happen, but the reason comes from the label `HiddenValue_NoLongerUsableReason`, and the Chain Monitor's Retry stays on
and refuses when you press it.

What changed:

- **A queued, batched or retried outbound call** whose saved parameters hold a hidden value is not sent. It is saved as
  **Aborted**, with no next retry, and its error says "This call was not sent." followed by the reason. An issue is
  written when the service's API setting logs issues.
- **A saved call of the generic HTTP client** (`kern.UTIL_HttpClient`, with no handler) gets no issue, because the
  setting that asks for one is inside the refused parameters. Its call record says why. A call made through a handler
  (`useHandler(...)`) gets an issue when the handler's own API setting logs issues.
- **Retry and Retry Selected on an outbound issue** whose saved parameters hold a hidden value are refused: "This issue
  was not retried."
- **A chain run** whose saved context holds a hidden value ends **Failed** before its next step, with the error "The
  chain stopped before its next step." followed by the reason. The Chain Monitor switches off its Retry and Restart
  and shows why.
- **A repeat of an inbound request** with the same Idempotency-Key, whose first call holds a hidden value, gets HTTP
  409 instead of the stored response. A replay of such an inbound request is refused: "This request was not run
  again."
- **New field: Reusable Data Protection** (`ReusableDataProtection__c`) on API Call, API Issue and Async Chain
  Execution. **Masked** means a rule hid a value in the data the framework sends again or runs from; a value masked
  only in a logged request or response does not set it. You can filter list views and reports on it. Its other value,
  **Encrypted**, means the real value is kept encrypted on the record (see
  [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works)).
- **Five identifier fields are no longer masked by a target that covers every field:** an API issue's Idempotency-Key,
  the Triggering Record Id of an API call and of an API issue, and a chain run's deduplication key and chain name. The
  framework finds its own records by them, so a long number there is now stored as it was given. A target that names
  one of these fields still masks it.
- **One more query when you send API calls through KernDX.**
  - Inserting API calls at **Queued**, or updating them to **Queued**, which starts KernDX's flow, now uses one extra
    SOQL query in your transaction for each batch of up to 200 calls saved, and one for each batch in the background
    job that sends them. Each scheduled retry of a failed call uses one extra query in KernDX's scheduled transaction
    and one in that job. Each reads only the calls' Id and Reusable Data Protection.
  - Handing calls to `kern.API_Dispatcher.execute` or to the Invoke Callout Asynchronously flow action costs the same,
    unless the calls are new or your own query already read Reusable Data Protection. A call your query read without
    that field costs one query in all.
  - A call built from its Id, or read by a flow's Get Records with chosen fields that leave the field out, costs one
    more query when a rule masked its saved call and it carries one of the saved texts.

Each refusal ends with the same reason, from the label `HiddenValue_Reason`: the real value is no longer stored; send
or start the work again from its source.

**What to check after upgrading:**

- Add **Reusable Data Protection** to your API Call, API Issue and Async Chain Execution page layouts. An upgrade does
  not change a layout already in your org. KernDX's own record pages already show the field.
- Records masked before the upgrade have a blank field and cannot be told apart from clean ones.
- If you have not upgraded yet: look at API calls at **Queued** or **Retry** for a rule's replacement text, such as
  `[CARD_REDACTED]`, in their request parameters. Such a call was saved before the field existed, so it is still sent
  with that text in place of the value. Abort it and send it again from the real data.
- If an outbound call, an issue retry or a chain run is now refused, start the work again from the real data. If it
  keeps happening, change the form of the value, or keep it out of call parameters and chain contexts.
- If your org puts a sensitive value in one of the five identifier fields, add a masking target that names that
  field.
- If your code updates, in user mode, a call it handed to `kern.API_Dispatcher.execute` or to an API flow action, that
  update can now be refused with `CANNOT_INSERT_UPDATE_ACTIVATE_ENTITY` and "fields being inaccessible ...
  ReusableDataProtection__c". Do not save the call yourself: API call records are KernDX's own log, and KernDX saves
  them.
- If your code saves a call, sends it from the record it still holds in a variable, and sends that same record again
  after the send fails: the second send is now refused when a masking rule hid a value in the saved call, and the
  call ends **Aborted**. KernDX cannot tell that the record's values are still real, so it stops rather than risk
  sending a masked value. Before 1.13 it went out with the real value. Build the call again from your own data
  instead. A clean call re-sent this way is still sent.
- A call that carries an Id with no saved call behind it, such as a test call built with `withoutInsertion(true)` and
  handed to `kern.API_Dispatcher.execute`, now ends **Aborted** as refused. Before 1.13 it was sent. In a test, insert
  the call before you hand it over, or hand over a call with no Id.

Read more: [What happens when a rule hides a value KernDX needs later?](../docs/Data%20Masking%20-%20Guide.md#what-happens-when-a-rule-hides-a-value-kerndx-needs-later)
in the Data Masking guide.

### A hidden value is kept encrypted, so a retry still works

**New: when a masking rule hides a value in data KernDX uses again, KernDX keeps the real value encrypted on the same
record for 14 days, and uses it.** A queued call, a Retry on an issue and a chain's next step send or run the real
value, while the record shows only the mask. It is on after the upgrade, with nothing to set up.

What changed:

- **Where a value is kept:** the parameters of an outbound API call and of an outbound API issue, and the context of
  a chain run. Nothing on the inbound side is kept.
- **Three new hidden fields hold it:** **Hidden Request Parameters** (`HiddenRequestParameters__c`) on API Call and on
  API Issue, and **Hidden Context Data** (`HiddenContextData__c`) on Async Chain Execution. They are on no page layout.
  The text is encrypted with AES-256 and a check against changes, with one key for your org, made the first time a value
  is kept and stored in a protected setting of the package.
- **The record says Encrypted** in its **Reusable Data Protection** field. Encrypted does not mean "ready to retry":
  once the value can no longer be used, the record still says Encrypted and is refused.
- **14 days, fixed,** from the moment the value was first kept. The issue of a failed call and the call of a Retry
  carry the same moment, so a Retry never starts the 14 days again.
- **When the work ends, the copy is emptied** and the record says Masked: a call saved Completed, Failed or Aborted,
  an issue saved Resolved (Dismiss does this too), a chain run saved Completed or Aborted.
- **A new refusal reason,** from the new label `HiddenValue_NoLongerUsableReason`, when the 14 days have passed, the
  value does not belong to this record (for example, its masked parameters were edited), the key is missing, or
  masking is switched off: "... The real value was kept encrypted, but it can no longer be used ... Send or start the
  work again from its source."
- **The value is only masked, and the work is refused as in the section above,** when the record is inbound, its work
  ends in the same save, the text is too long for the hidden field, the switch is off, or the key cannot be read or
  made.
- **Chain Monitor:** Retry is on for a Failed run that says Encrypted. Restart stays off for any run with a hidden
  value, because a restart starts from the run's first context, which is not kept.
- **The switch:** the feature flag **Keep Newly Hidden Values for Reuse** (`KeepHiddenValuesForReuse_Enabled`), on by
  default. Off, a newly hidden value is only masked; a value already kept is still used.
- **One more query for services with Resolve Issues on.** The first successful call of such a service in a
  transaction reads your org's key row: one SOQL query, even in an org that never kept a value. Until now it read none.

**What to check after upgrading:**

- **A kept value past its 14 days is not removed on its own.** It stays encrypted on its record until the record's
  work ends or the record is deleted, and every read refuses it. If you want it gone sooner: press **Dismiss** on open
  API issues you will not retry, abort Stalled chain runs, or purge old API calls, API issues and chain runs on a
  schedule with `kern.SCHED_PurgeRecords`. A deleted record stays in the Recycle Bin until the bin is emptied.
- **If you do not want real values kept,** untick **Is Active** on the feature flag record
  `KeepHiddenValuesForReuse_Enabled`. A retry or next step from a record with a newly hidden value is then refused, as
  in the section above.
- **Before you switch on a new masking rule,** let open retries of the services it affects finish, or dismiss them. A
  rule that matches the masked text of a record that keeps a value makes a later retry send that text with the masks
  in it.
- **If a service makes its own Idempotency-Key from the request,** the first send, made from the request your code has
  just built, and a later send of the same request from its saved call now get two different keys, because the key of
  a kept call is made from the masked text. Stamp your own key when the other system must see one key for every
  attempt.
- **If a test checks the number of SOQL queries** of a transaction that sends calls of a service with **Resolve
  Issues** on, allow one more.
- **Who can see the encrypted text:** users with the System Administrator profile (an install for administrators gives
  that profile read and edit access to the three fields), anyone who holds the Kern Administrator permission set (the
  set has View All Fields on these objects), and any export of those fields. It cannot be read without the key.

Read more: [When does KernDX keep the real value?](../docs/Data%20Masking%20-%20Guide.md#when-does-kerndx-keep-the-real-value)
in the Data Masking guide, and [Automatic resolve](../docs/Web%20Services%20-%20Guide.md#automatic-resolve) in the Web
Services guide.

## Data masking: a time in milliseconds is not hidden as a card number

**Fixed: the card rule no longer takes a 13-digit number that starts with 0, 1, 2 or 3 for a card number.** A time
in milliseconds, such as `Datetime.now().getTime()`, has 13 digits. About one in ten passes the Luhn check (the
checksum built into card numbers), so the shipped rule `MaskPaymentCard` saved it as `[CARD_REDACTED]`, and a test
that used the current time could fail at random.

What changed:

- A number of exactly 13 digits that starts with 0, 1, 2 or 3 is no longer hidden. No card brand in the published
  lists of card number ranges issues a 13-digit number that starts with those digits.
- A time in milliseconds starts with 1 until May 2033, with 2 until January 2065 and with 3 until October 2096. So
  a time in milliseconds that stands on its own, with no other digit joined to it by a space or a hyphen, is left
  alone when it is among the first 50 numbers the rule's pattern finds in the value (with the shipped pattern, runs
  of 13 to 19 digits).
- A South African identity number (13 digits with a Luhn check digit, starting with the last two digits of the
  holder's birth year) is no longer hidden when its holder was born from 2000 to 2039, or before 1940. The numbers of
  holders born from 1940 to 1999 are still hidden. KernDX ships no rule for South African identity numbers (see
  **What to do**).
- Numbers of 14 to 19 digits, and 13-digit numbers that start with 4 to 9, are checked as before, by the Luhn check
  alone. About one in ten of those that are not cards still passes it and is hidden.
- One limit stays: with the `MaskPaymentCard` pattern, a single space or hyphen joins the digits on both sides into
  one number of up to 19 digits, so `19 1795087137000` is read as one number of 15 digits and judged by the Luhn
  check alone.
- A second limit stays: in a value with more than 50 numbers the rule's pattern finds (with the shipped pattern, runs
  of 13 to 19 digits), every number after the first 50 is hidden without any check. A number that is left alone still
  counts as one of the 50, so in a list of 60 times in milliseconds the last 10 are hidden.
- A third limit stays: a card number written straight after another long number, joined to it by a space or a hyphen
  (for example, a time in milliseconds followed by a card written in groups of four), is read with it as one longer
  number. When that longer number fails the Luhn check, the whole card is saved readable. Keep such numbers apart in
  the values KernDX masks.
- Every rule in the `CreditCard` mode works this way, your own rules included. No rule or target record changes.

**A number the card rule still hides in a call's parameters:** a call sent later from its saved record (queued,
batched or retried) is no longer sent with `[CARD_REDACTED]` in place of the number. In most cases KernDX keeps the
real number encrypted and sends that; when it cannot, the call is saved as Aborted, with a message that says why (see [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)).
Keep numbers of 14 to 19 digits, and 13-digit numbers that start with 4 to 9, out of an outbound call's parameters.

**What to do:** most orgs need to do nothing after the upgrade. You must act if your org holds South African identity
numbers.

- If your data holds South African identity numbers, add your own rule in `Regex` mode that hides them, and a target
  for it on each object where the card rule runs. Until 1.13, the card rule hid every one of them. From 1.13 it leaves
  alone those that start with 0 to 3 (holders born from 2000 to 2039, or before 1940). Until you add the rule, those
  numbers are saved readable.
- If you switched off the shipped card target on API Call and added the card rule on the body fields only, to work
  around this, you can switch the shipped target back on. Until you do, a card number in an API call's parameters
  is not hidden.
- If you store a time or another long number in text that KernDX masks, and you choose its format, store a time as
  ISO 8601 text (`2026-11-27T14:32:17Z`) or as whole seconds (10 digits). Neither is read as a card number on its
  own.

Read more: [Which numbers does a card rule leave alone?](../docs/Data%20Masking%20-%20Guide.md#which-numbers-does-a-card-rule-leave-alone)

## Inbound APIs: a switched-off API and repeated or mocked requests

**Changed: a switched-off inbound API now refuses a repeated request and a mocked request.** Until now, such an API
still sent the stored answer to a repeat of a completed request, the HTTP 409 answer to a key reused with another body,
or a mock answer.

What changed:

- When an off switch is on for an inbound service, every request gets HTTP 400 with the switch's error, and its call
  is saved as Aborted. The off switches are the ones the Web Services guide lists under "Disabling APIs" for all
  APIs, for inbound APIs and for one service, and the service's Required Feature Flag.
- A repeat of a completed request gets no stored answer and no 409. It writes no issue, and its call is marked as a
  repeat (`IsIdempotencyHit__c`). When you switch the API back on, the next repeat gets the stored answer again.
- No mock answer is sent: not from a mock in a test, not from the API Test Harness, and not through the mock feature
  flags.
- `IsIdempotencyHit__c` is now also ticked on a refused repeat. Its description says so. On an upgraded org the
  field's help text keeps its earlier wording, because an upgrade does not change the help text of a field that is
  already installed.

**What to check after upgrading:**

- A test that mocks a switched-off inbound service now gets the refusal. In the test, switch the service back on
  first (for example, make the service active, or set the feature flag or the `ApiRuntimeSwitch__c` setting back), or
  change the test to expect HTTP 400 and the switch's error.
- The API Test Harness gets the same refusal when a feature flag or the `ApiRuntimeSwitch__c` setting switches the
  service off. The harness lists only active services, so an inactive service cannot be picked there.
- A report or a check that reads `IsIdempotencyHit__c` as "the stored answer was sent" now also counts refused
  repeats. Read the call's status too: a ticked call saved as Aborted did not get the stored answer.

Read more: [Disabling APIs](../docs/Web%20Services%20-%20Guide.md#disabling-apis) in the Web Services guide.

## Data masking when a trigger is bypassed

**Changed: records are now masked when a trigger is bypassed.** A trigger bypass (`kern.TRG_Base.bypass`, or the
Trigger Bypass Flow action (`kern.FLOW_BypassTrigger`) on an object) still skips the trigger's actions. Before insert
and before update, the records are now masked, as they are without a bypass.

What changed:

- Masking under a bypass follows the same rules as without one: the `MaskingFramework_Enabled` feature flag is on, and
  one of the object's trigger settings has Apply Masking ticked and Bypass Execution not ticked, and an active masking
  target covers a field on the object.
- The trigger actions and the post-trigger actions are still skipped, as before.
- A masking rule set to `BlockDml` that fails now refuses a bypassed save, as it refuses any other save.

**What to check after upgrading:**

- If a data load or a job relied on a bypass to save values without masking, use one of masking's own switches: turn
  off the `MaskingFramework_Enabled` feature flag, untick Apply Masking on each of the object's trigger settings, or
  tick Bypass Execution on each of the object's trigger settings that has Apply Masking ticked. Bypass Execution also
  skips every trigger action of those settings. A bypass lasts until the end of the transaction; these switches stay as
  you set them, for every user they apply to, until you switch them back.
- In the managed package, the trigger setting of the framework's own objects, such as `ApiCall__c`, is protected and
  you cannot tick Bypass Execution: there, only the feature flag, or making the object's masking targets or their
  rules inactive, switches masking off.
- A test that saves records under a bypass and reads back a field that a masking target covers now gets the masked
  value.

Read more: [The Three Gates](../docs/Data%20Masking%20-%20Guide.md#the-three-gates) in the Data Masking guide.

## Data masking: a long JSON body with a very large number

**Fixed: a long JSON body that holds a very large number is now masked. Nothing to do after upgrading.** In a JSON
value with more than 500 opening brackets, a number outside the range Apex can hold, such as `1e9999999999`, anywhere
other than under a matching key, made a JSON-key rule fail on the value. The value was then handled as the rule's
Failure Action says.

What changed:

- Such a value now goes to the text search. Every plain value under a matching key is masked, and the number is kept
  as written.
- The rule does not fail, under any Failure Action, and it goes on masking the later values of the transaction.
- One case still gets the failure marker: when a matching key in such a value holds an object or a list, the whole
  field is saved as `[MASKING_FAILURE]`. No secret is stored. A value with 500 opening brackets or fewer that holds
  such a number already worked this way.

Read more: [How does a JSON-key rule read a value?](../docs/Data%20Masking%20-%20Guide.md#how-does-a-json-key-rule-read-a-value)

## The package masking tests in an org that changed a shipped rule

**Package tests no longer fail when you change a shipped masking rule.** If you or your admin changed a shipped masking
rule or target (for example, switched a rule off or edited its replacement text), some of the package's own tests used
to fail when you ran all tests in your org. These tests now check copies of the shipped rules that they build
themselves, so your changes no longer fail them. Nothing to do after upgrading.

## Retry Selected on many inbound issues

**Fixed: Retry Selected no longer fails on many inbound issues.** A Retry Selected job now stops before it runs out of
its limits, and the rest continues in a new job. This was a known issue in 1.12
([kerndx#39](https://github.com/JVB-Consulting/kerndx/issues/39)).

What changed:

- Before each replay after the first, a job checks what it has left. When too few DML statements (saves), queries or
  CPU time are left for one more replay, or it can make no more callouts, it stops. The requests it did not reach run
  in a new job.
  Until now, twenty inbound replays in one job could pass the save limit; the job failed, undid its work, and its
  issues stayed Open.
- A job that sent outbound calls replays no inbound request, and passes them on to a new job. A failed replay can no
  longer undo the record of a call that was already sent.
- When a job fails on an error nothing catches, its inbound requests whose issues are still Open run again, one in
  each job, and the requests that were waiting follow. Until now, in a chain of jobs, the requests waiting behind a
  failed job never ran.
- A request that fails in a job of its own does not run again. Its issue stays Open, and the job's error entry in the
  log names it.
- A line of jobs (a job and every new job queued after it) stops at its sixth failed job. The six are counted over
  the whole line; they need not follow one another. An error entry in the log lists the issues left, and they stay
  Open. Select them and press Retry Selected again.
- A job no longer writes the warning `N API issue(s) deferred: callout budget exhausted`. The requests it did not reach
  now run in a new job, and the warning reads `N API issue(s) continue in a new job: this job can make no more
  callouts`. If a log alert of yours matches the old text, change it.

**What to check after upgrading:**

- If you created an Asynchronous Job Setting named `kern_FLOW_CallApiAsync` with a Batch Size of 10 or less only to
  work around this issue, you can delete it. The same setting sets the job size of queued outbound sends, so keep it
  if you also set it to keep those within 120 seconds.
- If an inbound handler calls another system, that call is made again when its request runs again after a failed job.
  Make sure the other system accepts the same request twice.
- If a flow or Apex of yours waits for the job in `jobId` to end, that job is now only the first one. A job that
  sent outbound calls passes its inbound requests to a new job, and a job that stops before a limit passes the rest on.
  Read the Status of the issues to see what was resolved.

Read more: [Running many failed calls again at once](../docs/Web%20Services%20-%20Guide.md#running-many-failed-calls-again-at-once)
in the Web Services guide.

## Outbound calls: a queued job fits the save limit

**Fixed: a queued job of outbound calls sends at most 22 calls, so KernDX's own saves in the job stay under the
Salesforce limit of 150 save statements.** A save statement (DML statement) is one write to the database, or one point
KernDX marks so it can undo a failed save. Until now, a `BatchSize__c` above 22 on the `kern_FLOW_CallApiAsync` record
let one job send up to 100 calls. KernDX uses up to 6 save statements for each call, so a large job could pass the
limit and fail.

What changed:

- The Invoke Callout Asynchronously flow action (`kern.FLOW_CallApiAsync`) and Retry Selected send at most 22 calls in
  one job. A larger `BatchSize__c` is lowered to 22. The default stays 20.
- A job of 22 calls leaves at least 10 save statements unused, on the path where KernDX saves the most.
- The 22 counts KernDX's own saves only. A save your handler, or your own flow or trigger, makes on each call is not
  counted, and it adds to the total on each call.

**What to check after upgrading:**

- Nothing, unless your handler, or your own flow or trigger, saves records on each call. Then lower `BatchSize__c` so
  that this stays at 150 or fewer: 2 for the job (4 for a Retry Selected job), plus the job size times the saves of
  one call (KernDX's 4, or 6 when a call keeps a long value in a file, plus your own).
- If your outbound handler saves records with the running user's permissions, in their own transaction, from
  `onSuccess()`: move that save to `onDMLFinished()`, after `super.onDMLFinished()`. This was already so in 1.12; the
  upgrade does not change it. From `onSuccess()`, the save comes before the next call of a queued job is sent, and
  every later call of the job fails with "You have uncommitted work pending". `onDMLFinished()` runs after every call
  of the job has been sent. It also runs for a call that got an error answer, so check `result.isSuccess` first if
  you save only for a good call. Each such save uses 2 save statements on each call.
  If the running user may not be allowed to save the record, catch the exception the save throws and log it with
  `kern.LOG_Builder`. Otherwise the call, though sent and answered, is marked Failed. With Log Issues on it gets an open
  issue, and with Retry Issues on, pressing Retry on that issue sends it again.
- If you set `BatchSize__c` above 22 on the `kern_FLOW_CallApiAsync` record, your jobs are now smaller. The same calls
  take more jobs: more queued Apex jobs a day, and a longer chain of jobs. This is so even where your calls succeed
  and the larger size worked. A very large single run moves to one chain of jobs sooner, as it already does at the
  default of 20.

Read more: [Asynchronous Callouts from Record-Triggered Flows](../docs/Web%20Services%20-%20Guide.md#asynchronous-callouts-from-record-triggered-flows)
in the Web Services guide.

## The Scheduled Job editor in an org with many Apex classes

**Fixed: the Scheduled Job editor opens quickly in an org with many Apex classes.** Opening the editor no longer loads
every Apex class in your org, and a class that does not compile no longer empties the Class Name suggestions.

What changed:

- Class Name opens with the framework's Schedulable classes and your `global` ones. The editor reads them from the
  table where Salesforce records which classes implement Schedulable, so it loads no class and creates none.
- If your org has a class type resolver (a `ClassTypeResolver__mdt` record), your `public` Schedulable classes are no
  longer in that first list. Type two characters or more of a name instead: after a short pause, the field searches
  the class names, checks up to ten matching names at a time, and suggests each one that can be scheduled. When
  more names match, it says `More classes match. Keep typing to narrow the search.` With no resolver, the field does
  not search. You can always type a full name.
- The search also finds your classes in your org's own namespace, and the classes of other installed packages that
  your resolver can reach. They are found as you type and shown with their namespace in front, such as
  `yourns.ClassName`. You can also type a name with its namespace, such as `yourns.Class`, to search that namespace
  only. In an org with large installed packages, the first names the search finds may be other packages' classes that
  cannot be scheduled: the field checks them, drops them and does not ask about them again, so keep typing to narrow
  the search. When KernDX is installed as a package, its own classes are not searched: the first list already holds
  every one you can schedule. A class with the same name as one the field already shows or has refused is not
  suggested, even in another namespace: type its full name.
- The field shows when it is working, with a small spinner and a line of text: `Loading classes…` while the first
  list loads, `Looking for more classes…` while it searches, and `Checking class…` while it checks a name you typed or
  picked.
- When a name is refused, the field now says why: no class has that name, KernDX cannot see the class (it is not
  `global` and no resolver finds it), the class does not compile (with the first line of Salesforce's error), or the
  class cannot be scheduled (it does not implement Schedulable, or it is abstract).
- Save waits until the check of a class name has answered. Until now, a name could be saved while it was still being
  checked.
- A class that cannot be created, such as an abstract class the search finds, can now be suggested. Picking it is
  refused at the field, with the reason.
- No constructor of a Schedulable class runs when the editor opens or while you type. It runs once you pick or type
  the class's name, when the editor reads the parameters the class declares.
- KernDX no longer keeps a class list in the org Platform Cache for eight hours. Your browser keeps the list the field
  opens with: reload the page to see a class you have just deployed.
- A user who may not create or edit Scheduled Job records gets no class list.
- The editor reads the job runner's state in a request of its own, so a slow class list no longer keeps Execution mode
  closed. While it waits for that state, it no longer says you need the Manage Job Runner permission. If it cannot read
  the state, it says `The job runner could not be checked. Reload the page to try again.`

**What to check after upgrading:**

- If your org stores a list of class names under the key `SchedulableClasses` (with
  `kern.UTIL_Cache.org().put('SchedulableClasses', ...)`), it still works: its names are now added to the list the
  field opens with, instead of replacing it. If you stored it only because the editor was slow, you can stop.
- The class list Kern 1.12 stored under that key stays in the org cache for up to eight hours after the upgrade. Until
  it expires, its names are added to the suggestions too.

Read more: [Your class is not in the list](../docs/Fast%20Start%20-%20Scheduled%20Jobs.md#your-class-is-not-in-the-list-type-its-name)
in the Scheduled Jobs Fast Start.

## Send Email: who the email comes from

**Fixed: the Send Email Flow action sends from the org-wide address you give it.** `kern.FLOW_SendEmail` now sends from
the address in Sender Org Wide Email Address. Until now, every email came from the running user's own address,
whatever you passed, so people outside your org could see that user's address
([kerndx#84](https://github.com/JVB-Consulting/kerndx/issues/84)). An org-wide email address is a shared address, such
as a support address, that you add in Setup, Organization-Wide Addresses.

What changed:

- Upper and lower case in the address do not matter, and spaces around it are ignored.
- The request is refused, and nothing is sent, when the address is not one of your org's org-wide email addresses,
  or when it is not verified. Send Successful is false, and Errors names the address and says which of the two it
  is. A flow that does not read the action's output will not notice, so check Send Successful.
- An org-wide email address can be limited to some profiles and permission sets in Setup. Salesforce decides
  whether the running user may use it. When the user may not, nothing is sent, Send Successful is false and Errors
  holds Salesforce's message. A record-triggered flow that calls the action still saves its record.
- The email is sent as the running user, so the user needs access to the related record and to the email template.
  A request whose related record the user cannot see fails, and Errors says why. A user without the Run Flows
  permission can still send, from a record-triggered flow or from Apex.
- With standard activity logging (Use Standard Activity Logging on), Salesforce saves the activity with the running
  user's own rights, so that user needs to be able to create it. With it off, KernDX saves its own activity as before.
- Sender Org Wide Email Address is now optional, so a flow can leave it empty. An empty address sends from the
  running user, as before. Salesforce drops an email from a running user whose own address is not verified, without
  an error. To avoid this, name a verified org-wide email address.
- When Salesforce cannot send, Errors holds Salesforce's own sentence, for example "Looks like you don't have
  permission to use this organization-wide email address...", or a KernDX message when Salesforce gives no reason.
  No failed flow interview is left, but Salesforce still emails your admin its flow error notice for each send it
  stops.

**What to check after upgrading:**

- If a flow passed the running user's own address, or any address that is not an org-wide email address, to mean
  "send from the running user", that request is now refused. Leave Sender Org Wide Email Address empty instead.
- If you sent such email with `Messaging.SingleEmailMessage` and `setOrgWideEmailAddressId` only to work around this,
  you can call `kern.FLOW_SendEmail` with the org-wide address instead.
- If a flow or Apex class of yours looked for the old start of a failed send's Errors, "Flow Invocation Failed: An
  unhandled fault has occurred...", check that Send Successful (`success`) is false instead.

Read more: [Email from Flows](../docs/Utilities%20-%20Guide.md#email-from-flows-flow_sendemail) in the Utilities
guide, "Who the email comes from".

## Your tests: a mocked query with an empty list

**Changed: in a test, a mocked query with an empty list now returns no record, as the real query does.** Until now,
giving `isIn()` or `includes()` an empty list made a mocked query return every mock record.

What changed:

- A mocked query whose condition is built from an empty list returns no record, and `count()` returns 0. A list of
  records that gives no value to compare counts as empty.
- This holds on every object, when the empty list stands alone, when `andCondition()` joins it to other conditions, and
  when every condition of an OR group is an empty list.
- An OR group that holds an empty list beside another condition still returns every mock record.
- This also holds for records you queue as the answer to one query with `kern.TST_Mock.registerNext()`. Rows you
  register for an aggregate query come back as before.

**What to check after upgrading:** a test of yours that hands an empty list to a mocked query and expects records back
now gets none. Give the list the values the test means to match, or change the test to expect no record.

Read more: [Which Query Conditions a Mock Checks](../docs/Selectors%20-%20Guide.md#which-query-conditions-a-mock-checks)

## Logging from a Flow: flood control

**New: a Flow can use flood control. Nothing to do after upgrading.** The two Flow log actions, **Write Detailed Log
Messages** (`kern.FLOW_WriteLog`) and **Log Flow Event** (`kern.FLOW_LoggerLog`), have a new optional **Fingerprint**
input. Fill it in with a fixed name for the kind of problem, such as `order-sync-failed`, and repeats of that problem
no longer fill the log.

- The first entry with that key is saved in full. Each repeat only adds one to a count for the day.
- The key follows the same rules as a key set from Apex with `withFingerprint`.
- Never put a record Id or a time in the key: every entry would then be saved on its own, plus a count row.
- Grouping does not keep the records or the correlation IDs of the repeats: only the first entry's values are saved.
  If your Flow needs them, leave the input blank.

Flows you already have are unchanged: with the input blank, each entry is saved as its own row, as before.

Read more: [Flood Control in a Flow](../docs/Logging%20-%20Guide.md#flood-control-in-a-flow)

## Saves: the access level while a save runs

**Changed: the access level of a save cannot be changed while the save runs.** A save through `kern.DML_Transaction` now
runs from start to end in the access level set before `commitWork` was called. Until now, a hook could switch the rest
of the save to another level, system mode included, and the bypass audit (the record KernDX keeps each time code turns
a safety check off) could record a level the save did not run in.

What changed:

- While `commitWork` runs, `setAccessLevel` throws a `kern.UTIL_Exceptions.IllegalStateException` with this message:
  "The access level cannot be changed while the save is running. Set it before calling commitWork." The level stays
  as it was.
- This covers a call from the five hooks (`onCommitWorkStarting`, `onDMLStarting`, `onDMLFinished`,
  `onCommitWorkFinishing` and `onCommitWorkFinished`) and from any method a hook calls.
- The exception from a hook, or from a method a hook calls, reaches the code that called `commitWork` unless a hook
  catches it, also on a save that allows partial success. An all-or-nothing save is rolled back first. Records already
  saved stay saved when the call comes from `onCommitWorkFinished`, and on a save that allows partial success.
- A trigger that runs during the save and calls `setAccessLevel` on the same transaction is refused too. The platform
  passes that on as a `DmlException`, or as an error on the row when the save allows partial success.
- On an inbound service, a refused call ends the request as Failed with the message above, as any hook that throws
  does.
- Once `commitWork` has returned, whether the save worked or failed, you can set the level again. A handler's
  `handleError` is never called while a save runs, so a call there is not refused.

**What to check after upgrading:**

- Search your classes that extend `kern.DML_Transaction`, `kern.API_Inbound` or `kern.API_Outbound` for
  `setAccessLevel` inside the five hooks, or inside a method KernDX calls from a hook while the save runs: on an
  outbound service `getHttpMethod()`, and on an inbound service `updateResponseDTO()`, `updateCallResult()` and
  `writeResponse()`. Move each call you find to before the save, as the next two points show.
- In a class that extends `kern.DML_Transaction` directly, set the level before the save. Either set it in your own
  code before you call `commitWork`:

  ```apex
  AccountTransaction accountTransaction = new AccountTransaction();
  accountTransaction.setAccessLevel(AccessLevel.USER_MODE);
  accountTransaction.doInsert(newAccount);
  accountTransaction.commitWork();
  ```

  Or override `commitWork(Boolean enforceSharing)`, set the level, then call `super.commitWork(enforceSharing)`.
  `commitWork()` passes through it too. Inside the class, write `System.AccessLevel.USER_MODE` in full, as here:

  ```apex
  public with sharing class AccountTransaction extends kern.DML_Transaction
  {
  	public override void commitWork(Boolean enforceSharing)
  	{
  		setAccessLevel(System.AccessLevel.USER_MODE);
  		super.commitWork(enforceSharing);
  	}
  }
  ```

- In an inbound or outbound service, save the records that need the running user's permissions in a transaction of
  their own. Do not change the service's own level for them: that level also applies to the service's saved record of
  the call (`ApiCall__c`). For example:

  ```apex
  kern.DML_Builder.newTransaction()
  	.withUserMode()
  	.doInsert(newCase)
  	.execute();
  ```

  In an outbound handler, make that save in `onDMLFinished()` (see
  [Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit)).

**New: a save by the test data builders outside a test is now recorded in the bypass audit.** `kern.TST_Builder` and
`kern.TST_Factory` save in system mode, which skips the running user's object and field permission checks. Until now,
that save was never recorded.

What changed:

- Outside a test, for example in anonymous Apex or a script you run to fill a sandbox, a save by `kern.TST_Builder`
  (`build()`, `buildList()`) writes one bypass entry for each object it saves.
- The same holds for the `kern.TST_Factory` methods that save users and permission set assignments: `insertUsers`,
  `insertUser`, `newUserWithPermissionSet` and `createPermissionSetAssignments`.
- Each entry names the object (`system-mode:Account`, for example), the operation (`insert`) and the number of rows.
  Its Class Method (`ClassMethod__c`) names the code that called the builder; from anonymous Apex it is
  `AnonymousBlock`.
- Inside a test nothing changes: the builders write no entry, even when the test turns logging on.

**What to check after upgrading:** if you fill sandboxes or scratch orgs with the builders from a script, expect new
bypass entries from those runs, with `AnonymousBlock` as the caller. A report or an alert of yours that watches bypass
entries will see them too.

Read more: [When can I change the access level of a save?](../docs/DML%20-%20Guide.md#when-can-i-change-the-access-level-of-a-save)
in the DML guide, and [How do I see who turned a check off?](../docs/Security%20-%20Guide.md#how-do-i-see-who-turned-a-check-off)
in the Security guide.

## Components: a user sees only what they may read and run

**Changed: the ready-made components no longer show a user fields they may not read, and the search lookup runs your
search class only for users who have access to it.** Users who hold the **Kern Component Access** permission set, portal
and guest users included, now get only what Salesforce would show them.

What changed:

- `createForm` and the components that read field details leave out every object and field the running user cannot read.
  For an object the user cannot read, or a form with no field they can read, the form shows its heading and buttons and
  the message "There are no fields for you to view on this form."
- The form's "field is not valid" warning shows only to users with the Customize Application permission.
- `searchLookup` runs your [`IF_Search`](../docs/reference/apex/IF_Search.md) class only for a user who has that class
  through their profile, a permission set or a permission set group, or who has Author Apex. Any other user sees an
  error that names the class. A permission set or group that must be switched on during a session never counts.
- Fixed: a `createForm` that uses a field set on a record page now shows its fields. Until now it kept loading.

**What to check after upgrading:**

- Add each search class of your own to the profile or a permission set of every user who searches with it. A grant only
  through a session-based permission set does not count. KernDX's own search classes need nothing: Kern Component Access
  gives them.
- If you relied on the "field is not valid" warning while setting up forms, check new forms as a user with Customize
  Application.

Read more: [searchLookup - Search Interface](../docs/LWC%20-%20Guide.md#searchlookup---search-interface) and
[createForm - Dynamic Record Forms](../docs/LWC%20-%20Guide.md#createform---dynamic-record-forms)

## Logging from components: limits on one send

**Changed: the server saves at most 100 log entries from one send of the component logger, and reads nothing from a send
longer than 500,000 characters. Nothing to do after upgrading:** `utilityLogger` sends every 20 entries, so it stays
under the entry limit. It reaches the character limit only when its entries carry very large messages, stacks or context
objects.

- A send of more than 100 entries saves the first 100. The rest are not saved.
- A send longer than 500,000 characters is not read, so none of its entries are saved.
- In both cases the send ends without an error, and one warning entry says what happened. The warning has a
  fingerprint, so repeats are stored once with a count, and it follows your org's log level setting like any warning.

Read more: [LWC Client-Side Logging](../docs/Logging%20-%20Guide.md#lwc-client-side-logging)

## Trigger actions and validation rules: a formula that gives no answer

**Fixed: a formula that gives no answer for a record no longer fails the save.** Some formulas give no answer (null)
instead of true or false when a field is blank: `CONTAINS()` and `BEGINS()`, also inside `NOT()`, and any comparison
of a date field or a date and time field. KernDX now counts no answer as not true, and logs nothing for it.

What changed:

- **A trigger action's entry formula:** the action does not run for a record whose formula gives no answer, and the
  save goes through. Until now, one such record failed the whole save.
- **A partial save** (`Database.insert(records, false)`) now saves every record, also the records whose formula gave
  no answer. Until now it failed every record of the statement.
- **A validation rule** whose formula gives no answer does not fire. Until now it wrote an error entry to the log for
  each such record.
- **A direct call of `kern.UTIL_FormulaFilter.filter()`** leaves such a record out of the result and no longer
  throws. If your code caught that error, it now gets the result without those records. No method signature changed.

**What to check after upgrading:**

- **Entry formulas that compare dates,** such as `newRecord.CloseDate <> oldRecord.CloseDate`. They do not run the
  action when the date is filled for the first time or cleared. To run it then too, write
  `OR(ISBLANK(newRecord.CloseDate) <> ISBLANK(oldRecord.CloseDate), newRecord.CloseDate <> oldRecord.CloseDate)`.
- **Formulas written as `NOT(CONTAINS(...))` or `NOT(BEGINS(...))`.** They are not true for a blank field, so the
  action skips that record and the rule does not fire. To include a blank field, write
  `OR(ISBLANK(newRecord.Name), NOT(CONTAINS(newRecord.Name, "x")))`.
- **Tests with mocked queries.** A mock record whose date field is blank is left out by `notEquals()` on that field,
  although a real query returns it. Give the mock a date, or test that case with saved records.

Read more: [Entry Criteria Fields](../docs/Triggers%20-%20Guide.md#entry-criteria-fields-subscriber-controlled) in the
Triggers guide, and [Formula Syntax](../docs/Validation%20-%20Guide.md#formula-syntax) in the Validation guide.

## Known issue: a card number or a secret in a call's web address

**Known issue, not changed in this release: the shipped card rule and secret-key rule do not read an API call's web
address.** A card number or a secret you put in a call's web address is stored readable.

- The URL field (`URL__c`) keeps a card number or a secret in an inbound call's query string, or in an outbound call's
  query parameters, as it was sent.
- When the address is longer than the field, the whole address is also saved readable in a file attached to the call.
- The same card number in the call's parameters is masked. A secret in an inbound call's query string is masked there
  only under a key name the secret-key rule knows, such as `password` or `token`. A secret in an outbound call's query
  parameters is readable there too: the parameters keep them as text, and the secret-key rule does not read inside that
  text.
- A masking target of your own that names `URL__c` with the shipped card rule does not hide it.

**What to do:** keep secrets in a Named Credential or an External Credential. Do not put a secret in the request body,
the web address or the query parameters, and do not put a card number in the web address or the query parameters.

Read more: [What Ships Masked by Default](../docs/Data%20Masking%20-%20Guide.md#what-ships-masked-by-default) in the
Data Masking guide.

---

## Changes that can affect code you have written

Each change below can make code or a test of yours behave differently after the upgrade. Each starts with what to do,
and links to its full section.

### The access level of a save cannot be changed while the save runs

**What to do:** search your classes that extend `kern.DML_Transaction`, `kern.API_Inbound` or `kern.API_Outbound` for
`setAccessLevel` inside a save hook, or inside a method KernDX calls from a hook while the save runs. Move each call to
before the save.

- While `commitWork` runs, `setAccessLevel` throws a `kern.UTIL_Exceptions.IllegalStateException`, and the level stays
  as it was.
- This covers the five hooks (`onCommitWorkStarting`, `onDMLStarting`, `onDMLFinished`, `onCommitWorkFinishing` and
  `onCommitWorkFinished`), any method a hook calls, and a trigger that runs during the save.
- On an outbound service, `getHttpMethod()` runs while the save runs. On an inbound service, so do
  `updateResponseDTO()`, `updateCallResult()` and `writeResponse()`.
- Once `commitWork` has returned, you can set the level again.

Read more: [Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs).

### Calls with a value a masking rule has hidden

**What to do:** do not save a call yourself after you hand it to `kern.API_Dispatcher.execute` or to an API flow
action, and build a call again from your own data rather than sending a masked call's record again.

- An update in user mode of a call your code handed over can now be refused with
  `CANNOT_INSERT_UPDATE_ACTIVATE_ENTITY` and "fields being inaccessible ... ReusableDataProtection__c". API call
  records are KernDX's own log, and KernDX saves them.
- If your code saves a call, sends it from the record it still holds in a variable, and sends that same record again
  after the send fails: the second send is now refused when a masking rule hid a value in the saved call, and the
  call ends **Aborted**. A clean call re-sent this way is still sent.
- A call that carries an Id with no saved call behind it, such as a test call built with `withoutInsertion(true)`, now
  ends **Aborted** as refused. In a test, insert the call before you hand it over, or hand over a call with no Id.
- If a service lets KernDX build its Idempotency-Key from the request, and a masking rule hides a value in the call's
  parameters, the first send, made from the request your code has just built, and a later send of the same request
  from its saved call now get two different keys. Stamp your own key with `withIdempotencyKey(...)` when the other
  system must see one key for every attempt.

Read more: [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
and [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works).

### More SOQL queries when you send API calls

**What to do:** if a test counts the SOQL queries of a transaction that queues or sends API calls, allow for these.

- Inserting API calls at **Queued**, or updating them to **Queued**, uses one extra query for each batch of up to 200
  calls saved, and one for each batch in the background job that sends them. Each scheduled retry of a failed call
  uses one extra query in KernDX's scheduled transaction and one in that job.
- Handing calls to `kern.API_Dispatcher.execute` or to the Invoke Callout Asynchronously flow action costs the same,
  unless the calls are new or your own query already read Reusable Data Protection.
- The first successful call of a service with **Resolve Issues** on, in a transaction, reads your org's key row: one
  query, even in an org that never kept a value.

Read more: [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record)
and [A hidden value is kept encrypted, so a retry still works](#a-hidden-value-is-kept-encrypted-so-a-retry-still-works).

### A save in an outbound handler's onSuccess()

**What to do:** if your outbound handler saves records with the running user's permissions, in their own transaction,
from `onSuccess()`, move that save to `onDMLFinished()`, after `super.onDMLFinished()`.

- From `onSuccess()`, the save comes before the next call of a queued job is sent, and every later call of the job
  fails with "You have uncommitted work pending".
- `onDMLFinished()` runs after every call of the job has been sent. It also runs for a call that got an error answer,
  so check `result.isSuccess` first if you save only for a good call.
- If your handler, or your own flow or trigger, saves records on each call, lower `BatchSize__c` so that the sum in the
  Web Services guide stays at 150 or fewer.

Read more: [Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit).

### A formula that gives no answer, and UTIL_FormulaFilter.filter()

**What to do:** check entry formulas that compare dates, and formulas written as `NOT(CONTAINS(...))` or
`NOT(BEGINS(...))`. If your code caught an error from `kern.UTIL_FormulaFilter.filter()`, it now gets the result
without the records whose formula gave no answer.

- A formula that gives no answer (null) on a blank field counts as not true. The action skips that record, or the rule
  does not fire, and the save goes through.
- `kern.UTIL_FormulaFilter.filter()` leaves such a record out and no longer throws. No method signature changed.
- In a test, a mock record whose date field is blank is left out by `notEquals()` on that field, although a real query
  returns it.

Read more: [Trigger actions and validation rules: a formula that gives no answer](#trigger-actions-and-validation-rules-a-formula-that-gives-no-answer).

### Retry Selected: the job in jobId is only the first job

**What to do:** if a flow or Apex of yours waits for the job in `jobId` to end, read the Status of the issues instead.

- A job that sent outbound calls passes its inbound requests to a new job, and a job that stops before a limit passes
  the rest on.
- If an inbound handler calls another system, that call is made again when its request runs again after a failed job.
  Make sure the other system accepts the same request twice.

Read more: [Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues).

### A mocked query with an empty list returns no record

**What to do:** in a test that hands an empty list to a mocked query and expects records back, give the list the values
the test means to match, or change the test to expect no record.

A mocked query whose condition is built from an empty list, given to `isIn()` or `includes()`, now returns no record,
and `count()` returns 0, as the real query does.

Read more: [Your tests: a mocked query with an empty list](#your-tests-a-mocked-query-with-an-empty-list).

### A test that mocks a switched-off inbound service is refused

**What to do:** in a test that mocks a switched-off inbound service, switch the service back on first, or change the
test to expect HTTP 400 and the switch's error.

No mock answer is sent while an off switch is on: not from a mock in a test, not from the API Test Harness, and not
through the mock feature flags.

Read more: [Inbound APIs: a switched-off API and repeated or mocked requests](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests).

### A test that saves records under a trigger bypass gets masked values

**What to do:** in a test that saves records under a bypass and reads back a field that a masking target covers, expect
the masked value.

Before insert and before update, records are now masked under a bypass (`kern.TRG_Base.bypass`, or the Trigger Bypass
Flow action), as they are without one. The trigger actions are still skipped.

Read more: [Data masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed).

### Send Email from Apex

**What to do:** if your Apex calls `kern.FLOW_SendEmail.sendEmail`, pass a verified org-wide address or leave
`orgWideEmailAddress` empty, and check `success`, not the words in `errors`.

Read more: [Send Email: who the email comes from](#send-email-who-the-email-comes-from).

## Guides corrected

Three guides now say what a feature does not do. Nothing in your org changes. Read the last one if you write trigger
actions with an entry formula: it has one thing to check.

### What the secret-keys rule does not read

The Data Masking guide now says what the secret-keys rule (`MaskSecretKeys`), and every JSON-key rule, does not read:
text that is not JSON, such as an Apex map printed into a log, a form-encoded body or a sentence. Such a value is
stored as it came. The guide shows a `Regex` rule of your own that covers these, and what that rule does not cover. If
your logs or API calls hold secrets in such text, add a rule like it.

Read more: [What does a JSON-key rule not read?](../docs/Data%20Masking%20-%20Guide.md#what-does-a-json-key-rule-not-read)

### What a mocked query does not check

The Selectors guide now lists more of the query conditions a mock does not check, and names the objects whose mocks are
checked with no setup. New in the list: a relative date, text at the start or the end of a value, a list filled by
another query, a condition class of your own, and an OR group that holds an empty list beside another condition. Apart
from an empty list, one condition the mock cannot check switches off the check of the whole query. Nothing to do.

Read more: [Which Query Conditions a Mock Checks](../docs/Selectors%20-%20Guide.md#which-query-conditions-a-mock-checks)

### What an entry formula does when no record matches

The Triggers guide said that a trigger action whose entry formula matches no record is skipped. It is not: the action
is still created and called, with empty lists of records. The guide now says so.

**What to check:** an action with an entry formula does nothing when its lists of records are empty.

Read more: [Entry Criteria Fields](../docs/Triggers%20-%20Guide.md#entry-criteria-fields-subscriber-controlled)

## Find what you need in the docs faster

The instructions for AI coding agents and the guides now name three features: a trigger action's entry formula, Custom
Labels in KernDX validation messages, and the record type helper. Nothing to do.

---

## Upgrading & compatibility

**The global Apex signatures are unchanged.** No global member is removed or changed in signature. Added:

- the `fingerprint` input (**Fingerprint**) on `kern.FLOW_WriteLog.DTO_Request` and on
  `kern.FLOW_LoggerLog.DTO_Request`.

The Lightning web components keep every public property and every setting they had.

These global members keep their signatures but change behaviour, as described in
[Changes that can affect code you have written](#changes-that-can-affect-code-you-have-written) and in the sections
linked:

- `kern.DML_Transaction.setAccessLevel`: it throws a `kern.UTIL_Exceptions.IllegalStateException` while `commitWork`
  runs;
- `kern.API_Dispatcher.execute` and `kern.FLOW_CallApiAsync.invokeApiCallAsynchronously`: a call whose saved parameters
  hold a value a rule hid, and that has no kept value it can use, is not sent and is saved as Aborted. A call handed to
  `kern.API_Dispatcher.execute` whose Id has no saved call behind it ends Aborted too (see
  [Data masking: values a rule has hidden in a saved record](#data-masking-values-a-rule-has-hidden-in-a-saved-record));
- `kern.FLOW_CallApiAsync.invokeApiCallAsynchronously` and Retry Selected: one queued job sends at most 22 calls (see
  [Outbound calls: a queued job fits the save limit](#outbound-calls-a-queued-job-fits-the-save-limit));
- `kern.FLOW_RetryApiIssues.retryApiIssues`: the job in `jobId` is only the first job, and an outbound issue whose
  saved parameters hold a hidden value is refused (see
  [Retry Selected on many inbound issues](#retry-selected-on-many-inbound-issues));
- `kern.API_Inbound`: while an off switch is on, a repeat of a completed request and a mocked request are refused (see
  [Inbound APIs: a switched-off API and repeated or mocked requests](#inbound-apis-a-switched-off-api-and-repeated-or-mocked-requests)),
  and a repeat whose first call holds a hidden value gets HTTP 409 instead of the stored response;
- `kern.TRG_Base.bypass` and `kern.FLOW_BypassTrigger`: records are masked under a bypass (see
  [Data masking when a trigger is bypassed](#data-masking-when-a-trigger-is-bypassed));
- `kern.UTIL_FormulaFilter.filter()`: a record whose formula gives no answer is left out, and it no longer throws;
- `kern.TST_Builder` (`build()`, `buildList()`) and the `kern.TST_Factory` methods `insertUsers`, `insertUser`,
  `newUserWithPermissionSet` and `createPermissionSetAssignments`: outside a test, a save writes one bypass entry for
  each object (see [Saves: the access level while a save runs](#saves-the-access-level-while-a-save-runs));
- reads mocked through `kern.TST_Mock` in your tests: a condition built from an empty list returns no record (see
  [Your tests: a mocked query with an empty list](#your-tests-a-mocked-query-with-an-empty-list));
- `kern.FLOW_SendEmail.sendEmail`: it sends from the org-wide address in `orgWideEmailAddress`, refuses one your org
  does not have or has not verified, and no longer requires that input, so an empty value sends from the running user
  (see [Send Email: who the email comes from](#send-email-who-the-email-comes-from)).

The `createForm` and `searchLookup` components also change what a user sees and may run (see
[Components: a user sees only what they may read and run](#components-a-user-sees-only-what-they-may-read-and-run)).

**The metadata surface mostly adds.** Nothing is removed or renamed. These existing items change:

- The description and help text of `IsIdempotencyHit__c` on API Call now say that it is also ticked on a refused
  repeat. An upgrade keeps the earlier help text.
- The description of the Retry Selected list action and of its flow now says that the calls run in background jobs, not
  in one job.
- The API Call, API Issue and Async Chain Execution page layouts and KernDX's record pages for them show Reusable Data
  Protection. An upgrade does not change a layout already in your org.
- The flow Send Email Service (`SendEmailService`), which `kern.FLOW_SendEmail` starts, now runs in User Mode, so
  Salesforce checks the running user's access, and it passes the org-wide address on as the sender. Both of its
  email actions have a fault path, and it has two new output variables, `varFailed` and `varFaultMessage`, that hand
  Salesforce's reason for a failed send back to KernDX. Its eight input variables are unchanged. The upgrade makes
  this version the active one.

Added:

- A new field, **Reusable Data Protection** (`ReusableDataProtection__c`), on API Call, API Issue and Async Chain
  Execution, with the values **Masked** and **Encrypted**. The Kern Administrator permission set can read it on all
  three objects, Kern API Issue Resolver on API Call and API Issue, and Kern Async Chain Monitor Read Only on Async
  Chain Execution.
- Three new hidden fields that hold a kept value, encrypted: **Hidden Request Parameters**
  (`HiddenRequestParameters__c`) on API Call and on API Issue, and **Hidden Context Data** (`HiddenContextData__c`) on
  Async Chain Execution. They are on no page layout. An install for administrators gives the System Administrator
  profile read and edit access to them, and the Kern Administrator permission set has View All Fields on these objects.
- A new protected setting of the package, **Encryption Key** (`EncryptionKey__c`), that holds your org's key. Only the
  framework can read it in the managed package.
- A new feature flag record, **Keep Newly Hidden Values for Reuse** (`KeepHiddenValuesForReuse_Enabled`), on by default.
- New Custom Labels carry the new messages:
  - the refusals of a call, an issue retry, a replay and a chain run whose data holds a hidden value, and their two
    reasons (`HiddenValue_Reason` and `HiddenValue_NoLongerUsableReason`);
  - the Chain Monitor's two texts for a run it cannot retry or restart;
  - the `searchLookup` error for a user without access to the search class;
  - the `createForm` message "There are no fields for you to view on this form.";
  - ten texts of the Scheduled Job editor's Class Name field: four refusal reasons, five progress and search notes,
    and the job runner check that failed;
  - three texts of Send Email (`SendEmail_OrgWideAddressNotFound`, `SendEmail_OrgWideAddressNotVerified` and
    `SendEmail_FlowFailedWithoutMessage`): its refusals of an org-wide address your org does not have or has not
    verified, and its message when Salesforce stops a send without giving a reason.

An upgrade does not add the new fields to your org's own permission sets, or to any profile other than System
Administrator. An install for administrators gives that profile access to the new fields. For every other user, only
the Kern permission sets named above grant them.

**Nothing to remove.** These changes reach your org with the package.
