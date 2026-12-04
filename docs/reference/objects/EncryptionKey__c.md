---
title: "EncryptionKey__c"
type: sobject
pageClass: reference
description: "Holds the key the framework uses to encrypt the hidden values it keeps on API calls, API issues and chain runs. The framework makes the key itself the first time it needs one, as one row for the whole"
category: objects
---

# EncryptionKey__c

**Sobject**

<div class="apex-member apex-class">

```apex
global class EncryptionKey__c extends SObject
```

**Extends:** [SObject](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_sobject.htm)

Holds the key the framework uses to encrypt the hidden values it keeps on API calls, API issues and chain runs. The framework makes the key itself the first time it needs one, as one row for the whole org. In the managed package, only the framework can read this setting.

</div>

---

## Fields

| Field | Description |
|-------|-------------|
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [EncodedKey__c](#encodedkey__c) | The encryption key, written as text (Base64, a way to write binary data with letters and digits). |

### EncodedKey__c

```apex
global String EncodedKey__c
```

The encryption key, written as text (Base64, a way to write binary data with letters and digits). The framework makes it once and never changes it.

**Field Attributes:**

| Attribute | Value |
|-----------|-------|
| Data Type | Text(64) |
| Required | false |
| Unique | false |
| External ID | false |

