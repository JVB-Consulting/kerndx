/**
 * Section 86c: the bulk retry at volume, the inbound leg, then a handler too costly for its job (verify; subscriber org)
 *
 * Run after section 86b, and again every 30 seconds while it prints SECTION86 PENDING. It has two stages, and the
 * handoff row that is left tells it which one to run.
 *
 * Stage 1, while the handoff row of section 86 (RetryLiveBulkHandoff) is there: the inbound leg of section 86.
 * Section 86 put 120 inbound issues for API_SubscriberCreateAccount in the same selection as the outbound ones, each
 * linked to a Failed inbound call that holds its request. The job replays an inbound issue in the org: it reads the
 * request (path, method, body and key) from the call, checks the body against the hash the call keeps, sends it
 * through the inbound route again, with its changes kept, and marks the issue Resolved with the date when the replay
 * succeeds. The new call of the replay links to the call it replayed (Previous Attempt). A Queueable that replays
 * stops before it runs out of DML statements, queries or CPU time, and hands the requests it did not reach back to the
 * job engine, whose finalizer queues them in a new job. The job that held both kinds handed its inbound requests back
 * too (86b-7). So the run goes on after section 86's own Queueables, and the stage waits until every job of the run
 * has ended and, while an issue is still Open, for 60 seconds after the last one ended.
 *   86c-1. All 120 inbound issues are Resolved, each with a resolved date.
 *   86c-2. Each replay created its record: 120 Accounts named RetryLiveBulkInbound 0 to 119, one per issue.
 *   86c-3. The inbound calls since section 86 are the 120 Failed calls section 86 seeded, each still Failed, and one
 *          call per replay: 120 more, all Completed, each linked to a different seeded call. 240 in all.
 *   86c-4. No job of the run failed: every Queueable of the job engine this user created since section 86 began ended
 *          Completed, at the default job size and with no Asynchronous Job Setting (section 86 refuses to start with
 *          one). The PASS line says how many jobs were queued after section 86's own transaction: the jobs that took
 *          requests handed back, and the retries of the RetryOutboundApiCall flow.
 *   86c-cleanup. Deletes the 120 Accounts, the 120 inbound issues, then the 240 inbound calls (the issues go first: a
 *          call with an Open issue cannot be deleted), the log entries written since section 86 that name
 *          API_SubscriberCreateAccount in their location or message, the job's warnings that landed after section 86b,
 *          and the handoff row, then proves by query that none is left.
 *   86c-5. Starts the run of a handler too costly for its job, once the cleanup left nothing: seeds 6 Open inbound
 *          issues for API_RetryLiveCostlyInbound, each linked to a Failed inbound call that holds its request and the
 *          SHA-256 hex of its body, and presses the action once. The action queues all 6 in one Queueable. The handler
 *          saves one Account per request, and the fifth request in one transaction also sets 130 savepoints, which
 *          Salesforce counts as DML statements. After four replays in the same job it goes over the limit of 150 DML
 *          statements, so the job fails. It writes the handoff row RetryLiveBulkCostlyHandoff for stage 2.
 * Expected on the run of stage 1: 6 passed, 0 failed (86c-1 to 86c-5 and 86c-cleanup).
 *
 * Stage 2, while only the handoff row RetryLiveBulkCostlyHandoff is there: the handler too costly for its job. The
 * stage waits until every job of the run has ended and, while fewer than 7 jobs have run or an issue is still Open,
 * for 60 seconds after the last one ended.
 *   86c-6. One job of the run failed, and it failed on the DML statement limit.
 *   86c-7. The requests of the failed job ran again, each in a new job of its own: the job logged one warning that its
 *          6 inbound issues run again, each in a new job, and 6 more jobs ran, all Completed. 7 jobs in all.
 *   86c-8. All 6 issues are Resolved with a resolved date, each replay created its Account (RetryLiveBulkCostly 0 to
 *          5), and the calls are the 6 seeded calls, still Failed, and 6 Completed replay calls, each linked to a
 *          different seeded call. Alone in its job, a request is the first of its transaction and sets no savepoints.
 *   86c-costly-cleanup. Deletes the 6 Accounts, the issues and calls of API_RetryLiveCostlyInbound, the job's warnings
 *          and the log entries that name the handler since stage 1 started it, and the handoff row, then proves by query
 *          that none is left.
 * Expected on the run of stage 2: 4 passed, 0 failed (86c-6 to 86c-8 and 86c-costly-cleanup).
 *
 * Then run section-84-outbound-retry-live-log-cleanup.apex for the RetryLive log entries.
 *
 * Prerequisites:
 *   - sections 86 and 86b ran, and the handoff row of section 86 (RetryLiveBulkHandoff) is still there
 *   - the running user is the one who ran section 86 and holds the Kern Administrator permission set (Retry API Issue,
 *     so stage 1 may press the action, and Delete API Records, so the cleanups may delete API calls and issues)
 *   - API_SubscriberCreateAccount and its setting SubscriberCreateAccount deployed and active, with Mocking Enabled off
 *   - API_RetryLiveCostlyInbound and its setting RetryLiveCostlyInbound deployed and active, with Retry Issues on and
 *     Mocking Enabled off (Phase 1.4 deploys both)
 *
 * Run:
 *   sf apex run --file release-testing/scripts/section-86c-bulk-retry-inbound-leg.apex -o $SF_SUBSCRIBER_ORG_ALIAS
 */

