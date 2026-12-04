---
title: "FLOW_LoggerLog.DTO_Request"
type: class
pageClass: reference
description: "Input parameters for logging a Flow event."
group: "Logging"
since: "1.0"
category: apex
---

# FLOW_LoggerLog.DTO_Request

**Class** · Group: `Logging`

<div class="apex-member apex-class">

```apex
global inherited sharing class FLOW_LoggerLog.DTO_Request
```

Input parameters for logging a Flow event.

</div>

---

## Fields

| Field | Description |
|-------|-------------|
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [additionalContext](#additionalcontext) | Additional context to include with the log entry |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [correlationId](#correlationid) | Correlation ID from Start Flow Correlation |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [fingerprint](#fingerprint) | An optional key that turns on flood control for this entry. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [flowName](#flowname) | The name of the Flow this event belongs to. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [flowStep](#flowstep) | Current step/screen name for context |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [logLevel](#loglevel) | The log level: Debug, Info, Warning, or Error (stored as DEBUG, INFO, WARN, or ERROR). |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [message](#message) | The text of the log entry. |
| global [Id](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_id.htm) [recordId](#recordid) | Optional record to associate with this log entry. |

### additionalContext

```apex
@InvocableVariable(description='Additional context to include with the log entry' label='Additional Context') global String additionalContext
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

Additional context to include with the log entry

**Example**

```apex
String value = instance.additionalContext;
```

### correlationId

```apex
@InvocableVariable(required=true description='Correlation ID from Start Flow Correlation' label='Correlation ID') global String correlationId
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

Correlation ID from Start Flow Correlation

**Example**

```apex
String value = instance.correlationId;
```

### fingerprint

```apex
@InvocableVariable(required=false description='Optional. Groups entries about the same problem: the first is saved in full, and each repeat only adds one to a count for the day. Use a fixed name for the kind of problem, such as order-sync-failed. Do not put a record Id or a time in it. If you do, every entry is saved in full and also gets its own count row.' label='Fingerprint') global String fingerprint
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

An optional key that turns on flood control for this entry. Flood control stops one problem
from filling the log. The first entry with a key is saved in full. Each repeat with the same key only adds one
to a count for the day. Leave it blank to save every entry as its own row.

Use a key that names the kind of problem and never changes, such as 'order-sync-failed'. Never put a record
Id or a time in the key. If you do, every entry is saved in full and also gets its own count row, so the log
grows faster, not slower.

The key goes to LOG_Builder.LogEntry.withFingerprint, so it follows the same rules as a key set from Apex.
Spaces at the start and end are removed. A key longer than 200 characters, or one that starts with
'bypass:', is saved as its hash (a fixed-length code worked out from the key), and the entry's context keeps
the key as given.

**Example**

```apex
FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
input.message = 'Order sync failed';
input.logLevel = 'ERROR';
input.fingerprint = 'order-sync-failed';
FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
```

### flowName

```apex
@InvocableVariable(description='The name of the Flow this event belongs to. Filled in, the entry is filed under the Flow and the step stays in the location text; left blank, the entry is filed under the step, as before.' label='Flow Name') global String flowName
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The name of the Flow this event belongs to. Filled in, the entry names the Flow as its source and
keeps the step in its location text; left blank, the entry names the step, as before.

**Example**

```apex
String value = instance.flowName;
```

### flowStep

```apex
@InvocableVariable(description='Current step/screen name for context' label='Flow Step') global String flowStep
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

Current step/screen name for context

**Example**

```apex
String value = instance.flowStep;
```

### logLevel

```apex
@InvocableVariable(description='Pick Debug, Info, Warning, or Error. Defaults to Info when left empty. Stored values are DEBUG, INFO, WARN, and ERROR.' label='Log Level') global String logLevel
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The log level: Debug, Info, Warning, or Error (stored as DEBUG, INFO, WARN, or ERROR).
Defaults to INFO when left empty.

**Example**

```apex
String value = instance.logLevel;
```

### message

```apex
@InvocableVariable(required=true description='Log message' label='Message') global String message
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The text of the log entry. It is saved with "[Flow] " in front of it, so entries written from
a Flow are easy to tell apart from entries written by Apex.

**Example**

```apex
String value = instance.message;
```

### recordId

```apex
@InvocableVariable(description='Optional record to associate with this log entry' label='Record ID') global Id recordId
```

**Type:** [Id](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_id.htm)

Optional record to associate with this log entry. When set, the
record is linked to the log entry so every log for that record can be filtered
and reported on together. Leave blank when the log is not about a specific record.

**Example**

```apex
Id value = instance.recordId;
```

