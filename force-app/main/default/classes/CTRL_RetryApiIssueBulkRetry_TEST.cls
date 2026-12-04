// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests for the bulk retry of selected API issues. Most tests schedule through
 * CTRL_RetryApiIssue.scheduleBulkRetryOfIssues inside Test.startTest() and Test.stopTest(), so the job runs as the platform
 * runs it, and assert what the job sent and what it left open.
 *
 * The tests of what one job does before its limits run out run the job's processor (FailureReplayProcessor) directly. They
 * then ask it the two questions the job engine asks: which items it did not run, and which items of a failed job may run
 * again. Their inbound handler (LimitUsingInbound) uses the share of a limit that the test sets.
 *
 * @see CTRL_RetryApiIssue
 * @see CTRL_RetryApiIssue_TEST
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date October 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.NcssCount, PMD.NcssTypeCount')
@IsTest(seeAllData=false isParallel=false)
private class CTRL_RetryApiIssueBulkRetry_TEST
{
	/**
	 * @description The outbound service whose calls succeed and whose setting allows retries.
	 */
	private static final String SERVICE_NAME = API_PostExample.class.getName();

	/**
	 * @description The outbound service whose setting does not allow retries.
	 */
	private static final String SERVICE_WITHOUT_RETRY_NAME = API_GetPwndPasswords.class.getName();

	/**
	 * @description The name of the one parameter every seeded request carries, so two requests differ only by its value.
	 */
	private static final String PARAMETER_NAME = 'reference';

	/**
	 * @description How many open issues the duplicate tests log for one request.
	 */
	private static final Integer DUPLICATE_ISSUE_COUNT = 3;

	/**
	 * @description A job size below the duplicate count, so issues of one request would fall into different batches if
	 * the job grouped them only within a batch.
	 */
	private static final Integer JOB_SIZE_BELOW_DUPLICATE_COUNT = 1;

	/**
	 * @description The start of a triggering record value that is not a record id, as a subscriber may write one.
	 */
	private static final String NON_ID_RECORD_PREFIX = 'ORDER-';
	/**
	 * @description How many digits follow the prefix of a triggering record value that is not a record id.
	 */
	private static final Integer NON_ID_RECORD_DIGITS = 8;

	/**
	 * @description Where the job logs its warnings.
	 */
	private static final String PROCESSOR_LOG_LOCATION = CTRL_RetryApiIssue.class.getName() + '/FailureReplayProcessor';

	/**
	 * @description Where scheduleBulkRetryOfIssues logs its refusal.
	 */
	private static final String ENTRY_LOG_LOCATION = CTRL_RetryApiIssue.class.getName() + '/scheduleBulkRetryOfIssues';

	/**
	 * @description The words the job's warning about an open call starts its reason with.
	 */
	private static final String OPEN_CALL_WARNING_PHRASE = 'still in progress';

	/**
	 * @description The inbound service whose requests the inbound tests replay.
	 */
	private static final String INBOUND_SERVICE_NAME = API_Echo.class.getName();

	/**
	 * @description The path of the inbound requests the inbound tests replay. It matches the route of the inbound setting.
	 */
	private static final String INBOUND_REQUEST_PATH = '/echo/test';

	/**
	 * @description The route the inbound setting of the inbound tests answers to.
	 */
	private static final String INBOUND_ROUTE_PATH = '/echo/*';

	/**
	 * @description The routing priority of the inbound setting of the inbound tests.
	 */
	private static final Integer INBOUND_ROUTE_PRIORITY = 100;

	/**
	 * @description The HTTP method of the inbound requests the inbound tests replay.
	 */
	private static final String INBOUND_REQUEST_METHOD = 'POST';

	/**
	 * @description How many inbound issues the mock answer test replays.
	 */
	private static final Integer MOCK_ANSWERED_INBOUND_ISSUE_COUNT = 2;

	/**
	 * @description The words the job's warning about mock answers follows its count with.
	 */
	private static final String MOCK_ANSWERED_WARNING_PHRASE = ' API issue(s) not resolved: the call was answered with mock data';

	/**
	 * @description Company name of the test user who holds the Kern API Issue Resolver permission set: a Standard User
	 * with no other Kern permission set.
	 */
	private static final String API_ISSUE_RESOLVER_USER_COMPANY = 'CTRL_RetryApiIssueBulkRetry_TEST-resolver';

	/**
	 * @description Company name of the user without the permission, a Standard User who holds no Kern permission set.
	 */
	private static final String USER_WITHOUT_RETRY_PERMISSION_COMPANY = 'CTRL_RetryApiIssueBulkRetry_TEST-no-permission';

	/**
	 * @description The inbound service of the tests that measure the job's limits: its handler uses the share of a limit
	 * that the test sets.
	 */
	private static final String LIMIT_USING_SERVICE_NAME = LimitUsingInbound.class.getName();

	/**
	 * @description The share of the DML statement limit that one replay of the handler uses, so that two replays fit in
	 * one job and a third does not. With the work the framework does for each replay, one replay uses a little more.
	 */
	private static final Decimal DML_STATEMENT_SHARE_FOR_TWO_REPLAYS = 0.32;

	/**
	 * @description The share of the query limit that one replay of the handler uses, so that two replays fit in one job
	 * and a third does not.
	 */
	private static final Decimal QUERY_SHARE_FOR_TWO_REPLAYS = 0.36;

	/**
	 * @description How much CPU time, in milliseconds, the bulk retry job keeps back for its work after the last replay.
	 * It is the same amount the job uses (CTRL_RetryApiIssue keeps back 2,000 ms, in a constant the test cannot read).
	 */
	private static final Integer JOB_CPU_TIME_RESERVE_MILLISECONDS = 2000;

	/**
	 * @description The number of the replay that uses CPU time in the CPU time test. This replay counts until less CPU time
	 * is left than the job keeps back. Every other replay uses none.
	 */
	private static final Integer CPU_TIME_USING_REPLAY_NUMBER = 2;

	/**
	 * @description How many inbound issues the CPU time test selects: more than the two the job replays before it stops.
	 */
	private static final Integer CPU_TIME_TEST_ISSUE_COUNT = 6;

	/**
	 * @description The words the CPU time test adds to its messages when the org started the CPU time count again between
	 * two replays, so a failure shows that the test checked only the outcome of each issue.
	 */
	private static final String CPU_TIME_COUNT_STARTED_AGAIN_NOTE = ' (the CPU time count started again between replays, so only the outcome of each issue was checked)';

	/**
	 * @description How many DML statements are left when the job's first replay starts, in the test that proves the first
	 * replay always runs. It is fewer than the job keeps back for its own work after the replays, and enough for one
	 * replay of a handler that saves nothing.
	 */
	private static final Integer DML_STATEMENTS_LEFT_BEFORE_THE_FIRST_REPLAY = 9;

	/**
	 * @description How many inbound issues the tests of a stop before the DML statement or query limit replay: two fit in
	 * one job, the third does not.
	 */
	private static final Integer LIMIT_TEST_ISSUE_COUNT = 3;

	/**
	 * @description How many replays fit in one job in the tests of a stop before the DML statement, query or CPU time
	 * limit.
	 */
	private static final Integer REPLAYS_IN_ONE_JOB = 2;

	/**
	 * @description How many cheap inbound replays the test of a selection that one job can finish runs.
	 */
	private static final Integer CHEAP_REPLAY_COUNT = 5;

	/**
	 * @description The words of the job's log entry when it hands issues back to run in a new job.
	 */
	private static final String HAND_BACK_PHRASE = 'continue in a new job';

	/**
	 * @description The words of the entry about a new job when the job sent outbound calls.
	 */
	private static final String SENT_CALLS_PHRASE = 'sent outbound calls';

	/**
	 * @description The words of the entry about a new job when too few DML statements are left.
	 */
	private static final String DML_STATEMENTS_PHRASE = 'DML statements';

	/**
	 * @description The words of the entry about a new job when too few queries are left.
	 */
	private static final String QUERIES_PHRASE = 'queries';

	/**
	 * @description The words of the entry about a new job when too little CPU time is left.
	 */
	private static final String CPU_TIME_PHRASE = 'CPU time';

	/**
	 * @description How the entry starts that names the requests of a failed job that run again, when it counts one issue.
	 */
	private static final String RUN_AGAIN_ENTRY_START = '1 inbound API issue(s) of a failed job run again';

	/**
	 * @description How the entry starts that says issues continue in a new job, when it counts one issue.
	 */
	private static final String ONE_ISSUE_HANDED_BACK_START = '1 API issue(s) ' + HAND_BACK_PHRASE;

	/**
	 * @description The job size of the test of a mixed selection that runs as a chain of jobs.
	 */
	private static final Integer CHAIN_JOB_SIZE = 3;

	/**
	 * @description How many inbound issues the test of a mixed selection in a chain of jobs selects.
	 */
	private static final Integer CHAIN_INBOUND_ISSUE_COUNT = 2;

	/**
	 * @description How many outbound issues the test of a mixed selection in a chain of jobs selects.
	 */
	private static final Integer CHAIN_OUTBOUND_ISSUE_COUNT = 5;

	/**
	 * @description How many jobs the chain of the mixed selection needs: one sends three calls, one sends two calls and
	 * hands back one inbound request, and one replays the two inbound requests.
	 */
	private static final Integer CHAIN_JOB_COUNT = 3;

	/**
	 * @description The job type of a Queueable job, as the platform records it.
	 */
	private static final String QUEUEABLE_JOB_TYPE = 'Queueable';

	/**
	 * @description A job size an administrator could set in BatchSize__c that is above the largest job size the save
	 * statement limit allows, so the bulk retry must lower it.
	 */
	private static final Integer CONFIGURED_JOB_SIZE_ABOVE_THE_CAP = 100;

	/**
	 * @description How many jobs one request more than the largest job size needs: one full job and one job with the
	 * request left over.
	 */
	private static final Integer JOBS_FOR_ONE_REQUEST_MORE_THAN_THE_CAP = 2;

	/**
	 * @description The fewest save statements (DML statements) a job of the largest job size must leave of the 150 one
	 * transaction may use.
	 */
	private static final Integer MINIMUM_SPARE_SAVE_STATEMENTS = 10;

	/**
	 * @description The character the long address path of a call is filled with.
	 */
	private static final String PATH_FILL_CHARACTER = 'x';

	/**
	 * @description The character an address path starts with, after the address of the named credential.
	 */
	private static final String PATH_START = '/';

	/**
	 * @description The save statements (DML statements) one call costs on the path that saves the most: it resolves its
	 * issue and keeps its address in a file. Each of its 3 saves costs 2 save statements, one to mark the point the save
	 * can go back to and one for the write. Measured, not read from code.
	 */
	private static final Integer SAVE_STATEMENTS_FOR_ONE_CALL_WITH_A_FILE = 6;

	/**
	 * @description The share of the DML statement limit that each replay of LimitUsingInbound uses. A test sets it.
	 */
	private static Decimal dmlStatementShare = 0;

