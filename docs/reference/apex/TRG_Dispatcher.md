---
title: "TRG_Dispatcher"
type: class
pageClass: reference
description: "Factory class for instantiating and executing configured trigger actions. Manages the lifecycle of trigger actions and supports bypassing specific actions. Adapted from: Apex Trigger Actions Framework"
author: "Jason Van Beukering"
group: "Triggers"
date: "February 2026, December 2026"
since: "1.0"
category: apex
---

# TRG_Dispatcher

**Class** · Group: `Triggers`

<div class="apex-member apex-class">

```apex
global inherited sharing class TRG_Dispatcher
```

Factory class for instantiating and executing configured trigger actions. Manages the lifecycle of trigger actions and supports bypassing specific actions. Adapted from: Apex Trigger Actions Framework

**Example**

```apex
trigger TRG_Foobar on Foobar__c (before insert, before update)
{
    new TRG_Dispatcher().run();
}
```

</div>

---

## Methods

| Method | Description |
|--------|-------------|
| global void [run](#run)() | Entry point for trigger execution. |

### run

<div class="apex-member">

```apex
global void run()
```

Entry point for trigger execution. Reads the trigger context, checks bypass status,
dispatches to configured trigger action handlers, and — at the outermost dispatch unwind — runs
any configured post-trigger actions.

**Post-trigger-action hook.** Each invocation records the dispatched object's `SObjectType` and,
when the current dispatch is the outermost one (`ACTION_STACK` empty after action execution) and
it completed without an unhandled exception, hands the accumulated touched-type set to
`UTIL_PostTriggerAction.run`. Outermost detection reuses `ACTION_STACK` — a self-initiated DML
that re-enters `run()` unwinds while the outer action frame is still on the stack, so only the
true outermost unwind fires. A dispatch that is object-bypassed or that aborts via a throwing
action does not fire post-actions (post-actions run only after the trigger-action chain
completes). Because each trigger timing (before/after) is a separate top-level dispatch,
post-actions can fire once per timing per DML operation; post-actions are expected to be
idempotent or to gate on `touchedSObjectTypes`.

**Bypassed objects are still masked.** When the object's trigger is bypassed (see `TRG_Base.bypass`), `run()`
still masks the records, then stops. No trigger action runs and no post-trigger action fires. `TRG_Base.bypass`
says when such records are masked and how to save them without masking.

**A masked record stays masked.** An API call, an API issue and a chain run each have a Reusable Data Protection
field: the field that says a masking rule hid a value in the data the framework sends again or runs from.

Before every update, and before the bypass check, `run()` keeps that field at `Masked`: when the stored record says
`Masked` and the update would save anything else, `Masked` is put back. Records of other objects are not touched.

This happens whatever the feature flag, the trigger setting or a bypass say, because the real value behind the mask
is no longer stored. In the same way, when the stored record says `Encrypted` and the update would save a blank
value, `Encrypted` is put back.

**A kept value is looked after at every save.** When a masking rule hides a value in one of these three objects,
the masking step can keep the real value, encrypted, on the record itself. The record then says `Encrypted`.

After the masking step, on every before insert and before update of the three objects, `run()` applies the rules
for that kept value. This also happens under a bypass and with masking off.

A record that says `Encrypted` and whose work ends in this save says `Masked`, and its kept value is emptied. A
chain run that says `Encrypted` and is saved with a new context has that context kept encrypted in place of the
old one. A record that does not say `Encrypted` has its encrypted field emptied.

**Throws**

| Exception | Description |
|-----------|-------------|
| [UTIL_Exceptions.ConfigurationException](UTIL_Exceptions.ConfigurationException.md) | If a TriggerAction__mdt row reaches dispatch with both ApexClassName__c and FlowName__c blank. The MutuallyExclusiveTarget validation rule blocks this configuration at deploy time, so the path is reachable only via Tooling-API insertion that bypasses the VR. |
| [UTIL_Exceptions.IllegalStateException](UTIL_Exceptions.IllegalStateException.md) | If called outside of a trigger execution context. |
| [UTIL_Exceptions.MaskingBlockedException](UTIL_Exceptions.MaskingBlockedException.md) | If a masking rule whose FailureAction__c is BlockDml fails on a record before insert or before update, whether the object's trigger is bypassed or not. |

**Example**

```apex
trigger TRG_Foobar on Foobar__c (before insert, before update)
{
    new TRG_Dispatcher().run();
}
```

</div>