System.debug('=== Section 86c: the bulk retry at volume, the inbound leg, then a handler too costly for its job (verify) ===');

Integer pass = 0;
Integer fail = 0;

final String SERVICE_INBOUND = API_SubscriberCreateAccount.class.getName();
final String SERVICE_COSTLY = API_RetryLiveCostlyInbound.class.getName();
final String ROW_PATTERN = '%RetryLive%';
final String HANDOFF_NAME = 'RetryLiveBulkHandoff';
final String COSTLY_HANDOFF_NAME = 'RetryLiveBulkCostlyHandoff';
final String INBOUND_MARKER = 'RetryLiveBulkInbound';
final String INBOUND_PATTERN = INBOUND_MARKER + '%';
final String COSTLY_MARKER = 'RetryLiveBulkCostly';
final String COSTLY_PATTERN = COSTLY_MARKER + '%';
// The log entries the replays wrote name the inbound service in their location or their message.
final String SERVICE_LOG_PATTERN = '%' + SERVICE_INBOUND + '%';
final String COSTLY_LOG_PATTERN = '%' + SERVICE_COSTLY + '%';
final String PROCESSOR_LOCATION_PATTERN = '%CTRL_RetryApiIssue/FailureReplayProcessor';
// The warning the job writes when the requests of a failed job run again.
final String RUN_AGAIN_TEXT = 'of a failed job run again';
final String DML_LIMIT_TEXT = 'Too many DML statements';
final String LAUNCHER_CLASS = 'UTIL_AdaptiveAsynchronousProcessor';
final String PACKAGE_NAMESPACE = 'kern';
final String STATUS_OPEN = 'Open';
final String STATUS_RESOLVED = 'Resolved';
final String STATUS_COMPLETED = 'Completed';
final String STATUS_FAILED = 'Failed';
final Set<String> JOB_ENDED = new Set<String> {'Completed', 'Failed', 'Aborted'};
final String JOB_FAILED = 'Failed';
final String HASH_ALGORITHM = 'SHA-256';
final String DIRECTION_INBOUND = 'Inbound';
final String COSTLY_PATH = '/v1/retry-live-costly-inbound';
final String INBOUND_METHOD = 'POST';
final String INBOUND_PHONE = '555-0100'; // the subscriber artifacts' Account rule requires a Phone or a Website
final String INBOUND_INDUSTRY = 'Technology'; // the subscriber artifacts' Account rule requires an Industry
final Integer EXPECTED_INBOUND = 120;
final Integer EXPECTED_INBOUND_CALLS = EXPECTED_INBOUND * 2;
final Integer COSTLY_COUNT = 6;
// The failed job, then one job for each of its requests.
final Integer COSTLY_EXPECTED_JOBS = COSTLY_COUNT + 1;
// A finalizer queues the next job just after a job ends; this long after the last end, no new job is coming.
final Integer SETTLE_SECONDS = 60;

