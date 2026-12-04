// Masking performance benchmark — compares bulk ApiCall__c insert with masking ON vs OFF.
//
// Purpose
// -------
// Measures the CPU and wall-clock overhead the data masking framework adds to a
// 200-record DML batch. Uses ApiCall__c because it ships with the full default target
// set (13 wildcard MaskingTarget__mdt records covering every active pre-built rule).
//
// How the baseline is taken
// -------------------------
// The script runs twice. Each run measures one pass, and the MaskingFramework_Enabled
// feature flag (Masking Framework Enabled) decides which:
//
//   1. Baseline run, with the flag switched OFF: masking does not run, so the run measures
//      the plain DML and checks that the stored request still holds the raw password 'hunter2'
//      (a value the shipped active rules mask, and the masked run checks is gone).
//      It prints the two baseline numbers to copy into BASELINE_WALL_MS and BASELINE_CPU_MS below.
//   2. Masked run, with the flag switched back ON (as shipped): masking runs with the default
//      targets, and the run compares its numbers with the baseline numbers (the regression gate).
//
// Run each pass twice and keep the second run: the first run after the flag is deployed reads
// cold caches and can be twice as slow (measured on the development org on 2026-11-28).
//
// The flag is read once per transaction, so one run cannot measure both passes. A trigger
// bypass (TRG_Base.bypass) does not give a baseline: a bypassed save is still masked.
// Switch the flag back on after the baseline run; it switches masking off for every user
// of the org while it is off.
//
// Two fixtures switch the flag on the installed package:
//   node release-testing/runner/cmdt-deployer.js masking-framework-disabled   (flag off, for the baseline run)
//   node release-testing/runner/cmdt-deployer.js masking-framework-enabled    (flag back on, as shipped)
//
// Which org
// ---------
// As written, the framework names carry no namespace, so the script runs on an org where the
// framework has no namespace, such as the development org. On the installed package the
// framework names take the kern__ prefix (objects and fields) and kern. (classes).
//
// Run
// ---
// sf apex run -o <ORG_ALIAS> -f release-testing/scripts/masking-performance-benchmark.apex
//
// Notes
// -----
// The ResetOutboundApiCall record-triggered flow runs before Apex triggers and nulls
// Request__c / Response__c / URL__c when Direction__c = Outbound AND Status__c = Queued.
// This benchmark sets Direction__c = Inbound and Status__c = Completed so the flow does
// not fire and the masker sees the full payload.
//
// The masking pre-step lives in TRG_Dispatcher, gated by the MaskingFramework_Enabled flag
// and TriggerSetting.ApplyMasking__c. Both runs save through the same trigger.

// Copy these two numbers from the output of the baseline run before the masked run. -1 means not taken yet.
Long BASELINE_WALL_MS = -1;
Long BASELINE_CPU_MS = -1;

Integer batchSize = 200;
String RAW_PASSWORD = 'hunter2';

String sampleRequest = '{"user":"alice@example.com","password":"hunter2","ssn":"123-45-6789","card":"4111-1111-1111-1111","jwt":"eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.abcdef"}';
String sampleResponse = '{"status":"ok","token":"secret-abc123","phone":"555-123-4567"}';
String sampleUrl = 'https://admin:hunter2@api.example.com/path';
String sampleParameters = '{"apiKey":"AKIAIOSFODNN7EXAMPLE","email":"bob@example.com"}';

Boolean isMaskingEnabled = UTIL_FeatureFlag.isEnabled('MaskingFramework_Enabled');
String serviceName = isMaskingEnabled ? 'MaskingPerfMasked' : 'MaskingPerfBaseline';

List<ApiCall__c> records = new List<ApiCall__c>();
for(Integer i = 0; i < batchSize; i++)
{
	ApiCall__c call = new ApiCall__c();
	call.ServiceName__c = serviceName;
	call.Direction__c = 'Inbound';
	call.Status__c = 'Completed';
	call.Request__c = sampleRequest.replace('alice@', 'alice' + i + '@');
	call.Response__c = sampleResponse;
	call.URL__c = sampleUrl + '/' + i;
	call.RequestParameters__c = sampleParameters.replace('bob@', 'bob' + i + '@');
	records.add(call);
}

// The save is rolled back after the read below, so the run leaves no API call and needs no delete permission.
SavePoint beforeBenchmarkSave = Database.setSavepoint();
Long cpuStart = Limits.getCpuTime();
Long wallStart = System.currentTimeMillis();
insert records;
Long wall = System.currentTimeMillis() - wallStart;
Long cpu = Limits.getCpuTime() - cpuStart;

// Query the DB to verify persistence. In-memory list refs do not always reflect
// before-insert trigger field mutations in anonymous Apex, but the committed row does.
ApiCall__c persistedSample =
[
		SELECT Id,
				Request__c,
				Response__c,
				URL__c,
				RequestParameters__c
		FROM ApiCall__c
		WHERE Id = :records[0].Id
];
Database.rollback(beforeBenchmarkSave);

