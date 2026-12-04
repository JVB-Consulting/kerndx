---
title: "FLOW_WriteLog.DTO_Request"
type: class
pageClass: reference
description: "Data Transfer Object (DTO) for log requests, specifying log level, message details, and context."
group: "Logging"
since: "1.0"
category: apex
---

# FLOW_WriteLog.DTO_Request

**Class** · Group: `Logging`

<div class="apex-member apex-class">

```apex
global inherited sharing class FLOW_WriteLog.DTO_Request
```

Data Transfer Object (DTO) for log requests, specifying log level, message details, and context.

</div>

---

## Fields

| Field | Description |
|-------|-------------|
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [classMethod](#classmethod) | An optional class and method name for context. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [correlationId](#correlationid) | An optional correlation ID for tracing across transactions. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [fingerprint](#fingerprint) | An optional key that turns on flood control for this entry. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [logLevel](#loglevel) | The logging level (DEBUG, INFO, WARN, ERROR). |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [message](#message) | The detailed (long) message to log. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [recordId](#recordid) | An optional record ID associated with the log entry. |
| global [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [shortMessage](#shortmessage) | An optional short summary of the message. |

### classMethod

```apex
@InvocableVariable(required=false description='The class and method name for logging context (defaults to FLOW_WriteLog.writeLog)' label='Class.Method' placeholderText='MyFlow.ErrorHandler') global String classMethod
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

An optional class and method name for context.

### correlationId

```apex
@InvocableVariable(required=false description='Links this log to related logs across transactions' label='Correlation Id') global String correlationId
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

An optional correlation ID for tracing across transactions.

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
FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
dtoRequest.logLevel = 'ERROR';
dtoRequest.message = 'Order sync failed';
dtoRequest.fingerprint = 'order-sync-failed';
FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});
```

### logLevel

```apex
@InvocableVariable(description='Pick Debug, Info, Warning, or Error for this log entry. Stored values are DEBUG, INFO, WARN, and ERROR; the field shows the stored value.' label='Log Level' placeholderText='INFO' defaultValue='INFO') global String logLevel
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The logging level (DEBUG, INFO, WARN, ERROR).

### message

```apex
@InvocableVariable(required=true description='The detailed message to be logged' label='Message') global String message
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The detailed (long) message to log.

**Example**

```apex
String value = instance.message;
```

### recordId

```apex
@InvocableVariable(required=false description='The Id of the record related to this log' label='Record Id') global String recordId
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

An optional record ID associated with the log entry.

**Example**

```apex
String value = instance.recordId;
```

### shortMessage

```apex
@InvocableVariable(required=false description='A brief summary of the message' label='Short Summary') global String shortMessage
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

An optional short summary of the message.

**Example**

```apex
String value = instance.shortMessage;
```

