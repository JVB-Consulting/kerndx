---
title: "UTIL_Email.DeliverabilityAccessLevel"
type: class
pageClass: reference
description: "Enum representing the three possible email deliverability settings in a Salesforce org."
group: "Email"
since: "1.0"
category: apex
---

# UTIL_Email.DeliverabilityAccessLevel

**Class** · Group: `Email`

<div class="apex-member apex-class">

```apex
global enum UTIL_Email.DeliverabilityAccessLevel
```

Enum representing the three possible email deliverability settings in a Salesforce org.

</div>

---

## Inner Classes

| Class | Description |
|-------|-------------|
| [ALL_EMAIL](#all_email) | All outbound email is permitted, both email that users send and email that Apex sends. |
| [NO_ACCESS](#no_access) | No outbound email is permitted. |
| [SYSTEM_EMAIL_ONLY](#system_email_only) | Only system-generated email (e.g., password resets) is permitted. |

---

## Value Details

### ALL_EMAIL

```apex
global ALL_EMAIL
```

All outbound email is permitted, both email that users send and email that Apex sends.

### NO_ACCESS

```apex
global NO_ACCESS
```

No outbound email is permitted.

### SYSTEM_EMAIL_ONLY

```apex
global SYSTEM_EMAIL_ONLY
```

Only system-generated email (e.g., password resets) is permitted.

