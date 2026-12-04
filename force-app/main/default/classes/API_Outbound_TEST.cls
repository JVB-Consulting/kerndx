// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests behaviour that belongs directly to `API_Outbound`, specifically the
 * framework-validation branches that are difficult to reach through subclass test helpers
 * because real `ApiSetting__mdt` records exist for every shipped subclass.
 * An "unkeyed" POST or PATCH is one sent without an Idempotency-Key header. With no key, the external system cannot tell
 * a repeat from a new request, so sending it again could do the work twice.
 *
 * Tests of this class save the org's one encryption key row when a save keeps a hidden value, so they do not run in
 * parallel with other tests.
 *
 * @see API_Outbound
 *
 * @author Jason van Beukering
 *
 * @group Web Services
 *
 * @date April 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.NcssCount,PMD.NcssTypeCount')
@IsTest(seeAllData=false isParallel=false)
public class API_Outbound_TEST
{
	/**
	 * @description Service name pointing at the inner `TestableOutbound` class, chosen because
	 * no `ApiSetting__mdt` record ships for this name, so `setting == null` inside
	 * `performValidation()` is guaranteed to fire.
	 */
	private static final String SERVICE_NAME = API_Outbound_TEST.TestableOutbound.class.getName();

	/**
	 * @description Required input name declared by the inner `DeclaringOutbound` service, so the
	 * accessor is asserted against a value that can only come from the subscriber's override.
	 */
	private static final String REQUIRED_INPUT_NAME = 'password';

	/**
	 * @description The retry budget the mocked settings carry: enough attempts that a call the engine refuses to retry is
	 * refused by the engine, never by an exhausted budget.
	 */
	private static final Integer RETRY_BUDGET = 3;

	/**
	 * @description The retry wait the mocked settings carry, in seconds.
	 */
	private static final Integer RETRY_BACKOFF_SECONDS = 30;

	/**
	 * @description The circuit breaker cool-off the open-circuit test's setting carries, in seconds; longer than the
	 * backoff, so the schedule proves the cool-off stretched the wait.
	 */
	private static final Integer CIRCUIT_TIMEOUT_SECONDS = 120;

	/**
	 * @description A circuit breaker cool-off of zero seconds. In a test the breaker reads a zero cool-off as passed once
	 * the clock has moved on by one millisecond, so a test can let the cool-off pass without waiting.
	 */
	private static final Integer IMMEDIATE_CIRCUIT_TIMEOUT_SECONDS = 0;

	/**
	 * @description A circuit breaker cool-off no test waits out, in seconds, so a half-open circuit that has used every
	 * trial request keeps refusing for the rest of the test.
	 */
	private static final Integer LONG_CIRCUIT_TIMEOUT_SECONDS = 60;

	/**
	 * @description How many trial requests a half-open circuit breaker lets through in one round when nothing sets
	 * another number. An API setting has no field for it, so a dispatched call always gets the breaker's default round of
	 * three, and the tests that use up a round rely on that default.
	 */
	private static final Integer HALF_OPEN_TRIAL_REQUESTS = 3;
	/**
	 * @description An HTTP method the call record's HttpMethod__c picklist does not hold.
	 */
	private static final String HEAD_METHOD = 'HEAD';

	/**
	 * @description A stored timestamp keeps whole seconds, so a read-back time is compared against a bound one second
	 * earlier than the capture.
	 */
	private static final Integer ONE_SECOND_TOLERANCE = 1;

	/**
	 * @description The start of the target of a bypass entry for a system-mode save. The object's name follows it.
	 */
	private static final String SYSTEM_MODE_TARGET_PREFIX = 'system-mode:';

	/**
	 * @description HTTP status code for an unauthorised request (401), a status the default never retries.
	 */
	private static final Integer HTTP_UNAUTHORIZED = 401;

	/**
	 * @description HTTP status code for a redirect (302), a 3xx the default never retries.
	 */
	private static final Integer HTTP_FOUND = 302;

	/**
	 * @description The message every throwing test handler of this class fails with.
	 */
	private static final String MESSAGE_HANDLER_THREW = 'the handler threw on purpose';

	/**
	 * @description The body marker the body-reading strategy treats as a permanent failure.
	 */
	private static final String PERMANENT_BODY_MARKER = 'PERMANENT';

	/**
	 * @description The phrase the platform's own message carries when it refuses a callout because the transaction has
	 * unsaved work pending.
	 */
	private static final String MESSAGE_UNCOMMITTED_WORK = 'uncommitted work pending';

	/**
	 * @description The phrase that opens the message of the transport failure a mock registered with
	 * withTransportFailure() throws at the send.
	 */
	private static final String MESSAGE_MOCKED_TRANSPORT_FAILURE = 'Simulated transport failure';

	/**
	 * @description The start of an order number from another system, which some test calls carry as their Triggering
	 * Record ID instead of a record Id.
	 */
	private static final String ORDER_NUMBER_PREFIX = 'ORD-';

	/**
	 * @description How many random letters and digits follow the start of an order number. The whole order number is then
	 * longer than the 18 characters of a record Id, and shorter than the 80 characters the field holds.
	 */
	private static final Integer ORDER_NUMBER_RANDOM_LENGTH = 26;

	/**
	 * @description How many times the counting handlers entered sendRequest in the running test.
	 */
	private static Integer sendCount = 0;

	/**
	 * @description How many times the counting handlers ran onSuccess in the running test.
	 */
	private static Integer successCount = 0;

	/**
	 * @description How many times the counting handler ran onCommitWorkStarting in the running test.
	 */
	private static Integer commitWorkStartingCount = 0;

	/**
	 * @description How many times the framework asked the request payload of the running test to fill itself.
	 */
	private static Integer populateCount = 0;

	/**
	 * @description The record Id the framework last gave the request payload of the running test to fill itself.
	 */
	private static Id populatedRecordId;

	/**
	 * @description The Idempotency-Key the key-setting handler set on its request in the running test; null when it found a
	 * key already on the request and set none of its own.
	 */
	private static String keySetByTheHandler;

	/**
	 * @description The name of the record the lock-retry handler registers, read back to prove which attempt saved it.
	 */
	private static final String SAVED_RECORD_NAME = 'Saved after a lock retry';

	/**
	 * @description The lock refusal the stand-in throws when a test lets the refusal reach the call's error text. It names
	 * the platform's lock status code, which is what the commit retry reads, and leaves out the phrase the platform puts
	 * in front of row errors, because an exception built in a test carries no rows to read.
	 */
	private static final String ROWLESS_LOCK_REFUSAL = DML_ThrowingLockProxy_TEST.LOCK_REFUSAL_MESSAGE;

	/**
	 * @description An email value the platform refuses, so saving a record that carries it fails with a row error.
	 */
	private static final String INVALID_EMAIL = 'not-an-email';

	/**
	 * @description The phrase that opens the summary line of a DmlException the platform raises for refused rows.
	 */
	private static final String PLATFORM_SUMMARY_PHRASE = 'First exception on row';

	/**
	 * @description A 16-digit Visa test number that passes the card check, which the shipped card rule hides.
	 */
	private static final String VISA_TEST_CARD = '4111111111111111';

	/**
	 * @description The name of the request parameter that holds the card number in the masking test.
	 */
	private static final String CARD_PARAMETER_NAME = 'note';

	/**
	 * @description A length longer than the request parameters field holds (131,072 characters), so the handler masks
	 * the parameters itself before the save.
	 */
	private static final Integer LONGER_THAN_THE_PARAMETERS_FIELD = 140000;

	/**
	 * @description A 16-digit number that fails the card check (its last digit is wrong), so the shipped card rule leaves
	 * it as it is.
	 */
	private static final String FAILING_CHECK_TEST_CARD = '4111111111111112';

	/**
	 * @description The name of a request parameter that the shipped secret-key rule hides by its name.
	 */
	private static final String SECRET_PARAMETER_NAME = 'password';

	/**
	 * @description How many minutes in the past the retry time of a call at Retry lies, so the call is due.
	 */
	private static final Integer MINUTES_SINCE_THE_RETRY_TIME = -5;

	/**
	 * @description How many retries a call at Retry has already used before the test runs it.
	 */
	private static final Integer RETRIES_ALREADY_USED = 1;

	/**
	 * @description How many clean calls the test that counts queries hands to the asynchronous action, one at a time: a
	 * first call, a call that carries its Reusable Data Protection field and a call read without it.
	 */
	private static final Integer CALLS_HANDED_TO_THE_ACTION = 3;

	/**
	 * @description The handler the kept-value tests send through: a POST that sends the value of its password parameter
	 * as the request body, so a test can see which value was sent.
	 */
	private static final String KEPT_VALUE_SERVICE_NAME = API_Outbound_TEST.SecretSendingOutbound.class.getName();

	/**
	 * @description A second 16-digit Visa test number that passes the card check, for a second payment of the same
	 * record with another card.
	 */
	private static final String OTHER_VISA_TEST_CARD = '4012888888881881';

	/**
	 * @description The title, without its file extension, of the file that holds a call's request parameters.
	 */
	private static final String REQUEST_PARAMETERS_FILE_TITLE = 'RequestParameters';

	/**
	 * @description How many days ago a kept value was first kept, so the days it can be used for have passed.
	 */
	private static final Integer EXPIRED_FIRST_MOMENT_DAYS_FROM_NOW = -(SVC_EncryptedValue.RETENTION_DAYS + 1);

	/**
	 * @description The company name of the test user who holds the API Issue Resolver permission set, and so may use Retry
	 * Selected on an issue.
	 */
	private static final String API_ISSUE_RESOLVER_USER_COMPANY = 'API_Outbound_TEST-resolver';

	/**
	 * @description How many kept calls the list test sends in one run of the dispatcher. A run that sends 100 calls stops
	 * on the limit of 150 save statements in one transaction, because the dispatcher saves the records of each call on
	 * their own, about two statements a call. So the test sends the largest list that fits under that limit.
	 */
	private static final Integer KEPT_CALLS_IN_ONE_RUN = 70;

	/**
	 * @description How many times the life of one request uses Retry Selected on the issue of the first send. Each run
	 * fails.
	 */
	private static final Integer RETRY_SELECTED_RUNS = 2;

	/**
	 * @description How many issues the request of the first card has before it succeeds in the life of one request: the
	 * issue of the first send and one issue for each Retry Selected run that failed.
	 */
	private static final Integer ISSUES_OF_THE_FIRST_CARD = 1 + RETRY_SELECTED_RUNS;

	/**
	 * @description How many times the life of one request reaches the external system: the first sends of the two cards,
	 * the two Retry Selected runs and the send that succeeds.
	 */
	private static final Integer SENDS_IN_THE_LIFE_OF_ONE_REQUEST = 5;

	/**
	 * @description Saves the call rows the saved-row tests dispatch, in their own transaction. Then each test's callout
	 * happens before anything in the test writes.
	 *
	 * It saves one row for the saved-row lock test, and one carrying the Idempotency-Key a first attempt recorded, for the
	 * test that retries it. It saves one more for the lock test of a call that fails. Each row is one the scheduled retry
	 * would run again: it has an Id, the Retry status and a retry time.
	 *
	 * It also saves two calls with their open issues, for the tests that resolve issues. One call holds an order number.
	 * The other holds a record Id in its short form of 15 characters.
	 *
	 * An issue holds the Triggering Record ID exactly as the failed call held it. So an issue of a 15-character value
	 * holds the same 15 characters, not the 18-character form of a record Id.
	 *
	 * It also saves a user who holds the API Issue Resolver permission set, for the test that uses Retry Selected. The
	 * user is saved as the running user in a block of its own, because the platform refuses a save of a user and of
	 * other records in one step.
	 */
	@TestSetup
	private static void insertTheSavedCallRowsTheTestsDispatch()
	{
		System.runAs(new User(Id = UserInfo.getUserId()))
		{
			TST_Factory.newUserWithPermissionSet(SEL_Profile.PROFILE_STANDARD_USER, API_ISSUE_RESOLVER_USER_COMPANY, CTRL_RetryApiIssue.API_ISSUE_RESOLVER_PERMISSION_SET_NAME);
		}
		insertARowTheScheduledRetryRuns(SavedRowOutbound.class.getName(), null);
		insertARowTheScheduledRetryRuns(SavedKeySettingPostOutbound.class.getName(), UTIL_Random.randomName());
		insertARowTheScheduledRetryRuns(SavedRowFailingOutbound.class.getName(), null);
		String orderNumber = newOrderNumber();
		insertACallWithOpenIssues(OrderNumberResolvingOutbound.class.getName(), orderNumber, new List<Object> {orderNumber, newOrderNumber()});
		String recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		String shortRecordId = recordId.left(SEL_ApiCall.SHORT_RECORD_ID_LENGTH);
		insertACallWithOpenIssues(ShortRecordIdResolvingOutbound.class.getName(), shortRecordId,
				new List<Object> {recordId, shortRecordId, shortRecordId.swapCase()});
	}

	/**
	 * @description Saves one outbound call row the scheduled retry would run again, with the given Triggering Record ID.
	 * It also saves one open issue for the same service and request for each of the given values.
	 *
	 * @param serviceName The handler class the call and its issues name.
	 * @param triggeringRecordValue The Triggering Record ID of the call.
	 * @param issueValues The Triggering Record ID of each open issue, in order.
	 */
	private static void insertACallWithOpenIssues(String serviceName, String triggeringRecordValue, List<Object> issueValues)
	{
		ApiCall__c savedCall = (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType).withOverrides(new Map<SObjectField, Object>
		{
				ApiCall__c.ServiceName__c => serviceName,
				ApiCall__c.Direction__c => SEL_ApiCall.TYPE_OUTBOUND,
				ApiCall__c.TriggeringRecordId__c => triggeringRecordValue,
				ApiCall__c.Status__c => SEL_ApiCall.STATUS_RETRY,
				ApiCall__c.NextRetry__c => Datetime.now()
		}).build();
		TST_Builder.of(ApiIssue__c.SObjectType)
				.withCount(issueValues.size())
				.withOverrides(new Map<SObjectField, Object>
				{
						ApiIssue__c.ServiceName__c => serviceName,
						ApiIssue__c.Status__c => SEL_ApiIssue.STATUS_OPEN,
						ApiIssue__c.RequestParametersHash__c => API_Outbound.buildRequestParametersHash(savedCall.RequestParameters__c)
				})
				.withCycle(ApiIssue__c.TriggeringRecordId__c, issueValues)
				.buildList();
	}

	/**
	 * @description Saves one outbound call row the scheduled retry would run again.
	 *
	 * @param serviceName The handler class the row names.
	 * @param idempotencyKey The Idempotency-Key the row carries, or null for none.
	 */
	private static void insertARowTheScheduledRetryRuns(String serviceName, String idempotencyKey)
	{
		TST_Builder.of(ApiCall__c.SObjectType).withOverrides(new Map<SObjectField, Object>
		{
				ApiCall__c.ServiceName__c => serviceName,
				ApiCall__c.Direction__c => SEL_ApiCall.TYPE_OUTBOUND,
				ApiCall__c.TriggeringRecordId__c => UserInfo.getUserId(),
				ApiCall__c.Status__c => SEL_ApiCall.STATUS_RETRY,
				ApiCall__c.NextRetry__c => Datetime.now(),
				ApiCall__c.IdempotencyKey__c => idempotencyKey
		}).build();
	}

	/**
	 * @description A row lock while saving a successful call's records retries the save once and never the callout: the
	 * first commit attempt is refused with the platform's lock refusal, the second saves the record, the call ends
	 * Completed on one row with no issue and a recorded commit time, and the request was sent exactly once. Whether a send
	 * a test mock responds to moves the callout counter is unmeasured, so the handler counts its own sends, which proves
	 * the single send either way.
	 */
	@IsTest
	private static void shouldRetryTheCommitOnceOnARowLockWithoutResendingTheCallout()
	{
		sendCount = 0;
		successCount = 0;
		String serviceName = RecordSavingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		API_Base handler = dispatchWithLockRefusals(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()), new DML_ThrowingLockProxy_TEST(1));

