---
title: "LOG_Builder"
type: class
pageClass: reference
description: "Primary logging interface for application debugging, monitoring, and error tracking. Uses a fluent builder API for rich contextual logging.  ```apex // Full chain with context LOG_Builder.build()     "
author: "Jason Van Beukering"
group: "Logging"
date: "October 2024, November 2026"
since: "1.0"
category: apex
---

# LOG_Builder

**Class** · Group: `Logging`

<div class="apex-member apex-class">

```apex
global inherited sharing class LOG_Builder
```

Primary logging interface for application debugging, monitoring, and error tracking.
Uses a fluent builder API for rich contextual logging.

```apex
// Full chain with context
LOG_Builder.build()
    .error(caughtException)
    .at('PaymentService.charge')
    .forRecord(paymentId)
    .withContext('amount', payment.Amount__c)
    .emit();

// Quick one-liner using emitAt shorthand
LOG_Builder.build().error(caughtException).emitAt('PaymentService.charge');

```

**Key Features:**

    - Fluent builder for combining level, location, record, and context in a single chain

    - Support for single messages, batch messages, and exception logging

    - Record ID correlation for tracing log entries to specific data

    - DML operation result analysis and error extraction

    - Correlation IDs for multi-transaction tracing

    - Scoped logging for batched publish

    - Integration with platform events for asynchronous log processing

**Querying log entries: filter by `UserId__c`, NOT `CreatedById`.**
`TRG_PersistLogEntry` saves log entries. It is the trigger on the `LogEntryEvent__e` platform event.
Salesforce runs platform event triggers as the Automated Process user. So EVERY saved `LogEntry__c` row
has `CreatedById` set to the Automated Process user, NOT to the user that called `LOG_Builder.emit()`.
When the event is published, the framework stores the Id of the user who logged the entry in
`LogEntry__c.UserId__c`. To query logs by that user, use:

```apex
// RIGHT: returns logs from the running user
QRY_Builder.selectFrom(LogEntry__c.SObjectType)
    .condition(LogEntry__c.UserId__c).equals(UserInfo.getUserId())
    .toList();

// WRONG: returns ZERO rows without any error (CreatedById is the Automated Process user)
QRY_Builder.selectFrom(LogEntry__c.SObjectType)
    .condition(LogEntry__c.CreatedById).equals(UserInfo.getUserId())
    .toList();

```

The same applies to your reports, dashboards, cleanup scripts, and audit queries. See
the section "Querying Log Entries" in the Logging Developer Guide for full examples.

**Example**

```apex
LOG_Builder.build().error(caughtException).emitAt('MyClass.myMethod');
LOG_Builder.build().info('Processing complete').emitAt('MyClass.myMethod');
```

**See Also:** [LoggingLevel](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_enum_System_LoggingLevel.htm)

</div>

---

## Methods