	/**
	 * @description The share of the query limit that each replay of LimitUsingInbound uses. A test sets it.
	 */
	private static Decimal queryShare = 0;

	/**
	 * @description The number of the replay of LimitUsingInbound that counts until less CPU time is left than the job keeps
	 * back. A test sets it; 0 means no replay uses CPU time.
	 */
	private static Integer cpuTimeUsingReplayNumber = 0;

	/**
	 * @description What LimitUsingInbound read from the CPU time limit in each replay, in the order of the replays.
	 */
	private static final List<CpuTimeReading> CPU_TIME_READINGS = new List<CpuTimeReading>();

	/**
	 * @description How many times LimitUsingInbound has run a replay in this test.
	 */
	private static Integer handlerReplayCount = 0;

	/**
	 * @description Creates two Standard Users: one who holds the Kern API Issue Resolver permission set, and one who
	 * holds no Kern permission set. They are created in setup so that System.runAs checks their permissions afresh in
	 * each test.
	 */
	@TestSetup
	private static void setupUsers()
	{
		TST_Factory.newUserWithPermissionSet(SEL_Profile.PROFILE_STANDARD_USER, API_ISSUE_RESOLVER_USER_COMPANY, CTRL_RetryApiIssue.API_ISSUE_RESOLVER_PERMISSION_SET_NAME);
		TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER, USER_WITHOUT_RETRY_PERMISSION_COMPANY);
	}

	/**
	 * @description Finds the test user who holds the Kern API Issue Resolver permission set.
	 *
	 * @return The Standard User holding only the Kern API Issue Resolver permission set
	 */
	private static User getUserWithApiIssueResolverPermissionSet()
	{
		return new SEL_User().findByCompanyName(API_ISSUE_RESOLVER_USER_COMPANY);
	}

	/**
	 * @description Finds the test user who holds no Kern permission set, and asserts that this user does not hold the
	 * Retry API Issue permission. When the package is installed for all users, the install gives the permission to
	 * every profile, so every user holds it. A refusal test in such an org would not be testing a user without the
	 * permission, and the assertion says so.
	 *
	 * @return The user without the permission, guaranteed to lack the permission
	 */
	private static User getUserWithoutRetryPermission()
	{
		return CTRL_RetryApiIssue_TEST.assertLacksRetryPermission(new SEL_User().findByCompanyName(USER_WITHOUT_RETRY_PERMISSION_COMPANY));
	}

	/**
	 * @description Builds an open outbound issue with no idempotency key, not yet saved, for one request: its parameters hash is the hash of the
	 * request parameters, as the engine logs it.
	 *
	 * @param serviceName The service the request was sent to
	 * @param recordId The record the request was made for, or null
	 * @param parameterValue The value of the request's one parameter
	 *
	 * @return The issue, not yet saved
	 */
	private static ApiIssue__c newOpenIssue(String serviceName, Id recordId, String parameterValue)
	{
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(serviceName, recordId, PARAMETER_NAME, parameterValue);
		return TST_Factory.newApiIssue(apiCall, UTIL_Crypto.generateMD5Hash(apiCall.RequestParameters__c));
	}

	/**
	 * @description Builds an open outbound issue of the service whose calls succeed, for a fresh request made for the running
	 * user, with no idempotency key. The service fails a request made for no record, so every issue it sends names one.
	 *
	 * @return The issue, not yet saved
	 */
	private static ApiIssue__c newOpenIssue()
	{
		return newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), UTIL_Random.randomName());
	}

	/**
	 * @description Saves the issues.
	 *
	 * @param issues The issues to save
	 *
	 * @return The ids of the saved issues
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static Set<Id> insertIssues(List<ApiIssue__c> issues)
	{
		DML_Builder.newTransaction().withSystemMode().doInsert(issues).execute();
		return UTIL_SObject.extractIds(issues);
	}

	/**
	 * @description Saves a call record.
	 *
	 * @param apiCall The call to save
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static void insertCall(ApiCall__c apiCall)
	{
		DML_Builder.newTransaction().withSystemMode().doInsert(apiCall).execute();
	}
	/**
	 * @description Counts the calls of a service.
	 *
	 * @param serviceName The service whose calls are counted
	 *
	 * @return How many calls the service has
	 */
	private static Integer countCalls(String serviceName)
	{
		return new SEL_ApiCall().findByServiceName(serviceName).size();
	}

	/**
	 * @description Counts the open issues of a service.
	 *
	 * @param serviceName The service whose open issues are counted
	 *
	 * @return How many open issues the service has
	 */
	private static Integer countOpenIssues(String serviceName)
	{
		return new SEL_ApiIssue().findUnresolvedByService(serviceName).size();
	}

	/**
	 * @description Registers the service's own setting with Resolve Issues turned off, so the engine's own resolution of
	 * matching issues after a successful call cannot resolve the duplicates and hide whether the job did.
	 *
	 * @param serviceName The service whose setting is registered
	 */
	private static void registerSettingWithoutIssueResolution(String serviceName)
	{
		ApiSetting__mdt setting = new SEL_ApiSetting().findByClassName(serviceName);
		setting.ResolveIssues__c = false;
		TST_Mock.register(ApiSetting__mdt.SObjectType, setting);
	}

	/**
	 * @description Registers a setting for the service that allows retries, with the given changes on top.
	 *
	 * @param overrides The setting fields to change
	 */
	private static void registerSetting(Map<SObjectField, Object> overrides)
	{
		Map<SObjectField, Object> settingOverrides = new Map<SObjectField, Object> {ApiSetting__mdt.RetryIssues__c => true};
		settingOverrides.putAll(overrides);
		TST_Factory.newOutboundApiSetting(SERVICE_NAME, settingOverrides);
	}

	/**
	 * @description Schedules the bulk retry of the issues as the given user, and lets the job run.
	 *
	 * @param runningUser The user who presses Retry Selected
	 * @param issueIds The ids of the selected issues
	 *
	 * @return What the entry answered
	 */
	private static CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduleAs(User runningUser, Set<Id> issueIds)
	{
		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry;
		System.runAs(runningUser)
		{
			Test.startTest();
			scheduledRetry = CTRL_RetryApiIssue.scheduleBulkRetryOfIssues(issueIds);
			Test.stopTest();
		}
		return scheduledRetry;
	}

	/**
	 * @description Asserts the status of every given issue.
	 *
	 * @param issueIds The issues to check
	 * @param expectedStatus The status each must have
	 */
	private static void assertStatus(Set<Id> issueIds, String expectedStatus)
	{
		assertStatus(issueIds, expectedStatus, '');
	}

	/**
	 * @description Asserts the status of every given issue, and adds the given details to the message of a failure.
	 *
	 * @param issueIds The issues to check
	 * @param expectedStatus The status each must have
	 * @param details Text added to the end of the message when the check fails
	 */
	private static void assertStatus(Set<Id> issueIds, String expectedStatus, String details)
	{
		for(ApiIssue__c issue : (List<ApiIssue__c>)new SEL_ApiIssue().findById(issueIds))
		{
			Assert.areEqual(expectedStatus, issue.Status__c, 'Expected issue ' + issue.Id + ' to be ' + expectedStatus + details);
		}
	}

	/**
	 * @description Asserts the status of one issue.
	 *
	 * @param issueId The issue to check
	 * @param expectedStatus The status it must have
	 */
	private static void assertStatus(Id issueId, String expectedStatus)
	{
		assertStatus(new Set<Id> {issueId}, expectedStatus);
	}

	/**
	 * @description Asserts that the job logged, at warn, that it skipped issues because a call is still in progress.
	 */
	private static void assertOpenCallWarning()
	{
		LogEntry__c warning = new SEL_LogEntry().findByMethod(PROCESSOR_LOG_LOCATION);
		Assert.isNotNull(warning, 'Expected the job to log the issues it skipped for an open call');
		Assert.isTrue(warning.ShortMessage__c.contains(OPEN_CALL_WARNING_PHRASE), 'Expected the warning to name the open call, got ' + warning.ShortMessage__c);
	}

	/**
	 * @description Three open issues logged for one keyed request (one service, record, parameters and key) are sent once,
	 * and the one success resolves all three. The setting has Resolve Issues off, so only the job can resolve the other two.
	 */
	@IsTest
	private static void shouldSendOneCallForKeyedDuplicateIssues()
	{
		registerSettingWithoutIssueResolution(SERVICE_NAME);
		Set<Id> issueIds = insertDuplicateIssues(UTIL_Random.randomUUID());
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call for the one request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Three open issues logged for one request without a key, the shape an exhausted automatic retry leaves,
	 * are sent once, and the one success resolves all three.
	 */
	@IsTest
	private static void shouldSendOneCallForUnkeyedDuplicateIssuesOfOneRequest()
	{
		registerSettingWithoutIssueResolution(SERVICE_NAME);
		Set<Id> issueIds = insertDuplicateIssues(null);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call for the one request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Seeds open issues logged for one request, of the service whose calls succeed, made for the running user.
	 *
	 * @param idempotencyKey The request's idempotency key, or null
	 *
	 * @return The ids of the saved issues
	 */
	private static Set<Id> insertDuplicateIssues(String idempotencyKey)
	{
		String parameterValue = UTIL_Random.randomName();
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		for(Integer index = 0; index < DUPLICATE_ISSUE_COUNT; index++)
		{
			ApiIssue__c issue = newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), parameterValue);
			issue.IdempotencyKey__c = idempotencyKey;
			issues.add(issue);
		}
		return insertIssues(issues);
	}

	/**
	 * @description Sets the bulk retry job size below the duplicate count.
	 */
	private static void useJobSizeBelowTheDuplicateCount()
	{
		useJobSize(JOB_SIZE_BELOW_DUPLICATE_COUNT);
	}

	/**
	 * @description Sets how many requests each job of the bulk retry holds.
	 *
	 * @param jobSize How many requests each job holds
	 */
	private static void useJobSize(Integer jobSize)
	{
		SEL_AsynchronousJobSetting.mockedSetting = (AsynchronousJobSetting__mdt)TST_Builder.of(AsynchronousJobSetting__mdt.SObjectType)
				.withOverride(AsynchronousJobSetting__mdt.BatchSize__c, jobSize)
				.withoutInsertion(true)
				.build();
	}

	/**
	 * @description Keyed duplicates of one request are sent once and all resolved even when the job size is below their
	 * count: the job holds the request as one item, so its duplicates never fall into different batches.
	 */
	@IsTest
	private static void shouldSendOneCallForKeyedDuplicatesBeyondTheJobSize()
	{
		useJobSizeBelowTheDuplicateCount();
		registerSettingWithoutIssueResolution(SERVICE_NAME);
		Set<Id> issueIds = insertDuplicateIssues(UTIL_Random.randomUUID());
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(DUPLICATE_ISSUE_COUNT, scheduledRetry.queuedCount, 'Expected every duplicate to be counted as queued');
		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call for the one request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Unkeyed duplicates of one request, the shape an exhausted automatic retry leaves, are sent once and all
	 * resolved even when the job size is below their count.
	 */
	@IsTest
	private static void shouldSendOneCallForUnkeyedDuplicatesBeyondTheJobSize()
	{
		useJobSizeBelowTheDuplicateCount();
		registerSettingWithoutIssueResolution(SERVICE_NAME);
		Set<Id> issueIds = insertDuplicateIssues(null);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call for the one request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description A triggering record value that is not a record id does not stop the job: the rest of the batch is
	 * still sent and resolved.
	 */
	@IsTest
	private static void shouldSendTheBatchWhenATriggeringRecordIsNotAnId()
	{
		ApiIssue__c issueWithoutRecordId = newOpenIssue();
		issueWithoutRecordId.TriggeringRecordId__c = NON_ID_RECORD_PREFIX + UTIL_Random.randomNumeric(NON_ID_RECORD_DIGITS);
		ApiIssue__c plainIssue = newOpenIssue();
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issueWithoutRecordId, plainIssue});

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.queuedCount, 'Expected both issues to be queued');
		assertStatus(plainIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Two open issues for one record but with different parameters are two requests, and both are sent.
	 */
	@IsTest
	private static void shouldSendSeparateCallsForDifferentRequests()
	{
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c>
		{
				newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), UTIL_Random.randomName()),
				newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), UTIL_Random.randomName())
		});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 2, countCalls(SERVICE_NAME), 'Expected one call per request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Two open issues of one record with no parameters hash are never taken for one request: each is its own
	 * group, so both are sent.
	 */
	@IsTest
	private static void shouldSendSeparateCallsWhenTheHashIsMissing()
	{
		List<ApiIssue__c> issues = new List<ApiIssue__c> {newOpenIssue(), newOpenIssue()};
		for(ApiIssue__c issue : issues)
		{
			issue.RequestParametersHash__c = null;
		}
		Set<Id> issueIds = insertIssues(issues);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 2, countCalls(SERVICE_NAME), 'Expected one call per issue without a hash');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Of three selected open issues, only the one the job will not certainly skip is handed over and counted:
	 * the flagged one and the one of a service without retries stay open and are not counted as queued.
	 */
	@IsTest
	private static void shouldQueueOnlyTheIssuesTheJobWouldNotCertainlySkip()
	{
		ApiIssue__c flaggedIssue = newOpenIssue();
		flaggedIssue.ExternalSystemMayHaveActed__c = true;
		ApiIssue__c plainIssue = newOpenIssue();
		ApiIssue__c issueWithoutRetry = newOpenIssue(SERVICE_WITHOUT_RETRY_NAME, null, UTIL_Random.randomName());
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {flaggedIssue, plainIssue, issueWithoutRetry});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.selectedCount, 'Expected every selected open issue to be counted as selected');
		Assert.areEqual(1, scheduledRetry.queuedCount, 'Expected only the plain issue to be queued');
		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call, for the plain issue');
		assertStatus(plainIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
		assertStatus(new Set<Id> {flaggedIssue.Id, issueWithoutRetry.Id}, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description An issue of an inactive service is not sent, stays open and no new issue is logged.
	 */
	@IsTest
	private static void shouldNotSendForAnInactiveService()
	{
		registerSetting(new Map<SObjectField, Object> {ApiSetting__mdt.IsActive__c => false});
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call to an inactive service');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(issueIds.size(), countOpenIssues(SERVICE_NAME), 'Expected no new issue');
	}

	/**
	 * @description An issue of a service whose required feature flag is off is not sent, stays open and no new issue is
	 * logged.
	 */
	@IsTest
	private static void shouldNotSendWhenTheRequiredFeatureFlagIsOff()
	{
		registerSetting(new Map<SObjectField, Object> {ApiSetting__mdt.RequiredFeatureFlag__c => TST_Factory.newFeatureFlag(UTIL_Random.randomName(), false)});
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while the required flag is off');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(issueIds.size(), countOpenIssues(SERVICE_NAME), 'Expected no new issue');
	}

	/**
	 * @description An issue of a service whose bypass feature flag is on is not sent, stays open and no new issue is logged.
	 */
	@IsTest
	private static void shouldNotSendWhenTheBypassFeatureFlagIsOn()
	{
		registerSetting(new Map<SObjectField, Object> {ApiSetting__mdt.BypassFeatureFlag__c => TST_Factory.newFeatureFlag(UTIL_Random.randomName())});
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while the bypass flag is on');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(issueIds.size(), countOpenIssues(SERVICE_NAME), 'Expected no new issue');
	}

	/**
	 * @description While the switch that disables every API is on, open issues of a service that accepts retries are not
	 * queued, nothing is sent and the issues stay open.
	 */
	@IsTest
	private static void shouldNotQueueWhileEveryApiIsDisabled()
	{
		TST_Factory.newFeatureFlag(API_Base.FLAG_DISABLE_ALL_APIS);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue(), newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.selectedCount, 'Expected both open issues to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected nothing queued while every API is disabled');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job while every API is disabled');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while every API is disabled');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description While only the switch that disables every outbound API is on, open outbound issues of a service that
	 * accepts retries are not queued, nothing is sent and the issues stay open.
	 */
	@IsTest
	private static void shouldNotQueueWhileEveryOutboundApiIsDisabled()
	{
		TST_Factory.newFeatureFlag(API_Outbound.FLAG_DISABLE_ALL_OUTBOUND_APIS);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue(), newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected nothing queued while every outbound API is disabled');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job while every outbound API is disabled');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while every outbound API is disabled');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description An issue whose own call is waiting for its automatic retry is not sent again: it stays open and the
	 * skip is logged at warn.
	 */
	@IsTest
	private static void shouldSkipAnIssueWhoseOwnCallIsStillOpen()
	{
		LOG_Builder.ignoreTestMode = true;
		ApiCall__c ownCall = TST_Factory.newOutboundApiCall(SERVICE_NAME);
		ownCall.Status__c = SEL_ApiCall.STATUS_RETRY;
		ownCall.NextRetry__c = Datetime.now().addHours(1);
		insertCall(ownCall);
		ApiIssue__c issue = newOpenIssue(SERVICE_NAME, null, UTIL_Random.randomName());
		issue.ApiCall__c = ownCall.Id;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while the issue\'s own call is open');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		assertOpenCallWarning();
	}

	/**
	 * @description An issue whose record has a call another user started, still being sent, is not sent: it stays open and
	 * the skip is logged at warn. The call stays at Processing: a Queued outbound call saved in a test is sent by the
	 * outbound call flow's own job when the test stops, before the bulk retry job reads it.
	 */
	@IsTest
	private static void shouldSkipAnIssueWhoseRecordHasAnotherUsersOpenCall()
	{
		LOG_Builder.ignoreTestMode = true;
		Id recordId = UserInfo.getUserId();
		ApiCall__c otherUsersCall = TST_Factory.newOutboundApiCall(SERVICE_NAME, recordId);
		otherUsersCall.Status__c = SEL_ApiCall.STATUS_PROCESSING;
		insertCall(otherUsersCall);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue(SERVICE_NAME, recordId, UTIL_Random.randomName())});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while another call for the record is open');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		assertOpenCallWarning();
	}

	/**
	 * @description An issue whose Triggering Record ID is an order number, not a record id, is not sent while a retried
	 * call for the same order number waits at Retry. It stays open and the skip is logged at warn, as for a record id.
	 * The waiting call is not the issue's own call: an earlier bulk retry made it.
	 */
	@IsTest
	private static void shouldSkipAnIssueWhoseOrderNumberHasARetriedCallWaiting()
	{
		LOG_Builder.ignoreTestMode = true;
		String orderNumber = NON_ID_RECORD_PREFIX + UTIL_Random.randomNumeric(NON_ID_RECORD_DIGITS);
		ApiCall__c retriedCall = TST_Factory.newOutboundApiCall(SERVICE_NAME);
		retriedCall.TriggeringRecordId__c = orderNumber;
		retriedCall.Status__c = SEL_ApiCall.STATUS_RETRY;
		retriedCall.NextRetry__c = Datetime.now().addHours(1);
		insertCall(retriedCall);
		ApiIssue__c issue = newOpenIssue(SERVICE_NAME, null, UTIL_Random.randomName());
		issue.TriggeringRecordId__c = orderNumber;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while a call for the order number waits at Retry');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		assertOpenCallWarning();
	}

	/**
	 * @description An issue whose Triggering Record ID is a record id in its short form of 15 characters is not sent while
	 * a retried call for the same value waits at Retry. The issue and the call both hold the same 15 characters, as the
	 * framework copies the value as it is.
	 *
	 * The issue stays open and the skip is logged at warn.
	 */
	@IsTest
	private static void shouldSkipAnIssueWhoseShortRecordIdHasARetriedCallWaiting()
	{
		LOG_Builder.ignoreTestMode = true;
		String shortRecordId = String.valueOf(UTIL_Random.randomId(Account.SObjectType)).left(SEL_ApiCall.SHORT_RECORD_ID_LENGTH);
		ApiCall__c retriedCall = TST_Factory.newOutboundApiCall(SERVICE_NAME);
		retriedCall.TriggeringRecordId__c = shortRecordId;
		retriedCall.Status__c = SEL_ApiCall.STATUS_RETRY;
		retriedCall.NextRetry__c = Datetime.now().addHours(1);
		insertCall(retriedCall);
		ApiIssue__c issue = newOpenIssue(SERVICE_NAME, null, UTIL_Random.randomName());
		issue.TriggeringRecordId__c = shortRecordId;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call while a call for the short record id waits at Retry');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		assertOpenCallWarning();
	}

	/**
	 * @description An issue with no call record, whose record has no open call, is sent and resolved: the open-call check
	 * does not hold back an issue it has nothing to check against.
	 */
	@IsTest
	private static void shouldSendAnIssueThatHasNoCallRecord()
	{
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), UTIL_Random.randomName())});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected the issue to be sent');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Of two open issues, the one the remote system may already have processed is not sent and stays open;
	 * the other is sent and resolved.
	 */
	@IsTest
	private static void shouldSkipAFlaggedIssue()
	{
		ApiIssue__c flaggedIssue = newOpenIssue();
		flaggedIssue.ExternalSystemMayHaveActed__c = true;
		ApiIssue__c plainIssue = newOpenIssue();
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {flaggedIssue, plainIssue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call, for the issue not flagged');
		assertStatus(flaggedIssue.Id, SEL_ApiIssue.STATUS_OPEN);
		assertStatus(plainIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description A request one of whose duplicates the remote system may already have processed is not sent from the
	 * other: nothing is queued, no call is made and both issues stay open, so the warning on the marked one is not hidden.
	 */
	@IsTest
	private static void shouldNotSendARequestWithAFlaggedDuplicate()
	{
		String parameterValue = UTIL_Random.randomName();
		ApiIssue__c flaggedIssue = newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), parameterValue);
		flaggedIssue.ExternalSystemMayHaveActed__c = true;
		ApiIssue__c plainIssue = newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), parameterValue);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {flaggedIssue, plainIssue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected no issue of the request to be queued');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for a request with a flagged duplicate');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description Of a selection holding an open issue, a resolved issue and an id that names no issue, only the open
	 * issue is counted, queued and resolved.
	 */
	@IsTest
	private static void shouldQueueOnlyOpenIssuesAndReturnTheCount()
	{
		ApiIssue__c openIssue = newOpenIssue();
		ApiIssue__c resolvedIssue = newOpenIssue();
		resolvedIssue.Status__c = SEL_ApiIssue.STATUS_RESOLVED;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {openIssue, resolvedIssue});
		issueIds.add(UTIL_Random.randomId(ApiIssue__c.SObjectType));

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(1, scheduledRetry.selectedCount, 'Expected only the open issue to be counted as selected');
		Assert.areEqual(1, scheduledRetry.queuedCount, 'Expected only the open issue to be queued');
		Assert.isNotNull(scheduledRetry.jobId, 'Expected a job for the open issue');
		assertStatus(openIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description A selection with no open issue schedules no job, counts nothing and sends nothing.
	 */
	@IsTest
	private static void shouldReturnNoJobWhenNoSelectedIssueIsOpen()
	{
		ApiIssue__c resolvedIssue = newOpenIssue();
		resolvedIssue.Status__c = SEL_ApiIssue.STATUS_RESOLVED;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {resolvedIssue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.isNull(scheduledRetry.jobId, 'Expected no job when no selected issue is open');
		Assert.areEqual(0, scheduledRetry.selectedCount, 'Expected nothing counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected nothing queued');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call');
	}

	/**
	 * @description An issue of a service whose setting does not allow retries is not sent and stays open.
	 */
	@IsTest
	private static void shouldNotSendForAServiceWithoutRetryIssues()
	{
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue(SERVICE_WITHOUT_RETRY_NAME, null, UTIL_Random.randomName())});
		Integer callCountBefore = countCalls(SERVICE_WITHOUT_RETRY_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(callCountBefore, countCalls(SERVICE_WITHOUT_RETRY_NAME), 'Expected no call to a service without retries');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description In one selection that mixes two services, each service gets its own answer to "does it accept retries":
	 * the issues of the service that accepts retries are sent and resolved, and those of the service that does not are
	 * neither queued nor sent and stay open. The issues of the two services alternate, so an answer shared by every issue
	 * of the selection would queue all four or none.
	 */
	@IsTest
	private static void shouldDecideForEachServiceInAMixedSelection()
	{
		List<ApiIssue__c> acceptingIssues = new List<ApiIssue__c> {newOpenIssue(), newOpenIssue()};
		List<ApiIssue__c> issuesWithoutRetry = new List<ApiIssue__c>
		{
				newOpenIssue(SERVICE_WITHOUT_RETRY_NAME, null, UTIL_Random.randomName()),
				newOpenIssue(SERVICE_WITHOUT_RETRY_NAME, null, UTIL_Random.randomName())
		};
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issuesWithoutRetry.get(0), acceptingIssues.get(0), issuesWithoutRetry.get(1), acceptingIssues.get(1)});
		Integer acceptingCallCountBefore = countCalls(SERVICE_NAME);
		Integer withoutRetryCallCountBefore = countCalls(SERVICE_WITHOUT_RETRY_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.selectedCount, 'Expected every selected open issue to be counted as selected');
		Assert.areEqual(acceptingIssues.size(), scheduledRetry.queuedCount, 'Expected only the issues of the service that accepts retries to be queued');
		Assert.areEqual(acceptingCallCountBefore + acceptingIssues.size(), countCalls(SERVICE_NAME), 'Expected one call for each issue of the service that accepts retries');
		Assert.areEqual(withoutRetryCallCountBefore, countCalls(SERVICE_WITHOUT_RETRY_NAME), 'Expected no call to the service without retries');
		assertStatus(UTIL_SObject.extractIds(acceptingIssues), SEL_ApiIssue.STATUS_RESOLVED);
		assertStatus(UTIL_SObject.extractIds(issuesWithoutRetry), SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description The call the job sends links to the call of the issue it was sent for (PreviousAttempt__c), so the
	 * attempts of one request can be followed from the first to the last.
	 */
	@IsTest
	private static void shouldLinkTheOutboundRetryCallToTheOriginalInTheJob()
	{
		ApiCall__c originalCall = TST_Factory.newOutboundApiCall(SERVICE_NAME, UserInfo.getUserId(), PARAMETER_NAME, UTIL_Random.randomName());
		originalCall.Status__c = SEL_ApiCall.STATUS_FAILED;
		insertCall(originalCall);
		ApiIssue__c issue = TST_Factory.newApiIssue(originalCall, UTIL_Crypto.generateMD5Hash(originalCall.RequestParameters__c));
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {issue});

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
		List<ApiCall__c> retryCalls = new List<ApiCall__c>();
		for(ApiCall__c apiCall : new SEL_ApiCall().findByServiceName(SERVICE_NAME))
		{
			if(apiCall.Id != originalCall.Id)
			{
				retryCalls.add(apiCall);
			}
		}
		Assert.areEqual(1, retryCalls.size(), 'Expected one call sent by the job');
		Assert.areEqual(originalCall.Id, retryCalls.get(0).PreviousAttempt__c, 'Expected the job\'s call to link to the original call');
	}

	/**
	 * @description An issue whose call is marked as a permanent failure is not queued and not sent: running it again
	 * cannot help. It stays open.
	 */
	@IsTest
	private static void shouldNotQueueAnIssueWhoseCallIsMarkedPermanent()
	{
		ApiCall__c originalCall = TST_Factory.newOutboundApiCall(SERVICE_NAME, UserInfo.getUserId(), PARAMETER_NAME, UTIL_Random.randomName());
		originalCall.Status__c = SEL_ApiCall.STATUS_FAILED;
		originalCall.IsPermanentFailure__c = true;
		insertCall(originalCall);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {TST_Factory.newApiIssue(originalCall, UTIL_Crypto.generateMD5Hash(originalCall.RequestParameters__c))});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(1, scheduledRetry.selectedCount, 'Expected the open issue to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected the issue of a permanent failure not to be queued');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description Saves a failed call for a request, and an open issue on it.
	 *
	 * @param parameterValue The value of the request's one parameter
	 * @param isPermanentFailure Whether the call is marked as a permanent failure
	 *
	 * @return The issue, saved
	 */
	private static ApiIssue__c insertIssueOnAFailedCall(String parameterValue, Boolean isPermanentFailure)
	{
		return insertIssueOnAFailedCall(UserInfo.getUserId(), parameterValue, isPermanentFailure);
	}

	/**
	 * @description Saves a failed call for a request on the given triggering record, and an open issue on it.
	 *
	 * @param triggeringRecordId The record the request was made for, or null for a request with no record
	 * @param parameterValue The value of the request's one parameter
	 * @param isPermanentFailure Whether the call is marked as a permanent failure
	 *
	 * @return The issue, saved
	 */
	private static ApiIssue__c insertIssueOnAFailedCall(Id triggeringRecordId, String parameterValue, Boolean isPermanentFailure)
	{
		ApiCall__c failedCall = TST_Factory.newOutboundApiCall(SERVICE_NAME, triggeringRecordId, PARAMETER_NAME, parameterValue);
		failedCall.Status__c = SEL_ApiCall.STATUS_FAILED;
		failedCall.IsPermanentFailure__c = isPermanentFailure;
		insertCall(failedCall);
		ApiIssue__c issue = TST_Factory.newApiIssue(failedCall, UTIL_Crypto.generateMD5Hash(failedCall.RequestParameters__c));
		insertIssues(new List<ApiIssue__c> {issue});
		return issue;
	}

	/**
	 * @description Saves two open issues logged for one request, each on its own failed call: the first on a call marked
	 * as a permanent failure, the second, the plain issue, on a call that is not. Both have the same service, record and
	 * parameters, so they share one request key and are duplicates of each other.
	 *
	 * @return The two saved issues: first the issue on the permanent call, then the plain issue
	 */
	private static List<ApiIssue__c> insertRequestWithAnIssueOnAPermanentCall()
	{
		String parameterValue = UTIL_Random.randomName();
		return new List<ApiIssue__c> {insertIssueOnAFailedCall(parameterValue, true), insertIssueOnAFailedCall(parameterValue, false)};
	}

	/**
	 * @description A request with two open issues, one of them on a call that failed permanently, is not queued from its
	 * duplicate: nothing is queued, no job starts, no call is made and both issues stay open. Sending it from the plain
	 * issue would send a request the remote system may already have processed.
	 */
	@IsTest
	private static void shouldNotQueueARequestWithADuplicateOnAPermanentCall()
	{
		Set<Id> issueIds = UTIL_SObject.extractIds(insertRequestWithAnIssueOnAPermanentCall());
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.selectedCount, 'Expected both open issues to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected no issue of the request to be queued');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job for a request with an issue on a permanent failure');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description An operator selects only the plain issue of a request whose other open issue is on a call that failed
	 * permanently. The other issue was not selected, but it still holds the request back: nothing is queued, no job
	 * starts, no call is made and both issues stay open.
	 */
	@IsTest
	private static void shouldNotQueueARequestWhenOnlyItsPlainIssueIsSelected()
	{
		List<ApiIssue__c> requestIssues = insertRequestWithAnIssueOnAPermanentCall();
		ApiIssue__c plainIssue = requestIssues.get(1);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), new Set<Id> {plainIssue.Id});

		Assert.areEqual(1, scheduledRetry.selectedCount, 'Expected only the plain issue to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected the plain issue not to be queued');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job for a request with an open issue on a permanent failure');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(UTIL_SObject.extractIds(requestIssues), SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description An operator selects only the plain issue of a request that has no triggering record, and whose other
	 * open issue is on a call that failed permanently. The other issue was not selected, but it still holds the request
	 * back: nothing is queued, no job starts, no call is made and both issues stay open.
	 */
	@IsTest
	private static void shouldNotQueueARequestWithoutARecordWhenItsOtherIssueIsOnAPermanentCall()
	{
		String parameterValue = UTIL_Random.randomName();
		ApiIssue__c permanentIssue = insertIssueOnAFailedCall(null, parameterValue, true);
		ApiIssue__c plainIssue = insertIssueOnAFailedCall(null, parameterValue, false);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), new Set<Id> {plainIssue.Id});

		Assert.areEqual(1, scheduledRetry.selectedCount, 'Expected only the plain issue to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected the plain issue not to be queued');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job for a request with an open issue on a permanent failure');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(new Set<Id> {permanentIssue.Id, plainIssue.Id}, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description An operator selects only the plain issue of a request whose other open issue is marked as possibly
	 * processed by the remote system. The marked issue was not selected, but it still holds the request back: nothing is
	 * queued, no job starts, no call is made and both issues stay open, so the warning on the marked issue is not hidden.
	 */
	@IsTest
	private static void shouldNotQueueARequestWhenItsFlaggedIssueIsNotSelected()
	{
		String parameterValue = UTIL_Random.randomName();
		ApiIssue__c flaggedIssue = newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), parameterValue);
		flaggedIssue.ExternalSystemMayHaveActed__c = true;
		ApiIssue__c plainIssue = newOpenIssue(SERVICE_NAME, UserInfo.getUserId(), parameterValue);
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {flaggedIssue, plainIssue});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), new Set<Id> {plainIssue.Id});

		Assert.areEqual(1, scheduledRetry.selectedCount, 'Expected only the plain issue to be counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected the plain issue not to be queued');
		Assert.isNull(scheduledRetry.jobId, 'Expected no job for a request with a flagged open issue');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description The retry of every open issue of a service schedules no job when its only request has an open issue on
	 * a call that failed permanently. Both issues stay open.
	 */
	@IsTest
	private static void shouldNotScheduleAServiceRetryForARequestWithADuplicateOnAPermanentCall()
	{
		Set<Id> issueIds = UTIL_SObject.extractIds(insertRequestWithAnIssueOnAPermanentCall());
		Integer callCountBefore = countCalls(SERVICE_NAME);
		Id jobId;

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			jobId = CTRL_RetryApiIssue.scheduleBulkRetry(SERVICE_NAME, 0);
			Test.stopTest();
		}

		Assert.isNull(jobId, 'Expected no job for a request with an issue on a permanent failure');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description The retry of every open issue of a service also checks the open issues the running user cannot see.
	 * The request has two open issues, and the one on a call that failed permanently is hidden from the user. The hidden
	 * issue still holds the request back: no job starts, no call is made and both issues stay open.
	 *
	 * TST_Mock.registerNext gives each read of the issues its own answer. The read of the service's issues returns only
	 * the plain issue. The read of the other open issues of the same request also returns the hidden one.
	 */
	@IsTest
	private static void shouldNotScheduleAServiceRetryWhenAnUnseenDuplicateIsOnAPermanentCall()
	{
		List<ApiIssue__c> requestIssues = insertRequestWithAnIssueOnAPermanentCall();
		ApiIssue__c unseenIssue = requestIssues.get(0);
		ApiIssue__c plainIssue = requestIssues.get(1);
		Integer callCountBefore = countCalls(SERVICE_NAME);
		Id jobId;

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			TST_Mock.registerNext(ApiIssue__c.SObjectType, plainIssue);
			TST_Mock.registerNext(ApiIssue__c.SObjectType, new List<SObject> {plainIssue, unseenIssue});
			Test.startTest();
			jobId = CTRL_RetryApiIssue.scheduleBulkRetry(SERVICE_NAME, 0);
			Test.stopTest();
		}

		Assert.isNull(jobId, 'Expected no job for a request with an unseen issue on a permanent failure');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call for the request');
		assertStatus(UTIL_SObject.extractIds(requestIssues), SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description A request with an issue on a call that failed permanently does not hold back a different request in the
	 * same selection: the other request is queued, sent and resolved, and the refused request's issues stay open.
	 */
	@IsTest
	private static void shouldStillQueueAPlainRequestBesideARefusedOne()
	{
		Set<Id> refusedIssueIds = UTIL_SObject.extractIds(insertRequestWithAnIssueOnAPermanentCall());
		ApiIssue__c plainIssue = newOpenIssue();
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {plainIssue});
		issueIds.addAll(refusedIssueIds);
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(issueIds.size(), scheduledRetry.selectedCount, 'Expected every open issue to be counted as selected');
		Assert.areEqual(1, scheduledRetry.queuedCount, 'Expected only the issue of the plain request to be queued');
		Assert.isNotNull(scheduledRetry.jobId, 'Expected a job for the plain request');
		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected one call, for the plain request');
		assertStatus(plainIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
		assertStatus(refusedIssueIds, SEL_ApiIssue.STATUS_OPEN);
	}

	/**
	 * @description Saves an open inbound issue made by hand: it links to no call and holds the request in its own fields, so a
	 * replay runs the request from those fields. Each issue has its own body, so no two issues are the same request.
	 *
	 * @return The saved issue
	 */
	private static ApiIssue__c newInboundIssue()
	{
		return newInboundIssue(INBOUND_SERVICE_NAME);
	}

	/**
	 * @description Saves an open inbound issue made by hand for the given service: it links to no call and holds the
	 * request in its own fields. Each issue has its own body, so no two issues are the same request.
	 *
	 * @param serviceName The inbound service the request was made to
	 *
	 * @return The saved issue
	 */
	private static ApiIssue__c newInboundIssue(String serviceName)
	{
		return (ApiIssue__c)TST_Builder.of(ApiIssue__c.SObjectType)
				.withOverride(ApiIssue__c.Direction__c, SEL_ApiIssue.DIRECTION_INBOUND)
				.withOverride(ApiIssue__c.ServiceName__c, serviceName)
				.withOverride(ApiIssue__c.Status__c, SEL_ApiIssue.STATUS_OPEN)
				.withOverride(ApiIssue__c.RequestPath__c, INBOUND_REQUEST_PATH)
				.withOverride(ApiIssue__c.RequestMethod__c, INBOUND_REQUEST_METHOD)
				.withOverride(ApiIssue__c.RequestBody__c, '{"reference":"' + UTIL_Random.randomName() + '"}')
				.build();
	}

	/**
	 * @description When the Mock All Inbound APIs feature flag is on, the job's replays are answered with mock data and the
	 * handlers never run. Such an answer resolves nothing. So both issues stay open with no resolved date. The job logs
	 * one warning that counts both issues and says a mock answered them, as it does for an outbound call.
	 */
	@IsTest
	private static void shouldCountAndLogInboundReplaysAnsweredByAMock()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.newInboundApiSetting
				(
						INBOUND_SERVICE_NAME,
						INBOUND_ROUTE_PATH,
						INBOUND_ROUTE_PRIORITY,
						new Map<SObjectField, Object>
						{
								ApiSetting__mdt.LogIssues__c => true,
								ApiSetting__mdt.RetryIssues__c => true,
								ApiSetting__mdt.ResolveIssues__c => false,
								ApiSetting__mdt.IdempotencyEnabled__c => false,
								ApiSetting__mdt.MockingEnabled__c => false
						}
				);
		TST_Factory.newFeatureFlag(API_Inbound.FLAG_MOCK_ALL_INBOUND_APIS);
		Set<Id> issueIds = new Set<Id>();
		for(Integer count = 0; count < MOCK_ANSWERED_INBOUND_ISSUE_COUNT; count++)
		{
			issueIds.add(newInboundIssue().Id);
		}

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		for(ApiIssue__c issue : (List<ApiIssue__c>)new SEL_ApiIssue().findById(issueIds))
		{
			Assert.isNull(issue.ResolvedDate__c, 'Expected issue ' + issue.Id + ' to get no resolved date');
		}
		List<LogEntry__c> warnings = new SEL_LogEntry().findAllByMethod(PROCESSOR_LOG_LOCATION);
		Assert.areEqual(1, warnings.size(), 'Expected exactly one warning from the job');
		Assert.isTrue
				(
						warnings.get(0).ShortMessage__c.startsWith(MOCK_ANSWERED_INBOUND_ISSUE_COUNT + MOCK_ANSWERED_WARNING_PHRASE),
						'Expected the count of both issues a mock answered, got ' + warnings.get(0).ShortMessage__c
				);
	}

	/**
	 * @description A user without the Retry API Issue permission schedules nothing: no job, both counts zero, no call, and
	 * one warn at the entry naming the permission.
	 */
	@IsTest
	private static void shouldRefuseTheIdEntryToAUserWithoutThePermission()
	{
		LOG_Builder.ignoreTestMode = true;
		Set<Id> issueIds = insertIssues(new List<ApiIssue__c> {newOpenIssue()});
		Integer callCountBefore = countCalls(SERVICE_NAME);

		CTRL_RetryApiIssue.DTO_ScheduledBulkRetry scheduledRetry = scheduleAs(getUserWithoutRetryPermission(), issueIds);

		Assert.isNull(scheduledRetry.jobId, 'Expected no job for a user without the permission');
		Assert.areEqual(0, scheduledRetry.selectedCount, 'Expected nothing counted as selected');
		Assert.areEqual(0, scheduledRetry.queuedCount, 'Expected nothing queued');
		Assert.areEqual(callCountBefore, countCalls(SERVICE_NAME), 'Expected no call');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_OPEN);
		LogEntry__c refusal = new SEL_LogEntry().findByMethod(ENTRY_LOG_LOCATION);
		Assert.isNotNull(refusal, 'Expected the refusal to be logged at the entry');
		Assert.isTrue
				(
						refusal.ShortMessage__c.contains(CTRL_RetryApiIssue.RETRY_API_ISSUE_CUSTOM_PERMISSION_NAME),
						'Expected the warning to name the permission, got ' + refusal.ShortMessage__c
				);
	}

	/**
	 * @description A job that holds one outbound request and two inbound requests sends the outbound call and resolves its
	 * issue, but replays neither inbound request. It hands back exactly the two inbound requests to run in a new job, and
	 * logs why.
	 *
	 * A replay saves data and can fail the job, and a failed job would undo the record of a call that already left the org.
	 */
	@IsTest
	private static void shouldReplayNoInboundIssueInAJobThatSentOutboundCalls()
	{
		LOG_Builder.ignoreTestMode = true;
		registerSetting(new Map<SObjectField, Object>());
		registerLimitUsingSetting();
		ApiIssue__c outboundIssue = newOpenIssue();
		insertIssues(new List<ApiIssue__c> {outboundIssue});
		List<ApiIssue__c> inboundIssues = insertLimitUsingIssues(2);
		List<Object> items = toItems(new List<ApiIssue__c> {outboundIssue, inboundIssues.get(0), inboundIssues.get(1)});
		Integer callCountBefore = countCalls(SERVICE_NAME);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();

		runJob(processor, items);

		Assert.areEqual(callCountBefore + 1, countCalls(SERVICE_NAME), 'Expected the outbound call to be sent');
		assertStatus(outboundIssue.Id, SEL_ApiIssue.STATUS_RESOLVED);
		Assert.areEqual(0, handlerReplayCount, 'Expected no inbound replay in a job that sent an outbound call');
		assertStatus(UTIL_SObject.extractIds(inboundIssues), SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(UTIL_SObject.extractIds(inboundIssues), collectIssueIds(processor.getItemsNotRun(items)), 'Expected exactly the two inbound requests back');
		String handBackMessage = findHandBackMessage();
		Assert.isTrue(handBackMessage.contains(SENT_CALLS_PHRASE), 'Expected the entry to name the outbound calls, got ' + handBackMessage);
	}

	/**
	 * @description Each replay of the handler uses about a third of the DML statement limit. The job replays two issues and
	 * resolves them.
	 *
	 * Before the third replay, fewer DML statements are left than the largest replay used plus what the job keeps back.
	 * So the job stops without a limit error and hands the third issue back to run in a new job.
	 */
	@IsTest
	private static void shouldStopBeforeTheDmlStatementsRunOut()
	{
		LOG_Builder.ignoreTestMode = true;
		dmlStatementShare = DML_STATEMENT_SHARE_FOR_TWO_REPLAYS;

		String handBackMessage = runJobThatStopsAfterTwoReplays();

		Assert.isTrue(handBackMessage.contains(DML_STATEMENTS_PHRASE), 'Expected the entry to name the DML statements, got ' + handBackMessage);
	}

	/**
	 * @description Each replay of the handler uses about a third of the query limit. The job replays two issues, then stops
	 * before the queries run out and hands the third issue back to run in a new job.
	 */
	@IsTest
	private static void shouldStopBeforeTheQueriesRunOut()
	{
		LOG_Builder.ignoreTestMode = true;
		queryShare = QUERY_SHARE_FOR_TWO_REPLAYS;

		String handBackMessage = runJobThatStopsAfterTwoReplays();

		Assert.isTrue(handBackMessage.contains(QUERIES_PHRASE), 'Expected the entry to name the queries, got ' + handBackMessage);
	}

	/**
	 * @description The first replay of the handler uses no CPU time. The second counts until less CPU time is left than
	 * the job keeps back for its work after the last replay.
	 *
	 * In most orgs the CPU time adds up over the whole job. There the job must stop before the third replay, whatever CPU
	 * limit the test gets. The test does not depend on the speed of the org.
	 *
	 * There the job resolves the first two issues and hands the other four back, still open, to run in a new job. Its log
	 * entry names the CPU time. Only this part of the test proves that the job stops before the CPU time runs out.
	 *
	 * In the org that runs the tests of a package build, the CPU time count has been seen to start again between two
	 * replays of the same job. There the test cannot make the job stop.
	 *
	 * So when a replay starts with less CPU time used than the replay before it ended with, the test checks only what holds
	 * however the org counts. Each replayed issue is Resolved, each other issue is Open and handed back, and together they
	 * are all six issues.
	 *
	 * The job logged one entry about a new job if it handed issues back, none if not, and no error. In both branches the
	 * job ran to its end, so no limit error was thrown. Only the CPU time readings of the platform decide the branch, never
	 * a value the job sets.
	 *
	 * Every message of the test lists what the handler read from the CPU time limit in each replay, so a failure in
	 * another org shows how that org counted the CPU time and which branch ran.
	 */
	@IsTest
	private static void shouldStopBeforeTheCpuTimeRunsOut()
	{
		LOG_Builder.ignoreTestMode = true;
		cpuTimeUsingReplayNumber = CPU_TIME_USING_REPLAY_NUMBER;
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(CPU_TIME_TEST_ISSUE_COUNT);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();

		runJob(processor, items);

		String readings = describeCpuTimeReadings();
		if(isCpuTimeCarriedOverToTheNextReplay())
		{
			assertJobStoppedBeforeTheCpuTimeRanOut(issues, items, processor, readings);
		}
		else
		{
			assertEveryIssueReplayedOrHandedBack(issues, items, processor, CPU_TIME_COUNT_STARTED_AGAIN_NOTE + readings);
		}
	}

	/**
	 * @description The first replay of a job always runs, so every job makes progress. Here fewer DML statements are left
	 * when the job starts than the job keeps back for its own work after the replays. The first issue is still replayed
	 * and resolved; the second is handed back to run in a new job.
	 */
	@IsTest
	private static void shouldAlwaysRunTheFirstReplayOfAJob()
	{
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(2);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			useDmlStatements(UTIL_Limits.dmlStatements().remaining() - DML_STATEMENTS_LEFT_BEFORE_THE_FIRST_REPLAY);
			processor.execute(items);
			Test.stopTest();
		}

		Assert.areEqual(1, handlerReplayCount, 'Expected the first replay to run');
		assertStatus(issues.get(0).Id, SEL_ApiIssue.STATUS_RESOLVED);
		assertStatus(issues.get(1).Id, SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(new Set<Id> {issues.get(1).Id}, collectIssueIds(processor.getItemsNotRun(items)), 'Expected the second issue back');
	}

	/**
	 * @description Five cheap replays fit in one job: all five issues are resolved, nothing is handed back, and the job
	 * logs no entry about issues that continue in a new job. A selection that one job can finish is replayed in that job,
	 * and nothing is handed back.
	 */
	@IsTest
	private static void shouldReplayEveryIssueWhenOneJobCanFinish()
	{
		LOG_Builder.ignoreTestMode = true;
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(CHEAP_REPLAY_COUNT);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();

		runJob(processor, items);

		Assert.areEqual(CHEAP_REPLAY_COUNT, handlerReplayCount, 'Expected every issue to be replayed');
		assertStatus(UTIL_SObject.extractIds(issues), SEL_ApiIssue.STATUS_RESOLVED);
		Assert.isTrue(processor.getItemsNotRun(items).isEmpty(), 'Expected nothing to be handed back');
		for(LogEntry__c entry : new SEL_LogEntry().findAllByMethod(PROCESSOR_LOG_LOCATION))
		{
			Assert.isFalse(entry.ShortMessage__c.contains(HAND_BACK_PHRASE), 'Expected no entry about a new job, got ' + entry.ShortMessage__c);
		}
	}

	/**
	 * @description After a failed job, only the inbound requests whose issues are still Open may run again. The job held
	 * an outbound request, an Open inbound request, an inbound request whose issue was resolved in the meantime, and an
	 * inbound request marked as possibly processed by the remote system.
	 *
	 * An outbound call may already have left the org, and the other two must not run again. So only the Open inbound
	 * request is named, as the item the job was given, and the job logs one entry that counts one issue.
	 */
	@IsTest
	private static void shouldNameOnlyOpenInboundRequestsToRunAgain()
	{
		LOG_Builder.ignoreTestMode = true;
		ApiIssue__c outboundIssue = newOpenIssue();
		insertIssues(new List<ApiIssue__c> {outboundIssue});
		List<ApiIssue__c> inboundIssues = insertLimitUsingIssues(3);
		ApiIssue__c resolvedIssue = inboundIssues.get(1);
		resolvedIssue.Status__c = SEL_ApiIssue.STATUS_RESOLVED;
		ApiIssue__c flaggedIssue = inboundIssues.get(2);
		flaggedIssue.ExternalSystemMayHaveActed__c = true;
		updateIssues(new List<ApiIssue__c> {resolvedIssue, flaggedIssue});
		List<Object> items = toItems(new List<ApiIssue__c> {outboundIssue, inboundIssues.get(0), resolvedIssue, flaggedIssue});
		List<Object> itemsToRunAgain;

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			itemsToRunAgain = new CTRL_RetryApiIssue.FailureReplayProcessor().getItemsToRunAgain(items);
			Test.stopTest();
		}

		Assert.areEqual(1, itemsToRunAgain.size(), 'Expected only one request to be named');
		Assert.areEqual(items.get(1), itemsToRunAgain.get(0), 'Expected the Open inbound request, as the item the job was given');
		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(PROCESSOR_LOG_LOCATION);
		Assert.areEqual(1, entries.size(), 'Expected one entry about the requests that run again');
		Assert.isTrue(entries.get(0).ShortMessage__c.startsWith(RUN_AGAIN_ENTRY_START), 'Expected the entry to count one issue, got ' + entries.get(0).ShortMessage__c);
	}

	/**
	 * @description A later job checks the Retry API Issue permission as the first job does. The first job runs as the
	 * resolver: it replays two issues and hands the third back. The second job runs on the same processor, given that
	 * third issue, as a user without the permission. It replays nothing, leaves the issue Open and hands nothing back.
	 */
	@IsTest
	private static void shouldRefuseALaterJobToAUserWithoutThePermission()
	{
		LOG_Builder.ignoreTestMode = true;
		dmlStatementShare = DML_STATEMENT_SHARE_FOR_TWO_REPLAYS;
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(LIMIT_TEST_ISSUE_COUNT);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();
		List<Object> itemsLeft;

		runJob(processor, items);
		itemsLeft = processor.getItemsNotRun(items);
		System.runAs(getUserWithoutRetryPermission())
		{
			processor.execute(itemsLeft);
		}

		Assert.areEqual(new Set<Id> {issues.get(2).Id}, collectIssueIds(itemsLeft), 'Expected the first job to hand back the third issue');
		Assert.areEqual(REPLAYS_IN_ONE_JOB, handlerReplayCount, 'Expected no replay in the job of the user without the permission');
		assertStatus(issues.get(2).Id, SEL_ApiIssue.STATUS_OPEN);
		Assert.isTrue(processor.getItemsNotRun(itemsLeft).isEmpty(), 'Expected the second job to hand nothing back');
	}

	/**
	 * @description A selection of three issues, of which one job can replay two, is finished by two jobs with no failure.
	 * The test runs the jobs the way the job engine does: the first job between Test.startTest() and Test.stopTest(),
	 * then a second job on the same processor, given the items the first job handed back. Every issue ends Resolved.
	 */
	@IsTest
	private static void shouldResolveEveryIssueOfASelectionOneJobCannotFinish()
	{
		dmlStatementShare = DML_STATEMENT_SHARE_FOR_TWO_REPLAYS;
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(LIMIT_TEST_ISSUE_COUNT);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();
		List<Object> itemsLeft;
		List<Object> itemsLeftAfterTheSecondJob;

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			processor.execute(items);
			itemsLeft = processor.getItemsNotRun(items);
			Test.stopTest();
			processor.execute(itemsLeft);
			itemsLeftAfterTheSecondJob = processor.getItemsNotRun(itemsLeft);
		}

		Assert.areEqual(LIMIT_TEST_ISSUE_COUNT - REPLAYS_IN_ONE_JOB, itemsLeft.size(), 'Expected the first job to hand back the issue it could not replay');
		Assert.isTrue(itemsLeftAfterTheSecondJob.isEmpty(), 'Expected the second job to hand nothing back');
		Assert.areEqual(LIMIT_TEST_ISSUE_COUNT, handlerReplayCount, 'Expected every issue to be replayed once');
		assertStatus(UTIL_SObject.extractIds(issues), SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description A selection of two inbound and five outbound issues, the inbound issues first, runs as a chain of jobs
	 * of three requests each. The job engine runs every job of the chain at Test.stopTest().
	 *
	 * When the jobs are built, every outbound request comes before every inbound one. So the first job sends three calls.
	 * The second job sends the last two calls and hands back the one inbound request it holds. The third job replays both
	 * inbound requests.
	 *
	 * Only one job hands an inbound request back, the selection takes three jobs, and every issue ends Resolved.
	 *
	 * With the inbound requests first, every job that still held an outbound request would hand the same two inbound
	 * requests back again, and the selection would take six jobs.
	 */
	@IsTest
	private static void shouldSendEveryOutboundRequestBeforeTheInboundRequests()
	{
		LOG_Builder.ignoreTestMode = true;
		useJobSize(CHAIN_JOB_SIZE);
		UTIL_AdaptiveAsynchronousProcessor.simulateQueueableLimits = true;
		registerSetting(new Map<SObjectField, Object>());
		registerLimitUsingSetting();
		List<ApiIssue__c> inboundIssues = insertLimitUsingIssues(CHAIN_INBOUND_ISSUE_COUNT);
		List<ApiIssue__c> outboundIssues = new List<ApiIssue__c>();
		for(Integer count = 0; count < CHAIN_OUTBOUND_ISSUE_COUNT; count++)
		{
			outboundIssues.add(newOpenIssue());
		}
		Set<Id> issueIds = UTIL_SObject.extractIds(inboundIssues);
		issueIds.addAll(insertIssues(outboundIssues));
		Integer callCountBefore = countCalls(SERVICE_NAME);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Assert.areEqual(CHAIN_JOB_COUNT, countQueueableJobs(), 'Expected the selection to take three jobs');
		Assert.areEqual(callCountBefore + CHAIN_OUTBOUND_ISSUE_COUNT, countCalls(SERVICE_NAME), 'Expected one call for each outbound request');
		Assert.areEqual(CHAIN_INBOUND_ISSUE_COUNT, handlerReplayCount, 'Expected each inbound request to be replayed once');
		String handBackMessage = findHandBackMessage();
		Assert.isTrue(handBackMessage.startsWith(ONE_ISSUE_HANDED_BACK_START), 'Expected one inbound request handed back once, got ' + handBackMessage);
		Assert.isTrue(handBackMessage.contains(SENT_CALLS_PHRASE), 'Expected the entry to name the outbound calls, got ' + handBackMessage);
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description With BatchSize__c set to 100, a selection of one outbound request more than the largest job size runs
	 * as two jobs: one full job, and one job with the request left over. One job of all the requests could pass the
	 * Salesforce limit of 150 save statements.
	 */
	@IsTest
	private static void shouldSplitTheSelectionIntoJobsNoLargerThanTheSaveStatementCap()
	{
		useJobSize(CONFIGURED_JOB_SIZE_ABOVE_THE_CAP);
		registerSetting(new Map<SObjectField, Object>());
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		for(Integer count = 0; count <= FLOW_CallApiAsync.MAXIMUM_JOB_SIZE_FOR_SAVE_STATEMENTS; count++)
		{
			issues.add(newOpenIssue());
		}
		Set<Id> issueIds = insertIssues(issues);

		scheduleAs(getUserWithApiIssueResolverPermissionSet(), issueIds);

		Integer jobCount = countQueueableJobs();
		Assert.areEqual(JOBS_FOR_ONE_REQUEST_MORE_THAN_THE_CAP, jobCount, 'Expected one full job and one job with the request left over, got ' + jobCount + ' jobs');
	}

	/**
	 * @description A Retry Selected job of the largest job size, on the path that saves the most, leaves at least 10 of
	 * the 150 save statements one transaction may use, and one more call would leave fewer than 10. So the largest job
	 * size is the largest size that leaves 10. Every call succeeds and resolves its issue. Every call also keeps its
	 * address in a file, because the address is longer than the URL field holds. Then the job marks the issues Resolved.
	 *
	 * The circuit breaker (which stops calling a failing system for a while) is off, so every call is sent. The test runs
	 * the job's processor directly, because the queued job adds no save of its own around it.
	 */
	@IsTest
	private static void shouldLeaveTenSaveStatementsInARetrySelectedJobAtTheCap()
	{
		LOG_Builder.ignoreTestMode = true;
		registerSettingWithALongAddress();
		API_MockFactory.forService(SERVICE_NAME).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		for(Integer count = 0; count < FLOW_CallApiAsync.MAXIMUM_JOB_SIZE_FOR_SAVE_STATEMENTS; count++)
		{
			issues.add(newOpenIssue());
		}
		Set<Id> issueIds = insertIssues(issues);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();
		Integer statementsLeft;
		Integer fileCount;

		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			processor.execute(items);
			statementsLeft = UTIL_Limits.dmlStatements().remaining();
			Test.stopTest();
			fileCount = new SEL_ContentVersion().findByFirstPublishLocationId(UTIL_SObject.extractIds(new SEL_ApiCall().findByServiceName(SERVICE_NAME))).size();
		}

		Assert.isTrue(statementsLeft >= MINIMUM_SPARE_SAVE_STATEMENTS, 'Expected at least ' + MINIMUM_SPARE_SAVE_STATEMENTS + ' save statements left, got ' + statementsLeft);
		Assert.isTrue(
				statementsLeft - SAVE_STATEMENTS_FOR_ONE_CALL_WITH_A_FILE < MINIMUM_SPARE_SAVE_STATEMENTS,
				'Expected one more call to leave fewer than ' + MINIMUM_SPARE_SAVE_STATEMENTS + ' save statements, got ' + statementsLeft + ' left before it'
		);
		Assert.areEqual(FLOW_CallApiAsync.MAXIMUM_JOB_SIZE_FOR_SAVE_STATEMENTS, fileCount, 'Expected one file for the address of each call');
		assertStatus(issueIds, SEL_ApiIssue.STATUS_RESOLVED);
	}

	/**
	 * @description Registers the setting of the service whose calls succeed with an address path longer than the URL field
	 * of a call holds, so each call keeps its address in a file. Resolve Issues and Retry Issues are on, and the circuit
	 * breaker is off.
	 */
	private static void registerSettingWithALongAddress()
	{
		ApiSetting__mdt setting = new SEL_ApiSetting().findByClassName(SERVICE_NAME);
		setting.EndpointPath__c = PATH_START + PATH_FILL_CHARACTER.repeat(SEL_ApiCall.URL_LENGTH);
		setting.ResolveIssues__c = true;
		setting.RetryIssues__c = true;
		setting.CircuitBreakerEnabled__c = false;
		TST_Mock.register(ApiSetting__mdt.SObjectType, setting);
	}

	/**
	 * @description Counts the Queueable jobs of this test: each job of a chain is one.
	 *
	 * @return How many Queueable jobs ran or wait to run
	 */
	private static Integer countQueueableJobs()
	{
		return new SEL_AsyncApexJob().findByField(AsyncApexJob.JobType, QUEUEABLE_JOB_TYPE).size();
	}

	/**
	 * @description Runs a job of three issues for the handler, with the share of a limit the test set, and asserts that the
	 * job replayed and resolved two and hands back the third. The job ran to its end, so no limit error was thrown.
	 *
	 * @return The one log entry message that says the third issue continues in a new job
	 */
	private static String runJobThatStopsAfterTwoReplays()
	{
		registerLimitUsingSetting();
		List<ApiIssue__c> issues = insertLimitUsingIssues(LIMIT_TEST_ISSUE_COUNT);
		List<Object> items = toItems(issues);
		CTRL_RetryApiIssue.FailureReplayProcessor processor = new CTRL_RetryApiIssue.FailureReplayProcessor();

		runJob(processor, items);

		Assert.areEqual(REPLAYS_IN_ONE_JOB, handlerReplayCount, 'Expected two replays in the job');
		assertStatus(new Set<Id> {issues.get(0).Id, issues.get(1).Id}, SEL_ApiIssue.STATUS_RESOLVED);
		assertStatus(issues.get(2).Id, SEL_ApiIssue.STATUS_OPEN);
		Assert.areEqual(new Set<Id> {issues.get(2).Id}, collectIssueIds(processor.getItemsNotRun(items)), 'Expected the third issue back');
		return findHandBackMessage();
	}

	/**
	 * @description Finds the job's log entry that says how many issues continue in a new job, and asserts that the job
	 * logged exactly one such entry.
	 *
	 * @return The message of that entry
	 */
	private static String findHandBackMessage()
	{
		return findHandBackMessage('');
	}

	/**
	 * @description Finds the job's log entry that says how many issues continue in a new job, and asserts that the job
	 * logged exactly one such entry. Adds the given details to the message of a failure.
	 *
	 * @param details Text added to the end of the message when the check fails
	 *
	 * @return The message of that entry
	 */
	private static String findHandBackMessage(String details)
	{
		List<String> handBackMessages = findHandBackMessages();
		Assert.areEqual(1, handBackMessages.size(), 'Expected one entry about a new job, got ' + handBackMessages + details);
		return handBackMessages.get(0);
	}

	/**
	 * @description Finds the job's log entries that say how many issues continue in a new job.
	 *
	 * @return The message of each such entry, in the order the selector returns them
	 */
	private static List<String> findHandBackMessages()
	{
		List<String> handBackMessages = new List<String>();
		for(LogEntry__c entry : new SEL_LogEntry().findAllByMethod(PROCESSOR_LOG_LOCATION))
		{
			if(entry.ShortMessage__c.contains(HAND_BACK_PHRASE))
			{
				handBackMessages.add(entry.ShortMessage__c);
			}
		}
		return handBackMessages;
	}

	/**
	 * @description Checks whether the platform carried the CPU time count from each replay of the job to the next. For
	 * each two replays in a row, it compares the CPU time used when the earlier replay ended its own work with the CPU time
	 * used when the later replay started its own work. Only the platform sets these readings.
	 *
	 * @return True when no replay started with less CPU time used than the replay before it ended with, or when fewer than
	 * two replays ran (then the test checks the stop, and that check fails and shows why)
	 */
	private static Boolean isCpuTimeCarriedOverToTheNextReplay()
	{
		for(Integer index = 1; index < CPU_TIME_READINGS.size(); index++)
		{
			if(CPU_TIME_READINGS.get(index).usedBefore < CPU_TIME_READINGS.get(index - 1).usedAfter)
			{
				return false;
			}
		}
		return true;
	}

	/**
	 * @description Asserts that the job of the CPU time test stopped before the CPU time ran out. It replayed and resolved
	 * the first two issues, handed the other four back, still Open, and logged one entry that names the CPU time.
	 *
	 * @param issues The six issues of the job, in the order the job replays them
	 * @param items The items the job was given
	 * @param processor The processor that ran the job
	 * @param readings The CPU time readings of the job, added to the end of every message
	 */
	private static void assertJobStoppedBeforeTheCpuTimeRanOut(
			List<ApiIssue__c> issues,
			List<Object> items,
			CTRL_RetryApiIssue.FailureReplayProcessor processor,
			String readings
	)
	{
		Assert.areEqual(REPLAYS_IN_ONE_JOB, handlerReplayCount, 'Expected exactly two replays in the job' + readings);
		Set<Id> replayedIssueIds = new Set<Id>();
		Set<Id> handedBackIssueIds = new Set<Id>();
		for(Integer index = 0; index < issues.size(); index++)
		{
			if(index < REPLAYS_IN_ONE_JOB)
			{
				replayedIssueIds.add(issues.get(index).Id);
			}
			else
			{
				handedBackIssueIds.add(issues.get(index).Id);
			}
		}
		assertStatus(replayedIssueIds, SEL_ApiIssue.STATUS_RESOLVED, readings);
		assertStatus(handedBackIssueIds, SEL_ApiIssue.STATUS_OPEN, readings);
		Assert.areEqual(
				handedBackIssueIds,
				collectIssueIds(processor.getItemsNotRun(items)),
				'Expected the job to hand back the four issues it did not replay' + readings
		);
		String handBackMessage = findHandBackMessage(readings);
		Assert.isTrue(handBackMessage.contains(CPU_TIME_PHRASE), 'Expected the entry to name the CPU time, got ' + handBackMessage + readings);
	}

	/**
	 * @description Asserts what holds after a job however the org counts the CPU time. Each issue the handler replayed is
	 * Resolved. Each issue it did not replay is Open and was handed back to run in a new job. Together they are every
	 * issue of the job.
	 *
	 * The job logged one entry about a new job when it handed issues back, and none when it did not. It logged no error,
	 * and it ran to its end, so no limit error was thrown.
	 *
	 * @param issues The issues of the job, in the order the job replays them
	 * @param items The items the job was given
	 * @param processor The processor that ran the job
	 * @param details Text added to the end of every message
	 */
	private static void assertEveryIssueReplayedOrHandedBack(
			List<ApiIssue__c> issues,
			List<Object> items,
			CTRL_RetryApiIssue.FailureReplayProcessor processor,
			String details
	)
	{
		Set<Id> handedBackIssueIds = collectIssueIds(processor.getItemsNotRun(items));
		Assert.areEqual(issues.size(), handlerReplayCount + handedBackIssueIds.size(), 'Expected every issue to be replayed or handed back' + details);
		Set<Id> replayedIssueIds = new Set<Id>();
		Set<Id> notReplayedIssueIds = new Set<Id>();
		for(Integer index = 0; index < issues.size(); index++)
		{
			if(index < handlerReplayCount)
			{
				replayedIssueIds.add(issues.get(index).Id);
			}
			else
			{
				notReplayedIssueIds.add(issues.get(index).Id);
			}
		}
		assertStatus(replayedIssueIds, SEL_ApiIssue.STATUS_RESOLVED, details);
		assertStatus(notReplayedIssueIds, SEL_ApiIssue.STATUS_OPEN, details);
		Assert.areEqual(notReplayedIssueIds, handedBackIssueIds, 'Expected the job to hand back every issue it did not replay' + details);
		Integer expectedHandBackEntryCount = handedBackIssueIds.isEmpty() ? 0 : 1;
		List<String> handBackMessages = findHandBackMessages();
		Assert.areEqual(
				expectedHandBackEntryCount,
				handBackMessages.size(),
				'Expected ' + expectedHandBackEntryCount + ' entry about a new job, got ' + handBackMessages + details
		);
		List<LogEntry__c> errorEntries = new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_ERROR);
		Assert.isTrue(errorEntries.isEmpty(), 'Expected no error entry, got ' + errorEntries + details);
	}

	/**
	 * @description Registers, through the test mock, the inbound setting of the handler that uses the share of a limit the
	 * test sets, with Log Issues and Retry Issues on and the switches that would change the outcome off.
	 */
	private static void registerLimitUsingSetting()
	{
		TST_Factory.newInboundApiSetting
				(
						LIMIT_USING_SERVICE_NAME,
						INBOUND_ROUTE_PATH,
						INBOUND_ROUTE_PRIORITY,
						new Map<SObjectField, Object>
						{
								ApiSetting__mdt.LogIssues__c => true,
								ApiSetting__mdt.RetryIssues__c => true,
								ApiSetting__mdt.ResolveIssues__c => false,
								ApiSetting__mdt.IdempotencyEnabled__c => false,
								ApiSetting__mdt.MockingEnabled__c => false
						}
				);
	}

	/**
	 * @description Saves open inbound issues for the handler that uses the share of a limit the test sets.
	 *
	 * @param issueCount How many issues to save
	 *
	 * @return The saved issues, in the order they were saved
	 */
	private static List<ApiIssue__c> insertLimitUsingIssues(Integer issueCount)
	{
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		for(Integer count = 0; count < issueCount; count++)
		{
			issues.add(newInboundIssue(LIMIT_USING_SERVICE_NAME));
		}
		return issues;
	}

	/**
	 * @description Saves changes to issues.
	 *
	 * @param issues The issues to save
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static void updateIssues(List<ApiIssue__c> issues)
	{
		DML_Builder.newTransaction().withSystemMode().doUpdate(issues).execute();
	}

	/**
	 * @description Turns issues into the items the bulk retry job holds: one group of issue ids for each issue, as the
	 * launcher builds them for issues logged for different requests.
	 *
	 * @param issues The issues, each its own request
	 *
	 * @return One group of issue ids for each issue, in the order of the issues
	 */
	private static List<Object> toItems(List<ApiIssue__c> issues)
	{
		List<Object> items = new List<Object>();
		for(ApiIssue__c issue : issues)
		{
			items.add(new List<Id> {issue.Id});
		}
		return items;
	}

	/**
	 * @description Collects the issue ids that the given items of the job hold.
	 *
	 * @param items Groups of issue ids, as the job holds them
	 *
	 * @return Every issue id the items hold
	 */
	private static Set<Id> collectIssueIds(List<Object> items)
	{
		Set<Id> issueIds = new Set<Id>();
		for(Object item : items)
		{
			issueIds.addAll((List<Id>)item);
		}
		return issueIds;
	}

	/**
	 * @description Runs one job of the processor on the items, as the test user who holds the Kern API Issue Resolver
	 * permission set, between Test.startTest() and Test.stopTest().
	 *
	 * @param processor The processor that runs the job
	 * @param items The groups of issue ids the job holds
	 */
	private static void runJob(CTRL_RetryApiIssue.FailureReplayProcessor processor, List<Object> items)
	{
		System.runAs(getUserWithApiIssueResolverPermissionSet())
		{
			Test.startTest();
			processor.execute(items);
			Test.stopTest();
		}
	}

	/**
	 * @description Works out how many units a share of a limit is.
	 *
	 * @param limitCheck The limit
	 * @param share The share of the limit, from 0 to 1
	 *
	 * @return The number of units, rounded down
	 */
	private static Integer findShareOfLimit(UTIL_Limits.LimitCheck limitCheck, Decimal share)
	{
		return (limitCheck.maximum() * share).intValue();
	}

	/**
	 * @description Uses up the given number of DML statements, or one more, by saving test records one at a time. The
	 * trigger of the test records is turned off, so a save uses no query.
	 *
	 * @param statementCount How many DML statements to use
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static void useDmlStatements(Integer statementCount)
	{
		Integer targetCount = UTIL_Limits.dmlStatements().used() + statementCount;
		TRG_Base.bypass(Foobar__c.SObjectType);
		while(UTIL_Limits.dmlStatements().used() < targetCount)
		{
			DML_Builder.newTransaction().withSystemMode().doInsert(TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build()).execute();
		}
	}

	/**
	 * @description Uses up the given number of queries, each one a read of an issue id that names no issue.
	 *
	 * @param queryCount How many queries to use
	 */
	private static void useQueries(Integer queryCount)
	{
		Integer targetCount = UTIL_Limits.soqlQueries().used() + queryCount;
		while(UTIL_Limits.soqlQueries().used() < targetCount)
		{
			new SEL_ApiIssue().findById(UTIL_Random.randomId(ApiIssue__c.SObjectType));
		}
	}

	/**
	 * @description Uses up CPU time by counting until less CPU time is left than the given amount.
	 *
	 * @param milliseconds How much CPU time, in milliseconds, may be left at most when it stops
	 *
	 * @return How many times it counted
	 */
	private static Integer useCpuTimeUntilLessIsLeftThan(Integer milliseconds)
	{
		Integer roundCount = 0;
		while(UTIL_Limits.cpuTime().remaining() >= milliseconds)
		{
			roundCount++;
		}
		return roundCount;
	}

	/**
	 * @description Lists what LimitUsingInbound read from the CPU time limit in each replay, as text to add to the end of a
	 * test's messages.
	 *
	 * @return The readings of every replay, one after the other
	 */
	private static String describeCpuTimeReadings()
	{
		List<String> descriptions = new List<String>();
		for(Integer index = 0; index < CPU_TIME_READINGS.size(); index++)
		{
			descriptions.add('replay ' + (index + 1) + ': ' + CPU_TIME_READINGS.get(index).describe());
		}
		return ' (CPU time read inside the job, in ms; ' + String.join(descriptions, '; ') + ')';
	}

	/**
	 * @description What LimitUsingInbound read from the CPU time limit in one replay: the limit, the time used before and
	 * after its own work, and the time left after it.
	 */
	private inherited sharing class CpuTimeReading
	{
		/**
		 * @description The CPU time limit of the job, in milliseconds.
		 */
		private final Integer maximum = UTIL_Limits.cpuTime().maximum();

		/**
		 * @description The CPU time the job had used when the replay started its own work, in milliseconds.
		 */
		private final Integer usedBefore = UTIL_Limits.cpuTime().used();

		/**
		 * @description The CPU time the job had used when the replay ended its own work, in milliseconds.
		 */
		private Integer usedAfter;

		/**
		 * @description The CPU time left when the replay ended its own work, in milliseconds.
		 */
		private Integer remainingAfter;

		/**
		 * @description How many times the replay counted to use up CPU time. It is 0 for a replay that uses none.
		 */
		private Integer roundCount = 0;

		/**
		 * @description Reads the CPU time used and left now, at the end of the replay's own work.
		 */
		private void readAfter()
		{
			usedAfter = UTIL_Limits.cpuTime().used();
			remainingAfter = UTIL_Limits.cpuTime().remaining();
		}

		/**
		 * @description Describes the reading as text.
		 *
		 * @return The limit, the time used before and after, the time left after, and how many times the replay counted
		 */
		private String describe()
		{
			return 'limit ' + maximum + ', used before ' + usedBefore + ', used after ' + usedAfter + ', left after ' + remainingAfter + ', counted ' + roundCount;
		}
	}

	/**
	 * @description An inbound handler for the tests that measure the job's limits. Each replay counts itself, then uses the
	 * share of the DML statement limit and the query limit that the test set.
	 *
	 * The replay whose number the test set for the CPU time counts until less CPU time is left than the job keeps back.
	 * Each replay records what it read from the CPU time limit. It declares no constructor, because the framework creates
	 * it by its name.
	 */
	public inherited sharing class LimitUsingInbound extends API_Inbound
	{
		/**
		 * @description Counts the replay, then uses the shares of the limits that the test set, and records what it read
		 * from the CPU time limit.
		 */
		public override void processRequest()
		{
			handlerReplayCount++;
			CpuTimeReading reading = new CpuTimeReading();
			useDmlStatements(findShareOfLimit(UTIL_Limits.dmlStatements(), dmlStatementShare));
			useQueries(findShareOfLimit(UTIL_Limits.soqlQueries(), queryShare));
			if(handlerReplayCount == cpuTimeUsingReplayNumber)
			{
				reading.roundCount = useCpuTimeUntilLessIsLeftThan(JOB_CPU_TIME_RESERVE_MILLISECONDS);
			}
			reading.readAfter();
			CPU_TIME_READINGS.add(reading);
		}
	}
}