		List<ApiCall__c> completed = SEL_ApiCall.assertServiceCompleted(serviceName);
		Assert.areEqual(1, completed.size(), 'Expected one call row after the retried commit, got ' + completed.size());
		Assert.areEqual(completed[0].Id, handler.apiCall.Id, 'Expected the handler to hold the saved row\'s Id, got ' + handler.apiCall.Id);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
		Assert.areEqual(1, successCount, 'Expected onSuccess() to run once, got ' + successCount);
		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(0, issueCount, 'Expected no issue for a call that completed, got ' + issueCount);
		Integer savedCount = new SEL_Foobar().findByField(Foobar__c.Name, SAVED_RECORD_NAME).size();
		Assert.areEqual(1, savedCount, 'Expected the record the handler registered to be saved on the second attempt, got ' + savedCount);
		Assert.isNotNull(handler.apiCall.CommitDurationMs__c, 'Expected a commit time on the call after the retried commit, got null');
	}

	/**
	 * @description The files that hold a call's data exist once after a commit that was retried, and are linked to the
	 * row the commit saved. The first commit attempt is refused for a row lock and saves nothing; the second saves the
	 * call row. With file storage switched on for every call, the saved row has files, each file exists once, and no file
	 * exists that is not linked to the saved row: the retried commit left neither a second copy nor a stray file behind.
	 */
	@IsTest
	private static void shouldCreateTheCallsFilesOnceWhenTheCommitIsRetriedOnARowLock()
	{
		API_Base.simulateStoreToFile = true;
		String serviceName = RecordSavingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		dispatchWithLockRefusals(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()), new DML_ThrowingLockProxy_TEST(1));

		List<ApiCall__c> completed = SEL_ApiCall.assertServiceCompleted(serviceName);
		Assert.areEqual(1, completed.size(), 'Expected one call row after the retried commit, got ' + completed.size());
		List<String> fileTitles = new List<String>();
		for(ContentVersion file : new SEL_ContentVersion().findByFirstPublishLocationId(completed[0].Id))
		{
			fileTitles.add(file.Title);
		}
		Assert.isFalse(fileTitles.isEmpty(), 'Expected the call\'s files to be linked to the saved row, got none');
		Assert.areEqual(new Set<String>(fileTitles).size(), fileTitles.size(), 'Expected each of the call\'s files once, got ' + fileTitles);
		Integer filesInTheTest = new SEL_ContentVersion().getAll().size();
		Assert.areEqual(fileTitles.size(), filesInTheTest, 'Expected every file to be linked to the saved row, got ' + filesInTheTest + ' files in all');
	}

	/**
	 * @description The files that hold a call's data are created only after the commit attempt that succeeds. The call
	 * row was saved before the call, the kind the scheduled retry runs again, so its Id names a row that a refused attempt
	 * does not roll back. The first commit attempt is refused for a row lock, the second saves the records. With file
	 * storage switched on for every call, each file is linked to the saved row exactly once: files made after the
	 * refused attempt would also have been linked to that row, and would show up as a second copy.
	 */
	@IsTest
	private static void shouldCreateTheSavedRowsFilesOnlyAfterTheAttemptThatSucceeds()
	{
		API_Base.simulateStoreToFile = true;
		ApiCall__c savedRow = prepareSavedRowCall();

		dispatchWithLockRefusals(savedRow, new DML_ThrowingLockProxy_TEST(1));

		SEL_ApiCall.assertServiceCompleted(savedRow.ServiceName__c);
		List<String> fileTitles = new List<String>();
		for(ContentVersion file : new SEL_ContentVersion().findByFirstPublishLocationId(savedRow.Id))
		{
			fileTitles.add(file.Title);
		}
		Assert.isFalse(fileTitles.isEmpty(), 'Expected the call\'s files to be linked to the saved row, got none');
		Assert.areEqual(new Set<String>(fileTitles).size(), fileTitles.size(), 'Expected each of the call\'s files once, got ' + fileTitles);
	}

	/**
	 * @description When the lock holds through the one retried commit, the call fails at once as any failure after a
	 * success does: Failed on one row whose error text is the lock refusal, no time, the request sent once, one issue
	 * marked as one the external system acted on.
	 */
	@IsTest
	private static void shouldFailAtOnceWhenTheLockHoldsOnTheRetriedCommit()
	{
		sendCount = 0;
		String serviceName = RecordSavingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		dispatchWithLockRefusals(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()), new DML_ThrowingLockProxy_TEST(2, ROWLESS_LOCK_REFUSAL));

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName);
		Assert.areEqual(1, failed.size(), 'Expected one call row after the commit failed for good, got ' + failed.size());
		String errorText = failed[0].ErrorMessages__c;
		Assert.isTrue(errorText.contains(ROWLESS_LOCK_REFUSAL), 'Expected the row\'s error text to be the lock refusal, got ' + errorText);
		Assert.isNull(failed[0].NextRetry__c, 'Expected a failure after a success to schedule nothing, got ' + failed[0].NextRetry__c);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system acted before the save failed');
	}

	/**
	 * @description A failed call whose save is refused once for a row lock gets one issue, not one for each attempt: the
	 * first attempt to save the call is refused, the second saves it, and only the attempt that succeeds saves the issue.
	 * The call row was saved before the call, the kind the scheduled retry runs again, so its Id still names a row after
	 * the refused attempt, and an issue saved after that attempt would point at a real row and stay. The handler
	 * registers a test record before it sends, so the save has a statement for the stand-in to refuse.
	 */
	@IsTest
	private static void shouldLogOneIssueWhenTheSaveOfAFailedCallIsRetriedOnARowLock()
	{
		String serviceName = SavedRowFailingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();
		ApiCall__c savedRow = new SEL_ApiCall().findByServiceName(serviceName)[0];

		dispatchWithLockRefusals(savedRow, new DML_ThrowingLockProxy_TEST(1));

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName);
		Assert.areEqual(savedRow.Id, failed[0].Id, 'Expected the saved row to end Failed, got ' + failed[0].Id);
		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(1, issueCount, 'Expected one issue for the failed call, got ' + issueCount);
		Integer savedCount = new SEL_Foobar().findByField(Foobar__c.Name, SAVED_RECORD_NAME).size();
		Assert.areEqual(1, savedCount, 'Expected the record the handler registered to be saved on the second attempt, got ' + savedCount);
	}

	/**
	 * @description A row lock while saving the records of a call whose row was saved before, the kind the scheduled retry
	 * runs again, retries the save once and keeps the row: the same row ends Completed, no second row appears for the
	 * service, and the request was sent exactly once.
	 */
	@IsTest
	private static void shouldKeepTheSavedCallRowWhenItsCommitIsRetriedOnARowLock()
	{
		ApiCall__c savedRow = prepareSavedRowCall();
		Id savedRowId = savedRow.Id;

		dispatchWithLockRefusals(savedRow, new DML_ThrowingLockProxy_TEST(1));

		List<ApiCall__c> completed = SEL_ApiCall.assertServiceCompleted(savedRow.ServiceName__c);
		Assert.areEqual(1, completed.size(), 'Expected the one saved row and no second row for the service, got ' + completed.size());
		Assert.areEqual(savedRowId, completed[0].Id, 'Expected the row saved before the call to be the one completed, got ' + completed[0].Id);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
		Integer savedCount = new SEL_Foobar().findByField(Foobar__c.Name, SAVED_RECORD_NAME).size();
		Assert.areEqual(1, savedCount, 'Expected the record the handler registered to be saved on the second attempt, got ' + savedCount);
	}

	/**
	 * @description When the lock holds through the one retried commit of a call whose row was saved before, the same row
	 * records the failure: it ends Failed with no time, no second row appears for the service, the request was sent
	 * exactly once, and one issue is logged.
	 */
	@IsTest
	private static void shouldFailTheSavedCallRowItselfWhenTheLockHoldsOnTheRetriedCommit()
	{
		ApiCall__c savedRow = prepareSavedRowCall();
		Id savedRowId = savedRow.Id;

		dispatchWithLockRefusals(savedRow, new DML_ThrowingLockProxy_TEST(2, ROWLESS_LOCK_REFUSAL));

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(savedRow.ServiceName__c, ROWLESS_LOCK_REFUSAL);
		Assert.areEqual(1, failed.size(), 'Expected the one saved row and no second row for the service, got ' + failed.size());
		Assert.areEqual(savedRowId, failed[0].Id, 'Expected the row saved before the call to be the one that failed, got ' + failed[0].Id);
		Assert.isNull(failed[0].NextRetry__c, 'Expected a failure after a success to schedule nothing, got ' + failed[0].NextRetry__c);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
		Integer issueCount = countIssuesFor(savedRow.ServiceName__c);
		Assert.areEqual(1, issueCount, 'Expected one issue for the failed call, got ' + issueCount);
	}

	/**
	 * @description In safe mode nothing is saved, and a call whose row was saved before still keeps that row's Id when its
	 * commit fails for good: the handler holds the saved row's Id, the row is left as it was, and no second row appears.
	 */
	@IsTest
	private static void shouldKeepTheSavedCallRowsIdWhenItsCommitFailsForGoodInSafeMode()
	{
		ApiCall__c savedRow = prepareSavedRowCall();
		Id savedRowId = savedRow.Id;
		API_Base.SafeModeContext safeMode = API_Base.enterSafeMode();
		API_Base handler;

		try
		{
			handler = dispatchWithLockRefusals(savedRow, new DML_ThrowingLockProxy_TEST(2, ROWLESS_LOCK_REFUSAL));
		}
		finally
		{
			safeMode.close();
		}

		Assert.areEqual(savedRowId, handler.apiCall.Id, 'Expected the handler to keep the saved row\'s Id, got ' + handler.apiCall.Id);
		List<ApiCall__c> rows = new SEL_ApiCall().findByServiceName(savedRow.ServiceName__c);
		Assert.areEqual(1, rows.size(), 'Expected the one saved row and no second row for the service, got ' + rows.size());
		Assert.areEqual(SEL_ApiCall.STATUS_RETRY, rows[0].Status__c, 'Expected safe mode to leave the saved row as it was, got ' + rows[0].Status__c);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
	}

	/**
	 * @description A DmlException a handler builds and throws itself carries no row errors, and the call records it by
	 * its own message: the row ends Failed with that message and no time, one issue is logged, and the batch's other call
	 * is saved Completed. The completing call goes first, so its callout runs before the failed call's log rows are saved.
	 */
	@IsTest
	private static void shouldRecordADmlExceptionTheHandlerBuiltByItsOwnMessage()
	{
		String throwingServiceName = HandlerBuiltDmlExceptionOutbound.class.getName();
		String completingServiceName = CompletingOutbound.class.getName();
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : new List<String> {completingServiceName, throwingServiceName})
		{
			registerRetryingSetting(serviceName);
			API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(throwingServiceName, MESSAGE_HANDLER_THREW);
		Assert.areEqual(1, failed.size(), 'Expected one row for the throwing call, got ' + failed.size());
		Assert.isNull(failed[0].NextRetry__c, 'Expected no next retry time on the throwing call, got ' + failed[0].NextRetry__c);
		Integer issueCount = countIssuesFor(throwingServiceName);
		Assert.areEqual(1, issueCount, 'Expected one issue on the throwing call, got ' + issueCount);
		Integer completedCount = SEL_ApiCall.assertServiceCompleted(completingServiceName).size();
		Assert.areEqual(1, completedCount, 'Expected the batch\'s other call to be saved once, got ' + completedCount);
	}

	/**
	 * @description A record the platform refuses while the handler's records are saved is recorded by its row errors, as
	 * the platform words them for each row, without the summary line the platform puts in front of them.
	 */
	@IsTest
	private static void shouldRecordAPlatformRefusalByItsRowErrors()
	{
		String serviceName = RefusedRecordOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		String errorText = SEL_ApiCall.assertServiceFailed(serviceName)[0].ErrorMessages__c;
		Assert.isTrue(errorText.contains(INVALID_EMAIL), 'Expected the refused row\'s own error, which names the value, got ' + errorText);
		Assert.isFalse(errorText.contains(PLATFORM_SUMMARY_PHRASE), 'Expected the row errors without the platform\'s summary line, got ' + errorText);
	}

	/**
	 * @description A commit that succeeds first time records the commit time and the handler time on the call, each taken
	 * from a stopwatch that has stopped: the commit time is the commit stopwatch's final reading, and the handler time is
	 * the service stopwatch's final reading less the callout's.
	 */
	@IsTest
	private static void shouldRecordTheServiceAndCommitTimesOfACommitThatSucceedsFirstTime()
	{
		String serviceName = CompletingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceCompleted(serviceName);
		Decimal commitTime = handler.apiCall.CommitDurationMs__c;
		Decimal handlerTime = handler.apiCall.HandlerDurationMs__c;
		Long expectedCommitTime = handler.commitProcessingTime.getTime();
		Long expectedHandlerTime = handler.serviceProcessingTime.getTime() - handler.calloutProcessingTime.getTime();
		Assert.areEqual(expectedCommitTime, commitTime?.longValue(), 'Expected the commit time to be the stopped stopwatch\'s ' + expectedCommitTime + ', got ' + commitTime);
		Assert.areEqual(expectedHandlerTime, handlerTime?.longValue(), 'Expected the handler time to be service less callout, ' + expectedHandlerTime + ', got ' + handlerTime);
	}

	/**
	 * @description An outbound handler can override onCommitWorkStarting(), the step that runs just before the framework
	 * saves the call's changes. One call that succeeds runs the override once, and the call still ends Completed.
	 */
	@IsTest
	private static void shouldRunTheOutboundHandlersCommitWorkStartingOverrideOnce()
	{
		commitWorkStartingCount = 0;
		String serviceName = CommitWorkStartingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		List<ApiCall__c> completed = SEL_ApiCall.assertServiceCompleted(serviceName);
		Assert.areEqual(1, completed.size(), 'Expected one completed call row, got ' + completed.size());
		Assert.areEqual(completed[0].Id, handler.apiCall.Id, 'Expected the handler to hold the saved row\'s Id, got ' + handler.apiCall.Id);
		Assert.areEqual(1, commitWorkStartingCount, 'Expected the onCommitWorkStarting() override to run once, got ' + commitWorkStartingCount);
	}

	/**
	 * @description Dispatching an outbound ApiCall__c whose ServiceName__c points at a handler
	 * class with no matching `ApiSetting__mdt` record aborts the call with the labelled line that says no API setting
	 * record was found for the service, from the framework's own validation in API_Outbound.performValidation().
	 */
	@IsTest
	private static void shouldAbortCallWhenApiSettingRecordIsMissing()
	{
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(SERVICE_NAME, UserInfo.getUserId());

		Test.startTest();

		List<API_Base> handlers = API_Dispatcher.execute(new List<ApiCall__c> {apiCall});

		Test.stopTest();

		Assert.areEqual(1, handlers.size(), 'Dispatcher should return a single handler');

		API_Base handler = handlers.iterator().next();
		String expectedError = String.format(System.Label.OutboundCall_ApiSettingNotFound, new List<Object> {SERVICE_NAME});
		Assert.isTrue(handler.result.errors.contains(expectedError), 'Expected the missing setting error "' + expectedError + '", got ' + handler.result.errors);
	}

	/**
	 * @description A call to a service that needs a triggering record, made without one, is refused with the message from
	 * the Custom Label.
	 */
	@IsTest
	private static void shouldRefuseCallWithoutTriggeringRecordIdUsingTheLabel()
	{
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(SERVICE_NAME);
		apiCall.TriggeringRecordId__c = null;

		Test.startTest();
		List<API_Base> handlers = API_Dispatcher.execute(new List<ApiCall__c> {apiCall});
		Test.stopTest();

		List<String> errors = handlers.iterator().next().result.errors;
		Assert.isTrue(errors.contains(System.Label.OutboundCall_TriggeringRecordIdRequired), 'Expected the triggering record Id error, got ' + errors);
	}

	/**
	 * @description A call made without an input its service requires is refused with the message from the Custom Label,
	 * which lists the required input names.
	 */
	@IsTest
	private static void shouldRefuseCallWithoutRequiredInputUsingTheLabel()
	{
		String serviceName = DeclaringOutbound.class.getName();
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(serviceName);

		Test.startTest();
		List<API_Base> handlers = API_Dispatcher.execute(new List<ApiCall__c> {apiCall});
		Test.stopTest();

		String expectedError = String.format(System.Label.OutboundCall_RequiredParametersMissing, new List<Object> {JSON.serialize(new Set<String> {REQUIRED_INPUT_NAME})});
		List<String> errors = handlers.iterator().next().result.errors;
		Assert.isTrue(errors.contains(expectedError), 'Expected the missing input error "' + expectedError + '", got ' + errors);
	}

	/**
	 * @description A service that declares a required input and clears the triggering-record
	 * requirement in `configure()` must report both through the package-internal accessors.
	 */
	@IsTest
	private static void describeRequiredInputsReadsTheSubscriberOverride()
	{
		API_Outbound service = new DeclaringOutbound();

		Assert.areEqual(new Set<String> {REQUIRED_INPUT_NAME}, service.describeRequiredInputs(), 'The accessor must return exactly the overridden set.');
		Assert.isFalse(service.isTriggeringRecordRequired(), 'configure() set requiresTriggeringRecord = false; the accessor must reflect it.');
	}

	/**
	 * @description A service that overrides neither `getRequiredInputs()` nor `requiresTriggeringRecord`
	 * must report the base-class defaults: no required inputs and a required triggering record.
	 */
	@IsTest
	private static void accessorsReportTheBaseDefaultsWhenNothingIsOverridden()
	{
		API_Outbound service = new TestableOutbound();

		Assert.areEqual(new Set<String>(), service.describeRequiredInputs(), 'No override means no required inputs.');
		Assert.isTrue(service.isTriggeringRecordRequired(), 'The base configure() defaults requiresTriggeringRecord to true.');
	}

	/**
	 * @description An override that returns null must never reach the caller as null: the accessor
	 * substitutes an empty set so package callers can iterate without a guard.
	 */
	@IsTest
	private static void describeRequiredInputsNeverReturnsNull()
	{
		Assert.areEqual(new Set<String>(), new NullDeclaringOutbound().describeRequiredInputs(), 'A null override must read as an empty set.');
	}

	/**
	 * @description A callout that got no response on a GET is safe to repeat: the call stays at Retry with a time and one
	 * issue, and the circuit breaker counted one failure. The registered mock reaches the handler through Test.setMock on
	 * the platform's send branch (mocking is not enabled for the service), so this test proves the marker around that
	 * branch; shouldClassifyAThrowFromTheFrameworksOwnMockAsACallThatGotNoResponse proves the marker around the other.
	 * In an org whose org cache has no space set aside, the breaker cannot save the failure, so a new breaker for the
	 * service reads no failures.
	 */
	@IsTest
	private static void shouldRetryATransportFailureOnACallThatIsSafeToRepeat()
	{
		Integer expectedFailures = UTIL_Cache.isOrgAllocated() ? 1 : 0;
		String serviceName = RetryProbeOutbound.class.getName();
		registerRetryingSettingWithCircuitBreaker(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();
		UTIL_CircuitBreaker.monitor(serviceName).reset();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		List<ApiCall__c> retrying = SEL_ApiCall.assertServiceRetrying(serviceName);
		Assert.areEqual(1, countRetriesOf(retrying[0]), 'Expected one attempt spent, got ' + retrying[0].Retries__c);
		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(1, issueCount, 'Expected one issue for the attempt, got ' + issueCount);
		Integer failureCount = UTIL_CircuitBreaker.monitor(serviceName).getMetrics().failureCount;
		Assert.areEqual(expectedFailures, failureCount, 'Expected a new breaker to read ' + expectedFailures + ' failures, got ' + failureCount);
	}

	/**
	 * @description A DELETE is safe to repeat too. Its enum value is DELETION, not DELETE, so this test checks that the
	 * set of safe methods still holds it. The same transport failure on a DELETE handler stays at Retry with a next
	 * retry time.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldTreatADeleteRequestAsSafeToRepeat()
	{
		String serviceName = DeleteTransportOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description The denylist a handler puts in createRetryStrategy() reaches the decision: a transport failure whose
	 * type the strategy denylists ends Failed with no time and one issue, where the same call without the denylist stays
	 * at Retry (shouldRetryATransportFailureOnACallThatIsSafeToRepeat).
	 */
	@IsTest
	private static void shouldNotScheduleARetryForAFailureTheStrategyDenylists()
	{
		String serviceName = DenylistingGetOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName);
		Assert.isNull(failed[0].NextRetry__c, 'Expected no next retry time for a denylisted failure, got ' + failed[0].NextRetry__c);
		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(1, issueCount, 'Expected one issue, got ' + issueCount);
	}

	/**
	 * @description A status failure carries no exception, so an exception allowlist never stops it: a 500 under
	 * retryOnlyOnException({CalloutException}) still goes to Retry. This is the documented limit of the allowlist.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldStillScheduleAStatusFailureUnderAnExceptionAllowlist()
	{
		String serviceName = AllowlistingStatusOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.registerErrorMock(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description A POST that got no response and carried no Idempotency-Key fails at once: no time, no attempt spent,
	 * the labelled line saying the request was not repeated, and one issue marked as one the external system may have
	 * acted on.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldFailAtOnceWhenAPostWithoutAKeyGetsNoResponse()
	{
		String serviceName = PostTransportOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertFailedAsNotRepeated(serviceName);
	}

	/**
	 * @description A PATCH that got no response and carried no Idempotency-Key fails at once the same way as a POST.
	 * It runs on its own, because a second callout after a failed call in the same test transaction would be refused by
	 * the platform for the first call's saved log rows, not by the mock.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldFailAtOnceWhenAPatchWithoutAKeyGetsNoResponse()
	{
		String serviceName = PatchTransportOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertFailedAsNotRepeated(serviceName);
	}

	/**
	 * @description A callout the platform refuses before it leaves the org is never sent, so it is retried whatever the
	 * method: a POST without an Idempotency-Key dispatched after a save in the same transaction stays at Retry with a
	 * time and one attempt spent, the circuit breaker counts no failure, and its issue neither says the external system
	 * may have acted nor carries the not-repeated line. The same POST that really got no response fails at once
	 * (shouldFailAtOnceWhenAPostWithoutAKeyGetsNoResponse).
	 */
	@IsTest
	private static void shouldRetryAPostThePlatformRefusedBeforeItLeftTheOrg()
	{
		String serviceName = PostTransportOutbound.class.getName();
		registerRetryingSettingWithCircuitBreaker(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		UTIL_CircuitBreaker.monitor(serviceName).reset();

		Test.startTest();
		TST_Builder.of(Foobar__c.SObjectType).build();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c retrying = SEL_ApiCall.assertServiceRetrying(serviceName)[0];
		Assert.areEqual(1, countRetriesOf(retrying), 'Expected one attempt spent, got ' + retrying.Retries__c);
		assertNothingBlamesTheExternalSystem(serviceName);
	}

	/**
	 * @description A callout the platform refuses before it leaves the org still ends Failed when the setting allows no
	 * retries: no time, the platform's own message on the issue, and the issue neither says the external system may have
	 * acted nor carries the not-repeated line; the circuit breaker counts no failure.
	 */
	@IsTest
	private static void shouldFailWithoutBlamingTheExternalSystemWhenARefusedCalloutHasNoBudget()
	{
		String serviceName = PostTransportOutbound.class.getName();
		registerSettingWithoutRetryBudget(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		UTIL_CircuitBreaker.monitor(serviceName).reset();

		Test.startTest();
		TST_Builder.of(Foobar__c.SObjectType).build();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_UNCOMMITTED_WORK)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time without retry budget, got ' + failed.NextRetry__c);
		List<ApiIssue__c> issues = assertNothingBlamesTheExternalSystem(serviceName);
		Assert.isTrue(issues[0].ErrorMessages__c.contains(MESSAGE_UNCOMMITTED_WORK), 'Expected the issue to carry the platform\'s own message, got ' + issues[0].ErrorMessages__c);
	}

	/**
	 * @description Idempotency Enabled on the setting makes a POST without an Idempotency-Key safe to repeat: the same
	 * transport failure stays at Retry with a time.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPostThatGotNoResponseWhenIdempotencyIsEnabled()
	{
		String serviceName = PostTransportOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS, ApiSetting__mdt.IdempotencyEnabled__c => true
		});
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description A key stamped on the call makes a POST safe to repeat: the same transport failure stays at Retry.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPostThatGotNoResponseWhenAKeyIsStamped()
	{
		String serviceName = PostTransportOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();
		ApiCall__c stampedCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId());
		stampedCall.IdempotencyKey__c = UTIL_Random.randomName();

		Test.startTest();
		API_Dispatcher.execute(stampedCall);
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description A handler that lists System.CalloutException takes responsibility for a POST without an
	 * Idempotency-Key that got no response: the call stays at Retry.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPostThatGotNoResponseWhenTheHandlerListsCalloutException()
	{
		String serviceName = PostOptingInCalloutOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description Only the statuses the external system asks a retry for are retried: on a GET, which is safe to repeat,
	 * 408, 425, 429, 500, 502, 503 and 504 stay at Retry with a time, one attempt spent and an issue that does not say the
	 * external system may have acted; 400, 401, 404, 302 and 409 end Failed at once with no attempt spent, one issue that
	 * does not say the external system may have acted, and no line saying the call was not sent again; 409 stays at
	 * Retry on a handler that adds it through getRetryableStatusCodes(). Each status has its own handler, because a
	 * registered mock response belongs to a service, and all the calls go in one batch, which makes every callout before
	 * any call is saved.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryOnlyTheStatusCodesTheExternalSystemAsksFor()
	{
		Map<String, Integer> retriedStatusByService = new Map<String, Integer>
		{
				RequestTimeoutOutbound.class.getName() => API_Base.HTTP_REQUEST_TIMEOUT,
				TooEarlyOutbound.class.getName() => API_Base.HTTP_TOO_EARLY,
				TooManyRequestsOutbound.class.getName() => API_Base.HTTP_TOO_MANY_REQUESTS,
				InternalServerErrorOutbound.class.getName() => API_Base.HTTP_INTERNAL_SERVER_ERROR,
				BadGatewayOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY,
				ServiceUnavailableOutbound.class.getName() => API_Base.HTTP_SERVICE_UNAVAILABLE,
				GatewayTimeoutOutbound.class.getName() => API_Base.HTTP_GATEWAY_TIMEOUT,
				ConflictRetryingOutbound.class.getName() => API_Base.HTTP_CONFLICT
		};
		Map<String, Integer> stoppedStatusByService = new Map<String, Integer>
		{
				BadRequestOutbound.class.getName() => API_Base.HTTP_BAD_REQUEST,
				UnauthorizedOutbound.class.getName() => HTTP_UNAUTHORIZED,
				NotFoundOutbound.class.getName() => API_Base.HTTP_NOT_FOUND,
				FoundOutbound.class.getName() => HTTP_FOUND,
				ConflictOutbound.class.getName() => API_Base.HTTP_CONFLICT
		};
		Map<String, Integer> statusByService = new Map<String, Integer>(retriedStatusByService);
		statusByService.putAll(stoppedStatusByService);
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : statusByService.keySet())
		{
			registerRetryingSetting(serviceName);
			API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(statusByService.get(serviceName)).register();
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		for(String serviceName : retriedStatusByService.keySet())
		{
			assertRetryingAndNotFlagged(serviceName, retriedStatusByService.get(serviceName));
		}
		for(String serviceName : stoppedStatusByService.keySet())
		{
			assertFailedAndNotFlagged(serviceName, stoppedStatusByService.get(serviceName));
		}
	}

	/**
	 * @description A handler whose getRetryableStatusCodes() returns null retries no status: a 500 to its GET ends Failed at
	 * once with no time and no attempt spent, and with no decision failure logged, because a null set reads as the empty
	 * set. The request is a GET, so it is safe to repeat: its one issue does not say the external system may have acted and
	 * the row carries no line saying the call was not sent again.
	 */
	@IsTest
	private static void shouldReadANullStatusSetAsNoRetryableStatus()
	{
		String serviceName = NullStatusSetOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.registerErrorMock(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		String errors = failed.ErrorMessages__c ?? UTIL_String.EMPTY;
		String notRepeatedLine = String.format(System.Label.OutboundCall_ServerErrorNotRepeated, new List<Object> {serviceName, API_Base.HTTP_INTERNAL_SERVER_ERROR});
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time, got ' + failed.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed), 'Expected no attempt spent, got ' + failed.Retries__c);
		Assert.isFalse(errors.contains(System.Label.OutboundCall_RetryDecisionFailed.substringBefore('{0}')),
				'Expected a null set to read as no retryable status, not a decision failure, got ' + errors);
		Assert.isFalse(errors.contains(notRepeatedLine), 'Expected no not-repeated line on a GET, got ' + errors);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isFalse(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue on a GET not to say the external system may have acted, got true');
	}

	/**
	 * @description A POST with no Idempotency-Key that gets a 500, 502 or 504 is not sent again: the external system may
	 * have processed it before the error. Each call ends Failed with no time and no attempt spent, carries the labelled
	 * line saying it was not sent again, and has one issue that says the external system may have acted. The setting has
	 * retry budget and a wait, so the refusal comes from the rule and never from a spent budget.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldNotSendAnUnkeyedPostAgainAfterAServerError()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				InternalServerErrorPostOutbound.class.getName() => API_Base.HTTP_INTERNAL_SERVER_ERROR,
				BadGatewayPostOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY,
				GatewayTimeoutPostOutbound.class.getName() => API_Base.HTTP_GATEWAY_TIMEOUT
		};

		dispatchOneCallPerService(statusByService);

		for(String serviceName : statusByService.keySet())
		{
			assertFailedAsServerErrorNotRepeated(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description A 408, 425, 429 or 503 says the external system did not process the request, so a POST with no
	 * Idempotency-Key is still retried: each call stays at Retry with a time and one attempt spent, and its issue does not
	 * say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAnUnkeyedPostOnAStatusThatSaysTheRequestWasNotProcessed()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				RequestTimeoutPostOutbound.class.getName() => API_Base.HTTP_REQUEST_TIMEOUT,
				TooEarlyPostOutbound.class.getName() => API_Base.HTTP_TOO_EARLY,
				TooManyRequestsPostOutbound.class.getName() => API_Base.HTTP_TOO_MANY_REQUESTS,
				ServiceUnavailablePostOutbound.class.getName() => API_Base.HTTP_SERVICE_UNAVAILABLE
		};

		dispatchOneCallPerService(statusByService);

		for(String serviceName : statusByService.keySet())
		{
			assertRetryingAndNotFlagged(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description A PATCH with no Idempotency-Key is no safer to repeat than a POST: a 504 ends it Failed with the
	 * labelled line and one issue that says the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldNotSendAnUnkeyedPatchAgainAfterAGatewayTimeout()
	{
		String serviceName = PatchTransportOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_GATEWAY_TIMEOUT});

		assertFailedAsServerErrorNotRepeated(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
	}

	/**
	 * @description A PATCH with no Idempotency-Key that gets a 500 or 502 is not sent again either: each call ends Failed
	 * with no time and no attempt spent, the labelled line and one issue that says the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldNotSendAnUnkeyedPatchAgainAfterAServerError()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				InternalServerErrorPatchOutbound.class.getName() => API_Base.HTTP_INTERNAL_SERVER_ERROR,
				BadGatewayPatchOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY
		};

		dispatchOneCallPerService(statusByService);

		for(String serviceName : statusByService.keySet())
		{
			assertFailedAsServerErrorNotRepeated(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description A 408, 425, 429 or 503 says the external system did not process the request, so a PATCH with no
	 * Idempotency-Key is still retried: each call stays at Retry with a time and one attempt spent, and its issue does not
	 * say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAnUnkeyedPatchOnAStatusThatSaysTheRequestWasNotProcessed()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				RequestTimeoutPatchOutbound.class.getName() => API_Base.HTTP_REQUEST_TIMEOUT,
				TooEarlyPatchOutbound.class.getName() => API_Base.HTTP_TOO_EARLY,
				TooManyRequestsPatchOutbound.class.getName() => API_Base.HTTP_TOO_MANY_REQUESTS,
				ServiceUnavailablePatchOutbound.class.getName() => API_Base.HTTP_SERVICE_UNAVAILABLE
		};

		dispatchOneCallPerService(statusByService);

		for(String serviceName : statusByService.keySet())
		{
			assertRetryingAndNotFlagged(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description Idempotency Enabled on the setting has the framework send a key, which makes a POST safe to repeat: a
	 * 502 or a 504 stays at Retry with a time and one attempt spent, and its issue does not say the external system may
	 * have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPostAfterAServerErrorWhenIdempotencyIsEnabled()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				BadGatewayPostOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY,
				GatewayTimeoutPostOutbound.class.getName() => API_Base.HTTP_GATEWAY_TIMEOUT
		};

		dispatchOneCallPerService(statusByService, true);

		for(String serviceName : statusByService.keySet())
		{
			assertRetryingAndNotFlagged(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description A PUT and a DELETE are safe to repeat: a 500, 502 or 504 to either stays at Retry with a time and one
	 * attempt spent, and its issue does not say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPutOrDeleteAfterAServerError()
	{
		Map<String, Integer> statusByService = new Map<String, Integer>
		{
				InternalServerErrorPutOutbound.class.getName() => API_Base.HTTP_INTERNAL_SERVER_ERROR,
				BadGatewayPutOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY,
				GatewayTimeoutPutOutbound.class.getName() => API_Base.HTTP_GATEWAY_TIMEOUT,
				InternalServerErrorDeleteOutbound.class.getName() => API_Base.HTTP_INTERNAL_SERVER_ERROR,
				BadGatewayDeleteOutbound.class.getName() => API_Base.HTTP_BAD_GATEWAY,
				GatewayTimeoutDeleteOutbound.class.getName() => API_Base.HTTP_GATEWAY_TIMEOUT
		};

		dispatchOneCallPerService(statusByService);

		for(String serviceName : statusByService.keySet())
		{
			assertRetryingAndNotFlagged(serviceName, statusByService.get(serviceName));
		}
	}

	/**
	 * @description A key stamped on the call makes a POST safe to repeat: the same 504 stays at Retry with a time and one
	 * attempt spent, and its issue does not say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAKeyedPostAfterAGatewayTimeout()
	{
		String serviceName = PostTransportOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();
		ApiCall__c stampedCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId());
		stampedCall.IdempotencyKey__c = UTIL_Random.randomName();

		Test.startTest();
		API_Dispatcher.execute(stampedCall);
		Test.stopTest();

		assertRetryingAndNotFlagged(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
	}

	/**
	 * @description Whether a POST is safe to repeat is judged from the request that was sent: Idempotency Enabled has the
	 * framework work out a key, but the handler's createRequest() override sends a request without the Idempotency-Key
	 * header, so a 504 ends the call Failed with no time, no attempt spent, the labelled line and one issue that says the
	 * external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldNotSendAPostAgainAfterAGatewayTimeoutWhenItsRequestDropsTheKey()
	{
		String serviceName = KeyDroppingPostOutbound.class.getName();
		registerRetryingSettingWithIdempotency(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertFailedAsServerErrorNotRepeated(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
	}

	/**
	 * @description The same POST whose request drops the Idempotency-Key header, getting no response, fails at once under
	 * Idempotency Enabled: no time, no attempt spent, the labelled not-repeated line and one issue that says the external
	 * system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldFailAtOnceWhenAPostWhoseRequestDropsTheKeyGetsNoResponse()
	{
		String serviceName = KeyDroppingPostOutbound.class.getName();
		registerRetryingSettingWithIdempotency(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertFailedAsNotRepeated(serviceName);
	}

	/**
	 * @description A POST whose handler sets the Idempotency-Key header itself in createRequest(), with no key stamped on
	 * the call and Idempotency Enabled off, was sent with a key, so it is safe to repeat: a 504 stays at Retry with a time
	 * and one attempt spent, and its issue does not say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAPostAfterAGatewayTimeoutWhenItsHandlerSetsTheKeyItself()
	{
		String serviceName = KeySettingPostOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertRetryingAndNotFlagged(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
	}

	/**
	 * @description The key recorded is the key sent: Idempotency Enabled has the framework work out a key, but the request
	 * sent drops the header, so the call row and its issue carry no Idempotency-Key and the logged request headers show
	 * none, agreeing with the issue's flag that the external system may have acted.
	 */
	@IsTest
	private static void shouldRecordNoKeyWhenTheRequestSentDropsIt()
	{
		String serviceName = KeyDroppingPostOutbound.class.getName();
		registerRetryingSettingWithIdempotency(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time, got ' + failed.NextRetry__c);
		Assert.isTrue(String.isBlank(failed.IdempotencyKey__c), 'Expected no key on the call row, got ' + failed.IdempotencyKey__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(String.isBlank(issues[0].IdempotencyKey__c), 'Expected no key on the issue, got ' + issues[0].IdempotencyKey__c);
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system may have acted, got false');
		String loggedKey = handler.result.requestHeaders.get(API_Base.HEADER_IDEMPOTENCY_KEY);
		Assert.isNull(loggedKey, 'Expected no Idempotency-Key among the logged request headers, got ' + loggedKey);
	}

	/**
	 * @description A key stamped on the call is cleared from the record when the request sent drops it: the call row and
	 * its issue carry no Idempotency-Key, and a 504 ends the call Failed with no time, the labelled line and one issue that
	 * says the external system may have acted, so the record never shows a key that did not leave the org.
	 */
	@IsTest
	private static void shouldClearAStampedKeyWhenTheRequestSentDropsIt()
	{
		String serviceName = KeyDroppingPostOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();
		ApiCall__c stampedCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId());
		stampedCall.IdempotencyKey__c = UTIL_Random.randomName();

		Test.startTest();
		API_Dispatcher.execute(stampedCall);
		Test.stopTest();

		assertFailedAsServerErrorNotRepeated(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isTrue(String.isBlank(failed.IdempotencyKey__c), 'Expected the stamped key cleared from the call row, got ' + failed.IdempotencyKey__c);
		ApiIssue__c issue = new SEL_ApiIssue().findUnresolvedByService(serviceName)[0];
		Assert.isTrue(String.isBlank(issue.IdempotencyKey__c), 'Expected no key on the issue, got ' + issue.IdempotencyKey__c);
	}

	/**
	 * @description The key recorded is the key sent: a key the handler set on the request itself, with none stamped on the
	 * call and Idempotency Enabled off, is the key on the call row, on its issue and among the logged request headers, so
	 * a retry of the call starts from it.
	 */
	@IsTest
	private static void shouldRecordTheKeyTheHandlerSetOnTheRequestSent()
	{
		String serviceName = KeySettingPostOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_GATEWAY_TIMEOUT).register();

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		Assert.isNotNull(keySetByTheHandler, 'Expected the handler to set a key of its own, got none');
		ApiCall__c retrying = SEL_ApiCall.assertServiceRetrying(serviceName)[0];
		Assert.isNotNull(retrying.NextRetry__c, 'Expected a next retry time, got null');
		Assert.areEqual(keySetByTheHandler, retrying.IdempotencyKey__c, 'Expected the call row to carry the key sent, got ' + retrying.IdempotencyKey__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.areEqual(keySetByTheHandler, issues[0].IdempotencyKey__c, 'Expected the issue to carry the key sent, got ' + issues[0].IdempotencyKey__c);
		String loggedKey = handler.result.requestHeaders.get(API_Base.HEADER_IDEMPOTENCY_KEY);
		Assert.areEqual(keySetByTheHandler, loggedKey, 'Expected the logged request headers to show the key sent, got ' + loggedKey);
	}

	/**
	 * @description A retry of a call whose first attempt recorded a key sends that same key: the scheduled retry runs the
	 * saved row, which carries the key, the handler finds it on the request and sets none of its own, and the call
	 * completes on the same row with the same key on it and among the logged request headers.
	 */
	@IsTest
	private static void shouldSendTheRecordedKeyAgainWhenTheCallIsRetried()
	{
		String serviceName = SavedKeySettingPostOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c savedRow = SEL_ApiCall.assertServiceRetrying(serviceName)[0];
		Assert.isFalse(String.isBlank(savedRow.IdempotencyKey__c), 'Expected the saved row to carry a recorded key, got none');

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(savedRow);
		Test.stopTest();

		Assert.isNull(keySetByTheHandler, 'Expected the handler to keep the recorded key and set none of its own, got ' + keySetByTheHandler);
		String loggedKey = handler.result.requestHeaders.get(API_Base.HEADER_IDEMPOTENCY_KEY);
		Assert.areEqual(savedRow.IdempotencyKey__c, loggedKey, 'Expected the retry to send the recorded key, got ' + loggedKey);
		ApiCall__c completed = SEL_ApiCall.assertServiceCompleted(serviceName)[0];
		Assert.areEqual(savedRow.Id, completed.Id, 'Expected the retry to complete the saved row, got ' + completed.Id);
		Assert.areEqual(savedRow.IdempotencyKey__c, completed.IdempotencyKey__c, 'Expected the row to keep the recorded key, got ' + completed.IdempotencyKey__c);
		Assert.isNull(completed.NextRetry__c, 'Expected no next retry time on the completed call, got ' + completed.NextRetry__c);
	}

	/**
	 * @description A call that fails before the send records the key the framework worked out, because no request was
	 * sent to read one from: under Idempotency Enabled a handler that throws after the framework built the request ends
	 * Failed with no time, and the call row and its issue carry the same non-blank key. With no request sent, the row
	 * records the method the handler declares, POST.
	 */
	@IsTest
	private static void shouldRecordTheComputedKeyWhenTheCallFailsBeforeTheSend()
	{
		String serviceName = KeyComputedThenThrowingPostOutbound.class.getName();
		registerRetryingSettingWithIdempotency(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time, got ' + failed.NextRetry__c);
		Assert.isFalse(String.isBlank(failed.IdempotencyKey__c), 'Expected the call row to carry the computed key, got none');
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.areEqual(failed.IdempotencyKey__c, issues[0].IdempotencyKey__c, 'Expected the issue to carry the computed key, got ' + issues[0].IdempotencyKey__c);
		String recordedMethod = readRecordedHttpMethod(serviceName);
		Assert.areEqual(API_Base.toHttpString(API_Base.HttpMethod.POST), recordedMethod, 'Expected the declared method with nothing sent, got ' + recordedMethod);
	}

	/**
	 * @description The method is judged from the request sent too: a handler that says GET but sends a POST with no
	 * Idempotency-Key is not safe to repeat, so a 504 ends it Failed with no time, no attempt spent, the labelled line and
	 * one issue that says the external system may have acted. The call row records the method that was sent, POST.
	 */
	@IsTest
	private static void shouldJudgeTheMethodFromTheRequestSent()
	{
		String serviceName = MethodChangingOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_GATEWAY_TIMEOUT});

		assertFailedAsServerErrorNotRepeated(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
		String recordedMethod = readRecordedHttpMethod(serviceName);
		Assert.areEqual(API_Base.toHttpString(API_Base.HttpMethod.POST), recordedMethod, 'Expected the call row to record the method sent, got ' + recordedMethod);
	}

	/**
	 * @description A method sent in lower case is recorded the way the call record's restricted picklist holds it: a
	 * request sent as "post" saves its row Completed with POST.
	 */
	@IsTest
	private static void shouldRecordASentMethodInLowerCaseAsThePicklistValue()
	{
		String serviceName = LowerCaseMethodOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_OK});

		SEL_ApiCall.assertServiceCompleted(serviceName);
		String recordedMethod = readRecordedHttpMethod(serviceName);
		Assert.areEqual(API_Base.toHttpString(API_Base.HttpMethod.POST), recordedMethod, 'Expected the picklist value POST, got ' + recordedMethod);
	}

	/**
	 * @description A method the call record's restricted picklist does not hold is not written to it: a handler that
	 * declares GET and sends HEAD saves its row Completed, recording the declared GET, instead of making the save fail.
	 */
	@IsTest
	private static void shouldRecordTheDeclaredMethodWhenTheSentMethodIsNotAPicklistValue()
	{
		String serviceName = HeadSendingOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_OK});

		SEL_ApiCall.assertServiceCompleted(serviceName);
		String recordedMethod = readRecordedHttpMethod(serviceName);
		Assert.areEqual(API_Base.toHttpString(API_Base.HttpMethod.GET), recordedMethod, 'Expected the declared GET, got ' + recordedMethod);
	}

	/**
	 * @description A status the handler adds to getRetryableStatusCodes() is the handler's own choice, so it is retried
	 * whatever the method: a POST with no Idempotency-Key that gets a 409 stays at Retry with a time, and its issue does
	 * not say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldRetryAStatusTheHandlerAddsOnAnUnkeyedPost()
	{
		String serviceName = ConflictRetryingPostOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_CONFLICT});

		assertRetryingAndNotFlagged(serviceName, API_Base.HTTP_CONFLICT);
	}

	/**
	 * @description Adding a status widens the set by that status only: the same handler that retries a 409 on a POST
	 * without an Idempotency-Key still ends a 504 Failed with the labelled line and the issue flag, because 504 is in
	 * the shared default and the handler did not add it.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldNotSendAnUnkeyedPostAgainAfterAGatewayTimeoutWhenTheHandlerAddsAnotherStatus()
	{
		String serviceName = ConflictRetryingPostOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_GATEWAY_TIMEOUT});

		assertFailedAsServerErrorNotRepeated(serviceName, API_Base.HTTP_GATEWAY_TIMEOUT);
	}

	/**
	 * @description A handler that leaves 500 out of its retryable statuses refuses the retry itself, so the call does not
	 * get the line about a request that is not safe to repeat, whose advice (add an idempotency key) would not help. The
	 * issue still says the external system may have acted, because that is a fact about the 500 and the POST.
	 */
	@IsTest
	private static void shouldLeaveOutTheNotRepeatedLineWhenTheHandlerLeavesTheStatusOut()
	{
		String serviceName = ServerErrorExcludingPostOutbound.class.getName();

		dispatchOneCallPerService(new Map<String, Integer> {serviceName => API_Base.HTTP_INTERNAL_SERVER_ERROR});

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time, got ' + failed.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed), 'Expected no attempt spent, got ' + failed.Retries__c);
		String notRepeatedLine = String.format(System.Label.OutboundCall_ServerErrorNotRepeated, new List<Object> {serviceName, API_Base.HTTP_INTERNAL_SERVER_ERROR});
		Assert.isFalse(failed.ErrorMessages__c?.contains(notRepeatedLine) == true, 'Expected no not-repeated line, got ' + failed.ErrorMessages__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system may have acted, got false');
	}

	/**
	 * @description A parseResponse() throw after a 200 fails at once: the external system acted, so a retry would repeat
	 * its side effect. StatusCode__c keeps the 200, onSuccess() does not run, one issue is marked as one the external
	 * system acted on and carries the labelled line.
	 */
	@IsTest
	private static void shouldFailAtOnceWhenParsingFailsAfterASuccessfulResponse()
	{
		successCount = 0;
		String serviceName = ParseThrowingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		String acceptedLine = String.format(System.Label.OutboundCall_ExternalSystemAcceptedBeforeFailure, new List<Object> {serviceName, String.valueOf(API_Base.HTTP_OK)});
		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName, acceptedLine);
		Assert.isNull(failed[0].NextRetry__c, 'Expected no next retry time, got ' + failed[0].NextRetry__c);
		Assert.areEqual(String.valueOf(API_Base.HTTP_OK), failed[0].StatusCode__c, 'Expected the row to keep the 200, got ' + failed[0].StatusCode__c);
		Assert.areEqual(0, successCount, 'Expected onSuccess() not to run after a parse failure, got ' + successCount + ' runs');
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system acted');
	}

	/**
	 * @description After a 2xx an opted-in exception type retries only on a request that is safe to repeat: the same
	 * parse throw with JSONException opted in stays at Retry on a GET and ends Failed on a POST without an
	 * Idempotency-Key. The POST ends with no time and no attempt spent, carries the exception's message, and has one
	 * issue that says the external system may have acted, because it answered with a success.
	 */
	@IsTest
	private static void shouldNotResendAfterASuccessfulResponseUnlessTheRequestIsSafeToRepeat()
	{
		String getServiceName = ParseThrowingOptedInGetOutbound.class.getName();
		String postServiceName = ParseThrowingOptedInPostOutbound.class.getName();
		registerRetryingSetting(getServiceName);
		registerRetryingSetting(postServiceName);
		API_MockFactory.forService(getServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		API_MockFactory.forService(postServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		List<ApiCall__c> apiCalls = new List<ApiCall__c>
		{
				TST_Factory.newOutboundApiCall(getServiceName, UserInfo.getUserId()), TST_Factory.newOutboundApiCall(postServiceName, UserInfo.getUserId())
		};

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(getServiceName);
		ApiCall__c post = SEL_ApiCall.assertServiceFailed(postServiceName, MESSAGE_HANDLER_THREW)[0];
		String postErrors = post.ErrorMessages__c ?? UTIL_String.EMPTY;
		Assert.isTrue(postErrors.startsWith(MESSAGE_HANDLER_THREW), 'Expected the POST\'s errors to open with the exception\'s message, got ' + postErrors);
		Assert.isNull(post.NextRetry__c, 'Expected a POST without an Idempotency-Key never to be sent again after a 2xx, got ' + post.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(post), 'Expected no attempt spent on the POST, got ' + post.Retries__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(postServiceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue on the POST, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue on the POST to say the external system may have acted, got false');
	}

	/**
	 * @description A throw in the handler's own code before the send (here a NullPointerException in prepareRequest())
	 * fails at once: no time, no attempt spent, one issue. The row must never read Retry with no time, a state the
	 * scheduled retry would never pick up.
	 */
	@IsTest
	private static void shouldFailAtOnceWhenAHandlerThrowsBeforeTheSend()
	{
		String serviceName = PrepareThrowingOutbound.class.getName();
		registerRetryingSetting(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName);
		Assert.isNull(failed[0].NextRetry__c, 'Expected no next retry time, got ' + failed[0].NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed[0]), 'Expected no attempt spent, got ' + failed[0].Retries__c);
		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(1, issueCount, 'Expected one issue, got ' + issueCount);
	}

	/**
	 * @description With issue logging on, an outbound call that fails gets exactly one issue, and every field of that
	 * issue comes from the call it failed for: the Outbound direction, the Open status, the service, the request
	 * parameters and their hash, the triggering record, the call itself and the call's error messages.
	 */
	@IsTest
	private static void shouldBuildTheOutboundIssueFromTheCallItFailedFor()
	{
		String serviceName = BadRequestOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId(), UTIL_Random.randomName(), UTIL_Random.randomName()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isFalse(String.isBlank(failed.RequestParameters__c), 'Expected the call to carry its request parameters, got none');
		Assert.isFalse(String.isBlank(failed.ErrorMessages__c), 'Expected the call to carry error messages, got none');
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		ApiIssue__c issue = issues[0];
		Assert.areEqual(SEL_ApiIssue.DIRECTION_OUTBOUND, issue.Direction__c, 'Expected an outbound issue, got ' + issue.Direction__c);
		Assert.areEqual(SEL_ApiIssue.STATUS_OPEN, issue.Status__c, 'Expected an open issue, got ' + issue.Status__c);
		Assert.areEqual(failed.ServiceName__c, issue.ServiceName__c, 'Expected the call\'s service, got ' + issue.ServiceName__c);
		Assert.areEqual(failed.RequestParameters__c, issue.RequestParameters__c, 'Expected the call\'s request parameters, got ' + issue.RequestParameters__c);
		Assert.areEqual(failed.TriggeringRecordId__c, issue.TriggeringRecordId__c, 'Expected the call\'s triggering record, got ' + issue.TriggeringRecordId__c);
		Assert.areEqual(failed.Id, issue.ApiCall__c, 'Expected the issue to point at the call, got ' + issue.ApiCall__c);
		Assert.areEqual(failed.ErrorMessages__c, issue.ErrorMessages__c, 'Expected the call\'s error messages, got ' + issue.ErrorMessages__c);
		String expectedHash = UTIL_String.abbreviate(UTIL_Crypto.generateMD5Hash(failed.RequestParameters__c), SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH);
		Assert.areEqual(expectedHash, issue.RequestParametersHash__c, 'Expected the hash of the call\'s request parameters, got ' + issue.RequestParametersHash__c);
	}

	/**
	 * @description A call whose Triggering Record ID is an order number, not a record Id, is sent when its handler does
	 * not need a triggering record. The framework builds the request once and gives the request payload no record Id, and
	 * the call ends Completed.
	 */
	@IsTest
	private static void shouldSendACallWhoseTriggeringRecordIdIsNotARecordId()
	{
		sendCount = 0;
		String serviceName = OrderNumberOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Dispatcher.execute(newCallWithTriggeringRecordValue(serviceName, newOrderNumber()));
		Test.stopTest();

		List<ApiCall__c> completed = SEL_ApiCall.assertServiceCompleted(serviceName);
		Assert.areEqual(1, completed.size(), 'Expected one completed call, got ' + completed.size());
		Assert.areEqual(1, populateCount, 'Expected the request to be built once, got ' + populateCount);
		Assert.isNull(populatedRecordId, 'Expected no record Id for the request payload, got ' + populatedRecordId);
		Assert.areEqual(1, sendCount, 'Expected the request to go out once, got ' + sendCount);
	}

	/**
	 * @description A failed call whose Triggering Record ID is an order number longer than the 18 characters of a record
	 * Id raises one issue, and the issue keeps the whole order number.
	 */
	@IsTest
	private static void shouldRaiseAnIssueThatKeepsATriggeringRecordIdLongerThanEighteenCharacters()
	{
		String serviceName = OrderNumberOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();
		String orderNumber = newOrderNumber();

		Test.startTest();
		API_Dispatcher.execute(newCallWithTriggeringRecordValue(serviceName, orderNumber));
		Test.stopTest();

		SEL_ApiCall.assertServiceFailed(serviceName);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.areEqual(orderNumber, issues[0].TriggeringRecordId__c, 'Expected the issue to keep the whole order number, got ' + issues[0].TriggeringRecordId__c);
	}

	/**
	 * @description A successful call whose Triggering Record ID is an order number resolves the open issue of the same
	 * request, with Resolve Issues on. The open issue for another order number stays open. The test setup saved the call
	 * and both issues.
	 */
	@IsTest
	private static void shouldResolveTheOpenIssueOfACallWhoseTriggeringRecordIdIsNotARecordId()
	{
		String serviceName = OrderNumberResolvingOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.ResolveIssues__c => true
		});
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c savedCall = new SEL_ApiCall().findByServiceName(serviceName)[0];

		Test.startTest();
		API_Dispatcher.execute(savedCall);
		Test.stopTest();

		SEL_ApiCall.assertServiceCompleted(serviceName);
		List<ApiIssue__c> stillOpen = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, stillOpen.size(), 'Expected one issue to stay open, got ' + stillOpen.size());
		Assert.areNotEqual(savedCall.TriggeringRecordId__c, stillOpen[0].TriggeringRecordId__c, 'Expected the issue for the other order number to stay open, got '
				+ stillOpen[0].TriggeringRecordId__c);
	}

	/**
	 * @description A successful call whose Triggering Record ID is a short record Id of 15 characters is looked up both as
	 * a record Id and as text. It resolves the open issue that holds the 18-character form of the same Id. It also
	 * resolves the open issue that holds the same 15 characters, as a failed call writes it.
	 *
	 * It leaves open the issue that holds the same 15 characters with upper and lower case swapped: in a short record Id,
	 * case makes a different record. The test setup saved the call and the three issues.
	 */
	@IsTest
	private static void shouldResolveByRecordIdWhenTheTriggeringRecordIdIsAShortRecordId()
	{
		String serviceName = ShortRecordIdResolvingOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.ResolveIssues__c => true
		});
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c savedCall = new SEL_ApiCall().findByServiceName(serviceName)[0];
		String fullRecordId = String.valueOf(Id.valueOf(savedCall.TriggeringRecordId__c));

		Test.startTest();
		API_Dispatcher.execute(savedCall);
		Test.stopTest();

		SEL_ApiCall.assertServiceCompleted(serviceName);
		List<ApiIssue__c> stillOpen = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, stillOpen.size(), 'Expected one issue to stay open, got ' + stillOpen.size());
		Assert.areNotEqual(fullRecordId, stillOpen[0].TriggeringRecordId__c, 'Expected the issue for the full record Id to be resolved, got ' + stillOpen);
		String swappedCaseRecordId = savedCall.TriggeringRecordId__c.swapCase();
		Assert.isTrue(swappedCaseRecordId.equals(stillOpen[0].TriggeringRecordId__c), 'Expected the issue whose case differs to stay open, got ' + stillOpen);
	}

	/**
	 * @description A failed call whose Triggering Record ID is a record Id in its short form of 15 characters raises one
	 * issue. The issue keeps the same 15 characters, not the 18-character form of the Id. So a later call for the same
	 * value must look for the 15 characters too.
	 */
	@IsTest
	private static void shouldRaiseAnIssueThatKeepsAShortRecordIdAsWritten()
	{
		String serviceName = OrderNumberOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();
		String shortRecordId = String.valueOf(UTIL_Random.randomId(Foobar__c.SObjectType)).left(SEL_ApiCall.SHORT_RECORD_ID_LENGTH);

		Test.startTest();
		API_Dispatcher.execute(newCallWithTriggeringRecordValue(serviceName, shortRecordId));
		Test.stopTest();

		SEL_ApiCall.assertServiceFailed(serviceName);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(shortRecordId.equals(issues[0].TriggeringRecordId__c), 'Expected the issue to keep the 15 characters as written, got '
				+ issues[0].TriggeringRecordId__c);
	}

	/**
	 * @description The framework saves the issue of a failed call in system mode. That save is the framework's own, so
	 * it writes no bypass entry while logging is on. The dispatcher saves the log entries of its calls when it ends, so
	 * the test reads the saved entries.
	 *
	 * @see API_Base.logApiIssues
	 */
	@IsTest
	private static void shouldWriteNoBypassEntryWhenAnIssueIsLogged()
	{
		String serviceName = BadRequestOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId(), UTIL_Random.randomName(), UTIL_Random.randomName()));
		Test.stopTest();

		Integer issueCount = countIssuesFor(serviceName);
		Assert.areEqual(1, issueCount, 'Expected one issue, got ' + issueCount);
		Integer bypassEntries = UTIL_BypassAudit_TEST.countSavedBypassEntries(UTIL_BypassAudit.SURFACE_DML, SYSTEM_MODE_TARGET_PREFIX + String.valueOf(ApiIssue__c.SObjectType));
		Assert.areEqual(0, bypassEntries, 'Expected no bypass entry for the framework\'s own save of the issue, got ' + bypassEntries);
	}

	/**
	 * @description Tests that the issue of a failed call carries `Masked` when the call's request parameters were masked
	 * in memory before the call was saved. The parameters are longer than their field and hold a card number, so the
	 * handler masks them itself and sets the call's Reusable Data Protection field. The issue is built from that call in
	 * memory: the issue the call's failure writes says `Masked`, and so does an issue built again from the same call.
	 *
	 * @see API_Outbound.buildOutboundFailureRecord
	 */
	@IsTest
	private static void shouldCarryMaskedToTheIssueOfACallMaskedInMemory()
	{
		String serviceName = BadRequestOutbound.class.getName();
		registerRetryingSetting(serviceName);
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();
		String parameterValue = VISA_TEST_CARD + ' ' + 'p'.repeat(LONGER_THAN_THE_PARAMETERS_FIELD);

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId(), CARD_PARAMETER_NAME, parameterValue));
		Test.stopTest();

		ApiIssue__c rebuiltIssue = API_Outbound.buildOutboundFailureRecord(handler.apiCall, UTIL_Random.randomName());
		Assert.isFalse(rebuiltIssue.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the issue to copy the masked parameters');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, rebuiltIssue.ReusableDataProtection__c,
				'Expected an issue built from the call in memory to read Masked, got ' + rebuiltIssue.ReusableDataProtection__c);
		List<ApiIssue__c> storedIssues = new SEL_ApiIssue().query
				.addField(ApiIssue__c.ReusableDataProtection__c)
				.condition(ApiIssue__c.ServiceName__c).equals(serviceName)
				.toList();
		Assert.areEqual(1, storedIssues.size(), 'Expected one issue, got ' + storedIssues.size());
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedIssues[0].ReusableDataProtection__c, 'Expected the stored issue to read Masked, got '
				+ storedIssues[0].ReusableDataProtection__c);
	}

	/**
	 * @description A queued call whose saved parameters hold a hidden card number is not sent. The save masks the number
	 * and marks the call `Masked`. The shipped flow Invoke Outbound Api Call then hands the saved record to the
	 * asynchronous action, and the job runs the call.
	 *
	 * The call ends Aborted with no retry time and the same retry count, and its error says why it was not sent. Its
	 * stored parameters, its Reusable Data Protection field and its blank Idempotency-Key stay as they were, so no key is
	 * made from the masked parameters. The service logs issues, so one issue says the same and reads `Masked`. Keeping is
	 * switched off, so the value is only masked.
	 */
	@IsTest
	private static void shouldNotSendAQueuedCallWhoseSavedParametersHoldAHiddenValue()
	{
		String serviceName = API_PostExample.class.getName();
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		TST_Factory.newDisabledFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		ApiCall__c beforeTheRun = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_QUEUED, API_PostExample.PARAMETER_NAME, VISA_TEST_CARD).Id);
		Test.stopTest();

		assertSavedWithAHiddenValue(beforeTheRun);
		Assert.isNull(beforeTheRun.IdempotencyKey__c, 'Expected the queued call to have no Idempotency-Key, got ' + beforeTheRun.IdempotencyKey__c);
		assertRefusedForAHiddenValue(beforeTheRun);
	}

	/**
	 * @description A call at Retry whose saved parameters hold a hidden card number is not sent either. The call is read
	 * back with every field, as the flow Retry Outbound Api Call holds it, and handed to the asynchronous action, as that
	 * flow does. It ends as a queued call does: Aborted, with the reason, and its stored values unchanged. Keeping is
	 * switched off, so the value is only masked.
	 */
	@IsTest
	private static void shouldNotSendARetriedCallWhoseSavedParametersHoldAHiddenValue()
	{
		String serviceName = API_PostExample.class.getName();
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		TST_Factory.newDisabledFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c beforeTheRun = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_RETRY, API_PostExample.PARAMETER_NAME, VISA_TEST_CARD).Id);
		assertSavedWithAHiddenValue(beforeTheRun);

		Test.startTest();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {beforeTheRun});
		Test.stopTest();

		assertRefusedForAHiddenValue(beforeTheRun);
	}

	/**
	 * @description A queued call whose card number a masking rule hides, with keeping switched on, is sent with its real
	 * value through the shipped flow.
	 *
	 * The save masks the number and keeps the real parameters encrypted, so the call says Encrypted. The shipped flow
	 * Invoke Outbound Api Call then hands the saved record to the asynchronous action, and the background job sends the
	 * call.
	 *
	 * The request the service received carries the card number. The stored call ends Completed and says Masked, its
	 * parameters show only the mask, and its encrypted field is empty.
	 */
	@IsTest
	private static void sendsAKeptQueuedCallThroughTheShippedFlow()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);

		Test.startTest();
		Id callId = TST_Builder.of(ApiCall__c.SObjectType).withOverrides(buildCallFields(KEPT_VALUE_SERVICE_NAME, SEL_ApiCall.STATUS_QUEUED,
				new Map<String, String> {SECRET_PARAMETER_NAME => VISA_TEST_CARD})).build().Id;
		ApiCall__c beforeTheRun = readStoredHiddenValueFields(callId);
		Test.stopTest();

		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, beforeTheRun.ReusableDataProtection__c, 'Expected the saved call to say Encrypted');
		Assert.isFalse(beforeTheRun.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the saved parameters to hold the mask');
		assertSentFromTheKeptValueAndEnded(callId);
	}

	/**
	 * @description A call at Retry whose card number a masking rule hides, with keeping switched on, is sent with its
	 * real value.
	 *
	 * The call is read back with every field, as the flow Retry Outbound Api Call holds it, and handed to the
	 * asynchronous action, as that flow does. The action saves the call at Retrying, and the background job sends it.
	 *
	 * Before the job runs, the stored call is at Retrying, still says Encrypted, and its encrypted text has not changed.
	 * The request the service received carries the card number. The stored call ends Completed and says Masked, its
	 * parameters show only the mask, and its encrypted field is empty.
	 */
	@IsTest
	private static void sendsAKeptRetryCallAsTheRetryFlowHandsItOver()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String encryptedTextBeforeTheAction = keptCall.HiddenRequestParameters__c;

		Test.startTest();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {keptCall});
		assertRetryingAndStillKept(keptCall.Id, encryptedTextBeforeTheAction);
		Test.stopTest();

		assertSentFromTheKeptValueAndEnded(keptCall.Id);
	}

	/**
	 * @description A call at Retry whose card number a masking rule hides, with keeping switched on, is sent with its
	 * real value even when it is handed over without the two fields of its kept value.
	 *
	 * The call is read back through the API call selector, which leaves out the Reusable Data Protection field and the
	 * encrypted field, and handed to the asynchronous action. The action reads both fields from the stored row before it
	 * saves the call at Retrying, and the background job sends it.
	 *
	 * The request the service received carries the card number. The stored call ends Completed and says Masked, its
	 * parameters show only the mask, and its encrypted field is empty.
	 */
	@IsTest
	private static void sendsAKeptRetryCallHandedOverWithoutItsKeptValueFields()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		ApiCall__c callWithoutKeptValueFields = (ApiCall__c)new SEL_ApiCall().findById(keptCall.Id);
		Set<String> loadedFields = callWithoutKeptValueFields.getPopulatedFieldsAsMap().keySet();
		Assert.isFalse(loadedFields.contains(UTIL_SObjectDescribe.getCachedFieldName(ApiCall__c.ReusableDataProtection__c)),
				'Expected the selector to leave out the Reusable Data Protection field');
		Assert.isFalse(loadedFields.contains(UTIL_SObjectDescribe.getCachedFieldName(ApiCall__c.HiddenRequestParameters__c)),
				'Expected the selector to leave out the encrypted field');

		Test.startTest();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {callWithoutKeptValueFields});
		Test.stopTest();

		assertSentFromTheKeptValueAndEnded(keptCall.Id);
	}

	/**
	 * @description The check for a hidden value comes before the handler's own validation. A handler that overrides
	 * performValidation() to accept every call still does not send a call whose saved parameters hold a hidden value.
	 */
	@IsTest
	private static void shouldNotSendAHiddenValueWhenAHandlerOverridesValidation()
	{
		String serviceName = ValidationSkippingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c beforeTheRun = readEveryField(insertMaskedCall(serviceName).Id);

		Test.startTest();
		API_Dispatcher.execute(beforeTheRun);
		Test.stopTest();

		assertRefusedForAHiddenValue(beforeTheRun);
	}

	/**
	 * @description A saved call handed straight to the dispatcher is refused for a hidden value as the other entries refuse
	 * it: no request, Aborted, no retry time, the same retry count and the reason as its first error line.
	 *
	 * Its issue is built from the call the framework loaded, and it reads `Masked` too. The issue's parameters are the masked
	 * parameters of the call, and its first error line says why the call was not sent.
	 */
	@IsTest
	private static void shouldCarryMaskedFromARefusedCallToItsIssue()
	{
		String serviceName = API_PostExample.class.getName();
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c beforeTheRun = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_FAILED, API_PostExample.PARAMETER_NAME, VISA_TEST_CARD).Id);
		assertSavedWithAHiddenValue(beforeTheRun);

		Test.startTest();
		API_Dispatcher.execute(beforeTheRun);
		Test.stopTest();

		assertRefusedForAHiddenValue(beforeTheRun);
		ApiIssue__c issue = readTheOneIssue(serviceName);
		Assert.areEqual(beforeTheRun.RequestParameters__c, issue.RequestParameters__c, 'Expected the issue to hold the masked parameters of the call');
	}

	/**
	 * @description What worked before still works: a call whose stored response held a hidden value, and whose
	 * parameters are clean, is retried and sent. A value hidden in the logged response does not mark the call.
	 */
	@IsTest
	private static void shouldStillRetryACallWhoseResponseAloneHeldAHiddenValue()
	{
		String serviceName = API_PostExample.class.getName();
		registerShippedRuleOn(ApiCall__c.Response__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		Map<SObjectField, Object> fields = buildPostExampleCallFields(SEL_ApiCall.STATUS_RETRY, API_PostExample.PARAMETER_NAME, UTIL_Random.randomName());
		fields.put(ApiCall__c.Response__c, VISA_TEST_CARD);
		ApiCall__c storedCall = readEveryField(TST_Builder.of(ApiCall__c.SObjectType).withOverrides(fields).build().Id);
		Assert.isFalse(storedCall.Response__c.contains(VISA_TEST_CARD), 'Expected the stored response to be masked');
		Assert.isNull(storedCall.ReusableDataProtection__c, 'Expected the call not to be marked, got ' + storedCall.ReusableDataProtection__c);

		Test.startTest();
		API_Dispatcher.execute(storedCall);
		Test.stopTest();

		Assert.areEqual(1, API_MockFactory.getInvocationCount(serviceName), 'Expected the call to be sent once');
		SEL_ApiCall.assertServiceCompleted(serviceName);
	}

	/**
	 * @description A clean queued call goes through the shipped flow as before. Its parameter holds a 16-digit number that
	 * fails the card check, so the card rule hides nothing, the call is not marked, and it is sent and ends Completed.
	 */
	@IsTest
	private static void shouldSendACleanQueuedCallThroughTheShippedFlow()
	{
		String serviceName = API_PostExample.class.getName();
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		ApiCall__c beforeTheRun = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_QUEUED, API_PostExample.PARAMETER_NAME, FAILING_CHECK_TEST_CARD).Id);
		Test.stopTest();

		Assert.isTrue(beforeTheRun.RequestParameters__c.contains(FAILING_CHECK_TEST_CARD), 'Expected the number to be stored as it is');
		Assert.isNull(beforeTheRun.ReusableDataProtection__c, 'Expected the call not to be marked, got ' + beforeTheRun.ReusableDataProtection__c);
		Assert.areEqual(1, API_MockFactory.getInvocationCount(serviceName), 'Expected the call to be sent once');
		SEL_ApiCall.assertServiceCompleted(serviceName);
	}

	/**
	 * @description A clean call at Retry, read back with every field and handed to the asynchronous action as the flow
	 * Retry Outbound Api Call hands it, is sent and ends Completed. The call carries its Reusable Data Protection field, so
	 * reading that field again costs no query: the same action given a clean call read without the field costs exactly one
	 * query more. A first action runs before both, so the settings each action reads are already cached.
	 */
	@IsTest
	private static void shouldSendACleanRetryCallAsTheRetryFlowHandsItOver()
	{
		String serviceName = API_PostExample.class.getName();
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		ApiCall__c firstCall = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_RETRY, API_PostExample.PARAMETER_NAME, UTIL_Random.randomName()).Id);
		ApiCall__c callWithTheField = readEveryField(insertPostExampleCall(SEL_ApiCall.STATUS_RETRY, API_PostExample.PARAMETER_NAME, UTIL_Random.randomName()).Id);
		Id callWithoutTheFieldId = insertPostExampleCall(SEL_ApiCall.STATUS_RETRY, API_PostExample.PARAMETER_NAME, UTIL_Random.randomName()).Id;
		ApiCall__c callWithoutTheField = (ApiCall__c)new SEL_ApiCall().findById(callWithoutTheFieldId);

		Test.startTest();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {firstCall});
		Integer queriesBefore = UTIL_Limits.soqlQueries().used();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {callWithTheField});
		Integer queriesWithTheField = UTIL_Limits.soqlQueries().used() - queriesBefore;
		queriesBefore = UTIL_Limits.soqlQueries().used();
		FLOW_CallApiAsync.invokeApiCallAsynchronously(new List<ApiCall__c> {callWithoutTheField});
		Integer queriesWithoutTheField = UTIL_Limits.soqlQueries().used() - queriesBefore;
		Test.stopTest();

		Assert.areEqual(queriesWithTheField + 1, queriesWithoutTheField, 'Expected only the call read without the field to cost one query more, got '
				+ queriesWithTheField + ' and ' + queriesWithoutTheField);
		Assert.areEqual(CALLS_HANDED_TO_THE_ACTION, API_MockFactory.getInvocationCount(serviceName), 'Expected each call to be sent once');
		Assert.areEqual(CALLS_HANDED_TO_THE_ACTION, SEL_ApiCall.assertServiceCompleted(serviceName).size(), 'Expected every call to end Completed');
	}

	/**
	 * @description What worked before still works: code saves a call whose parameter named password holds a value, and
	 * then sends the call from the same record in memory. The save masks the stored row and marks it `Masked`, but the
	 * record in memory still holds the real value and a blank field. The framework goes by the record it is handed, so the
	 * call is sent with the real value. Keeping is switched off, so the value is only masked.
	 */
	@IsTest
	private static void shouldSendTheRealValueFromTheCopyInMemoryAfterTheSaveMaskedIt()
	{
		String serviceName = SecretSendingOutbound.class.getName();
		registerRetryingSetting(serviceName);
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_SECRET_KEYS);
		TST_Factory.newDisabledFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		String secretValue = UTIL_Random.randomName();
		ApiCall__c callInMemory = (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType)
				.withOverrides(buildCallFields(serviceName, SEL_ApiCall.STATUS_BATCHED, new Map<String, String> {SECRET_PARAMETER_NAME => secretValue}))
				.build();
		ApiCall__c storedCall = readEveryField(callInMemory.Id);
		Assert.isFalse(storedCall.RequestParameters__c.contains(secretValue), 'Expected the stored parameters to be masked');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedCall.ReusableDataProtection__c, 'Expected the stored row to read Masked');
		Assert.isTrue(callInMemory.RequestParameters__c.contains(secretValue), 'Expected the record in memory to hold the real value');
		Assert.isNull(callInMemory.ReusableDataProtection__c, 'Expected the record in memory to have a blank field');

		Test.startTest();
		API_Dispatcher.execute(callInMemory);
		Test.stopTest();

		Assert.areEqual(1, API_MockFactory.getInvocationCount(serviceName), 'Expected the call to be sent once');
		Assert.isTrue(API_MockFactory.lastRequestContains(serviceName, secretValue), 'Expected the request sent to carry the real value');
	}

	/**
	 * @description The save of a call changes the stored row, never the call the handler holds in memory. A kept call
	 * (one whose real parameters were kept encrypted on the record) is sent and ends Completed. The save of a call at its
	 * end empties its encrypted field and makes it say Masked on the stored row. The handler's call in memory still says
	 * Encrypted and still holds the encrypted text it was given.
	 */
	@IsTest
	private static void theHandlersCallIsNotChangedByItsOwnSave()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String encryptedTextBeforeTheRun = keptCall.HiddenRequestParameters__c;

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(keptCall);
		Test.stopTest();

		ApiCall__c storedCall = readStoredHiddenValueFields(keptCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, storedCall.Status__c, 'Expected the call to end Completed, got ' + storedCall.Status__c);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedCall.ReusableDataProtection__c, 'Expected the stored row to say Masked');
		Assert.isNull(storedCall.HiddenRequestParameters__c, 'Expected the encrypted field of the stored row to be empty');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, handler.apiCall.ReusableDataProtection__c,
				'Expected the call in memory to still say Encrypted');
		Assert.areEqual(encryptedTextBeforeTheRun, handler.apiCall.HiddenRequestParameters__c, 'Expected the call in memory to keep its encrypted text');
	}

	/**
	 * @description A kept call is sent with its real value: the request body holds the card number. The stored call
	 * still shows the mask, never the card number.
	 */
	@IsTest
	private static void sendsTheRealValueOfAKeptCall()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		Assert.isTrue(API_MockFactory.lastRequestContains(KEPT_VALUE_SERVICE_NAME, VISA_TEST_CARD), 'Expected the request sent to carry the real card number');
		ApiCall__c storedCall = readStoredHiddenValueFields(keptCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, storedCall.Status__c, 'Expected the call to end Completed, got ' + storedCall.Status__c);
		Assert.isFalse(storedCall.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the stored parameters to show the mask');
	}

	/**
	 * @description After a kept call is sent, the handler writes the stored mask back, not the parameters it sent. The
	 * external system asks to be called later, so the call stays at Retry: it still says Encrypted, and its parameters
	 * and its encrypted text are the ones it was saved with, so the save did not keep the value again.
	 */
	@IsTest
	private static void writesTheMaskBackAfterAKeptSend()
	{
		registerTheKeptValueService(API_Base.HTTP_SERVICE_UNAVAILABLE);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String maskBeforeTheRun = keptCall.RequestParameters__c;
		String encryptedTextBeforeTheRun = keptCall.HiddenRequestParameters__c;

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		ApiCall__c storedCall = readStoredHiddenValueFields(keptCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_RETRY, storedCall.Status__c, 'Expected the call to wait for its next retry, got ' + storedCall.Status__c);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, storedCall.ReusableDataProtection__c, 'Expected the call to still say Encrypted');
		Assert.areEqual(maskBeforeTheRun, storedCall.RequestParameters__c, 'Expected the stored mask to be written back');
		Assert.areEqual(encryptedTextBeforeTheRun, storedCall.HiddenRequestParameters__c, 'Expected the encrypted text to stay as it was saved');
	}

	/**
	 * @description The file Kern makes for the request parameters of a kept call holds the mask, never the parameters it
	 * sent. The test asks for a file for every payload. The call stays at Retry and still says Encrypted: making the file
	 * did not mark it Masked.
	 */
	@IsTest
	private static void putsTheMaskInTheLongPayloadFile()
	{
		registerTheKeptValueService(API_Base.HTTP_SERVICE_UNAVAILABLE);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String maskBeforeTheRun = keptCall.RequestParameters__c;
		API_Base.simulateStoreToFile = true;

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		String fileText;
		for(ContentVersion version : new SEL_ContentVersion().findByFirstPublishLocationId(keptCall.Id))
		{
			fileText = version.Title.startsWith(REQUEST_PARAMETERS_FILE_TITLE) ? version.VersionData.toString() : fileText;
		}
		Assert.areEqual(maskBeforeTheRun, fileText, 'Expected the request parameters file to hold the mask');
		ApiCall__c storedCall = readStoredHiddenValueFields(keptCall.Id);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, storedCall.ReusableDataProtection__c, 'Expected the call to still say Encrypted');
	}

	/**
	 * @description The issue of a kept call that failed gets the three fields the call started with: the mask, Encrypted
	 * and the encrypted text. The call ends Failed, so its own save empties its encrypted field and makes it say Masked;
	 * the issue keeps its own encrypted text.
	 */
	@IsTest
	private static void givesTheIssueTheFieldsTheCallStartedWith()
	{
		registerTheKeptValueService(API_Base.HTTP_BAD_REQUEST);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String maskBeforeTheRun = keptCall.RequestParameters__c;
		String encryptedTextBeforeTheRun = keptCall.HiddenRequestParameters__c;

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		ApiCall__c storedCall = readStoredHiddenValueFields(keptCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_FAILED, storedCall.Status__c, 'Expected the call to end Failed, got ' + storedCall.Status__c);
		Assert.isNull(storedCall.HiddenRequestParameters__c, 'Expected the encrypted field of the failed call to be emptied');
		ApiIssue__c issue = readTheOneIssueWithHiddenValueFields(KEPT_VALUE_SERVICE_NAME);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, issue.ReusableDataProtection__c, 'Expected the issue to say Encrypted');
		Assert.areEqual(maskBeforeTheRun, issue.RequestParameters__c, 'Expected the issue to hold the mask');
		Assert.areEqual(encryptedTextBeforeTheRun, issue.HiddenRequestParameters__c, 'Expected the issue to hold the encrypted text the call started with');
	}

	/**
	 * @description The issue of a call sent from memory that failed is built from the call: it gets the parameters the
	 * handler serialised and a blank Reusable Data Protection field, and its own save hides the card number and keeps
	 * the real parameters encrypted on the issue, with their keyed fingerprint.
	 */
	@IsTest
	private static void keepsTheIssueOfAFirstSendFromMemory()
	{
		registerTheKeptValueService(API_Base.HTTP_BAD_REQUEST);
		String realParameters = buildKeptValueParameters(VISA_TEST_CARD);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(KEPT_VALUE_SERVICE_NAME, UserInfo.getUserId(), new Map<String, String> {SECRET_PARAMETER_NAME => VISA_TEST_CARD}));
		Test.stopTest();

		ApiIssue__c issue = readTheOneIssueWithHiddenValueFields(KEPT_VALUE_SERVICE_NAME);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, issue.ReusableDataProtection__c, 'Expected the issue to say Encrypted');
		Assert.isFalse(issue.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the issue to hold the mask');
		SVC_EncryptedValue.OpeningResult opened = SVC_EncryptedValue.openKeptValue(issue.HiddenRequestParameters__c, issue, ApiIssue__c.RequestParameters__c,
				SVC_EncryptedValue.readKey());
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, opened.outcome, 'Expected the kept value of the issue to open');
		Assert.areEqual(realParameters, opened.keptValue.realText, 'Expected the issue to keep the parameters the handler serialised');
		Assert.areEqual(SVC_EncryptedValue.buildRequestFingerprint(realParameters), issue.RequestParametersHash__c, 'Expected the keyed fingerprint');
	}

	/**
	 * @description The issue of a kept call that failed gets the keyed fingerprint of the parameters the handler sent
	 * (the text it serialised, before the mask was written back), never the plain hash of the mask.
	 */
	@IsTest
	private static void givesTheIssueOfAKeptCallTheKeyedFingerprint()
	{
		registerTheKeptValueService(API_Base.HTTP_BAD_REQUEST);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String expectedFingerprint = SVC_EncryptedValue.buildRequestFingerprint(buildKeptValueParameters(VISA_TEST_CARD));

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		Assert.isNotNull(expectedFingerprint, 'Expected the org to have a key, so a keyed fingerprint can be made');
		ApiIssue__c issue = readTheOneIssueWithHiddenValueFields(KEPT_VALUE_SERVICE_NAME);
		Assert.areEqual(expectedFingerprint, issue.RequestParametersHash__c, 'Expected the keyed fingerprint of the parameters sent');
	}

	/**
	 * @description An issue that says Encrypted gets no fingerprint when the handler did not read the real text. Here
	 * two kept calls fail without it: one whose period ended, so it is refused at the read, and one whose handler throws
	 * before it reads its call. Both issues say Encrypted and have a blank fingerprint, never the plain hash of the mask.
	 */
	@IsTest
	private static void leavesTheFingerprintBlankWithoutTheRealText()
	{
		String throwingServiceName = ThrowsBeforeReadingOutbound.class.getName();
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c expiredCall = insertKeptCall(VISA_TEST_CARD);
		makeThePeriodEnd(expiredCall, buildKeptValueParameters(VISA_TEST_CARD));
		ApiCall__c unreadCall = insertKeptCall(throwingServiceName, UserInfo.getUserId(), VISA_TEST_CARD);

		Test.startTest();
		API_Dispatcher.execute(new List<ApiCall__c> {expiredCall, unreadCall});
		Test.stopTest();

		for(String serviceName : new List<String> {KEPT_VALUE_SERVICE_NAME, throwingServiceName})
		{
			ApiIssue__c issue = readTheOneIssueWithHiddenValueFields(serviceName);
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, issue.ReusableDataProtection__c, 'Expected the issue of ' + serviceName
					+ ' to say Encrypted');
			Assert.isNull(issue.RequestParametersHash__c, 'Expected no fingerprint on the issue of ' + serviceName + ', got ' + issue.RequestParametersHash__c);
		}
	}

	/**
	 * @description An issue that only says Masked keeps the fingerprint it had before: the plain hash of the parameters
	 * it holds. The call was refused, because a rule hid a value that was not kept.
	 */
	@IsTest
	private static void keepsThePlainFingerprintForAMaskedIssue()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c maskedCall = readEveryField(insertMaskedCall(KEPT_VALUE_SERVICE_NAME).Id);

		Test.startTest();
		API_Dispatcher.execute(maskedCall);
		Test.stopTest();

		ApiIssue__c issue = readTheOneIssueWithHiddenValueFields(KEPT_VALUE_SERVICE_NAME);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, issue.ReusableDataProtection__c, 'Expected the issue to say Masked');
		Assert.areEqual(API_Outbound.buildRequestParametersHash(maskedCall.RequestParameters__c), issue.RequestParametersHash__c, 'Expected the plain fingerprint');
	}

	/**
	 * @description A kept call that succeeds closes the open issues of the same request whichever fingerprint they hold:
	 * the plain one or the keyed one, both made from the parameters it sent. The call's Triggering Record ID is a record
	 * Id, so the issues are found by that Id.
	 */
	@IsTest
	private static void closesTheIssuesOfTheSameRequestByEitherFingerprint()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		String realParameters = buildKeptValueParameters(VISA_TEST_CARD);
		List<ApiIssue__c> issues = insertOpenIssues(UserInfo.getUserId(), new List<Object>
		{
				API_Outbound.buildRequestParametersHash(realParameters), SVC_EncryptedValue.buildRequestFingerprint(realParameters)
		});

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		assertOnlyTheseIssuesStayOpen(issues, new Set<Integer>());
	}

	/**
	 * @description A kept call whose Triggering Record ID is a record Id in its short form of 15 characters closes the
	 * open issues of the same request by either fingerprint, both those that hold the 18-character form of the Id and
	 * those that hold the same 15 characters.
	 */
	@IsTest
	private static void closesTheIssuesOfTheSameRequestByEitherFingerprintForAShortRecordId()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		String fullRecordId = UserInfo.getUserId();
		String shortRecordId = fullRecordId.left(SEL_ApiCall.SHORT_RECORD_ID_LENGTH);
		ApiCall__c keptCall = insertKeptCall(KEPT_VALUE_SERVICE_NAME, shortRecordId, VISA_TEST_CARD);
		String realParameters = buildKeptValueParameters(VISA_TEST_CARD);
		String plainFingerprint = API_Outbound.buildRequestParametersHash(realParameters);
		String keyedFingerprint = SVC_EncryptedValue.buildRequestFingerprint(realParameters);
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		issues.addAll(insertOpenIssues(shortRecordId, new List<Object> {plainFingerprint, keyedFingerprint}));
		issues.addAll(insertOpenIssues(fullRecordId, new List<Object> {keyedFingerprint}));

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		assertOnlyTheseIssuesStayOpen(issues, new Set<Integer>());
	}

	/**
	 * @description Two payments of one record, with two different cards, have two different keyed fingerprints. The
	 * kept call of the first card succeeds and closes its own issue; the issue of the second card stays open, unsent.
	 */
	@IsTest
	private static void leavesTheIssueOfAnotherHiddenValueOpen()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		List<ApiIssue__c> issues = insertOpenIssues(UserInfo.getUserId(), new List<Object>
		{
				SVC_EncryptedValue.buildRequestFingerprint(buildKeptValueParameters(VISA_TEST_CARD)),
				SVC_EncryptedValue.buildRequestFingerprint(buildKeptValueParameters(OTHER_VISA_TEST_CARD))
		});

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		assertOnlyTheseIssuesStayOpen(issues, new Set<Integer> {1});
	}

	/**
	 * @description In an org with no key, a call that succeeds looks up only the plain fingerprint of its parameters. A
	 * keyed fingerprint it cannot make is left out, never looked up as blank: the issue of the same record with no
	 * fingerprint stays open. Nothing in the test hides a value, so no key is made.
	 */
	@IsTest
	private static void looksUpOnlyThePlainFingerprintWithoutAKey()
	{
		registerTheResolvingServiceWithoutRules();
		String parameterValue = UTIL_Random.randomName();
		List<ApiIssue__c> issues = insertOpenIssues(UserInfo.getUserId(), new List<Object>
		{
				API_Outbound.buildRequestParametersHash(buildKeptValueParameters(parameterValue)), null
		});

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(KEPT_VALUE_SERVICE_NAME, UserInfo.getUserId(), new Map<String, String> {SECRET_PARAMETER_NAME => parameterValue}));
		Test.stopTest();

		Assert.isNull(SVC_EncryptedValue.readKey(), 'Expected the org to have no key');
		SEL_ApiCall.assertServiceCompleted(KEPT_VALUE_SERVICE_NAME);
		assertOnlyTheseIssuesStayOpen(issues, new Set<Integer> {1});
	}

	/**
	 * @description A call with no parameters that succeeds closes the open issue of the same record and service that
	 * has no fingerprint, as before.
	 */
	@IsTest
	private static void closesAnIssueWithNoFingerprintOnASuccessWithNoParameters()
	{
		registerTheResolvingServiceWithoutRules();
		List<ApiIssue__c> issues = insertOpenIssues(UserInfo.getUserId(), new List<Object> {null});

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(KEPT_VALUE_SERVICE_NAME, UserInfo.getUserId()));
		Test.stopTest();

		assertOnlyTheseIssuesStayOpen(issues, new Set<Integer>());
	}

	/**
	 * @description A list of kept calls (calls whose card number a masking rule hid, with the real parameters kept
	 * encrypted on the call) is sent in one run of the dispatcher. Each call is sent from its real value and ends
	 * Completed. The save at the end of each call empties its encrypted field and makes it say Masked, and its stored
	 * parameters still show the mask.
	 *
	 * The list is the largest that fits in one transaction (see KEPT_CALLS_IN_ONE_RUN), not the 100 calls one background
	 * job may send. This test runs with Resolve Issues off. The save of this test makes the org's encryption key. In the
	 * transaction that made the key, the key is read from the database each time it is needed, so each call that also
	 * closes issues costs three queries. This many such calls would pass the limit of 100 queries. The life of one
	 * request proves that a success closes issues.
	 */
	@IsTest
	private static void sendsAListOfKeptCallsFromTheirRealValues()
	{
		registerTheKeptValueService(API_Base.HTTP_OK, new Map<SObjectField, Object> {ApiSetting__mdt.ResolveIssues__c => false});
		Map<SObjectField, Object> fields = buildCallFields(KEPT_VALUE_SERVICE_NAME, SEL_ApiCall.STATUS_RETRY,
				new Map<String, String> {SECRET_PARAMETER_NAME => VISA_TEST_CARD});
		Set<Id> callIds = UTIL_SObject.extractIds(TST_Builder.of(ApiCall__c.SObjectType).withCount(KEPT_CALLS_IN_ONE_RUN).withOverrides(fields).buildList());
		List<ApiCall__c> keptCalls = readEveryField(callIds);

		Test.startTest();
		API_Dispatcher.execute(keptCalls);
		Test.stopTest();

		Assert.areEqual(KEPT_CALLS_IN_ONE_RUN, API_MockFactory.getInvocationCount(KEPT_VALUE_SERVICE_NAME), 'Expected every kept call to be sent once');
		Assert.isTrue(API_MockFactory.lastRequestContains(KEPT_VALUE_SERVICE_NAME, VISA_TEST_CARD), 'Expected the request sent to carry the real card number');
		List<ApiCall__c> storedCalls = readStoredHiddenValueFields(callIds);
		Assert.areEqual(KEPT_CALLS_IN_ONE_RUN, storedCalls.size(), 'Expected every call to be found');
		for(ApiCall__c storedCall : storedCalls)
		{
			Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, storedCall.Status__c, 'Expected every call to end Completed, got ' + storedCall.Status__c);
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedCall.ReusableDataProtection__c, 'Expected every call to say Masked at its end');
			Assert.isNull(storedCall.HiddenRequestParameters__c, 'Expected the encrypted field of every call to be emptied at its end');
			Assert.isFalse(storedCall.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the stored parameters of every call to show the mask');
		}
	}

	/**
	 * @description The life of one payment whose card number a masking rule hides, from its first send to its success.
	 *
	 * 1. The first send fails. Its issue keeps the real parameters encrypted, with a fingerprint made with the org's key
	 *    from the parameters as the issue's save received them.
	 * 2. Retry Selected of that issue fails, twice. Each new call is sent from the kept value. Each logs an issue whose
	 *    fingerprint the handler makes with the org's key from the parameters it sent. Those are the same parameters, so
	 *    all three issues of the payment have the same fingerprint.
	 * 3. The same payment is sent again from its source and succeeds. It closes every open issue of the payment, and the
	 *    save that closes an issue empties its encrypted field and makes it say Masked.
	 *
	 * A second payment of the same record with another card fails at its first send too. Its issue has another
	 * fingerprint, so it stays open with its kept value.
	 *
	 * The platform refuses a callout after the test has saved a record in the same part of the test. So the first sends
	 * run inside the test's limits block, the two Retry Selected runs in the background jobs that run when the block
	 * ends, and the send that succeeds after the block.
	 *
	 * The block runs as a user with the API Issue Resolver permission set, because Retry Selected and its background
	 * jobs need it. The payments are for a record no other call of the test names, because a background job of Retry
	 * Selected skips a request while another call for its record is still in progress.
	 */
	@IsTest
	private static void closesEveryIssueOfOneRequestAtTheEndOfItsLife()
	{
		registerTheKeptValueService(API_Base.HTTP_BAD_REQUEST, new Map<SObjectField, Object> {ApiSetting__mdt.RetryIssues__c => true});
		User resolver = new SEL_User().findByCompanyName(API_ISSUE_RESOLVER_USER_COMPANY);
		Id paymentRecordId = UTIL_Random.randomId(Foobar__c.SObjectType);

		String firstCardFingerprint;
		String otherCardFingerprint;

		System.runAs(resolver)
		{
			Test.startTest();
			API_Dispatcher.execute(new List<ApiCall__c> {newKeptValueCall(paymentRecordId, VISA_TEST_CARD), newKeptValueCall(paymentRecordId, OTHER_VISA_TEST_CARD)});
			firstCardFingerprint = SVC_EncryptedValue.buildRequestFingerprint(buildKeptValueParameters(VISA_TEST_CARD));
			otherCardFingerprint = SVC_EncryptedValue.buildRequestFingerprint(buildKeptValueParameters(OTHER_VISA_TEST_CARD));
			Assert.areNotEqual(firstCardFingerprint, otherCardFingerprint, 'Expected the two cards to give two fingerprints');
			ApiIssue__c firstIssue = findTheOneIssueWithFingerprint(firstCardFingerprint);
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, firstIssue.ReusableDataProtection__c, 'Expected the first issue to say Encrypted');
			for(Integer run = 1; run <= RETRY_SELECTED_RUNS; run++)
			{
				Integer queuedCount = CTRL_RetryApiIssue.scheduleBulkRetryOfIssues(new Set<Id> {firstIssue.Id}).queuedCount;
				Assert.areEqual(1, queuedCount, 'Expected Retry Selected run ' + run + ' to queue the first issue, got ' + queuedCount);
			}
			Test.stopTest();
		}

		List<ApiIssue__c> firstCardIssues = findIssuesWithFingerprint(firstCardFingerprint);
		Assert.areEqual(ISSUES_OF_THE_FIRST_CARD, firstCardIssues.size(), 'Expected each failed send of the first card to log an issue with the same fingerprint');
		for(ApiIssue__c issue : firstCardIssues)
		{
			Assert.areEqual(SEL_ApiIssue.STATUS_OPEN, issue.Status__c, 'Expected every issue of the first card to be open before the success');
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, issue.ReusableDataProtection__c, 'Expected every issue of the first card to say Encrypted');
		}
		API_MockFactory.forService(KEPT_VALUE_SERVICE_NAME).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		API_Dispatcher.execute(newKeptValueCall(paymentRecordId, VISA_TEST_CARD));

		Assert.areEqual(SENDS_IN_THE_LIFE_OF_ONE_REQUEST, API_MockFactory.getInvocationCount(KEPT_VALUE_SERVICE_NAME), 'Expected every send to reach the service');
		Assert.isTrue(API_MockFactory.lastRequestContains(KEPT_VALUE_SERVICE_NAME, VISA_TEST_CARD), 'Expected the last request sent to carry the real card number');
		List<ApiIssue__c> closedIssues = findIssuesWithFingerprint(firstCardFingerprint);
		Assert.areEqual(ISSUES_OF_THE_FIRST_CARD, closedIssues.size(), 'Expected the read to return every issue of the first card');
		for(ApiIssue__c issue : closedIssues)
		{
			Assert.areEqual(SEL_ApiIssue.STATUS_RESOLVED, issue.Status__c, 'Expected the success to close every issue of the first card');
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, issue.ReusableDataProtection__c, 'Expected every closed issue to say Masked');
			Assert.isNull(issue.HiddenRequestParameters__c, 'Expected the encrypted field of every closed issue to be emptied');
		}
		ApiIssue__c otherIssue = findTheOneIssueWithFingerprint(otherCardFingerprint);
		Assert.areEqual(SEL_ApiIssue.STATUS_OPEN, otherIssue.Status__c, 'Expected the issue of the other card to stay open');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, otherIssue.ReusableDataProtection__c, 'Expected the issue of the other card to say Encrypted');
		Assert.isNotNull(otherIssue.HiddenRequestParameters__c, 'Expected the issue of the other card to keep its encrypted parameters');
	}

	/**
	 * @description A kept call whose period has ended is not sent. It ends Aborted, and its error says the kept value
	 * can no longer be used (the label HiddenValue_NoLongerUsableReason), not that no real value is stored.
	 */
	@IsTest
	private static void abortsAKeptCallPastItsPeriodWithTheSecondMessage()
	{
		registerTheKeptValueService(API_Base.HTTP_OK);
		ApiCall__c keptCall = insertKeptCall(VISA_TEST_CARD);
		makeThePeriodEnd(keptCall, buildKeptValueParameters(VISA_TEST_CARD));

		Test.startTest();
		API_Dispatcher.execute(keptCall);
		Test.stopTest();

		Assert.areEqual(0, API_MockFactory.getInvocationCount(KEPT_VALUE_SERVICE_NAME), 'Expected no request to reach the service');
		ApiCall__c storedCall = readEveryField(keptCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_ABORTED, storedCall.Status__c, 'Expected the call to end Aborted, got ' + storedCall.Status__c);
		String expectedText = String.format(System.Label.OutboundCall_HiddenValueNotSent, new List<Object> {System.Label.HiddenValue_NoLongerUsableReason});
		Assert.areEqual(expectedText, storedCall.ErrorMessages__c.split(UTIL_String.LF)[0], 'Expected the first error line to give the second message');
	}

	/**
	 * @description With issue logging off, an outbound call that fails gets no issue, wherever it fails. A handler that
	 * throws before the send fails inside the dispatcher's error handling, where the issue record is the only place that
	 * checks the setting. A call the external system refuses with 400 fails in the handler's own save. The refused call is
	 * sent first, because the platform refuses a callout after the first call's records are saved.
	 */
	@IsTest
	private static void shouldWriteNoOutboundIssueWhenLogIssuesIsOff()
	{
		String throwingServiceName = PrepareThrowingOutbound.class.getName();
		String refusedServiceName = BadRequestOutbound.class.getName();
		registerRetryingSettingWithoutIssueLogging(throwingServiceName);
		registerRetryingSettingWithoutIssueLogging(refusedServiceName);
		API_MockFactory.forService(refusedServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_BAD_REQUEST).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(refusedServiceName, UserInfo.getUserId()));
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(throwingServiceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceFailed(throwingServiceName);
		SEL_ApiCall.assertServiceFailed(refusedServiceName);
		Integer throwingIssueCount = countIssuesFor(throwingServiceName);
		Assert.areEqual(0, throwingIssueCount, 'Expected no issue for the handler that threw, got ' + throwingIssueCount);
		Integer refusedIssueCount = countIssuesFor(refusedServiceName);
		Assert.areEqual(0, refusedIssueCount, 'Expected no issue for the refused call, got ' + refusedIssueCount);
	}

	/**
	 * @description A handler exception retries only when its exact type is opted in, and the budget still ends it: the
	 * first dispatch stays at Retry with one attempt spent, dispatching the same row again spends the second and the
	 * third, and the dispatch that finds the budget spent ends Failed with the count at the maximum, and no new retry is scheduled.
	 */
	@IsTest
	private static void shouldRetryAHandlerExceptionOnlyWhenItsTypeIsOptedIn()
	{
		String serviceName = PrepareThrowingOptedInOutbound.class.getName();
		registerRetryingSetting(serviceName);
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId());

		Test.startTest();
		for(Integer attempt = 1; attempt <= RETRY_BUDGET; attempt++)
		{
			API_Dispatcher.execute(apiCall);
			ApiCall__c retrying = SEL_ApiCall.assertServiceRetrying(serviceName)[0];
			Assert.areEqual(attempt, countRetriesOf(retrying), 'Expected dispatch ' + attempt + ' to leave ' + attempt + ' attempts spent, got ' + retrying.Retries__c);
		}
		API_Dispatcher.execute(apiCall);
		Test.stopTest();

		List<ApiCall__c> failed = SEL_ApiCall.assertServiceFailed(serviceName);
		Assert.areEqual(RETRY_BUDGET, countRetriesOf(failed[0]), 'Expected the retry count to stay at the budget and never start again, got ' + failed[0].Retries__c);
		Assert.isNull(failed[0].NextRetry__c, 'Expected no next retry time once the budget is spent, got ' + failed[0].NextRetry__c);
	}

	/**
	 * @description A CalloutException thrown by the handler's own code (an authorisation token fetch inside setHeaders())
	 * is a handler failure, not a callout that got no response: it fails at once on a GET, where a real transport failure
	 * would retry. The framework classifies by position, never by exception type.
	 */
	@IsTest
	private static void shouldTreatACalloutExceptionFromHandlerCodeAsAHandlerFailure()
	{
		String serviceName = TokenThrowingOutbound.class.getName();
		registerRetryingSetting(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time for a handler throw, whatever its type, got ' + failed.NextRetry__c);
	}

	/**
	 * @description UTIL_Exceptions.PermanentFailureException ends the call Failed with its own message, no next retry time
	 * and one issue from each place a handler can throw it: parseResponse() (onSuccess() skipped), prepareRequest() (the
	 * dispatcher's error path), onSuccess(), and createRetryStrategy() on a 500. Only the createRetryStrategy() row is a
	 * failure the framework would otherwise retry: there the throw is honoured as the refusal it means and is not logged
	 * as a failure of the decision. The other three would end Failed without the refusal too, so they prove the message
	 * and the issue, not the outranking; shouldLetTheRefusalOutrankTheOptIn proves the refusal wins over an opted-in
	 * type. The batch puts every call that makes a callout before the calls that fail through the dispatcher's error
	 * path, whose saved log rows would make the platform refuse a later callout in the same test transaction.
	 */
	@IsTest
	private static void shouldFailAtOnceWhenTheHandlerRefusesTheRetry()
	{
		LOG_Builder.ignoreTestMode = true;
		successCount = 0;
		String strategyServiceName = RefusingStrategyOutbound.class.getName();
		List<String> serviceNames = new List<String>
		{
				RefusingParseOutbound.class.getName(), strategyServiceName, RefusingOnSuccessOutbound.class.getName(), RefusingPrepareOutbound.class.getName()
		};
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : serviceNames)
		{
			registerRetryingSetting(serviceName);
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}
		API_MockFactory.forService(RefusingParseOutbound.class.getName()).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		API_MockFactory.forService(RefusingOnSuccessOutbound.class.getName()).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		API_MockFactory.registerErrorMock(strategyServiceName);

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		for(String serviceName : serviceNames)
		{
			ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
			Assert.isNull(failed.NextRetry__c, 'Expected no next retry time for ' + serviceName + ', got ' + failed.NextRetry__c);
			Integer issueCount = countIssuesFor(serviceName);
			Assert.areEqual(1, issueCount, 'Expected one issue for ' + serviceName + ', got ' + issueCount);
		}
		Assert.areEqual(0, successCount, 'Expected onSuccess() not to run after a refusal in parseResponse(), got ' + successCount + ' runs');
		LogEntry__c decisionFailureEntry = new SEL_LogEntry().findByMethod(strategyServiceName + '/retry');
		Assert.isNull(decisionFailureEntry, 'Expected the refusal from createRetryStrategy() not to be logged as a decision failure, got ' + decisionFailureEntry);
	}

	/**
	 * @description UTIL_Exceptions.RequestRefusedException thrown from parseResponse() after a success status ends the call
	 * Failed with no next retry time and one issue whose External System May Have Acted box is clear: a refusal in the
	 * body means the external system did not act. Thrown from onSuccess() the same exception leaves the box ticked, because
	 * by then the external system has acted; and the plain PermanentFailureException from parseResponse() leaves it ticked
	 * too. The three calls are sent in one batch, all answered 200; the onSuccess() refusal goes last, because its throw
	 * leaves work pending that would make the platform refuse a later callout in the same test transaction.
	 */
	@IsTest
	private static void shouldClearTheFlagOnlyWhenParseResponseRefusesTheRequest()
	{
		LOG_Builder.ignoreTestMode = true;
		String parseRefusal = RefusingRequestInParseOutbound.class.getName();
		String onSuccessRefusal = RefusingRequestInOnSuccessOutbound.class.getName();
		String plainRefusal = RefusingParseOutbound.class.getName();
		List<String> serviceNames = new List<String> {parseRefusal, plainRefusal, onSuccessRefusal};
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : serviceNames)
		{
			registerRetryingSetting(serviceName);
			API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		Assert.isFalse(readTheOneIssue(parseRefusal).ExternalSystemMayHaveActed__c, 'Expected a refusal read from a success body to leave the flag clear');
		Assert.isTrue(readTheOneIssue(onSuccessRefusal).ExternalSystemMayHaveActed__c, 'Expected a refusal thrown from onSuccess() to leave the flag set');
		Assert.isTrue(readTheOneIssue(plainRefusal).ExternalSystemMayHaveActed__c, 'Expected the plain permanent failure to leave the flag set');
		for(String serviceName : serviceNames)
		{
			ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
			Assert.isNull(failed.NextRetry__c, 'Expected no next retry time for ' + serviceName + ', got ' + failed.NextRetry__c);
		}
	}

	/**
	 * @description Reads the one open issue of a service, asserting there is exactly one.
	 *
	 * @param serviceName The service whose issue to read
	 *
	 * @return The issue
	 */
	private static ApiIssue__c readTheOneIssue(String serviceName)
	{
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue for ' + serviceName + ', got ' + issues.size());
		return issues.get(0);
	}

	/**
	 * @description The refusal outranks the opt-in: a UTIL_Exceptions.PermanentFailureException whose own type is listed in
	 * getRetryableExceptionTypes() still ends the call Failed.
	 */
	@IsTest
	private static void shouldLetTheRefusalOutrankTheOptIn()
	{
		String serviceName = RefusingOptedInOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected the refusal to win over the opt-in, got a next retry time ' + failed.NextRetry__c);
	}

	/**
	 * @description A UTIL_Exceptions.PermanentFailureException thrown from validation means Aborted, because a refusal in
	 * validation always does.
	 */
	@IsTest
	private static void shouldEndAbortedWhenTheRefusalComesFromValidation()
	{
		String serviceName = RefusingValidationOutbound.class.getName();
		registerRetryingSetting(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c aborted = SEL_ApiCall.assertServiceAborted(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isNull(aborted.NextRetry__c, 'Expected no next retry time on an aborted call, got ' + aborted.NextRetry__c);
	}

	/**
	 * @description On the dispatcher's path, which Retry and the retry job also use, a call is marked as a permanent
	 * failure when a UTIL_Exceptions.PermanentFailureException is thrown: from prepareRequest(), before the send, or from
	 * createRetryStrategy(), inside the retry decision after a 500. A call whose handler throws an ordinary exception is
	 * not marked. The call that makes a callout goes first in the batch, because the log rows the dispatcher's error path
	 * saves would make the platform refuse a later callout in the same test transaction.
	 */
	@IsTest
	private static void shouldMarkTheOutboundCallPermanentWhenTheHandlerRaisesAPermanentFailure()
	{
		String strategyServiceName = RefusingStrategyOutbound.class.getName();
		String prepareServiceName = RefusingPrepareOutbound.class.getName();
		String ordinaryServiceName = PrepareThrowingOutbound.class.getName();
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : new List<String> {strategyServiceName, prepareServiceName, ordinaryServiceName})
		{
			registerRetryingSetting(serviceName);
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}
		API_MockFactory.registerErrorMock(strategyServiceName);

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		ApiCall__c strategyRefusal = SEL_ApiCall.assertServiceFailed(strategyServiceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isTrue(strategyRefusal.IsPermanentFailure__c, 'Expected a permanent failure from createRetryStrategy() to mark the call');
		ApiCall__c prepareRefusal = SEL_ApiCall.assertServiceFailed(prepareServiceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isTrue(prepareRefusal.IsPermanentFailure__c, 'Expected a permanent failure from prepareRequest() to mark the call');
		ApiCall__c ordinaryFailure = SEL_ApiCall.assertServiceFailed(ordinaryServiceName)[0];
		Assert.isFalse(ordinaryFailure.IsPermanentFailure__c, 'Expected an ordinary exception not to mark the call');
	}

	/**
	 * @description A UTIL_Exceptions.RequestRefusedException says the external system refused the request, so a person
	 * may run the call again with Retry once the cause is fixed. The call still ends Failed with no next retry time, but it
	 * is not marked as a permanent failure: neither when parseResponse() throws it after a 200, nor when
	 * createRetryStrategy() throws it inside the retry decision after a 500.
	 */
	@IsTest
	private static void shouldNotMarkTheOutboundCallPermanentWhenTheRequestIsRefused()
	{
		String parseServiceName = RefusingRequestInParseOutbound.class.getName();
		String strategyServiceName = RefusingRequestInStrategyOutbound.class.getName();
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : new List<String> {parseServiceName, strategyServiceName})
		{
			registerRetryingSetting(serviceName);
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}
		API_MockFactory.forService(parseServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		API_MockFactory.registerErrorMock(strategyServiceName);

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		List<String> markedServiceNames = new List<String>();
		for(String serviceName : new List<String> {parseServiceName, strategyServiceName})
		{
			ApiCall__c refused = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
			Assert.isNull(refused.NextRetry__c, 'Expected no next retry time for ' + serviceName + ', got ' + refused.NextRetry__c);
			if(refused.IsPermanentFailure__c)
			{
				markedServiceNames.add(serviceName);
			}
		}
		Assert.isTrue(markedServiceNames.isEmpty(), 'Expected a refused request not to mark the call, got marked calls for ' + markedServiceNames);
	}

	/**
	 * @description A UTIL_Exceptions.PermanentFailureException thrown from getValidationErrors() ends the call Aborted, not
	 * Failed, and the call is still marked as a permanent failure. Retry can reach an Aborted call through its issue, so
	 * the mark is what stops it from sending the call again.
	 */
	@IsTest
	private static void shouldMarkTheAbortedOutboundCallPermanentWhenValidationRaisesAPermanentFailure()
	{
		String serviceName = RefusingValidationOutbound.class.getName();
		registerRetryingSetting(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c aborted = SEL_ApiCall.assertServiceAborted(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isTrue(aborted.IsPermanentFailure__c, 'Expected a permanent failure from the checks to mark the aborted call');
	}

	/**
	 * @description A handler whose self-retry scheduling is suppressed, as the async chain's step sets up the handler it
	 * runs, also marks its call as a permanent failure when its code throws a UTIL_Exceptions.PermanentFailureException.
	 * The handler also reports to the chain that a permanent failure refuses the repeat.
	 */
	@IsTest
	private static void shouldMarkTheOutboundCallPermanentOnTheChainPath()
	{
		String serviceName = SuppressedRefusingPrepareOutbound.class.getName();
		registerRetryingSetting(serviceName);

		Test.startTest();
		API_Outbound handler = (API_Outbound)API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isTrue(failed.IsPermanentFailure__c, 'Expected a permanent failure on the chain path to mark the call');
		Assert.isTrue(handler.isRepeatRefusedByAPermanentFailure(), 'Expected the handler to tell the chain that a permanent failure refuses the repeat');
	}

	/**
	 * @description createRetryStrategy() runs after the response has arrived, so it may read result.responseBody.
	 * Returning a strategy whose shouldRetry is false refuses a 500 whose body shows the failure is permanent. The GET
	 * ends Failed with no time and no attempt spent, and its one issue does not say the external system may have acted.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldLetTheStrategyRefuseAStatusFailureItReadsAsPermanent()
	{
		String serviceName = BodyReadingStrategyOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(PERMANENT_BODY_MARKER).statusCode(API_Base.HTTP_INTERNAL_SERVER_ERROR).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		assertFailedAndNotFlagged(serviceName, API_Base.HTTP_INTERNAL_SERVER_ERROR);
	}

	/**
	 * @description An open circuit on a call whose setting allows retries never ends Aborted: with budget left the call
	 * is scheduled at the cool-off and spends one attempt; with the budget spent it ends Failed with one issue and the
	 * labelled line, as any failure whose retries are used up does. The breaker is forced open before the dispatch, so no
	 * send happens; each row is read back by its id. In an org whose org cache has no space set aside, the open state
	 * cannot be saved, so the breaker the handler builds would start CLOSED and no call could meet an open circuit: the
	 * test checks that a new breaker for the service starts CLOSED instead.
	 */
	@IsTest
	private static void shouldScheduleAtTheCoolOffWhenTheCircuitIsOpenAndBudgetRemains()
	{
		String serviceName = RetryProbeOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true, ApiSetting__mdt.CircuitBreakerEnabled__c => true, ApiSetting__mdt.CircuitBreakerTimeout__c => CIRCUIT_TIMEOUT_SECONDS
		});
		ApiCall__c exhaustedCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId());
		exhaustedCall.Retries__c = RETRY_BUDGET;
		String circuitOpenLine = String.format(System.Label.OutboundCall_CircuitOpen, new List<Object> {serviceName});

		try
		{
			UTIL_CircuitBreaker.monitor(serviceName).forceOpen();
			if(!UTIL_Cache.isOrgAllocated())
			{
				assertTheNextBreakerStartsClosed(serviceName);
				return;
			}
			Datetime beforeDispatch = Datetime.now();

			Test.startTest();
			ApiCall__c scheduled = dispatch(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
			ApiCall__c failed = dispatch(exhaustedCall);
			Test.stopTest();

			Assert.areEqual(SEL_ApiCall.STATUS_RETRY, scheduled.Status__c, 'Expected the call to wait at Retry for the cool-off while budget remains, got ' + scheduled.Status__c);
			Assert.areEqual(1, countRetriesOf(scheduled), 'Expected one attempt spent waiting for the cool-off, got ' + scheduled.Retries__c);
			Datetime earliestRetry = beforeDispatch.addSeconds(CIRCUIT_TIMEOUT_SECONDS - ONE_SECOND_TOLERANCE);
			Assert.isTrue(scheduled.NextRetry__c >= earliestRetry, 'Expected a wait of at least the cool-off, got ' + scheduled.NextRetry__c);
			Assert.areEqual(SEL_ApiCall.STATUS_FAILED, failed.Status__c, 'Expected Failed, not Aborted, once the budget is spent, got ' + failed.Status__c);
			Assert.isNull(failed.NextRetry__c, 'Expected no next retry time once the budget is spent, got ' + failed.NextRetry__c);
			Assert.areEqual(RETRY_BUDGET, countRetriesOf(failed), 'Expected the count to stay at the maximum, with no new retry scheduled, got ' + failed.Retries__c);
			Assert.isTrue(failed.ErrorMessages__c.contains(circuitOpenLine), 'Expected the labelled open-circuit line, got ' + failed.ErrorMessages__c);
			Integer issueCount = countIssuesFor(serviceName);
			Assert.areEqual(2, issueCount, 'Expected one issue per attempt, the scheduled one and the failed one, got ' + issueCount);
		}
		finally
		{
			UTIL_CircuitBreaker.monitor(serviceName).reset();
		}
	}

	/**
	 * @description An open circuit on a call whose setting allows no retries ends Aborted with the labelled line, as every
	 * validation refusal does: there is no budget to wait with, so nothing is scheduled and the call never left the org.
	 * In an org whose org cache has no space set aside, the open state cannot be saved, so the test checks that a new
	 * breaker for the service starts CLOSED instead.
	 */
	@IsTest
	private static void shouldAbortAnOpenCircuitRefusalOnACallThatAllowsNoRetries()
	{
		String serviceName = RetryProbeOutbound.class.getName();
		registerSettingWithoutRetryBudget(serviceName);
		String circuitOpenLine = String.format(System.Label.OutboundCall_CircuitOpen, new List<Object> {serviceName});

		try
		{
			UTIL_CircuitBreaker.monitor(serviceName).forceOpen();
			if(!UTIL_Cache.isOrgAllocated())
			{
				assertTheNextBreakerStartsClosed(serviceName);
				return;
			}

			Test.startTest();
			ApiCall__c aborted = dispatch(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
			Test.stopTest();

			Assert.areEqual(SEL_ApiCall.STATUS_ABORTED, aborted.Status__c, 'Expected a call that allows no retries to end Aborted, got ' + aborted.Status__c);
			Assert.isNull(aborted.NextRetry__c, 'Expected no next retry time on an aborted call, got ' + aborted.NextRetry__c);
			Assert.isTrue(aborted.ErrorMessages__c.contains(circuitOpenLine), 'Expected the labelled open-circuit line, got ' + aborted.ErrorMessages__c);
		}
		finally
		{
			UTIL_CircuitBreaker.monitor(serviceName).reset();
		}
	}

	/**
	 * @description A half-open circuit whose trial calls were never sent recovers. The breaker is forced open and its zero
	 * cool-off passes, so the circuit is half-open when the calls arrive. Three calls dispatched after a save in the same
	 * transaction are let through as trial calls, refused by the platform before they leave the org, and stay at Retry
	 * with a time. Each of them uses exactly one trial request, when it is let through, and records neither a success nor
	 * a failure; scheduling its retry uses none. The three calls therefore use the round's three trial requests and no
	 * more. The later call arrives with no trial request left and the zero cool-off passed since the round began, so a
	 * new round starts and the call is let through: it gets a 200 response, completes, and its success closes the
	 * circuit. The calls that are never sent run before Test.startTest() and the call that is sent runs after it, because
	 * the platform allows a callout again from there.
	 */
	@IsTest
	private static void shouldLetALaterCallThroughWhenTheTrialCallsOfAHalfOpenCircuitWereNeverSent()
	{
		String serviceName = PostTransportOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS, ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.CircuitBreakerEnabled__c => true, ApiSetting__mdt.CircuitBreakerTimeout__c => IMMEDIATE_CIRCUIT_TIMEOUT_SECONDS,
				ApiSetting__mdt.CircuitBreakerSuccessThreshold__c => 1
		});
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		UTIL_CircuitBreaker.monitor(serviceName).forceOpen();
		TST_Builder.of(Foobar__c.SObjectType).build();
		List<ApiCall__c> neverSentCalls = dispatchOneCallPerTrialRequest(serviceName);

		Test.startTest();
		ApiCall__c completed = dispatch(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		for(ApiCall__c neverSent : neverSentCalls)
		{
			Assert.areEqual(SEL_ApiCall.STATUS_RETRY, neverSent.Status__c, 'Expected a call that was never sent to stay at Retry, got ' + neverSent.Status__c);
			Assert.isNotNull(neverSent.NextRetry__c, 'Expected a next retry time on a call that was never sent, got none');
			String errorText = neverSent.ErrorMessages__c;
			Assert.isTrue(errorText.contains(MESSAGE_UNCOMMITTED_WORK), 'Expected the platform\'s refusal on a trial call that was never sent, got ' + errorText);
		}
		String completedSummary = completed.Status__c + ': ' + completed.ErrorMessages__c;
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, completed.Status__c, 'Expected the later call to be let through and complete, got ' + completedSummary);
		UTIL_CircuitBreaker.State stateAfterTheSuccess = UTIL_CircuitBreaker.monitor(serviceName).getState();
		Assert.areEqual(UTIL_CircuitBreaker.State.CLOSED, stateAfterTheSuccess, 'Expected the completed call to close the circuit, got ' + stateAfterTheSuccess);
	}

	/**
	 * @description Working out the wait of a retry uses no trial request of a half-open circuit. The circuit is half-open
	 * with three trial requests and a cool-off that does not pass during the test, so no new round can start. Three calls
	 * are dispatched after a save in the same transaction, so the platform refuses each callout before it leaves the org.
	 * Each call uses one trial request when it is let through, and scheduling its retry uses none, so the third call is
	 * still let through by the circuit: like the first two it stays at Retry with a time and carries the platform's own
	 * message, never the open-circuit line. If scheduling a retry used a trial request, the first two calls would use
	 * all three and the circuit would refuse the third. In an org whose org cache has no space set aside, the half-open
	 * state cannot be saved, so the test checks that a new breaker for the service starts CLOSED instead.
	 */
	@IsTest
	private static void shouldLeaveTheTrialRequestsOfAHalfOpenCircuitAloneWhenARetryIsScheduled()
	{
		String serviceName = PostTransportOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS, ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.CircuitBreakerEnabled__c => true, ApiSetting__mdt.CircuitBreakerTimeout__c => LONG_CIRCUIT_TIMEOUT_SECONDS
		});
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		String circuitOpenLine = String.format(System.Label.OutboundCall_CircuitOpen, new List<Object> {serviceName});
		List<ApiCall__c> neverSentCalls;

		try
		{
			UTIL_CircuitBreaker.State stateBeforeTheCalls = moveTheCircuitToHalfOpen(serviceName);
			if(!UTIL_Cache.isOrgAllocated())
			{
				assertTheNextBreakerStartsClosed(serviceName);
				return;
			}
			Assert.areEqual(UTIL_CircuitBreaker.State.HALF_OPEN, stateBeforeTheCalls, 'Expected the circuit to be half-open before the calls, got ' + stateBeforeTheCalls);

			Test.startTest();
			TST_Builder.of(Foobar__c.SObjectType).build();
			neverSentCalls = dispatchOneCallPerTrialRequest(serviceName);
			Test.stopTest();
		}
		finally
		{
			UTIL_CircuitBreaker.monitor(serviceName).reset();
		}

		for(Integer position = 0; position < HALF_OPEN_TRIAL_REQUESTS; position++)
		{
			ApiCall__c neverSent = neverSentCalls[position];
			String errorText = neverSent.ErrorMessages__c;
			String callName = 'call ' + (position + 1) + ' of ' + HALF_OPEN_TRIAL_REQUESTS;
			Assert.areEqual(SEL_ApiCall.STATUS_RETRY, neverSent.Status__c, 'Expected ' + callName + ' to stay at Retry, got ' + neverSent.Status__c);
			Assert.isNotNull(neverSent.NextRetry__c, 'Expected a next retry time on ' + callName + ', got none');
			Assert.isTrue(errorText.contains(MESSAGE_UNCOMMITTED_WORK), 'Expected ' + callName + ' to be refused by the platform, got ' + errorText);
			Assert.isFalse(errorText.contains(circuitOpenLine), 'Expected ' + callName + ' to be let through by the circuit, got the open-circuit line: ' + errorText);
		}
	}

	/**
	 * @description A call the half-open circuit refuses waits for the cool-off, as a call the open circuit refuses does.
	 * The circuit is half-open with three trial requests and a cool-off longer than the retry backoff that does not pass
	 * during the test. Three calls dispatched after a save use the three trial requests (the platform refuses each before
	 * it leaves the org); the fourth finds none left and is refused by the circuit with the labelled line. It stays at
	 * Retry with one attempt spent and a next retry time at or after the cool-off, not after the shorter backoff, and none
	 * of the four issues says the external system may have acted. In an org whose org cache has no space set aside, the
	 * half-open state cannot be saved, so the test checks that a new breaker for the service starts CLOSED instead.
	 */
	@IsTest
	private static void shouldWaitForTheCoolOffWhenAHalfOpenCircuitWithNoTrialLeftRefusesTheCall()
	{
		String serviceName = PostTransportOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS, ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.CircuitBreakerEnabled__c => true, ApiSetting__mdt.CircuitBreakerTimeout__c => LONG_CIRCUIT_TIMEOUT_SECONDS
		});
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		String circuitOpenLine = String.format(System.Label.OutboundCall_CircuitOpen, new List<Object> {serviceName});
		ApiCall__c refused;
		Datetime beforeTheRefusedCall;

		try
		{
			UTIL_CircuitBreaker.State stateBeforeTheCalls = moveTheCircuitToHalfOpen(serviceName);
			if(!UTIL_Cache.isOrgAllocated())
			{
				assertTheNextBreakerStartsClosed(serviceName);
				return;
			}
			Assert.areEqual(UTIL_CircuitBreaker.State.HALF_OPEN, stateBeforeTheCalls, 'Expected the circuit to be half-open before the calls, got ' + stateBeforeTheCalls);

			Test.startTest();
			TST_Builder.of(Foobar__c.SObjectType).build();
			dispatchOneCallPerTrialRequest(serviceName);
			beforeTheRefusedCall = Datetime.now();
			refused = dispatch(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
			Test.stopTest();
		}
		finally
		{
			UTIL_CircuitBreaker.monitor(serviceName).reset();
		}

		Assert.areEqual(SEL_ApiCall.STATUS_RETRY, refused.Status__c, 'Expected the refused call to wait at Retry, got ' + refused.Status__c);
		Assert.isTrue(refused.ErrorMessages__c.contains(circuitOpenLine), 'Expected the labelled open-circuit line, got ' + refused.ErrorMessages__c);
		Assert.areEqual(1, countRetriesOf(refused), 'Expected one attempt spent waiting for the cool-off, got ' + refused.Retries__c);
		Datetime earliestRetry = beforeTheRefusedCall.addSeconds(LONG_CIRCUIT_TIMEOUT_SECONDS - ONE_SECOND_TOLERANCE);
		Assert.isTrue(refused.NextRetry__c >= earliestRetry, 'Expected a next retry time at or after ' + earliestRetry + ', got ' + refused.NextRetry__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(HALF_OPEN_TRIAL_REQUESTS + 1, issues.size(), 'Expected one issue per call, got ' + issues.size());
		for(ApiIssue__c issue : issues)
		{
			Assert.isFalse(issue.ExternalSystemMayHaveActed__c, 'Expected no issue to say the external system may have acted, got true on ' + issue.Id);
		}
	}

	/**
	 * @description The send point has two branches: the framework's own mock responds when mocking is enabled for the
	 * service (API_MockFactory.enableMocking), and the platform's send otherwise, which in a unit test runs the registered
	 * mock through Test.setMock. Every other test of this class takes the second branch; this one takes the first, so a
	 * throw from the framework's own mock is classified as a callout that got no response too and the GET stays at Retry.
	 */
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	@IsTest
	private static void shouldClassifyAThrowFromTheFrameworksOwnMockAsACallThatGotNoResponse()
	{
		String serviceName = RetryProbeOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();
		API_MockFactory.enableMocking(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
	}

	/**
	 * @description The external system acted before a refusal from parseResponse(), and the issue says so: the flag
	 * follows the phase on every exit of the decision, the refusal included. This is the "200 whose body carries a
	 * business failure" recipe the guide teaches; the operator must see the box checked before pressing Retry.
	 */
	@IsTest
	private static void shouldMarkTheExternalSystemAsHavingActedWhenTheHandlerRefusesAfterASuccess()
	{
		String serviceName = RefusingParseOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time after the refusal, got ' + failed.NextRetry__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system acted before the refusal');
	}

	/**
	 * @description A handler whose self-retry scheduling is suppressed (the async chain's per-step retry owns the retry)
	 * still gets the fact onto its issue: a POST without an Idempotency-Key that got no response ends Failed with no
	 * time, and the issue says the external system may have acted, because the flag is derived before the suppression
	 * stops the decision.
	 */
	@IsTest
	private static void shouldMarkTheExternalSystemAsHavingActedWhenSelfRetrySchedulingIsSuppressed()
	{
		String serviceName = SuppressedPostOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected a suppressed handler to schedule nothing, got ' + failed.NextRetry__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue, got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue to say the external system may have acted');
	}

	/**
	 * @description The breaker record on a callout that got no response is guarded: when the breaker itself fails, the
	 * transport failure still reaches the decision and the GET stays at Retry, and the breaker's failure is logged at
	 * warn under the handler's send method.
	 */
	@IsTest
	private static void shouldKeepTheTransportFailureWhenTheBreakerCannotRecordIt()
	{
		LOG_Builder.ignoreTestMode = true;
		API_Outbound.simulateCircuitBreakerFailure = true;
		String serviceName = RetryProbeOutbound.class.getName();
		registerRetryingSettingWithCircuitBreaker(serviceName);
		API_MockFactory.forService(serviceName).withTransportFailure().register();

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		SEL_ApiCall.assertServiceRetrying(serviceName);
		Assert.isNotNull(new SEL_LogEntry().findByMethod(serviceName + '/sendRequest'), 'Expected the breaker failure to be logged under the send');
	}

	/**
	 * @description A backoff of zero schedules nothing although budget remains: a zero wait never means "retry now", so
	 * the call ends Failed with no next retry time. A scheduled retry needs a wait.
	 */
	@IsTest
	private static void shouldNotScheduleWhenTheBackoffIsZero()
	{
		String serviceName = RetryProbeOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => 0
		});
		API_MockFactory.registerErrorMock(serviceName);

		Test.startTest();
		API_Dispatcher.execute(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected a zero wait to schedule nothing, got ' + failed.NextRetry__c);
	}

	/**
	 * @description A handler whose createRetryStrategy() throws costs its own call only: that row ends Failed with the
	 * labelled decision text and one issue, and the batch's other call completes and is saved. A throw that escaped the
	 * dispatcher would leave no row of the batch saved. The completing call goes first, so its callout runs before the
	 * failed call's log rows are saved.
	 */
	@IsTest
	private static void shouldKeepTheBatchWhenOneHandlersRetryStrategyThrows()
	{
		String throwingServiceName = ThrowingStrategyOutbound.class.getName();
		String completingServiceName = CompletingOutbound.class.getName();
		registerRetryingSetting(throwingServiceName);
		registerRetryingSetting(completingServiceName);
		API_MockFactory.registerErrorMock(throwingServiceName);
		API_MockFactory.forService(completingServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		List<ApiCall__c> apiCalls = new List<ApiCall__c>
		{
				TST_Factory.newOutboundApiCall(completingServiceName, UserInfo.getUserId()), TST_Factory.newOutboundApiCall(throwingServiceName, UserInfo.getUserId())
		};

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		String decisionFailedLine = String.format(System.Label.OutboundCall_RetryDecisionFailed, new List<Object> {throwingServiceName, MESSAGE_HANDLER_THREW});
		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(throwingServiceName, decisionFailedLine)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time on the throwing call, got ' + failed.NextRetry__c);
		Integer issueCount = countIssuesFor(throwingServiceName);
		Assert.areEqual(1, issueCount, 'Expected one issue on the throwing call, got ' + issueCount);
		List<ApiCall__c> completingRows = new SEL_ApiCall().findByServiceName(completingServiceName);
		Assert.areEqual(1, completingRows.size(), 'Expected one saved row for the completing call, got ' + completingRows.size());
		ApiCall__c completed = completingRows[0];
		String completedSummary = completed.Status__c + ': ' + completed.ErrorMessages__c;
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, completed.Status__c, 'Expected the batch\'s other call to complete, got ' + completedSummary);
		Assert.isNull(completed.NextRetry__c, 'Expected no next retry time on the completed call, got ' + completed.NextRetry__c);
	}

	/**
	 * @description A handleError override that throws on the dispatcher's error path costs its own call only: the row
	 * ends Failed carrying both messages (the transport failure the call met and the one its error handling threw), with
	 * no next retry time and no issue, and the batch's other call completes. The completing call goes first, so its
	 * callout runs before the failed call's log rows are saved.
	 */
	@IsTest
	private static void shouldKeepTheBatchWhenAHandleErrorOverrideThrows()
	{
		String throwingServiceName = ThrowingHandleErrorOutbound.class.getName();
		String completingServiceName = CompletingOutbound.class.getName();
		registerRetryingSetting(throwingServiceName);
		registerRetryingSetting(completingServiceName);
		API_MockFactory.forService(throwingServiceName).withTransportFailure().register();
		API_MockFactory.forService(completingServiceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();

		List<ApiCall__c> apiCalls = new List<ApiCall__c>
		{
				TST_Factory.newOutboundApiCall(completingServiceName, UserInfo.getUserId()), TST_Factory.newOutboundApiCall(throwingServiceName, UserInfo.getUserId())
		};

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();

		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(throwingServiceName, MESSAGE_HANDLER_THREW)[0];
		String errorText = failed.ErrorMessages__c;
		Assert.isTrue(errorText.contains(MESSAGE_MOCKED_TRANSPORT_FAILURE), 'Expected the row to keep the call\'s own failure beside the handler\'s, got ' + errorText);
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time on the throwing call, got ' + failed.NextRetry__c);
		Integer issueCount = countIssuesFor(throwingServiceName);
		Assert.areEqual(0, issueCount, 'Expected no issue, because building one runs the handler code that threw, got ' + issueCount);
		ApiCall__c completed = SEL_ApiCall.assertServiceCompleted(completingServiceName)[0];
		Assert.isNull(completed.NextRetry__c, 'Expected no next retry time on the completed call, got ' + completed.NextRetry__c);
	}

	/**
	 * @description Asserts that a call that got no response and could not be repeated ended Failed with no time, no attempt
	 * spent, the labelled not-repeated line, and one issue marked as one the external system may have acted on.
	 *
	 * @param serviceName The handler whose row and issue are read back.
	 */
	private static void assertFailedAsNotRepeated(String serviceName)
	{
		String notRepeatedLine = String.format(System.Label.OutboundCall_NoResponseNotRepeated, new List<Object> {serviceName});
		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, notRepeatedLine)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time on ' + serviceName + ', got ' + failed.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed), 'Expected no attempt spent on ' + serviceName + ', got ' + failed.Retries__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue on ' + serviceName + ', got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue on ' + serviceName + ' to say the external system may have acted');
	}

	/**
	 * @description Asserts that a call the platform refused before it left the org left one issue that does not blame the
	 * external system: the box is unchecked, the not-repeated line is absent, and the circuit breaker counted no failure.
	 *
	 * @param serviceName The handler whose issue and breaker are read back.
	 *
	 * @return The service's open issues.
	 */
	private static List<ApiIssue__c> assertNothingBlamesTheExternalSystem(String serviceName)
	{
		String notRepeatedLine = String.format(System.Label.OutboundCall_NoResponseNotRepeated, new List<Object> {serviceName});
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue on ' + serviceName + ', got ' + issues.size());
		Assert.isFalse(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue not to say the external system may have acted: nothing was sent');
		Assert.isFalse(issues[0].ErrorMessages__c.contains(notRepeatedLine), 'Expected no not-repeated line on the issue, got ' + issues[0].ErrorMessages__c);
		Integer failureCount = UTIL_CircuitBreaker.monitor(serviceName).getMetrics().failureCount;
		Assert.areEqual(0, failureCount, 'Expected no circuit breaker failure for a callout that never left the org, got ' + failureCount);
		return issues;
	}

	/**
	 * @description Registers the retrying setting and a mocked response for each handler, then dispatches one call per
	 * handler in one batch, so every callout is made before any call is saved.
	 *
	 * @param statusByService The status each handler's mocked external system responds with, by handler class name.
	 */
	private static void dispatchOneCallPerService(Map<String, Integer> statusByService)
	{
		dispatchOneCallPerService(statusByService, false);
	}

	/**
	 * @description Registers the retrying setting, with or without Idempotency Enabled, and a mocked response for each
	 * handler, then dispatches one call per handler in one batch, so every callout is made before any call is saved.
	 *
	 * @param statusByService The status each handler's mocked external system responds with, by handler class name.
	 * @param isIdempotencyEnabled Whether the setting has the framework work out a key for each call.
	 */
	private static void dispatchOneCallPerService(Map<String, Integer> statusByService, Boolean isIdempotencyEnabled)
	{
		List<ApiCall__c> apiCalls = new List<ApiCall__c>();
		for(String serviceName : statusByService.keySet())
		{
			if(isIdempotencyEnabled)
			{
				registerRetryingSettingWithIdempotency(serviceName);
			}
			else
			{
				registerRetryingSetting(serviceName);
			}
			API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(statusByService.get(serviceName)).register();
			apiCalls.add(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId()));
		}

		Test.startTest();
		API_Dispatcher.execute(apiCalls);
		Test.stopTest();
	}

	/**
	 * @description Asserts that a call whose request was not safe to repeat ended Failed after a server error: no time, no
	 * attempt spent, the labelled line saying it was not sent again on the row and on its issue, and one issue that says
	 * the external system may have acted.
	 *
	 * @param serviceName The handler whose row and issue are read back.
	 * @param statusCode The status the external system responded with.
	 */
	private static void assertFailedAsServerErrorNotRepeated(String serviceName, Integer statusCode)
	{
		String notRepeatedLine = String.format(System.Label.OutboundCall_ServerErrorNotRepeated, new List<Object> {serviceName, statusCode});
		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName, notRepeatedLine)[0];
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time after status ' + statusCode + ', got ' + failed.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed), 'Expected no attempt spent after status ' + statusCode + ', got ' + failed.Retries__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue after status ' + statusCode + ', got ' + issues.size());
		Assert.isTrue(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue after status ' + statusCode + ' to say the external system may have acted, got false');
		Assert.isTrue(issues[0].ErrorMessages__c.contains(notRepeatedLine), 'Expected the issue to carry the not-repeated line, got ' + issues[0].ErrorMessages__c);
	}

	/**
	 * @description Asserts that a call stays at Retry with a time and one attempt spent, and that its one issue does not
	 * say the external system may have acted.
	 *
	 * @param serviceName The handler whose row and issue are read back.
	 * @param statusCode The status the external system responded with.
	 */
	private static void assertRetryingAndNotFlagged(String serviceName, Integer statusCode)
	{
		ApiCall__c retrying = SEL_ApiCall.assertServiceRetrying(serviceName)[0];
		Assert.isNotNull(retrying.NextRetry__c, 'Expected a next retry time after status ' + statusCode + ', got null');
		Assert.areEqual(1, countRetriesOf(retrying), 'Expected status ' + statusCode + ' to spend one attempt, got ' + retrying.Retries__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue after status ' + statusCode + ', got ' + issues.size());
		Assert.isFalse(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue after status ' + statusCode + ' not to say the external system may have acted, got true');
	}

	/**
	 * @description Asserts that a call ended Failed at once after a status: no time, no attempt spent, no line saying the
	 * call was not sent again, and one issue that does not say the external system may have acted.
	 *
	 * @param serviceName The handler whose row and issue are read back.
	 * @param statusCode The status the external system responded with.
	 */
	private static void assertFailedAndNotFlagged(String serviceName, Integer statusCode)
	{
		ApiCall__c failed = SEL_ApiCall.assertServiceFailed(serviceName)[0];
		String errors = failed.ErrorMessages__c ?? UTIL_String.EMPTY;
		String serverErrorLine = String.format(System.Label.OutboundCall_ServerErrorNotRepeated, new List<Object> {serviceName, statusCode});
		String noResponseLine = String.format(System.Label.OutboundCall_NoResponseNotRepeated, new List<Object> {serviceName});
		Assert.isNull(failed.NextRetry__c, 'Expected no next retry time after status ' + statusCode + ', got ' + failed.NextRetry__c);
		Assert.areEqual(0, countRetriesOf(failed), 'Expected status ' + statusCode + ' to spend no attempt, got ' + failed.Retries__c);
		Assert.isFalse(errors.contains(serverErrorLine) || errors.contains(noResponseLine), 'Expected no not-repeated line after status ' + statusCode + ', got ' + errors);
		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue after status ' + statusCode + ', got ' + issues.size());
		Assert.isFalse(issues[0].ExternalSystemMayHaveActed__c, 'Expected the issue after status ' + statusCode + ' not to say the external system may have acted, got true');
	}

	/**
	 * @description Reads the HTTP method recorded on the service's saved call row. The call selector does not select that
	 * field, so the read goes through QRY_Builder, in system mode: the user a package build runs its tests as has no
	 * access to the package's own fields, and a user-mode read of one fails there with "No such column".
	 *
	 * @param serviceName The handler whose row is read back.
	 *
	 * @return The recorded method.
	 */
	private static String readRecordedHttpMethod(String serviceName)
	{
		ApiCall__c saved = (ApiCall__c)QRY_Builder.selectFrom(ApiCall__c.SObjectType)
				.fields(new List<SObjectField> {ApiCall__c.HttpMethod__c})
				.condition(ApiCall__c.ServiceName__c).equals(serviceName)
				.withSystemMode()
				.getFirst();
		return saved?.HttpMethod__c;
	}

	/**
	 * @description Registers the mocked setting the dispatcher-created handler reads: retries on, a wait, issues logged.
	 * A test with several handlers registers one setting per handler with these same values, because the mock hands the
	 * first registered row to every setting lookup of the test.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerRetryingSetting(String serviceName)
	{
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET,
				ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true
		});
	}

	/**
	 * @description Switches masking on, switches on the setting that keeps a hidden value encrypted, and registers a
	 * masking target on one field of the API call or the API issue, whose rule is a copy of a shipped rule built in the
	 * test.
	 *
	 * So neither the org's own rules nor its own feature flag records decide the result. A test that needs keeping off
	 * turns it off after this call.
	 *
	 * @param field The API call or API issue field the target names.
	 * @param ruleName The developer name of the shipped rule to copy.
	 */
	private static void registerShippedRuleOn(SObjectField field, String ruleName)
	{
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		TST_Factory.newFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(UTIL_SObjectDescribe.getCachedFieldDescribe(field).getSObjectType());
		TST_Mock.of(MaskingTarget__mdt.SObjectType)
				.withOverride(MaskingTarget__mdt.IsActive__c, true)
				.withOverride(MaskingTarget__mdt.SObjectType__c, objectName)
				.withOverride(MaskingTarget__mdt.Field__c, objectName + UTIL_String.DOT + UTIL_SObjectDescribe.getCachedFieldName(field))
				.withOverride(MaskingTarget__mdt.Rule__c, MaskingRules_TEST.buildShippedRuleCopy(ruleName))
				.build();
	}

	/**
	 * @description Reads a saved call back with every field of the object, as a record-triggered flow holds its record.
	 *
	 * @param callId The Id of the call.
	 *
	 * @return The call as it is stored.
	 */
	private static ApiCall__c readEveryField(Id callId)
	{
		return readEveryField(new Set<Id> {callId})[0];
	}

	/**
	 * @description Reads saved calls back with every field of the object, in one query (see readEveryField for one
	 * call).
	 *
	 * The fields are named one by one, from the object's full field list. A query that selects all fields leaves out each
	 * field the running user cannot read, and the user a package build runs its tests as cannot read the package's own
	 * fields. The selector reads in system mode, so every named field is returned.
	 *
	 * @param callIds The Ids of the calls.
	 *
	 * @return The calls as they are stored.
	 */
	private static List<ApiCall__c> readEveryField(Set<Id> callIds)
	{
		return new SEL_ApiCall().query
				.fields(UTIL_SObjectDescribe.getObjectFieldMap(ApiCall__c.SObjectType).values())
				.condition(ApiCall__c.Id).isIn(new List<Id>(callIds))
				.toList();
	}

	/**
	 * @description Builds the field values of an outbound call with one request parameter, never sent by this test. A
	 * call at Retry also gets a retry time in the past and one retry already used, as a call the scheduled retry runs.
	 *
	 * @param serviceName The handler class the call names.
	 * @param status The status of the call.
	 * @param valueByParameterName The request parameter, its value by its name.
	 *
	 * @return The field values, by field.
	 */
	private static Map<SObjectField, Object> buildCallFields(String serviceName, String status, Map<String, String> valueByParameterName)
	{
		ApiCall__c newCall = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId(), valueByParameterName);
		Boolean isAtRetry = status == SEL_ApiCall.STATUS_RETRY;
		return new Map<SObjectField, Object>
		{
				ApiCall__c.ServiceName__c => serviceName,
				ApiCall__c.Direction__c => SEL_ApiCall.TYPE_OUTBOUND,
				ApiCall__c.TriggeringRecordId__c => UserInfo.getUserId(),
				ApiCall__c.RequestParameters__c => newCall.RequestParameters__c,
				ApiCall__c.Status__c => status,
				ApiCall__c.Retries__c => isAtRetry ? RETRIES_ALREADY_USED : 0,
				ApiCall__c.NextRetry__c => isAtRetry ? Datetime.now().addMinutes(MINUTES_SINCE_THE_RETRY_TIME) : null
		};
	}

	/**
	 * @description Builds the field values of an outbound call of the example service with one request parameter (see
	 * buildCallFields).
	 *
	 * @param status The status of the call.
	 * @param parameterName The name of the request parameter.
	 * @param parameterValue The value of the request parameter.
	 *
	 * @return The field values, by field.
	 */
	private static Map<SObjectField, Object> buildPostExampleCallFields(String status, String parameterName, String parameterValue)
	{
		return buildCallFields(API_PostExample.class.getName(), status, new Map<String, String> {parameterName => parameterValue});
	}

	/**
	 * @description Saves an outbound call of the example service with one request parameter, through its trigger, so the
	 * masking targets of the test apply. A call saved at Queued is handed to the asynchronous action by the shipped flow
	 * Invoke Outbound Api Call.
	 *
	 * @param status The status of the call.
	 * @param parameterName The name of the request parameter.
	 * @param parameterValue The value of the request parameter.
	 *
	 * @return The call as it was given to the save.
	 */
	private static ApiCall__c insertPostExampleCall(String status, String parameterName, String parameterValue)
	{
		return (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType).withOverrides(buildPostExampleCallFields(status, parameterName, parameterValue)).build();
	}

	/**
	 * @description Saves a failed outbound call whose Reusable Data Protection field already says `Masked`, as a call whose
	 * parameters a masking rule hid. It is saved in system mode, because the field is read-only for users.
	 *
	 * @param serviceName The handler class the call names.
	 *
	 * @return The saved call.
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static ApiCall__c insertMaskedCall(String serviceName)
	{
		Map<String, String> valueByParameterName = new Map<String, String> {API_PostExample.PARAMETER_NAME => UTIL_Random.randomName()};
		Map<SObjectField, Object> fields = buildCallFields(serviceName, SEL_ApiCall.STATUS_FAILED, valueByParameterName);
		fields.put(ApiCall__c.ReusableDataProtection__c, UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED);
		ApiCall__c maskedCall = (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType).withOverrides(fields).withoutInsertion().build();
		DML_Builder.newTransaction().withSystemMode().doInsert(maskedCall).execute();
		return maskedCall;
	}

	/**
	 * @description Checks that the save hid the card number in the call's parameters and marked the call `Masked`, so the
	 * test starts from a call whose stored parameters hold a hidden value.
	 *
	 * @param storedCall The call as it is stored.
	 */
	private static void assertSavedWithAHiddenValue(ApiCall__c storedCall)
	{
		Assert.isFalse(storedCall.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the card number in the stored parameters to be hidden');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedCall.ReusableDataProtection__c, 'Expected the stored call to read Masked, got '
				+ storedCall.ReusableDataProtection__c);
	}

	/**
	 * @description The text a call refused for a hidden value carries as its error: the label that says it was not sent,
	 * filled with the label that says why.
	 *
	 * @return The labelled text.
	 */
	private static String buildHiddenValueNotSentText()
	{
		return String.format(System.Label.OutboundCall_HiddenValueNotSent, new List<Object> {System.Label.HiddenValue_Reason});
	}

	/**
	 * @description Checks that a call was refused because its saved parameters hold a hidden value. No request reached the
	 * service. The stored call is Aborted, with no retry time, the same retry count, and the reason as its first error
	 * line. Its stored parameters, its Reusable Data Protection field and its Idempotency-Key are as they were before the
	 * run. The service logs issues, so its one open issue has the same first error line and reads `Masked`.
	 *
	 * @param beforeTheRun The call as it was stored before the run.
	 */
	private static void assertRefusedForAHiddenValue(ApiCall__c beforeTheRun)
	{
		String serviceName = beforeTheRun.ServiceName__c;
		Assert.areEqual(0, API_MockFactory.getInvocationCount(serviceName), 'Expected no request to reach the service');
		ApiCall__c storedCall = readEveryField(beforeTheRun.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_ABORTED, storedCall.Status__c, 'Expected the call to end Aborted, got ' + storedCall.Status__c + ': ' + storedCall.ErrorMessages__c);
		Assert.isNull(storedCall.NextRetry__c, 'Expected no retry time, got ' + storedCall.NextRetry__c);
		Assert.areEqual(beforeTheRun.Retries__c, storedCall.Retries__c, 'Expected the retry count to stay as it was');
		Assert.areEqual(buildHiddenValueNotSentText(), storedCall.ErrorMessages__c.split(UTIL_String.LF)[0], 'Expected the first error line to say why');
		Assert.areEqual(beforeTheRun.RequestParameters__c, storedCall.RequestParameters__c, 'Expected the stored parameters to stay as they were');
		Assert.areEqual(beforeTheRun.ReusableDataProtection__c, storedCall.ReusableDataProtection__c, 'Expected the Reusable Data Protection to stay as it was');
		Assert.areEqual(beforeTheRun.IdempotencyKey__c, storedCall.IdempotencyKey__c, 'Expected the Idempotency-Key to stay as it was, got ' + storedCall.IdempotencyKey__c);

		ApiIssue__c issue = readTheOneIssue(serviceName);
		Assert.areEqual(buildHiddenValueNotSentText(), issue.ErrorMessages__c.split(UTIL_String.LF)[0], 'Expected the issue\'s first error line to say why');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, issue.ReusableDataProtection__c, 'Expected the issue to read Masked, got '
				+ issue.ReusableDataProtection__c);
	}

	/**
	 * @description Prepares the service the kept-value tests send through (SecretSendingOutbound): its setting (retries,
	 * issues logged and resolved), the shipped card rule on the request parameters of the API call and of the API issue,
	 * and the status its mocked external system answers with.
	 *
	 * @param statusCode The HTTP status the mocked external system answers with.
	 */
	private static void registerTheKeptValueService(Integer statusCode)
	{
		registerTheKeptValueService(statusCode, new Map<SObjectField, Object>());
	}

	/**
	 * @description Prepares the kept-value service as registerTheKeptValueService does, with some fields of its setting
	 * set another way.
	 *
	 * @param statusCode The HTTP status the mocked external system answers with.
	 * @param changedSettingFields The setting fields to set another way, with their values.
	 */
	private static void registerTheKeptValueService(Integer statusCode, Map<SObjectField, Object> changedSettingFields)
	{
		Map<SObjectField, Object> settingFields = new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET,
				ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.ResolveIssues__c => true
		};
		settingFields.putAll(changedSettingFields);
		TST_Factory.newOutboundApiSetting(KEPT_VALUE_SERVICE_NAME, settingFields);
		registerShippedRuleOn(ApiCall__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		registerShippedRuleOn(ApiIssue__c.RequestParameters__c, SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		API_MockFactory.forService(KEPT_VALUE_SERVICE_NAME).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(statusCode).register();
	}

	/**
	 * @description Prepares the kept-value service with its setting (issues logged and resolved) and a successful
	 * mocked answer, and with no masking rule, so nothing in the test hides a value and the org gets no key.
	 */
	private static void registerTheResolvingServiceWithoutRules()
	{
		TST_Factory.newOutboundApiSetting(KEPT_VALUE_SERVICE_NAME, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.LogIssues__c => true,
				ApiSetting__mdt.ResolveIssues__c => true
		});
		API_MockFactory.forService(KEPT_VALUE_SERVICE_NAME).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
	}

	/**
	 * @description Builds the request parameters of a call of the kept-value service, as the framework serialises them:
	 * one parameter, the one the handler sends as the request body.
	 *
	 * @param parameterValue The value of the parameter.
	 *
	 * @return The request parameters.
	 */
	private static String buildKeptValueParameters(String parameterValue)
	{
		return TST_Factory.newOutboundApiCall(KEPT_VALUE_SERVICE_NAME, UserInfo.getUserId(), new Map<String, String> {SECRET_PARAMETER_NAME => parameterValue})
				.RequestParameters__c;
	}

	/**
	 * @description Saves a call of the kept-value service at Retry through its trigger, so the card rule hides the value
	 * and the save keeps the real parameters encrypted on the call. Reads it back with every field, as the flow Retry
	 * Outbound Api Call holds it, and checks that it says Encrypted.
	 *
	 * @param parameterValue The value of the parameter the handler sends; a card number the rule hides.
	 *
	 * @return The stored call.
	 */
	private static ApiCall__c insertKeptCall(String parameterValue)
	{
		return insertKeptCall(KEPT_VALUE_SERVICE_NAME, UserInfo.getUserId(), parameterValue);
	}

	/**
	 * @description Saves a kept call at Retry for the given service and Triggering Record ID (see insertKeptCall).
	 *
	 * @param serviceName The handler class the call names.
	 * @param triggeringRecordValue The Triggering Record ID of the call.
	 * @param parameterValue The value of the parameter the handler sends; a card number the rule hides.
	 *
	 * @return The stored call.
	 */
	private static ApiCall__c insertKeptCall(String serviceName, String triggeringRecordValue, String parameterValue)
	{
		Map<SObjectField, Object> fields = buildCallFields(serviceName, SEL_ApiCall.STATUS_RETRY, new Map<String, String> {SECRET_PARAMETER_NAME => parameterValue});
		fields.put(ApiCall__c.TriggeringRecordId__c, triggeringRecordValue);
		ApiCall__c storedCall = readEveryField(TST_Builder.of(ApiCall__c.SObjectType).withOverrides(fields).build().Id);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, storedCall.ReusableDataProtection__c, 'Expected the saved call to say Encrypted');
		Assert.isFalse(storedCall.RequestParameters__c.contains(parameterValue), 'Expected the stored parameters to hold the mask');
		return storedCall;
	}

	/**
	 * @description Checks that a kept call handed to the asynchronous action waits for its job as it should: the stored
	 * call is at Retrying, still says Encrypted, and its encrypted text is the same as before the action.
	 *
	 * @param callId The call handed to the action.
	 * @param encryptedTextBeforeTheAction The call's encrypted text, read before the action ran.
	 */
	private static void assertRetryingAndStillKept(Id callId, String encryptedTextBeforeTheAction)
	{
		Assert.isNotNull(encryptedTextBeforeTheAction, 'Expected the call to hold encrypted text before the action');
		ApiCall__c storedCall = readStoredHiddenValueFields(callId);
		Assert.areEqual(SEL_ApiCall.STATUS_RETRYING, storedCall.Status__c, 'Expected the call to be saved at Retrying, got ' + storedCall.Status__c);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, storedCall.ReusableDataProtection__c, 'Expected the call to still say Encrypted, got '
				+ storedCall.ReusableDataProtection__c);
		Assert.areEqual(encryptedTextBeforeTheAction, storedCall.HiddenRequestParameters__c, 'Expected the encrypted text of the call to be unchanged');
	}

	/**
	 * @description Checks that a kept call of the kept-value service was sent once with its real value and ended: the
	 * request the service received carries the card number, and the stored call is Completed, says Masked, shows only the
	 * mask in its parameters, and has an empty encrypted field.
	 *
	 * @param callId The Id of the call.
	 */
	private static void assertSentFromTheKeptValueAndEnded(Id callId)
	{
		Assert.areEqual(1, API_MockFactory.getInvocationCount(KEPT_VALUE_SERVICE_NAME), 'Expected the call to be sent once');
		Assert.isTrue(API_MockFactory.lastRequestContains(KEPT_VALUE_SERVICE_NAME, VISA_TEST_CARD), 'Expected the request sent to carry the real card number');
		ApiCall__c storedCall = readStoredHiddenValueFields(callId);
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, storedCall.Status__c, 'Expected the call to end Completed, got ' + storedCall.Status__c);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, storedCall.ReusableDataProtection__c, 'Expected the call to say Masked at its end, got '
				+ storedCall.ReusableDataProtection__c);
		Assert.isFalse(storedCall.RequestParameters__c.contains(VISA_TEST_CARD), 'Expected the stored parameters to show the mask');
		Assert.isNull(storedCall.HiddenRequestParameters__c, 'Expected the encrypted field of the call to be emptied at its end');
	}

	/**
	 * @description Reads the status, the request parameters and the two fields of a kept value from a stored call, in
	 * system mode, because the running user may have no access to the encrypted field.
	 *
	 * @param callId The Id of the call.
	 *
	 * @return The stored call.
	 */
	private static ApiCall__c readStoredHiddenValueFields(Id callId)
	{
		return readStoredHiddenValueFields(new Set<Id> {callId})[0];
	}

	/**
	 * @description Reads the status, the request parameters and the two fields of a kept value from stored calls, in
	 * one query, in system mode (see readStoredHiddenValueFields for one call).
	 *
	 * @param callIds The Ids of the calls.
	 *
	 * @return The stored calls.
	 */
	private static List<ApiCall__c> readStoredHiddenValueFields(Set<Id> callIds)
	{
		return QRY_Builder.selectFrom(ApiCall__c.SObjectType)
				.fields(new List<SObjectField>
				{
						ApiCall__c.Status__c, ApiCall__c.RequestParameters__c, ApiCall__c.ReusableDataProtection__c, ApiCall__c.HiddenRequestParameters__c
				})
				.condition(ApiCall__c.Id).isIn(new List<Id>(callIds))
				.withSystemMode()
				.toList();
	}

	/**
	 * @description Reads the issues of one service with the fields the kept-value tests check, in system mode, because
	 * the running user may have no access to the encrypted field.
	 *
	 * @param serviceName The service of the issues.
	 *
	 * @return The issues of the service, open and resolved.
	 */
	private static List<ApiIssue__c> readIssuesWithHiddenValueFields(String serviceName)
	{
		return QRY_Builder.selectFrom(ApiIssue__c.SObjectType)
				.fields(new List<SObjectField>
				{
						ApiIssue__c.Status__c, ApiIssue__c.RequestParameters__c, ApiIssue__c.RequestParametersHash__c, ApiIssue__c.ReusableDataProtection__c,
						ApiIssue__c.HiddenRequestParameters__c, ApiIssue__c.ErrorMessages__c, ApiIssue__c.TriggeringRecordId__c, ApiIssue__c.ServiceName__c
				})
				.condition(ApiIssue__c.ServiceName__c).equals(serviceName)
				.withSystemMode()
				.toList();
	}

	/**
	 * @description Reads the one issue of a service with the fields the kept-value tests check, asserting there is
	 * exactly one.
	 *
	 * @param serviceName The service of the issue.
	 *
	 * @return The issue.
	 */
	private static ApiIssue__c readTheOneIssueWithHiddenValueFields(String serviceName)
	{
		List<ApiIssue__c> issues = readIssuesWithHiddenValueFields(serviceName);
		Assert.areEqual(1, issues.size(), 'Expected one issue for ' + serviceName + ', got ' + issues.size());
		return issues[0];
	}

	/**
	 * @description Finds the issues of the kept-value service that hold the given fingerprint, with the fields the
	 * kept-value tests check.
	 *
	 * @param fingerprint The fingerprint of the request.
	 *
	 * @return The issues of that request, open and resolved.
	 */
	private static List<ApiIssue__c> findIssuesWithFingerprint(String fingerprint)
	{
		List<ApiIssue__c> issues = new List<ApiIssue__c>();
		for(ApiIssue__c issue : readIssuesWithHiddenValueFields(KEPT_VALUE_SERVICE_NAME))
		{
			if(issue.RequestParametersHash__c == fingerprint)
			{
				issues.add(issue);
			}
		}
		return issues;
	}

	/**
	 * @description Finds the one issue of the kept-value service that holds the given fingerprint, asserting there is
	 * exactly one.
	 *
	 * @param fingerprint The fingerprint of the request.
	 *
	 * @return The issue.
	 */
	private static ApiIssue__c findTheOneIssueWithFingerprint(String fingerprint)
	{
		List<ApiIssue__c> issues = findIssuesWithFingerprint(fingerprint);
		Assert.areEqual(1, issues.size(), 'Expected one issue with the fingerprint ' + fingerprint + ', got ' + issues.size());
		return issues[0];
	}

	/**
	 * @description Builds a call of the kept-value service in memory, as code that sends a payment builds it: the card
	 * number is the value of the parameter the handler sends, and nothing is saved yet.
	 *
	 * @param triggeringRecordId The record the payment is for.
	 * @param cardNumber The card number of the payment; one the card rule hides.
	 *
	 * @return The call, not yet saved.
	 */
	private static ApiCall__c newKeptValueCall(Id triggeringRecordId, String cardNumber)
	{
		return TST_Factory.newOutboundApiCall(KEPT_VALUE_SERVICE_NAME, triggeringRecordId, new Map<String, String> {SECRET_PARAMETER_NAME => cardNumber});
	}

	/**
	 * @description Makes a kept call in memory whose period has ended: its encrypted field holds its real parameters
	 * again, kept for the mask it holds, with a first moment longer ago than the days a kept value can be used for.
	 *
	 * @param keptCall The stored kept call, read with every field.
	 * @param realParameters The real parameters of the call.
	 */
	private static void makeThePeriodEnd(ApiCall__c keptCall, String realParameters)
	{
		SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(keptCall, realParameters, keptCall.RequestParameters__c,
				Datetime.now().addDays(EXPIRED_FIRST_MOMENT_DAYS_FROM_NOW));
		keptCall.HiddenRequestParameters__c = SVC_EncryptedValue.encryptKeptValue(keptValue, SVC_EncryptedValue.readKey());
	}

	/**
	 * @description Saves open outbound issues of the kept-value service, one for each fingerprint, with the given
	 * Triggering Record ID.
	 *
	 * @param triggeringRecordValue The Triggering Record ID of every issue.
	 * @param fingerprints The fingerprint of each issue, in order; null for an issue with no fingerprint.
	 *
	 * @return The saved issues, in order.
	 */
	private static List<ApiIssue__c> insertOpenIssues(String triggeringRecordValue, List<Object> fingerprints)
	{
		return TST_Builder.of(ApiIssue__c.SObjectType)
				.withCount(fingerprints.size())
				.withOverrides(new Map<SObjectField, Object>
				{
						ApiIssue__c.ServiceName__c => KEPT_VALUE_SERVICE_NAME,
						ApiIssue__c.Direction__c => SEL_ApiIssue.DIRECTION_OUTBOUND,
						ApiIssue__c.Status__c => SEL_ApiIssue.STATUS_OPEN,
						ApiIssue__c.TriggeringRecordId__c => triggeringRecordValue
				})
				.withCycle(ApiIssue__c.RequestParametersHash__c, fingerprints)
				.buildList();
	}

	/**
	 * @description Checks which of the given issues the run left open: only those at the given positions.
	 *
	 * @param issues The issues, as they were saved.
	 * @param openPositions The positions in the list of the issues that must still be open.
	 */
	private static void assertOnlyTheseIssuesStayOpen(List<ApiIssue__c> issues, Set<Integer> openPositions)
	{
		Set<Id> stillOpenIds = new Map<Id, ApiIssue__c>(new SEL_ApiIssue().findUnresolvedByService(KEPT_VALUE_SERVICE_NAME)).keySet();
		for(Integer position = 0; position < issues.size(); position++)
		{
			Assert.areEqual(openPositions.contains(position), stillOpenIds.contains(issues[position].Id), 'Expected the issue at position ' + position
					+ (openPositions.contains(position) ? ' to stay open' : ' to be resolved'));
		}
	}

	/**
	 * @description Registers the retrying setting with Idempotency Enabled, so the framework works out a key for a POST.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerRetryingSettingWithIdempotency(String serviceName)
	{
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true, ApiSetting__mdt.IdempotencyEnabled__c => true
		});
	}

	/**
	 * @description Registers the retrying setting with the circuit breaker turned on.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerRetryingSettingWithCircuitBreaker(String serviceName)
	{
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true, ApiSetting__mdt.CircuitBreakerEnabled__c => true
		});
	}

	/**
	 * @description Registers a setting that allows no retries, with a wait, issues logged and the circuit breaker on.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerSettingWithoutRetryBudget(String serviceName)
	{
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => 0, ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => true, ApiSetting__mdt.CircuitBreakerEnabled__c => true
		});
	}

	/**
	 * @description Registers the retrying setting with issue logging off, so a failed call writes no issue.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerRetryingSettingWithoutIssueLogging(String serviceName)
	{
		TST_Factory.newOutboundApiSetting(serviceName, new Map<SObjectField, Object>
		{
				ApiSetting__mdt.MaxRetryCount__c => RETRY_BUDGET,
				ApiSetting__mdt.RetryBackoffSeconds__c => RETRY_BACKOFF_SECONDS,
				ApiSetting__mdt.LogIssues__c => false
		});
	}

	/**
	 * @description Dispatches one new call of a service and reads the saved row back, so a test that dispatches several
	 * calls of one service asserts each row on its own.
	 *
	 * @param apiCall The call to dispatch.
	 *
	 * @return The saved row.
	 */
	private static ApiCall__c dispatch(ApiCall__c apiCall)
	{
		API_Base handler = API_Dispatcher.execute(apiCall);
		return (ApiCall__c)new SEL_ApiCall().findById(handler.apiCall.Id);
	}

	/**
	 * @description Dispatches one new call of a service for each trial request a half-open circuit lets through in one
	 * round, one call after the other, and reads each saved row back.
	 *
	 * @param serviceName The handler to dispatch.
	 *
	 * @return The saved rows, in dispatch order.
	 */
	private static List<ApiCall__c> dispatchOneCallPerTrialRequest(String serviceName)
	{
		List<ApiCall__c> savedCalls = new List<ApiCall__c>();
		for(Integer trial = 0; trial < HALF_OPEN_TRIAL_REQUESTS; trial++)
		{
			savedCalls.add(dispatch(TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId())));
		}
		return savedCalls;
	}

	/**
	 * @description Prepares a test that dispatches the call row the test setup saved: resets the send counter, registers
	 * the setting and a successful response for the row's service, and reads the row. Reading comes last and writes nothing,
	 * so the test's callout still happens before anything in the test writes.
	 *
	 * @return The saved call row.
	 */
	private static ApiCall__c prepareSavedRowCall()
	{
		sendCount = 0;
		String serviceName = SavedRowOutbound.class.getName();
		registerRetryingSetting(serviceName);
		API_MockFactory.forService(serviceName).body(UTIL_String.EMPTY_JSON_RESPONSE).statusCode(API_Base.HTTP_OK).register();
		return new SEL_ApiCall().findByServiceName(serviceName)[0];
	}

	/**
	 * @description Dispatches one call while a stand-in refuses the first statements of the handler's commit with a lock
	 * refusal, and takes the stand-in away again whatever happens. The stand-in is set after the test has started, so it
	 * refuses only the commit's statements.
	 *
	 * @param apiCall The call to dispatch.
	 * @param lockProxy The stand-in that refuses the statements.
	 *
	 * @return The handler that ran the call.
	 */
	private static API_Base dispatchWithLockRefusals(ApiCall__c apiCall, DML_ThrowingLockProxy_TEST lockProxy)
	{
		try
		{
			Test.startTest();
			DML_SharingProxy.sharingProxyForTest = lockProxy;
			API_Base handler = API_Dispatcher.execute(apiCall);
			Test.stopTest();
			return handler;
		}
		finally
		{
			DML_SharingProxy.sharingProxyForTest = null;
		}
	}

	/**
	 * @description Takes a service's circuit to half-open with no trial request used. One breaker opens the circuit; a
	 * second breaker for the same circuit, with a zero cool-off and built once the clock has moved on by a millisecond,
	 * reads the cool-off as passed and moves the circuit to half-open. That state is saved, so the breaker the handler
	 * builds from its setting finds the circuit half-open.
	 *
	 * @param serviceName The service whose circuit is taken to half-open.
	 *
	 * @return The state the circuit was left in, for the test to check.
	 */
	private static UTIL_CircuitBreaker.State moveTheCircuitToHalfOpen(String serviceName)
	{
		UTIL_CircuitBreaker.monitor(serviceName).forceOpen();
		Long openedAt = Datetime.now().getTime();
		Long currentTime = openedAt;
		while(currentTime == openedAt)
		{
			currentTime = Datetime.now().getTime();
		}
		return UTIL_CircuitBreaker.monitor(serviceName).withTimeout(IMMEDIATE_CIRCUIT_TIMEOUT_SECONDS).getState();
	}

	/**
	 * @description Checks what a circuit breaker does in an org whose org cache has no space set aside. A breaker keeps
	 * its state in the org cache only, so the state an earlier breaker set cannot be saved, and a new breaker for the
	 * service, like the one the handler builds from its setting, finds no state and starts CLOSED.
	 *
	 * @param serviceName The service whose circuit the test opened.
	 */
	private static void assertTheNextBreakerStartsClosed(String serviceName)
	{
		UTIL_CircuitBreaker.State stateOfTheNextBreaker = UTIL_CircuitBreaker.monitor(serviceName).getState();
		Assert.areEqual(UTIL_CircuitBreaker.State.CLOSED, stateOfTheNextBreaker, 'Expected a new breaker to start CLOSED with no org cache space, got ' + stateOfTheNextBreaker);
	}

	/**
	 * @description Counts the open issues of a service.
	 *
	 * @param serviceName The service.
	 *
	 * @return How many issues are open for it.
	 */
	private static Integer countIssuesFor(String serviceName)
	{
		return new SEL_ApiIssue().findUnresolvedByService(serviceName).size();
	}

	/**
	 * @description Makes a random order number, the kind of value another system uses instead of a record Id.
	 *
	 * @return The order number.
	 */
	private static String newOrderNumber()
	{
		return ORDER_NUMBER_PREFIX + UTIL_Random.randomAlphanumeric(ORDER_NUMBER_RANDOM_LENGTH);
	}

	/**
	 * @description Makes a new outbound call with the given Triggering Record ID.
	 *
	 * @param serviceName The handler class the call names.
	 * @param triggeringRecordValue The Triggering Record ID the call carries: a record Id or text, such as an order number.
	 *
	 * @return The call, not yet saved.
	 */
	private static ApiCall__c newCallWithTriggeringRecordValue(String serviceName, String triggeringRecordValue)
	{
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(serviceName);
		apiCall.TriggeringRecordId__c = triggeringRecordValue;
		return apiCall;
	}

	/**
	 * @description Reads a row's retry count as an integer, null counting as zero.
	 *
	 * @param item The row.
	 *
	 * @return The retry count.
	 */
	private static Integer countRetriesOf(ApiCall__c item)
	{
		return (item.Retries__c ?? 0).intValue();
	}

	/**
	 * @description A GET handler that registers one record for the commit, counting its sends and its successes, so a
	 * test can tell a retried commit from a re-sent callout.
	 */
	public virtual class RecordSavingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Counts the send, then sends.
		 *
		 * @param requestObj The request.
		 */
		public override void sendRequest(HttpRequest requestObj)
		{
			sendCount++;
			super.sendRequest(requestObj);
		}

		/**
		 * @description Counts the success and registers the record the commit must save.
		 */
		public override void onSuccess()
		{
			successCount++;
			registerFoobar(Foobar__c.Name, SAVED_RECORD_NAME);
		}
	}

	/**
	 * @description A handler for a call that fails, under its own service name, for a call row the test setup saves. It
	 * registers a test record before it sends, so the save of the failed call has a statement the lock stand-in refuses.
	 */
	public class SavedRowFailingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Registers the record the commit must save, then prepares the request.
		 */
		public override void prepareRequest()
		{
			registerFoobar(Foobar__c.Name, SAVED_RECORD_NAME);
			super.prepareRequest();
		}
	}

	/**
	 * @description The record-saving handler under its own service name, for the call row the test setup saves, so that
	 * row is never read by the tests that dispatch a new call.
	 */
	public class SavedRowOutbound extends RecordSavingOutbound
	{
	}

	/**
	 * @description A handler that registers a record the platform refuses, so saving the handler's records fails with a
	 * DmlException the platform raised.
	 */
	public class RefusedRecordOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Registers a record whose email value the platform refuses.
		 */
		public override void onSuccess()
		{
			registerFoobar(Foobar__c.Email__c, INVALID_EMAIL);
		}
	}

	/**
	 * @description A handler that builds a DmlException and throws it after the external system responded with a success.
	 */
	public class HandlerBuiltDmlExceptionOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws a DmlException built in code, which carries no row errors.
		 */
		public override void onSuccess()
		{
			throw new DmlException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description Test-only outbound handler with no `ApiSetting__mdt` record. Deliberately
	 * minimal: `configure()` only sets the request/response DTOs the validation pipeline expects
	 * before it reaches the setting-lookup branch.
	 */
	public class TestableOutbound extends API_Outbound
	{
		/**
		 * @description Initialises the handler: identical to `API_Outbound.configure()` plus DTO
		 * setup, so the validation pipeline advances to the `setting == null` check instead of
		 * aborting earlier on a missing payload.
		 */
		public override void configure()
		{
			super.configure();
			requestPayload = new DTO_Payload();
			responsePayload = new DTO_Payload();
		}
	}

	/**
	 * @description A subscriber-shaped service that declares one required input and no triggering record,
	 * so the accessors are proven through the override path rather than the base defaults.
	 */
	public with sharing class DeclaringOutbound extends API_Outbound
	{
		/**
		 * @description Initialises the handler the way a subscriber service does: payload DTOs plus an
		 * explicit opt-out of the triggering-record requirement the base `configure()` switches on.
		 */
		public override void configure()
		{
			super.configure();
			requestPayload = new DTO_Base();
			responsePayload = new DTO_Base();
			requiresTriggeringRecord = false;
		}

		/**
		 * @description Declares the one required input the accessor is expected to read back.
		 *
		 * @return The base set plus this service's required input name.
		 */
		public override Set<String> getRequiredInputs()
		{
			Set<String> requiredInputs = super.getRequiredInputs();
			requiredInputs.add(REQUIRED_INPUT_NAME);
			return requiredInputs;
		}
	}

	/**
	 * @description A service whose override returns null, proving the accessor never hands null to a caller.
	 */
	public with sharing class NullDeclaringOutbound extends API_Outbound
	{
		/**
		 * @description Returns null deliberately, standing in for a subscriber override that forgets the
		 * empty-set contract.
		 *
		 * @return Always null.
		 */
		public override Set<String> getRequiredInputs()
		{
			return null;
		}
	}

	/**
	 * @description A GET handler with in-memory payloads and no triggering record, the base of this class's retry
	 * handlers: a GET, so a callout that got no response is safe to repeat.
	 */
	public virtual class RetryProbeOutbound extends API_Outbound
	{
		/**
		 * @description Sets the payloads and clears the triggering-record requirement.
		 */
		public override virtual void configure()
		{
			super.configure();
			requestPayload = new DTO_Base();
			responsePayload = new DTO_Base();
			requiresTriggeringRecord = false;
		}

		/**
		 * @description A GET, so a repeat is safe.
		 *
		 * @return GET.
		 */
		public override virtual HttpMethod getHttpMethod()
		{
			return HttpMethod.GET;
		}

		/**
		 * @description Registers one new test record for the handler's commit to save, with one field set, so a handler
		 * can give its commit a record the platform saves or one it refuses.
		 *
		 * @param field The field to set on the record.
		 * @param value The value the field gets.
		 */
		protected void registerFoobar(SObjectField field, Object value)
		{
			doInsert(TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().withOverride(field, value).build());
		}
	}

	/**
	 * @description The external system responds with 408 in the status test.
	 */
	public class RequestTimeoutOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 425 in the status test.
	 */
	public class TooEarlyOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 429 in the status test.
	 */
	public class TooManyRequestsOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 500 in the status test.
	 */
	public class InternalServerErrorOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 502 in the status test.
	 */
	public class BadGatewayOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 503 in the status test.
	 */
	public class ServiceUnavailableOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 504 in the status test.
	 */
	public class GatewayTimeoutOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 400 in the status test.
	 */
	public class BadRequestOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description A GET handler for calls whose Triggering Record ID is an order number. Its request payload counts how
	 * often the framework asks it to fill itself, and the handler counts its sends.
	 */
	public class OrderNumberOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Sets the request payload that notes what the framework gives it.
		 */
		public override void configure()
		{
			super.configure();
			requestPayload = new RecordNotingPayload();
		}

		/**
		 * @description Counts the send, then sends.
		 *
		 * @param requestObj The request.
		 */
		public override void sendRequest(HttpRequest requestObj)
		{
			sendCount++;
			super.sendRequest(requestObj);
		}
	}

	/**
	 * @description A GET handler for the saved call whose Triggering Record ID is an order number, in the test that
	 * resolves its open issue.
	 */
	public class OrderNumberResolvingOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description A GET handler for the saved call whose Triggering Record ID is a record Id in its short form, in the
	 * test that resolves its open issue.
	 */
	public class ShortRecordIdResolvingOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description A request payload that notes each time the framework asks it to fill itself, and the record Id it was
	 * given.
	 */
	public class RecordNotingPayload extends DTO_Base
	{
		/**
		 * @description Notes the request to fill the payload and the record Id it came with.
		 *
		 * @param recordId The record Id the framework gave, or null when there is none.
		 */
		public override void populate(Id recordId)
		{
			populateCount++;
			populatedRecordId = recordId;
		}
	}

	/**
	 * @description The external system responds with 401 in the status test.
	 */
	public class UnauthorizedOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 404 in the status test.
	 */
	public class NotFoundOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 302 in the status test.
	 */
	public class FoundOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description The external system responds with 409 in the status test, with the default set of retryable statuses.
	 */
	public class ConflictOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description A POST handler: a POST that got no response and carried no Idempotency-Key is not safe to repeat.
	 */
	public virtual class PostTransportOutbound extends RetryProbeOutbound
	{
		/**
		 * @description A POST, so a repeat is not safe without a key.
		 *
		 * @return POST.
		 */
		public override HttpMethod getHttpMethod()
		{
			return HttpMethod.POST;
		}
	}

	/**
	 * @description A PATCH handler: a PATCH that got no response and carried no Idempotency-Key is not safe to repeat.
	 */
	public virtual class PatchTransportOutbound extends RetryProbeOutbound
	{
		/**
		 * @description A PATCH, so a repeat is not safe without a key.
		 *
		 * @return PATCH.
		 */
		public override HttpMethod getHttpMethod()
		{
			return HttpMethod.PATCH;
		}
	}

	/**
	 * @description A DELETE handler: a DELETE is safe to repeat.
	 */
	public virtual class DeleteTransportOutbound extends RetryProbeOutbound
	{
		/**
		 * @description A DELETE, whose enum value is DELETION.
		 *
		 * @return DELETION.
		 */
		public override HttpMethod getHttpMethod()
		{
			return HttpMethod.DELETION;
		}
	}

	/**
	 * @description A PUT handler: a PUT is safe to repeat.
	 */
	public virtual class PutTransportOutbound extends RetryProbeOutbound
	{
		/**
		 * @description A PUT, so a repeat is safe.
		 *
		 * @return PUT.
		 */
		public override HttpMethod getHttpMethod()
		{
			return HttpMethod.PUT;
		}
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 500 in the server-error test.
	 */
	public class InternalServerErrorPatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 502 in the server-error test.
	 */
	public class BadGatewayPatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 408 in the not-processed test.
	 */
	public class RequestTimeoutPatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 425 in the not-processed test.
	 */
	public class TooEarlyPatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 429 in the not-processed test.
	 */
	public class TooManyRequestsPatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PATCH without an Idempotency-Key to which the external system responds with 503 in the not-processed test.
	 */
	public class ServiceUnavailablePatchOutbound extends PatchTransportOutbound
	{
	}

	/**
	 * @description A PUT to which the external system responds with 500 in the safe-method test.
	 */
	public class InternalServerErrorPutOutbound extends PutTransportOutbound
	{
	}

	/**
	 * @description A PUT to which the external system responds with 502 in the safe-method test.
	 */
	public class BadGatewayPutOutbound extends PutTransportOutbound
	{
	}

	/**
	 * @description A PUT to which the external system responds with 504 in the safe-method test.
	 */
	public class GatewayTimeoutPutOutbound extends PutTransportOutbound
	{
	}

	/**
	 * @description A DELETE to which the external system responds with 500 in the safe-method test.
	 */
	public class InternalServerErrorDeleteOutbound extends DeleteTransportOutbound
	{
	}

	/**
	 * @description A DELETE to which the external system responds with 502 in the safe-method test.
	 */
	public class BadGatewayDeleteOutbound extends DeleteTransportOutbound
	{
	}

	/**
	 * @description A DELETE to which the external system responds with 504 in the safe-method test.
	 */
	public class GatewayTimeoutDeleteOutbound extends DeleteTransportOutbound
	{
	}

	/**
	 * @description A POST handler that lists System.CalloutException, taking responsibility for repeating a POST without an Idempotency-Key.
	 */
	public class PostOptingInCalloutOutbound extends PostTransportOutbound
	{
		/**
		 * @description Opts the callout exception in.
		 *
		 * @return The callout exception type.
		 */
		public override Set<Type> getRetryableExceptionTypes()
		{
			return new Set<Type> {System.CalloutException.class};
		}
	}

	/**
	 * @description A POST handler whose createRequest() override sends a request of its own, copied from the framework's
	 * request without any of its headers, so the request sent carries no Idempotency-Key although the framework worked
	 * one out.
	 */
	public class KeyDroppingPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Builds the framework's request, then returns a new request with the same method, endpoint and body
		 * and none of its headers.
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return The request that is sent, without the Idempotency-Key header.
		 */
		@SuppressWarnings('PMD.KernNoRawHttp')
		public override HttpRequest createRequest(String requestBody)
		{
			HttpRequest frameworkRequest = super.createRequest(requestBody);
			HttpRequest requestWithoutTheKey = new HttpRequest();
			requestWithoutTheKey.setMethod(frameworkRequest.getMethod());
			if(String.isNotBlank(frameworkRequest.getEndpoint()))
			{
				requestWithoutTheKey.setEndpoint(frameworkRequest.getEndpoint());
			}
			if(String.isNotBlank(frameworkRequest.getBody()))
			{
				requestWithoutTheKey.setBody(frameworkRequest.getBody());
			}
			return requestWithoutTheKey;
		}
	}

	/**
	 * @description A POST handler whose createRequest() override sets the Idempotency-Key header itself when the request
	 * has none, on a call with no stamped key and Idempotency Enabled off, so the framework works out no key of its own.
	 * A key already on the request (one recorded by an earlier attempt) is kept, as an idempotency key must be.
	 */
	public virtual class KeySettingPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Builds the framework's request and, when it carries no key, sets one of the handler's own on it,
		 * keeping the key in keySetByTheHandler.
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return The request that is sent, with an Idempotency-Key header.
		 */
		public override HttpRequest createRequest(String requestBody)
		{
			HttpRequest keyedRequest = super.createRequest(requestBody);
			if(String.isBlank(keyedRequest.getHeader(API_Base.HEADER_IDEMPOTENCY_KEY)))
			{
				keySetByTheHandler = UTIL_Random.randomName();
				keyedRequest.setHeader(API_Base.HEADER_IDEMPOTENCY_KEY, keySetByTheHandler);
			}
			return keyedRequest;
		}
	}

	/**
	 * @description The key-setting handler under its own service name, for the saved call row that carries a recorded
	 * key, so that row is never read by the tests that dispatch a new call.
	 */
	public class SavedKeySettingPostOutbound extends KeySettingPostOutbound
	{
	}

	/**
	 * @description A POST handler whose createRequest() override lets the framework build the request (working out a key
	 * under Idempotency Enabled), then throws before the send.
	 */
	public class KeyComputedThenThrowingPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Builds the framework's request, then throws.
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return Never returns.
		 */
		public override HttpRequest createRequest(String requestBody)
		{
			super.createRequest(requestBody);
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that says GET but whose createRequest() override sends the request as a POST, with no
	 * Idempotency-Key.
	 */
	public class MethodChangingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Builds the framework's request as a GET, then changes its method to POST.
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return The request that is sent, as a POST.
		 */
		public override HttpRequest createRequest(String requestBody)
		{
			HttpRequest postRequest = super.createRequest(requestBody);
			postRequest.setMethod(API_Base.toHttpString(HttpMethod.POST));
			return postRequest;
		}
	}

	/**
	 * @description A handler whose createRequest() override sends its request with the method written in lower case.
	 */
	public class LowerCaseMethodOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Builds the framework's request, then sets its method to "post".
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return The request that is sent.
		 */
		public override HttpRequest createRequest(String requestBody)
		{
			HttpRequest builtRequest = super.createRequest(requestBody);
			builtRequest.setMethod(API_Base.toHttpString(HttpMethod.POST).toLowerCase());
			return builtRequest;
		}
	}

	/**
	 * @description A handler that declares GET and whose createRequest() override sends HEAD, a method the call record's
	 * picklist does not hold.
	 */
	public class HeadSendingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Builds the framework's request, then sets its method to HEAD.
		 *
		 * @param requestBody The body content of the request.
		 *
		 * @return The request that is sent.
		 */
		public override HttpRequest createRequest(String requestBody)
		{
			HttpRequest builtRequest = super.createRequest(requestBody);
			builtRequest.setMethod(HEAD_METHOD);
			return builtRequest;
		}
	}

	/**
	 * @description A POST handler whose self-retry scheduling is suppressed, as the async chain's step sets up the handler it runs.
	 */
	public class SuppressedPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Suppresses this instance's self-retry scheduling, then processes the call. The suppression is set
		 * here and not in configure(), which runs while the handler is still being built, before its own fields are set.
		 *
		 * @param apiCall The API call being processed.
		 */
		public override void process(ApiCall__c apiCall)
		{
			suppressSelfRetryScheduling();
			super.process(apiCall);
		}
	}

	/**
	 * @description A GET handler whose strategy denylists the callout exception.
	 */
	public class DenylistingGetOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Wraps the default strategy in a denylist of the callout exception.
		 *
		 * @return The denylisting strategy.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			return UTIL_Retry.dontRetryOnException(super.createRetryStrategy(), new Set<Type> {System.CalloutException.class});
		}
	}

	/**
	 * @description A GET handler whose strategy allows only the callout exception, which a status failure never carries.
	 */
	public class AllowlistingStatusOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Wraps the default strategy in an allowlist of the callout exception.
		 *
		 * @return The allowlisting strategy.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			return UTIL_Retry.retryOnlyOnException(super.createRetryStrategy(), new Set<Type> {System.CalloutException.class});
		}
	}

	/**
	 * @description A handler that adds 409 to the statuses a retry may follow.
	 */
	public class ConflictRetryingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Adds the conflict status to the default set.
		 *
		 * @return The default statuses plus 409.
		 */
		public override Set<Integer> getRetryableStatusCodes()
		{
			Set<Integer> codes = super.getRetryableStatusCodes();
			codes.add(API_Base.HTTP_CONFLICT);
			return codes;
		}
	}

	/**
	 * @description A handler whose status set is null, which reads as no retryable status.
	 */
	public class NullStatusSetOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Returns null on purpose.
		 *
		 * @return Always null.
		 */
		public override Set<Integer> getRetryableStatusCodes()
		{
			return null;
		}
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 500 in the server-error test.
	 */
	public class InternalServerErrorPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 502 in the server-error test.
	 */
	public class BadGatewayPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 504 in the server-error test.
	 */
	public class GatewayTimeoutPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 408 in the not-processed test.
	 */
	public class RequestTimeoutPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 425 in the not-processed test.
	 */
	public class TooEarlyPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 429 in the not-processed test.
	 */
	public class TooManyRequestsPostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST without an Idempotency-Key to which the external system responds with 503 in the not-processed test.
	 */
	public class ServiceUnavailablePostOutbound extends PostTransportOutbound
	{
	}

	/**
	 * @description A POST handler that adds 409 to the statuses a retry may follow, its own choice for its unsafe requests.
	 */
	public class ConflictRetryingPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Adds the conflict status to the default set.
		 *
		 * @return The default statuses plus 409.
		 */
		public override Set<Integer> getRetryableStatusCodes()
		{
			Set<Integer> codes = super.getRetryableStatusCodes();
			codes.add(API_Base.HTTP_CONFLICT);
			return codes;
		}
	}

	/**
	 * @description A POST handler that leaves 500 out of the statuses a retry may follow.
	 */
	public class ServerErrorExcludingPostOutbound extends PostTransportOutbound
	{
		/**
		 * @description Removes the internal server error status from the default set.
		 *
		 * @return The default statuses without 500.
		 */
		public override Set<Integer> getRetryableStatusCodes()
		{
			Set<Integer> codes = super.getRetryableStatusCodes();
			codes.remove(API_Base.HTTP_INTERNAL_SERVER_ERROR);
			return codes;
		}
	}

	/**
	 * @description A handler whose parseResponse() throws after a successful response and whose onSuccess() counts its runs.
	 */
	public virtual class ParseThrowingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws while reading the response.
		 */
		public override void parseResponse()
		{
			throw new JSONException(MESSAGE_HANDLER_THREW);
		}

		/**
		 * @description Counts the run, so a test proves onSuccess() did not run.
		 */
		public override void onSuccess()
		{
			successCount++;
		}
	}

	/**
	 * @description The parse-throwing GET handler with the JSON exception opted in.
	 */
	public virtual class ParseThrowingOptedInGetOutbound extends ParseThrowingOutbound
	{
		/**
		 * @description Opts the JSON exception in.
		 *
		 * @return The JSON exception type.
		 */
		public override Set<Type> getRetryableExceptionTypes()
		{
			return new Set<Type> {System.JSONException.class};
		}
	}

	/**
	 * @description The opted-in parse-throwing handler as a POST without an Idempotency-Key.
	 */
	public class ParseThrowingOptedInPostOutbound extends ParseThrowingOptedInGetOutbound
	{
		/**
		 * @description A POST, so a repeat after a success is not safe.
		 *
		 * @return POST.
		 */
		public override HttpMethod getHttpMethod()
		{
			return HttpMethod.POST;
		}
	}

	/**
	 * @description A handler whose prepareRequest() throws before the send.
	 */
	public virtual class PrepareThrowingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws before the request is built.
		 */
		public override void prepareRequest()
		{
			throw new NullPointerException();
		}
	}

	/**
	 * @description The prepare-throwing handler with the null pointer exception opted in.
	 */
	public class PrepareThrowingOptedInOutbound extends PrepareThrowingOutbound
	{
		/**
		 * @description Opts the null pointer exception in.
		 *
		 * @return The null pointer exception type.
		 */
		public override Set<Type> getRetryableExceptionTypes()
		{
			return new Set<Type> {System.NullPointerException.class};
		}
	}

	/**
	 * @description A handler whose authorisation token fetch throws a callout exception from its own code.
	 */
	public class TokenThrowingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws a callout exception while the headers are set.
		 *
		 * @return Never returns.
		 */
		public override String getAuthorisationToken()
		{
			throw new CalloutException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that refuses the retry from parseResponse() and whose onSuccess() counts its runs.
	 */
	public virtual class RefusingParseOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the retry while reading the response.
		 */
		public override void parseResponse()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}

		/**
		 * @description Counts the run, so a test proves onSuccess() did not run.
		 */
		public override void onSuccess()
		{
			successCount++;
		}
	}

	/**
	 * @description A handler whose parseResponse() says the external system refused the request in a success body.
	 */
	public class RefusingRequestInParseOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the request while reading the response.
		 */
		public override void parseResponse()
		{
			throw new UTIL_Exceptions.RequestRefusedException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that throws the refusal from onSuccess(), where the external system has already acted.
	 */
	public class RefusingRequestInOnSuccessOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses after the response was read.
		 */
		public override void onSuccess()
		{
			throw new UTIL_Exceptions.RequestRefusedException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that refuses the retry from prepareRequest().
	 */
	public class RefusingPrepareOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the retry before the request is built.
		 */
		public override void prepareRequest()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler whose self-retry scheduling is suppressed, as the async chain's step sets up the handler it
	 * runs, and that refuses the retry from prepareRequest().
	 */
	public class SuppressedRefusingPrepareOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Suppresses this instance's self-retry scheduling, then processes the call.
		 *
		 * @param apiCall The API call being processed.
		 */
		public override void process(ApiCall__c apiCall)
		{
			suppressSelfRetryScheduling();
			super.process(apiCall);
		}

		/**
		 * @description Refuses the retry before the request is built.
		 */
		public override void prepareRequest()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that refuses the retry from onSuccess().
	 */
	public class RefusingOnSuccessOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the retry after a successful response.
		 */
		public override void onSuccess()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that refuses the retry from createRetryStrategy().
	 */
	public class RefusingStrategyOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the retry instead of building a strategy.
		 *
		 * @return Never returns.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler whose createRetryStrategy() says the external system refused the request.
	 */
	public class RefusingRequestInStrategyOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the request instead of building a strategy.
		 *
		 * @return Never returns.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			throw new UTIL_Exceptions.RequestRefusedException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description The parse-refusing handler with the refusal's own type opted in.
	 */
	public class RefusingOptedInOutbound extends RefusingParseOutbound
	{
		/**
		 * @description Opts the refusal's own type in.
		 *
		 * @return The refusal type.
		 */
		public override Set<Type> getRetryableExceptionTypes()
		{
			return new Set<Type> {UTIL_Exceptions.PermanentFailureException.class};
		}
	}

	/**
	 * @description A handler that refuses the call from getValidationErrors().
	 */
	public class RefusingValidationOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the call during validation.
		 *
		 * @return Never returns.
		 */
		public override List<String> getValidationErrors()
		{
			throw new UTIL_Exceptions.PermanentFailureException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler whose own validation accepts every call, without the framework's checks.
	 */
	public class ValidationSkippingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Accepts every call.
		 *
		 * @return Always false: nothing is refused.
		 */
		protected override Boolean performValidation()
		{
			return false;
		}
	}

	/**
	 * @description A POST handler that sends the value of its password parameter as the request body, so a test can see
	 * which value was sent.
	 */
	public class SecretSendingOutbound extends PostTransportOutbound
	{
		/**
		 * @description Sends the password parameter as the body.
		 *
		 * @return The value of the password parameter.
		 */
		public override String getBody()
		{
			return inputs.get(SECRET_PARAMETER_NAME);
		}
	}

	/**
	 * @description A POST handler whose run fails before it reads its call: it throws before the framework gives it the
	 * call record.
	 */
	public class ThrowsBeforeReadingOutbound extends PostTransportOutbound
	{
		/**
		 * @description Throws before the framework reads the call.
		 *
		 * @param apiCall The call to send; it is never read.
		 */
		public override void process(ApiCall__c apiCall)
		{
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler whose strategy reads the response body and refuses a retry the body marks as permanent.
	 */
	public class BodyReadingStrategyOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Refuses the retry when the body carries the permanent marker.
		 *
		 * @return A strategy that never retries, or the default.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			return result.responseBody.contains(PERMANENT_BODY_MARKER) ? UTIL_Retry.linear().withMaxRetries(0) : super.createRetryStrategy();
		}
	}

	/**
	 * @description A handler whose createRetryStrategy() throws.
	 */
	public class ThrowingStrategyOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws instead of building a strategy.
		 *
		 * @return Never returns.
		 */
		public override UTIL_Retry.Strategy createRetryStrategy()
		{
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler whose handleError override throws.
	 */
	public class ThrowingHandleErrorOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Throws while handling the failure.
		 *
		 * @param exceptionThrown The failure being handled.
		 */
		public override void handleError(Exception exceptionThrown)
		{
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_HANDLER_THREW);
		}
	}

	/**
	 * @description A handler that completes, the other call of a batch whose first handler fails.
	 */
	public class CompletingOutbound extends RetryProbeOutbound
	{
	}

	/**
	 * @description A handler that counts how many times the framework runs its onCommitWorkStarting override.
	 */
	public class CommitWorkStartingOutbound extends RetryProbeOutbound
	{
		/**
		 * @description Keeps the framework's own work before the save, then counts the run.
		 */
		public override void onCommitWorkStarting()
		{
			super.onCommitWorkStarting();
			commitWorkStartingCount++;
		}
	}

	/**
	 * @description Minimal DTO: any payload satisfies the base-level DTO check. Its contents are
	 * irrelevant because the test aborts at the setting-lookup branch before any HTTP work fires.
	 */
	@JsonAccess(serializable='always' deserializable='always')
	public class DTO_Payload extends DTO_JsonBase
	{
	}
}