| Method | Description |
|--------|-------------|
| global static [LOG_Builder.LogEntry](LOG_Builder.LogEntry.md) [build](#build)() | Creates a new fluent log entry builder for constructing rich contextual log entries. |
| global static void [clearAllGlobalContext](#clearallglobalcontext)() | Removes every global context value at once, so log entries emitted later in this transaction carry none of them. |
| global static void [clearGlobalContext](#clearglobalcontext)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) key) | Removes one value that setGlobalContext added, so log entries emitted later in this transaction no longer carry it. |
| global static [Boolean](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_boolean.htm) [errorDMLOperationResults](#errordmloperationresults)([List](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_list.htm)<[Object](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_Object.htm)> operationResults, [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) classMethod) | Analyzes DML operation results and logs any errors encountered during database operations. |
| global static void [flushBuffer](#flushbuffer)() | Manually flushes buffered logs without resuming. |
| global static void [hydrateContext](#hydratecontext)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) serializedContext) | Restores logging context in async jobs. |
| global static void [resumeSaving](#resumesaving)() | Resumes log publishing and flushes buffer. |
| global static [LOG_Builder.LogScope](LOG_Builder.LogScope.md) [scope](#scope)() | Creates a logging scope that suspends immediate log publishing. |
| global static [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [serializeContext](#serializecontext)() | Serializes logging context for async job transfer. |
| global static [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [serializeContext](#serializecontext)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) correlationId) | Serializes a logging context carrying the SUPPLIED correlation id: for handing a different execution its own logging identity (for example, a restarted chain's fresh run) without reading or touching this transaction's live context. |
| global static void [setCorrelationId](#setcorrelationid)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) correlationId) | Sets the correlation ID for child transactions. |
| global static void [setGlobalContext](#setglobalcontext)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) key, [Object](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_Object.htm) value) | Sets a global context value included in ALL logs this transaction. |
| global static void [setParentTransactionId](#setparenttransactionid)([String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) parentTransactionId) | Sets parent transaction ID for hierarchy tracking. |
| global static [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [startCorrelation](#startcorrelation)() | Starts a new correlation context for multi-transaction tracing. |
| global static void [suspendSaving](#suspendsaving)() | Suspends log publishing. |

### build

<div class="apex-member">

```apex
global static LOG_Builder.LogEntry build()
```

Creates a new fluent log entry builder for constructing rich contextual log entries.

**Returns** [LOG_Builder.LogEntry](LOG_Builder.LogEntry.md) — LogEntry A new builder instance

**Example**

```apex
LOG_Builder.build()
    .error(caughtException)
    .at('PaymentService.charge')
    .forRecord(paymentId)
    .withContext('amount', payment.Amount__c)
    .emit();
```

</div>

### clearAllGlobalContext

<div class="apex-member">

```apex
global static void clearAllGlobalContext()
```

Removes every global context value at once, so log entries emitted later in this transaction carry
none of them. Use it when one piece of work ends and the next one should start with no shared context.

**Example**

```apex
LOG_Builder.clearAllGlobalContext();
```

</div>

### clearGlobalContext

<div class="apex-member">

```apex
global static void clearGlobalContext(String key)
```

Removes one value that setGlobalContext added, so log entries emitted later in this transaction no
longer carry it. Does nothing when no value is stored under the key.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `key` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | The key to remove |

**Example**

```apex
LOG_Builder.clearGlobalContext('value');
```

</div>

### errorDMLOperationResults

<div class="apex-member">

```apex
global static Boolean errorDMLOperationResults(List<Object> operationResults, String classMethod)
```

Analyzes DML operation results and logs any errors encountered during database operations.
Automatically extracts and logs error details from failed DML operations, supporting various result types
including SaveResult, DeleteResult, UpsertResult, and UndeleteResult.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `operationResults` | [List](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_list.htm) | Collection of DML operation results to analyze for errors |
| `classMethod` | [Object](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_Object.htm) | The originating class and method in format 'ClassName.methodName' |

**Returns** [Boolean](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_boolean.htm) — Boolean indicating whether any errors were found and logged

**Example**

```apex
List<Database.SaveResult> results = Database.insert(accounts, false);
Boolean hasErrors = LOG_Builder.errorDMLOperationResults(results, 'AccountService.insertAccounts');
if(hasErrors)
{
	// Handle the fact that some records failed
	// The failed rows are already logged: tell the caller or retry here
}
```

</div>

### flushBuffer

<div class="apex-member">

```apex
global static void flushBuffer()
```

Manually flushes buffered logs without resuming.

**Example**

```apex
LOG_Builder.flushBuffer();
```

</div>

### hydrateContext

<div class="apex-member">

```apex
global static void hydrateContext(String serializedContext)
```

Restores logging context in async jobs.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `serializedContext` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | JSON from serializeContext() |

**Example**

```apex
public void execute(QueueableContext ctx)
{
    LOG_Builder.hydrateContext(this.logContext);
    LOG_Builder.build().info('Processing with correlation').at('MyQueueable.execute').emit();
}
```

</div>

### resumeSaving

<div class="apex-member">

```apex
global static void resumeSaving()
```

Resumes log publishing and flushes buffer.

**Example**

```apex
LOG_Builder.resumeSaving();
```

</div>

### scope

<div class="apex-member">

```apex
global static LOG_Builder.LogScope scope()
```

Creates a logging scope that suspends immediate log publishing. Logs emitted within
the scope are buffered until the scope is closed, at which point the buffer is flushed and
publishing resumes. This replaces the manual suspendSaving/flushBuffer/resumeSaving try/finally
pattern with a single close() call.

**Returns** [LOG_Builder.LogScope](LOG_Builder.LogScope.md) — LogScope A new scope instance that must be closed when logging is complete

**Example**

```apex
LOG_Builder.LogScope scope = LOG_Builder.scope();
for(Account account : accounts)
{
    LOG_Builder.build().debug('Processing: ' + account.Name).at('BatchJob.execute').emit();
}
scope.close();
```

</div>

### serializeContext

<div class="apex-member">

```apex
global static String serializeContext()
```

Serializes logging context for async job transfer.

**Returns** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) — String JSON context to pass to Queueable/Batch/Future

**Example**

```apex
String logContext = LOG_Builder.serializeContext();
System.enqueueJob(new MyQueueable(logContext));
```

</div>

<div class="apex-member">

```apex
global static String serializeContext(String correlationId)
```

Serializes a logging context carrying the SUPPLIED correlation id: for
handing a different execution its own logging identity (for example, a restarted chain's
fresh run) without reading or touching this transaction's live context. The document is
minimal on purpose: it carries no transaction lineage and no live context data, because it
is written for another execution and outlives this request. It starts a new action: a job that
restores it names the supplied id as both its correlation id and its root, so a search for the
launching action's root does not find that job's entries. A job meant to continue the current
action should carry serializeContext() instead.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `correlationId` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | The correlation id the serialized context carries. |

**Returns** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) — String JSON context for the supplied correlation id, ready for hydrateContext.

**Example**

```apex
String cloneLogContext = LOG_Builder.serializeContext(cloneCorrelationId);
```

</div>

### setCorrelationId

<div class="apex-member">

```apex
global static void setCorrelationId(String correlationId)
```

Sets the correlation ID for child transactions. When the transaction has no root correlation id
yet, this id becomes it; a later call moves the correlation id and keeps that root.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `correlationId` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | The correlation ID from parent transaction |

**Example**

```apex
LOG_Builder.setCorrelationId('value');
```

</div>

### setGlobalContext

<div class="apex-member">

```apex
global static void setGlobalContext(String key, Object value)
```

Sets a global context value included in ALL logs this transaction.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `key` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | Context key (e.g., 'orderId') |
| `value` | [Object](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_Object.htm) | Context value |

**Example**

```apex
LOG_Builder.setGlobalContext('orderId', order.Id);
LOG_Builder.build().info('Processing order').at('OrderService.process').emit(); // Includes orderId
```

</div>

### setParentTransactionId

<div class="apex-member">

```apex
global static void setParentTransactionId(String parentTransactionId)
```

Sets parent transaction ID for hierarchy tracking.

**Parameters**

| Parameter | Type | Description |
|-----------|------|-------------|
| `parentTransactionId` | [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) | The parent transaction's Request ID |

**Example**

```apex
LOG_Builder.setParentTransactionId('value');
```

</div>

### startCorrelation

<div class="apex-member">

```apex
global static String startCorrelation()
```

Starts a new correlation context for multi-transaction tracing. The first correlation a transaction
starts also becomes its root correlation id, the id the entries that follow name as their action; a later
correlation started in the same transaction moves the correlation id and keeps that root.

**Returns** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) — String The generated correlation ID to pass to child processes

**Example**

```apex
String correlationId = LOG_Builder.startCorrelation();
System.enqueueJob(new MyQueueable(correlationId));
```

</div>

### suspendSaving

<div class="apex-member">

```apex
global static void suspendSaving()
```

Suspends log publishing. Use try/finally to ensure resumeSaving().
ERROR logs bypass buffer and trigger immediate flush, except inside a trigger the framework runs on a
platform event or change event, where an ERROR waits with the rest and is written when the trigger ends.

While saving is suspended, bypass audit entries wait in the buffer too. A bypass audit entry is the record the
framework writes when code turns a safety check off. All waiting entries are written when you call resumeSaving or
flushBuffer. If the transaction ends first, they are lost, so call resumeSaving in a finally block.

**Example**

```apex
LOG_Builder.suspendSaving();
try
{
    for(Account account : accounts)
    {
        LOG_Builder.build().debug('Processing: ' + account.Name).at('BatchJob.execute').emit();
    }
    LOG_Builder.flushBuffer();
}
finally
{
    LOG_Builder.resumeSaving();
}
```

</div>

## Properties

| Property | Description |
|----------|-------------|
| global static [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [correlationId](#correlationid) | The current correlation ID for log grouping across related operations. |
| global static [Boolean](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_boolean.htm) [ignoreTestMode](#ignoretestmode) | Controls whether logging events are published during test execution. |
| global static [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm) [rootCorrelationId](#rootcorrelationid) | The root correlation id: the tracking id of the action that started everything the current transaction belongs to. |

### correlationId

```apex
global static String correlationId
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The current correlation ID for log grouping across related operations.

### ignoreTestMode

```apex
global static Boolean ignoreTestMode
```

**Type:** [Boolean](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_boolean.htm)

Controls whether logging events are published during test execution.
When set to true, enables logging in test mode for debugging test-specific issues.
Defaults to false to avoid unnecessary logging overhead during unit tests.

### rootCorrelationId

```apex
global static String rootCorrelationId
```

**Type:** [String](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_methods_system_string.htm)

The root correlation id: the tracking id of the action that started everything the current
transaction belongs to. It equals the correlation id until a background chain continues the action under a
tracking id of its own; then the correlation id names that run and the root still names the action. Search the
Log Console for it to see every entry the action produced.

## Inner Classes

| Class | Description |
|-------|-------------|
| [LogEntry](LOG_Builder.LogEntry.md) | Fluent builder for constructing rich log entries with context. |
| [LogScope](LOG_Builder.LogScope.md) | A logging scope that buffers log entries until closed. |

---

