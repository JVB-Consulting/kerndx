// Single-size perf pass. Pass the size via the SIZE constant below.
//
// How the baseline is taken
// -------------------------
// The script runs twice for each size. Each run measures one pass, and the MaskingFramework_Enabled
// feature flag (Masking Framework Enabled) decides which:
//
//   1. Baseline run, with the flag switched OFF: masking does not run, so the run measures the plain
//      insert and checks that the stored request still holds the raw password 'hunter2' (a value the
//      shipped active rules mask). It prints a PERF_BASELINE line with the two numbers to copy into
//      BASELINE_CPU_MS and BASELINE_WALL_MS below.
//   2. Masked run, with the flag switched back ON (as shipped): masking runs, the run checks that
//      'hunter2' is gone from the stored request, and it prints the PERF_ROW line against the baseline.
//
// Run each pass twice and keep the second run: the first run after the flag is deployed reads cold
// caches and can be twice as slow.
//
// The flag is read once per transaction, so one run cannot measure both passes. A trigger bypass
// (kern.TRG_Base.bypass) does not give a baseline: a bypassed save is still masked. Switch the flag
// back on after the baseline run; it switches masking off for every user of the org while it is off.
//
//   node release-testing/runner/cmdt-deployer.js masking-framework-disabled   (flag off, for the baseline run)
//   node release-testing/runner/cmdt-deployer.js masking-framework-enabled    (flag back on, as shipped)
//
// Each pass rolls its save back, so the run leaves no API call and needs no delete permission.
Integer batchSize = __SIZE__;

// Copy these two numbers from the PERF_BASELINE line of the baseline run of the same size. -1 means not taken yet.
Long BASELINE_CPU_MS = -1;
Long BASELINE_WALL_MS = -1;

String RAW_PASSWORD = 'hunter2';

String sampleRequest = '{"user":"alice@example.com","password":"hunter2","ssn":"123-45-6789","card":"4111-1111-1111-1111","jwt":"eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.abcdef"}';
String sampleResponse = '{"status":"ok","token":"secret-abc123","phone":"555-123-4567"}';
String sampleUrl = 'https://admin:hunter2@api.example.com/path';
String sampleParameters = '{"apiKey":"AKIAIOSFODNN7EXAMPLE","email":"bob@example.com"}';

Boolean isMaskingEnabled = kern.UTIL_FeatureFlag.isEnabled('MaskingFramework_Enabled');

List<kern__ApiCall__c> records = new List<kern__ApiCall__c>();
for(Integer i = 0; i < batchSize; i++)
{
	kern__ApiCall__c call = new kern__ApiCall__c();
	call.kern__ServiceName__c = (isMaskingEnabled ? 'PerfMasked_' : 'PerfBaseline_') + batchSize;
	call.kern__Direction__c = 'Inbound';
	call.kern__Status__c = 'Completed';
	call.kern__Request__c = sampleRequest;
	call.kern__Response__c = sampleResponse;
	call.kern__URL__c = sampleUrl + '/' + i;
	call.kern__RequestParameters__c = sampleParameters;
	records.add(call);
}

SavePoint beforeSweepSave = Database.setSavepoint();
Long cpuStart = Limits.getCpuTime();
Long wallStart = System.currentTimeMillis();
insert records;
Long wall = System.currentTimeMillis() - wallStart;
Long cpu = Limits.getCpuTime() - cpuStart;

kern__ApiCall__c sample =
[
		SELECT kern__Request__c
		FROM kern__ApiCall__c
		WHERE Id = :records[0].Id
];
Database.rollback(beforeSweepSave);

Decimal perRecord = batchSize == 0 ? 0 : ((Decimal)cpu / batchSize).setScale(2);

if(!isMaskingEnabled)
{
	Assert.isTrue(sample.kern__Request__c.contains(RAW_PASSWORD),
			'With the MaskingFramework_Enabled flag off the stored request should hold the raw password; stored: ' + sample.kern__Request__c);
	System.debug('PERF_BASELINE: count=' + batchSize + ' baseline_cpu_ms=' + cpu + ' baseline_wall_ms=' + wall + ' baseline_per_record_ms=' + perRecord
			+ ' persisted_raw=true (set BASELINE_CPU_MS = ' + cpu + '; and BASELINE_WALL_MS = ' + wall
			+ '; switch the MaskingFramework_Enabled flag back on, then run this script again)');
	return;
}

Boolean persisted = sample.kern__Request__c.contains('***SECRET***') && !sample.kern__Request__c.contains(RAW_PASSWORD);
Assert.isFalse(sample.kern__Request__c.contains(RAW_PASSWORD),
		'With the MaskingFramework_Enabled flag on the stored request should be masked; stored: ' + sample.kern__Request__c);
Assert.isTrue(BASELINE_CPU_MS >= 0 && BASELINE_WALL_MS >= 0,
		'No baseline numbers: switch the MaskingFramework_Enabled flag off, run this script, copy the two numbers it prints into '
		+ 'BASELINE_CPU_MS and BASELINE_WALL_MS, switch the flag back on and run it again.');

Decimal baselinePerRecord = batchSize == 0 ? 0 : ((Decimal)BASELINE_CPU_MS / batchSize).setScale(2);
Decimal overheadPerRecord = (perRecord - baselinePerRecord).setScale(2);
Decimal budgetShare = ((Decimal)cpu / 10000 * 100).setScale(1);

System.debug('PERF_ROW: count=' + batchSize + ' baseline_cpu_ms=' + BASELINE_CPU_MS + ' baseline_wall_ms=' + BASELINE_WALL_MS
		+ ' masked_cpu_ms=' + cpu + ' masked_wall_ms=' + wall + ' baseline_per_record_ms=' + baselinePerRecord + ' masked_per_record_ms=' + perRecord
		+ ' overhead_per_record_ms=' + overheadPerRecord + ' budget_share_pct=' + budgetShare + ' persisted_masked=' + persisted);