List<kern__Foobar__c> handoffRows = [SELECT Id, kern__TextAreaLong__c FROM kern__Foobar__c WHERE Name = :HANDOFF_NAME LIMIT 1];
List<kern__Foobar__c> costlyHandoffRows = [SELECT Id, kern__TextAreaLong__c FROM kern__Foobar__c WHERE Name = :COSTLY_HANDOFF_NAME LIMIT 1];
if(handoffRows.isEmpty() && costlyHandoffRows.isEmpty())
{
	throw new System.AssertException('Section 86c: neither the handoff row of section 86 nor the one of stage 1 is there; run section 86 first');
}

if(!handoffRows.isEmpty())
{
	// Stage 1: the inbound leg of section 86.
	Map<String, Object> handoff = (Map<String, Object>)JSON.deserializeUntyped(handoffRows[0].kern__TextAreaLong__c);
	Datetime windowStart = Datetime.newInstance(Long.valueOf(String.valueOf(handoff.get('startedAtMs')))).addSeconds(-2);
	Datetime windowEnd = Datetime.newInstance(Long.valueOf(String.valueOf(handoff.get('finishedAtMs')))).addSeconds(5);
	Integer expectedJobs = Integer.valueOf(String.valueOf(handoff.get('expectedJobs')));

	// Every job of the run: section 86's own Queueables, then the jobs the finalizers queued for requests handed back.
	List<AsyncApexJob> jobs = [SELECT Id, Status, CreatedDate, CompletedDate, ExtendedStatus FROM AsyncApexJob
			WHERE ApexClass.Name = :LAUNCHER_CLASS AND ApexClass.NamespacePrefix = :PACKAGE_NAMESPACE AND JobType = 'Queueable'
			AND CreatedById = :UserInfo.getUserId() AND CreatedDate >= :windowStart];
	Integer firstJobs = 0;
	Boolean isAnyJobRunning = false;
	Datetime lastEnded;
	for(AsyncApexJob job : jobs)
	{
		firstJobs += job.CreatedDate <= windowEnd ? 1 : 0;
		isAnyJobRunning = isAnyJobRunning || !JOB_ENDED.contains(job.Status);
		lastEnded = job.CompletedDate != null && (lastEnded == null || job.CompletedDate > lastEnded) ? job.CompletedDate : lastEnded;
	}
	Integer outboundRowsLeft = [SELECT COUNT() FROM kern__ApiIssue__c WHERE kern__ServiceName__c LIKE :ROW_PATTERN];
	List<kern__ApiIssue__c> inboundIssues = [SELECT Id, kern__Status__c, kern__ResolvedDate__c, kern__ApiCall__c FROM kern__ApiIssue__c
			WHERE kern__ServiceName__c = :SERVICE_INBOUND AND kern__ApiCall__r.kern__IdempotencyKey__c LIKE :INBOUND_PATTERN];
	Integer openInbound = 0;
	for(kern__ApiIssue__c issue : inboundIssues)
	{
		openInbound += issue.kern__Status__c == STATUS_OPEN ? 1 : 0;
	}
	Boolean isSettling = openInbound > 0 && (lastEnded == null || lastEnded > Datetime.now().addSeconds(-SETTLE_SECONDS));

	if(firstJobs < expectedJobs || isAnyJobRunning || outboundRowsLeft > 0 || isSettling)
	{
		System.debug('SECTION86 PENDING: ' + firstJobs + ' of ' + expectedJobs + ' jobs of section 86 found, ' + jobs.size() + ' jobs of the run in all, '
				+ 'a job still running: ' + isAnyJobRunning + ', ' + openInbound + ' inbound issues still Open, ' + outboundRowsLeft
				+ ' RetryLive issues left (section 86b deletes them). Nothing was deleted. Run section 86b if it has not passed, then this script again.');
	}
	else
	{
		// 86c-1: every inbound issue was replayed and resolved.
		Integer unresolved = 0;
		for(kern__ApiIssue__c issue : inboundIssues)
		{
			unresolved += issue.kern__Status__c == STATUS_RESOLVED && issue.kern__ResolvedDate__c != null ? 0 : 1;
		}
		if(inboundIssues.size() == EXPECTED_INBOUND && unresolved == 0)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-1: all ' + inboundIssues.size() + ' inbound issues are Resolved with a resolved date');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-1: expected ' + EXPECTED_INBOUND + ' inbound issues Resolved with a date; got ' + inboundIssues.size() + ', '
					+ unresolved + ' not resolved');
		}

		// 86c-2: each replay kept its change: one Account per issue.
		Set<String> accountNames = new Set<String>();
		for(Account account : [SELECT Name FROM Account WHERE Name LIKE :INBOUND_PATTERN])
		{
			accountNames.add(account.Name);
		}
		Integer accountCount = [SELECT COUNT() FROM Account WHERE Name LIKE :INBOUND_PATTERN];
		if(accountNames.size() == EXPECTED_INBOUND && accountCount == EXPECTED_INBOUND)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-2: the replays created ' + accountCount + ' Accounts, one per issue');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-2: expected ' + EXPECTED_INBOUND + ' Accounts with distinct names; got ' + accountCount + ' Accounts, '
					+ accountNames.size() + ' distinct names');
		}

		// 86c-3: the seeded calls stay Failed, and each replay left one completed call linked to a different seeded call.
		Set<Id> seededCallIds = new Set<Id>();
		for(kern__ApiIssue__c issue : inboundIssues)
		{
			seededCallIds.add(issue.kern__ApiCall__c);
		}
		List<kern__ApiCall__c> inboundCalls = [SELECT Id, kern__Status__c, kern__PreviousAttempt__c FROM kern__ApiCall__c WHERE kern__ServiceName__c = :SERVICE_INBOUND
				AND CreatedDate >= :windowStart];
		Integer seededNotFailed = 0;
		Integer replaysNotCompleted = 0;
		Set<Id> replayedCallIds = new Set<Id>();
		for(kern__ApiCall__c call : inboundCalls)
		{
			if(seededCallIds.contains(call.Id))
			{
				seededNotFailed += call.kern__Status__c == STATUS_FAILED ? 0 : 1;
			}
			else
			{
				replaysNotCompleted += call.kern__Status__c == STATUS_COMPLETED && seededCallIds.contains(call.kern__PreviousAttempt__c) ? 0 : 1;
				replayedCallIds.add(call.kern__PreviousAttempt__c);
			}
		}
		Integer replayCount = inboundCalls.size() - seededCallIds.size();
		if(inboundCalls.size() == EXPECTED_INBOUND_CALLS && seededCallIds.size() == EXPECTED_INBOUND && seededNotFailed == 0 && replaysNotCompleted == 0
				&& replayedCallIds.size() == EXPECTED_INBOUND)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-3: ' + inboundCalls.size() + ' inbound calls: the ' + seededCallIds.size() + ' seeded calls still Failed, and '
					+ replayCount + ' replay calls, all Completed, each linked to a different seeded call');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-3: expected ' + EXPECTED_INBOUND_CALLS + ' inbound calls (' + EXPECTED_INBOUND + ' seeded and Failed, '
					+ EXPECTED_INBOUND + ' Completed replays each linked to a different seeded call); got ' + inboundCalls.size() + ' calls, '
					+ seededCallIds.size() + ' seeded, ' + seededNotFailed + ' seeded not Failed, ' + replaysNotCompleted + ' replays not Completed or not linked, '
					+ replayedCallIds.size() + ' seeded calls replayed');
		}

		// 86c-4: no job of the run failed, at the default job size.
		List<String> badJobs = new List<String>();
		for(AsyncApexJob job : jobs)
		{
			if(job.Status != STATUS_COMPLETED)
			{
				badJobs.add(job.Id + ' ' + job.Status + ' ' + job.ExtendedStatus);
			}
		}
		if(badJobs.isEmpty())
		{
			pass++;
			System.debug('SECTION86 PASS 86c-4: no job failed: all ' + jobs.size() + ' jobs of the run Completed, ' + (jobs.size() - firstJobs)
					+ ' of them queued after section 86 (requests handed back, and the flow\'s retries)');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-4: expected every job of the run Completed; not completed: ' + String.join(badJobs, ', ').left(2000));
		}

		// Cleanup: the replays' records, the inbound issues and calls, the job's later warnings, then the handoff.
		delete [SELECT Id FROM Account WHERE Name LIKE :INBOUND_PATTERN];
		// The issues first: a call with an Open issue cannot be deleted.
		delete inboundIssues;
		// A replay that failed has an Open issue of its own; delete it too, or the call cannot be deleted.
		delete [SELECT Id FROM kern__ApiIssue__c WHERE kern__ApiCall__c IN :inboundCalls];
		delete inboundCalls;
		delete handoffRows;
		delete [SELECT Id FROM kern__LogEntry__c WHERE (kern__ClassMethod__c LIKE :SERVICE_LOG_PATTERN OR kern__ShortMessage__c LIKE :SERVICE_LOG_PATTERN)
				AND CreatedDate >= :windowStart];
		delete [SELECT Id FROM kern__LogEntry__c WHERE kern__ClassMethod__c LIKE :PROCESSOR_LOCATION_PATTERN AND CreatedDate >= :windowStart];

		Integer left = [SELECT COUNT() FROM kern__LogEntry__c WHERE (kern__ClassMethod__c LIKE :SERVICE_LOG_PATTERN OR kern__ShortMessage__c LIKE :SERVICE_LOG_PATTERN)
				AND CreatedDate >= :windowStart]
				+ [SELECT COUNT() FROM kern__LogEntry__c WHERE kern__ClassMethod__c LIKE :PROCESSOR_LOCATION_PATTERN AND CreatedDate >= :windowStart]
				+ [SELECT COUNT() FROM Account WHERE Name LIKE :INBOUND_PATTERN]
				+ [SELECT COUNT() FROM kern__ApiIssue__c WHERE kern__ServiceName__c = :SERVICE_INBOUND AND CreatedDate >= :windowStart]
				+ [SELECT COUNT() FROM kern__ApiCall__c WHERE kern__ServiceName__c = :SERVICE_INBOUND AND CreatedDate >= :windowStart]
				+ [SELECT COUNT() FROM kern__Foobar__c WHERE Name = :HANDOFF_NAME];
		if(left == 0)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-cleanup: no Account, inbound issue, inbound call, replay log entry, job warning or handoff of section 86 is left');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-cleanup: ' + left + ' rows of section 86 left behind');
		}

		// 86c-5: start the run of the handler too costly for its job, once nothing of section 86 and no costly row is left.
		Integer costlyRowsLeft = [SELECT COUNT() FROM kern__ApiCall__c WHERE kern__ServiceName__c = :SERVICE_COSTLY]
				+ [SELECT COUNT() FROM kern__ApiIssue__c WHERE kern__ServiceName__c = :SERVICE_COSTLY]
				+ [SELECT COUNT() FROM Account WHERE Name LIKE :COSTLY_PATTERN];
		if(left > 0 || costlyRowsLeft > 0)
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-5: the costly run was not started: ' + left + ' rows of section 86 and ' + costlyRowsLeft + ' rows of an earlier '
					+ 'costly run are left; delete them (section 84b deletes RetryLive rows), then run sections 86 to 86c again');
		}
		else
		{
			Long costlyStartedAtMs = System.currentTimeMillis();
			System.Savepoint beforeCostlySeed = Database.setSavepoint();
			try
			{
				// Each request is held by a Failed call, as a failed request leaves it; the hash proves the body is an exact copy.
				List<kern__ApiCall__c> costlyCalls = new List<kern__ApiCall__c>();
				for(Integer index = 0; index < COSTLY_COUNT; index++)
				{
					String body = JSON.serialize(new Map<String, Object> {'accountName' => COSTLY_MARKER + ' ' + index, 'phone' => INBOUND_PHONE,
							'industry' => INBOUND_INDUSTRY});
					costlyCalls.add(new kern__ApiCall__c(kern__ServiceName__c = SERVICE_COSTLY, kern__Status__c = STATUS_FAILED, kern__Direction__c = DIRECTION_INBOUND,
							kern__URL__c = COSTLY_PATH, kern__HttpMethod__c = INBOUND_METHOD, kern__Request__c = body, kern__IdempotencyKey__c = COSTLY_MARKER + index,
							kern__IdempotencyKeyBodyHash__c = EncodingUtil.convertToHex(Crypto.generateDigest(HASH_ALGORITHM, Blob.valueOf(body)))));
				}
				insert costlyCalls;
				List<kern__ApiIssue__c> costlyIssues = new List<kern__ApiIssue__c>();
				for(kern__ApiCall__c costlyCall : costlyCalls)
				{
					costlyIssues.add(new kern__ApiIssue__c(kern__ServiceName__c = SERVICE_COSTLY, kern__Status__c = STATUS_OPEN, kern__Direction__c = DIRECTION_INBOUND,
							kern__ApiCall__c = costlyCall.Id));
				}
				insert costlyIssues;

				kern.FLOW_RetryApiIssues.DTO_Request request = new kern.FLOW_RetryApiIssues.DTO_Request();
				request.apiIssueIds = new List<String>();
				for(kern__ApiIssue__c issue : costlyIssues)
				{
					request.apiIssueIds.add(String.valueOf(issue.Id));
				}
				kern.FLOW_RetryApiIssues.DTO_Response response = kern.FLOW_RetryApiIssues.retryApiIssues(new List<kern.FLOW_RetryApiIssues.DTO_Request> {request}).get(0);
				String expectedMessage = String.format(System.Label.kern.RetryApiIssues_Queued, new List<Object> {COSTLY_COUNT, COSTLY_COUNT});
				if(response.success == true && response.jobId != null && response.queuedCount == COSTLY_COUNT && response.message == expectedMessage)
				{
					pass++;
					System.debug('SECTION86 PASS 86c-5: seeded ' + COSTLY_COUNT + ' open issues of ' + SERVICE_COSTLY + ' and the action queued all of them, job '
							+ response.jobId + '. Run this script again in 30 seconds for the costly run');
					insert new kern__Foobar__c(Name = COSTLY_HANDOFF_NAME, kern__TextAreaLong__c = JSON.serialize(new Map<String, Object>
					{
							'startedAtMs' => costlyStartedAtMs,
							'firstJobId' => response.jobId
					}));
				}
				else
				{
					Database.rollback(beforeCostlySeed);
					fail++;
					System.debug('SECTION86 FAIL 86c-5: expected success, a job id, ' + COSTLY_COUNT + ' queued and the labelled message; got success '
							+ response.success + ', job ' + response.jobId + ', queued ' + response.queuedCount + ', message: ' + response.message
							+ '. The seed was rolled back.');
				}
			}
			catch(Exception scenarioError)
			{
				Database.rollback(beforeCostlySeed);
				fail++;
				System.debug('SECTION86 FAIL 86c-5: ' + scenarioError.getMessage() + '. The seed was rolled back.\n' + scenarioError.getStackTraceString());
			}
		}

		System.debug('Section 86c, stage 1: ' + pass + ' passed, ' + fail + ' failed');
	}
}
else
{
	// Stage 2: the handler too costly for its job.
	Map<String, Object> costlyHandoff = (Map<String, Object>)JSON.deserializeUntyped(costlyHandoffRows[0].kern__TextAreaLong__c);
	Datetime costlyStart = Datetime.newInstance(Long.valueOf(String.valueOf(costlyHandoff.get('startedAtMs')))).addSeconds(-2);

	List<AsyncApexJob> jobs = [SELECT Id, Status, CompletedDate, ExtendedStatus FROM AsyncApexJob
			WHERE ApexClass.Name = :LAUNCHER_CLASS AND ApexClass.NamespacePrefix = :PACKAGE_NAMESPACE AND JobType = 'Queueable'
			AND CreatedById = :UserInfo.getUserId() AND CreatedDate >= :costlyStart];
	Boolean isAnyJobRunning = false;
	Datetime lastEnded;
	for(AsyncApexJob job : jobs)
	{
		isAnyJobRunning = isAnyJobRunning || !JOB_ENDED.contains(job.Status);
		lastEnded = job.CompletedDate != null && (lastEnded == null || job.CompletedDate > lastEnded) ? job.CompletedDate : lastEnded;
	}
	List<kern__ApiIssue__c> costlyIssues = [SELECT Id, kern__Status__c, kern__ResolvedDate__c, kern__ApiCall__c FROM kern__ApiIssue__c
			WHERE kern__ServiceName__c = :SERVICE_COSTLY AND kern__ApiCall__r.kern__IdempotencyKey__c LIKE :COSTLY_PATTERN];
	Integer openCostly = 0;
	for(kern__ApiIssue__c issue : costlyIssues)
	{
		openCostly += issue.kern__Status__c == STATUS_OPEN ? 1 : 0;
	}
	Boolean isSettling = (jobs.size() < COSTLY_EXPECTED_JOBS || openCostly > 0)
			&& (lastEnded == null || lastEnded > Datetime.now().addSeconds(-SETTLE_SECONDS));

	if(isAnyJobRunning || isSettling)
	{
		System.debug('SECTION86 PENDING: the costly run has ' + jobs.size() + ' of ' + COSTLY_EXPECTED_JOBS + ' jobs, a job still running: ' + isAnyJobRunning
				+ ', ' + openCostly + ' issues still Open. Nothing was deleted. Run this script again in 30 seconds.');
	}
	else
	{
		// 86c-6: one job failed, on the DML statement limit.
		List<AsyncApexJob> failedJobs = new List<AsyncApexJob>();
		Integer completedJobs = 0;
		for(AsyncApexJob job : jobs)
		{
			if(job.Status == JOB_FAILED)
			{
				failedJobs.add(job);
			}
			completedJobs += job.Status == STATUS_COMPLETED ? 1 : 0;
		}
		if(failedJobs.size() == 1 && failedJobs[0].ExtendedStatus?.contains(DML_LIMIT_TEXT) == true)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-6: one job of the costly run failed, on the DML statement limit: ' + failedJobs[0].ExtendedStatus);
		}
		else
		{
			fail++;
			List<String> failures = new List<String>();
			for(AsyncApexJob job : failedJobs)
			{
				failures.add(job.Id + ' ' + job.ExtendedStatus);
			}
			System.debug('SECTION86 FAIL 86c-6: expected one job Failed with "' + DML_LIMIT_TEXT + '"; got ' + failedJobs.size() + ' failed: '
					+ String.join(failures, ', ').left(2000));
		}

		// 86c-7: the failed job's requests ran again, each in a new job of its own.
		List<kern__LogEntry__c> processorWarnings = [SELECT Id, kern__ShortMessage__c FROM kern__LogEntry__c
				WHERE kern__ClassMethod__c LIKE :PROCESSOR_LOCATION_PATTERN AND CreatedDate >= :costlyStart];
		Integer runAgainWarnings = 0;
		Integer runAgainIssues = 0;
		for(kern__LogEntry__c warning : processorWarnings)
		{
			String message = warning.kern__ShortMessage__c ?? '';
			String leadingCount = message.substringBefore(' ');
			if(message.contains(RUN_AGAIN_TEXT))
			{
				runAgainWarnings++;
				runAgainIssues += leadingCount.isNumeric() ? Integer.valueOf(leadingCount) : 0;
			}
		}
		if(runAgainWarnings == 1 && runAgainIssues == COSTLY_COUNT && completedJobs == COSTLY_COUNT && jobs.size() == COSTLY_EXPECTED_JOBS)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-7: the job logged that its ' + runAgainIssues + ' inbound issues run again, each in a new job, and '
					+ completedJobs + ' more jobs ran, all Completed; ' + jobs.size() + ' jobs in all');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-7: expected one "' + RUN_AGAIN_TEXT + '" warning for ' + COSTLY_COUNT + ' issues, ' + COSTLY_COUNT
					+ ' Completed jobs and ' + COSTLY_EXPECTED_JOBS + ' jobs in all; got ' + runAgainWarnings + ' warnings for ' + runAgainIssues + ' issues, '
					+ completedJobs + ' Completed, ' + jobs.size() + ' jobs');
		}

		// 86c-8: every request was resolved alone in its job, with its Account and one replay call.
		Integer unresolved = 0;
		Set<Id> seededCallIds = new Set<Id>();
		for(kern__ApiIssue__c issue : costlyIssues)
		{
			unresolved += issue.kern__Status__c == STATUS_RESOLVED && issue.kern__ResolvedDate__c != null ? 0 : 1;
			seededCallIds.add(issue.kern__ApiCall__c);
		}
		Set<String> accountNames = new Set<String>();
		for(Account account : [SELECT Name FROM Account WHERE Name LIKE :COSTLY_PATTERN])
		{
			accountNames.add(account.Name);
		}
		Integer accountCount = [SELECT COUNT() FROM Account WHERE Name LIKE :COSTLY_PATTERN];
		List<kern__ApiCall__c> costlyCalls = [SELECT Id, kern__Status__c, kern__PreviousAttempt__c FROM kern__ApiCall__c WHERE kern__ServiceName__c = :SERVICE_COSTLY];
		Integer seededNotFailed = 0;
		Integer replaysNotCompleted = 0;
		Set<Id> replayedCallIds = new Set<Id>();
		for(kern__ApiCall__c call : costlyCalls)
		{
			if(seededCallIds.contains(call.Id))
			{
				seededNotFailed += call.kern__Status__c == STATUS_FAILED ? 0 : 1;
			}
			else
			{
				replaysNotCompleted += call.kern__Status__c == STATUS_COMPLETED && seededCallIds.contains(call.kern__PreviousAttempt__c) ? 0 : 1;
				replayedCallIds.add(call.kern__PreviousAttempt__c);
			}
		}
		if(costlyIssues.size() == COSTLY_COUNT && unresolved == 0 && accountCount == COSTLY_COUNT && accountNames.size() == COSTLY_COUNT
				&& costlyCalls.size() == COSTLY_COUNT * 2 && seededNotFailed == 0 && replaysNotCompleted == 0 && replayedCallIds.size() == COSTLY_COUNT)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-8: all ' + costlyIssues.size() + ' issues are Resolved with a date, with ' + accountCount + ' Accounts and '
					+ costlyCalls.size() + ' calls: the seeded calls still Failed, and one Completed replay call for each');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-8: expected ' + COSTLY_COUNT + ' issues Resolved, ' + COSTLY_COUNT + ' Accounts and ' + COSTLY_COUNT * 2
					+ ' calls; got ' + costlyIssues.size() + ' issues, ' + unresolved + ' not resolved, ' + accountCount + ' Accounts (' + accountNames.size()
					+ ' distinct names), ' + costlyCalls.size() + ' calls, ' + seededNotFailed + ' seeded not Failed, ' + replaysNotCompleted
					+ ' replays not Completed or not linked, ' + replayedCallIds.size() + ' seeded calls replayed');
		}

		// Cleanup: the Accounts, the issues before the calls, the job's warnings and the handler's log entries, then the handoff.
		delete [SELECT Id FROM Account WHERE Name LIKE :COSTLY_PATTERN];
		delete [SELECT Id FROM kern__ApiIssue__c WHERE kern__ServiceName__c = :SERVICE_COSTLY OR kern__ApiCall__c IN :costlyCalls];
		delete costlyCalls;
		delete processorWarnings;
		delete [SELECT Id FROM kern__LogEntry__c WHERE (kern__ClassMethod__c LIKE :COSTLY_LOG_PATTERN OR kern__ShortMessage__c LIKE :COSTLY_LOG_PATTERN)
				AND CreatedDate >= :costlyStart];
		delete costlyHandoffRows;

		Integer left = [SELECT COUNT() FROM Account WHERE Name LIKE :COSTLY_PATTERN]
				+ [SELECT COUNT() FROM kern__ApiIssue__c WHERE kern__ServiceName__c = :SERVICE_COSTLY]
				+ [SELECT COUNT() FROM kern__ApiCall__c WHERE kern__ServiceName__c = :SERVICE_COSTLY]
				+ [SELECT COUNT() FROM kern__LogEntry__c WHERE kern__ClassMethod__c LIKE :PROCESSOR_LOCATION_PATTERN AND CreatedDate >= :costlyStart]
				+ [SELECT COUNT() FROM kern__LogEntry__c WHERE (kern__ClassMethod__c LIKE :COSTLY_LOG_PATTERN OR kern__ShortMessage__c LIKE :COSTLY_LOG_PATTERN)
						AND CreatedDate >= :costlyStart]
				+ [SELECT COUNT() FROM kern__Foobar__c WHERE Name = :COSTLY_HANDOFF_NAME];
		if(left == 0)
		{
			pass++;
			System.debug('SECTION86 PASS 86c-costly-cleanup: no Account, issue, call, job warning, log entry or handoff of the costly run is left; '
					+ 'run section-84-outbound-retry-live-log-cleanup.apex next');
		}
		else
		{
			fail++;
			System.debug('SECTION86 FAIL 86c-costly-cleanup: ' + left + ' rows of the costly run left behind');
		}

		System.debug('Section 86c, stage 2: ' + pass + ' passed, ' + fail + ' failed');
	}
}