if(!isMaskingEnabled)
{
	System.debug('=== MASKING OFF (baseline — MaskingFramework_Enabled flag switched off) ===');
	System.debug('Records: ' + batchSize);
	System.debug('Wall clock: ' + wall + ' ms');
	System.debug('CPU time: ' + cpu + ' ms');
	System.debug('CPU per record: ' + (cpu / (Decimal)batchSize).setScale(2) + ' ms');
	System.debug('Baseline sample Request from DB (should contain the raw password ' + RAW_PASSWORD + ', masking is off): ' + persistedSample.Request__c);
	Assert.isTrue(persistedSample.Request__c.contains(RAW_PASSWORD),
			'With the MaskingFramework_Enabled flag off the stored request should hold the raw password; stored: ' + persistedSample.Request__c);
	System.debug('=== BASELINE TAKEN: set BASELINE_WALL_MS = ' + wall + '; and BASELINE_CPU_MS = ' + cpu
			+ '; switch the MaskingFramework_Enabled flag back on, then run this script again ===');
	return;
}

System.debug('=== MASKING ON (default targets) ===');
System.debug('Records: ' + batchSize);
System.debug('Wall clock: ' + wall + ' ms');
System.debug('CPU time: ' + cpu + ' ms');
System.debug('CPU per record: ' + (cpu / (Decimal)batchSize).setScale(2) + ' ms');

System.debug('=== PERSISTED MASKED RECORD (from DB) ===');
System.debug('Request: ' + persistedSample.Request__c);
System.debug('Response: ' + persistedSample.Response__c);
System.debug('URL: ' + persistedSample.URL__c);
System.debug('RequestParameters: ' + persistedSample.RequestParameters__c);
Assert.isFalse(persistedSample.Request__c.contains(RAW_PASSWORD),
		'With the MaskingFramework_Enabled flag on the stored request should be masked; stored: ' + persistedSample.Request__c);

Assert.isTrue(BASELINE_WALL_MS >= 0 && BASELINE_CPU_MS >= 0,
		'No baseline numbers: switch the MaskingFramework_Enabled flag off, run this script, copy the two numbers it prints into '
		+ 'BASELINE_WALL_MS and BASELINE_CPU_MS, switch the flag back on and run it again.');

Long wallOverhead = wall - BASELINE_WALL_MS;
Long cpuOverhead = cpu - BASELINE_CPU_MS;

System.debug('=== OVERHEAD ===');
System.debug('Wall: +' + wallOverhead + ' ms');
System.debug('CPU: +' + cpuOverhead + ' ms');
System.debug('CPU per record: +' + (cpuOverhead / (Decimal)batchSize).setScale(2) + ' ms');

// Regression gate — runs against the managed-package runtime, which is where the 99cdf4e
// SOQL-cost regression manifested (and where an Apex-class CPU gate on the dev org would
// have missed it). Wall-clock overhead above the budget indicates the masker pre-step has
// picked up a slow cold-path SOQL or similar structural slowdown; CPU overhead above its
// budget indicates per-record masking work has ballooned.
//
// Budgets are calibrated from observed fast-path numbers (~270ms wall, ~610ms CPU overhead
// on the kern dev scratch org for 200 records) with ~3x headroom for CI variance — tight
// enough that re-introducing the MetadataRelationship-joined SOQL in SEL_MaskingTarget
// (~880ms cold) pushes wall overhead past the budget and fails this gate loudly.
// These budgets were measured with both passes in one transaction. If the two-run numbers
// differ from that, measure again and set new budgets.
Integer WALL_OVERHEAD_BUDGET_MS = 900;
Integer CPU_OVERHEAD_BUDGET_MS = 1800;
Assert.isTrue(wallOverhead < WALL_OVERHEAD_BUDGET_MS,
		'Masking wall-clock overhead exceeded budget: observed=' + wallOverhead + 'ms budget=' + WALL_OVERHEAD_BUDGET_MS + 'ms '
		+ '(would have caught 99cdf4e SOQL-cost regression — see commit history).');
Assert.isTrue(cpuOverhead < CPU_OVERHEAD_BUDGET_MS,
		'Masking CPU overhead exceeded budget: observed=' + cpuOverhead + 'ms budget=' + CPU_OVERHEAD_BUDGET_MS + 'ms.');

System.debug('=== GATE: PASS ===');
System.debug('Wall overhead ' + wallOverhead + 'ms < ' + WALL_OVERHEAD_BUDGET_MS + 'ms budget');
System.debug('CPU overhead ' + cpuOverhead + 'ms < ' + CPU_OVERHEAD_BUDGET_MS + 'ms budget');
